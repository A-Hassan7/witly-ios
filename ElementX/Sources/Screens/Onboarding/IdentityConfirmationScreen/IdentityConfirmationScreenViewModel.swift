//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial
// Please see LICENSE files in the repository root for full details.
//

import Combine
import SwiftUI

typealias IdentityConfirmationScreenViewModelType = StateStoreViewModelV2<IdentityConfirmationScreenViewState, IdentityConfirmationScreenViewAction>

class IdentityConfirmationScreenViewModel: IdentityConfirmationScreenViewModelType, IdentityConfirmationScreenViewModelProtocol {
    private let userSession: UserSessionProtocol
    
    // WITLY SEAM (saved-code)
    private let witlySavedCode: WitlySavedRecoveryCode?
    private let witlySavedCodeTimeout: Duration
    private var witlyCouldNotReadCode = false
    @CancellableTask private var witlySavedCodeTask: Task<Void, Never>?
    @CancellableTask private var witlySavedCodeTimer: Task<Void, Never>?
    
    // WITLY SEAM (identity-reset)
    private let witlyReplaceMissingIdentity: () async -> WitlyMissingIdentity
    private let witlyReplacedTimeout: Duration
    private let witlyLookForWayIn: () async -> WitlyIdentityWayIn
    private let witlyCanDeleteAccount: Bool
    private var witlyWayIn = WitlyIdentityWayIn.possible
    private var witlyHasLookedForIdentity = false
    private var witlyIsLookingForIdentity = false
    private var witlyHasCheckedAgain = false
    private var witlyCannotFinish = false
    
    // WITLY SEAM (log-out question)
    private let witlyLogoutCheck: WitlyLogoutCheck
    private let witlyIndicators: UserIndicatorControllerProtocol?
    @CancellableTask private var witlyLogoutTask: Task<Void, Never>?
    
    private let actionsSubject: PassthroughSubject<IdentityConfirmationScreenViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<IdentityConfirmationScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(userSession: UserSessionProtocol, userSettings: UserSettings,
         witlySavedCode: WitlySavedRecoveryCode? = nil, witlySavedCodeTimeout: Duration = .seconds(30),
         witlyNotificationCenter: NotificationCenter = .default,
         witlyReplaceMissingIdentity: @escaping () async -> WitlyMissingIdentity = { .notMissing }, witlyReplacedTimeout: Duration = .seconds(10),
         witlyLookForWayIn: @escaping () async -> WitlyIdentityWayIn = { .possible }, witlyCanDeleteAccount: Bool = WitlyConfig.isAccountDeletionEnabled,
         witlyLogoutCheck: WitlyLogoutCheck? = nil, witlyIndicators: UserIndicatorControllerProtocol? = nil) {
        self.userSession = userSession
        self.witlySavedCode = witlySavedCode
        self.witlySavedCodeTimeout = witlySavedCodeTimeout
        self.witlyReplaceMissingIdentity = witlyReplaceMissingIdentity
        self.witlyReplacedTimeout = witlyReplacedTimeout
        self.witlyLookForWayIn = witlyLookForWayIn
        self.witlyCanDeleteAccount = witlyCanDeleteAccount
        self.witlyLogoutCheck = witlyLogoutCheck ?? WitlyLogoutCheck(clientProxy: userSession.clientProxy)
        self.witlyIndicators = witlyIndicators
        
        super.init(initialViewState: IdentityConfirmationScreenViewState(isUnverified: userSession.sessionSecurityStatePublisher.value.verificationState == .unverified,
                                                                         learnMoreURL: userSettings.app.deviceVerificationURL,
                                                                         userProfile: userSession.clientProxy.userProfilePublisher.value,
                                                                         witlyCanDeleteAccount: witlyCanDeleteAccount), // WITLY SEAM (account-deletion)
                   mediaProvider: userSession.mediaProvider)
        
        Task { [weak self] in
            for await state in userSession.sessionSecurityStatePublisher.values {
                // We need to call this inside an AsyncSequence otherwise there's a race condition when the method suspends.
                await self?.updateWithSessionSecurityState(state)
            }
        }
        .store(in: &cancellables)
        
        userSession.clientProxy.userProfilePublisher
            .receive(on: DispatchQueue.main)
            .weakAssign(to: \.state.userProfile, on: self)
            .store(in: &cancellables)
        
        witlyNotificationCenter.publisher(for: UIApplication.didBecomeActiveNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.witlyLookForSavedCodeAgain() }
            .store(in: &cancellables)
    }
    
    // MARK: - Public
    
    override func process(viewAction: IdentityConfirmationScreenViewAction) {
        MXLog.info("View model: received view action: \(viewAction)")
        switch viewAction {
        case .otherDevice:
            actionsSubject.send(.otherDevice)
        case .recoveryKey:
            actionsSubject.send(.recoveryKey)
        case .witlyRetrySavedCode:
            guard !state.witlySaysCodeHasChanged else { return }
            witlyTrySavedCode()
        case .skip:
            actionsSubject.send(.skip)
        case .witlyCheckAgain:
            witlyCheckAgain()
        case .witlyDeleteAccount:
            guard state.witlyIsLocked else { return }
            actionsSubject.send(.witlyDeleteAccount)
        case .witlyStartFresh: // WITLY SEAM (start-fresh)
            guard state.witlyIsLocked else { return }
            actionsSubject.send(.witlyStartFresh)
        case .witlyLostCode:
            witlyOpenLostCode()
        case .reset:
            witlyReset()
        case .logout:
            witlyAskBeforeLogout()
        }
    }
    
    /// WITLY SEAM (start-fresh): as when the page opened, also the code saved on this phone. Only the homeserver's answer makes the page say that
    /// the code has changed.
    func witlyLookAgain() {
        guard state.isUnverified else { return }
        state.availableActions = nil
        state.witlyCheckedAgain = nil
        witlyHasLookedForIdentity = false
        if state.witlySavedCode != .trying {
            state.witlySavedCode = .untried
        }
        Task { [weak self] in
            guard let self else { return }
            await updateWithSessionSecurityState(userSession.sessionSecurityStatePublisher.value)
        }
    }
    
    // MARK: - Private
    
    private func updateWithSessionSecurityState(_ sessionSecurityState: SessionSecurityState) async {
        state.isUnverified = sessionSecurityState.verificationState == .unverified
        
        // Note: Until the actions are unset, there's a disabled action button with a loading spinner.
        
        guard sessionSecurityState.verificationState == .unverified else {
            // WITLY SEAM (log-out question): not while the state isn't known, as just after a start. The page stays then.
            if sessionSecurityState.verificationState == .verified {
                witlyStopAskingBeforeLogout()
            }
            return
        }
        
        // WITLY SEAM (identity-reset): what it does changes the state too. Whoever looks goes on with the newest one.
        guard !witlyIsLookingForIdentity else { return }
        
        // Continue to show the loading action button until we know that there's a recovery set up.
        // https://github.com/element-hq/element-x-ios/issues/4699
        guard sessionSecurityState.recoveryState != .unknown else {
            return
        }
        
        // WITLY SEAM (saved-code): once by itself, and only when there is something for a code to open.
        if state.witlySavedCode == .untried, [.enabled, .incomplete].contains(sessionSecurityState.recoveryState) {
            witlyTrySavedCode()
        }
        
        var availableActions: [IdentityConfirmationScreenViewState.AvailableActions] = []
        
        if case let .success(hasDevicesToVerifyAgainst) = await userSession.clientProxy.hasDevicesToVerifyAgainst(),
           hasDevicesToVerifyAgainst {
            availableActions.append(.interactiveVerification)
        }
        
        if sessionSecurityState.recoveryState == .enabled || sessionSecurityState.recoveryState == .incomplete {
            availableActions.append(.recovery)
        }
        
        // WITLY SEAM (identity-reset): once by itself, and with every "Try again".
        if availableActions.isEmpty, !witlyHasLookedForIdentity {
            witlyHasLookedForIdentity = true
            await witlyLookForIdentity()
            let newState = userSession.sessionSecurityStatePublisher.value
            guard newState == sessionSecurityState else {
                await updateWithSessionSecurityState(newState)
                return
            }
        }
        
        // WITLY SEAM (account-deletion): known before the buttons show. Without an answer the page says what it said before.
        if !availableActions.isEmpty || state.witlyOffersReset {
            state.witlyIsLocked = false
        } else if witlyWayIn != .noAnswer {
            // What only this phone can finish gets a second try first, by the user. One that failed for now may work at the next.
            let isLocked = witlyWayIn == .nothing || (witlyWayIn == .onlyThisPhone && witlyCannotFinish && witlyHasCheckedAgain)
            state.witlyIsLocked = isLocked && witlyCanDeleteAccount
        }
        
        state.availableActions = availableActions
    }
    
    /// WITLY SEAM (identity-reset): when it repaired the sign-up, the page goes on loading until the flow moves on by itself.
    private func witlyLookForIdentity() async {
        witlyIsLookingForIdentity = true
        defer { witlyIsLookingForIdentity = false }
        let outcome = await witlyReplaceMissingIdentity()
        state.witlyOffersReset = WitlyIdentityReset.isOffered || outcome == .needsReset
        if outcome == .replaced || outcome == .signedDevice {
            try? await Task.sleep(for: witlyReplacedTimeout)
        }
        witlyCannotFinish = outcome == .cannotFinish
        witlyWayIn = [.notMissing, .cannotFinish].contains(outcome) ? await witlyLookForWayIn() : .possible
    }
    
    /// WITLY SEAM (identity-reset): looks once more first, as the reset is a trap as soon as the homeserver has an identity.
    private func witlyReset() {
        guard state.witlyOffersReset, let availableActions = state.availableActions else { return }
        state.availableActions = nil
        let oldState = userSession.sessionSecurityStatePublisher.value
        Task { [weak self] in
            await self?.witlyLookForIdentity()
            guard let self else { return }
            let newState = userSession.sessionSecurityStatePublisher.value
            guard newState == oldState else {
                await updateWithSessionSecurityState(newState)
                return
            }
            state.availableActions = availableActions
            if state.witlyOffersReset {
                actionsSubject.send(.reset(hasConfirmationOptions: !availableActions.isEmpty))
            }
        }
    }
    
    /// WITLY SEAM (identity-reset): asks once more what the page asked when it opened. The button shows "Loading…" for at least
    /// a second. A device that is confirmed by then moves the flow on by itself.
    private func witlyCheckAgain() {
        guard state.witlyOffersCheckAgain else { return }
        state.availableActions = nil
        state.witlyCheckedAgain = nil
        witlyHasLookedForIdentity = false
        witlyHasCheckedAgain = true
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self else { return }
            await updateWithSessionSecurityState(userSession.sessionSecurityStatePublisher.value)
            if state.witlyOffersCheckAgain {
                let isUnclear = witlyWayIn == .noAnswer || (witlyWayIn == .onlyThisPhone && !witlyCannotFinish)
                state.witlyCheckedAgain = isUnclear ? .noAnswer : .unchanged
            }
        }
    }
    
    /// WITLY SEAM (account-deletion): the next page offers to delete the account, so it asks for another device once more first.
    /// Without an answer that page names both, as there may be one.
    private func witlyOpenLostCode() {
        guard state.witlyLostCode != nil, let shownActions = state.availableActions else { return }
        state.availableActions = nil
        Task { [weak self, clientProxy = userSession.clientProxy] in
            let look = ExpiringTaskRunner { @MainActor in try await clientProxy.hasDevicesToVerifyAgainst().get() }
            let hasDevice = try? await look.run(timeout: .seconds(10))
            guard let self, state.isUnverified else { return }
            
            let actions = state.availableActions ?? shownActions
            let withDevice = actions.contains(.interactiveVerification) ? actions : [.interactiveVerification] + actions
            state.availableActions = hasDevice == true ? withDevice : actions
            guard state.witlyLostCode != nil, let lost = WitlyLostCode(availableActions: hasDevice == false ? actions : withDevice) else { return }
            actionsSubject.send(.witlyLostCode(lost))
        }
    }
    
    /// WITLY SEAM (log-out question): Element signs out at once. The page also shows on a device that was in use, and what
    /// arrived there may exist nowhere else. After a sign-up that was cut off the phone even has the only keys of the identity.
    /// It asks here, as an alert of the flow behind would close this page.
    private func witlyAskBeforeLogout() {
        witlyIndicators?.submitIndicator(.init(id: Self.witlyLoadingID, type: .modal, title: L10n.commonLoading, persistent: true), delay: .milliseconds(300))
        witlyLogoutTask = Task { [weak self, witlyLogoutCheck, witlyIndicators] in
            defer { witlyIndicators?.retractIndicatorWithId(Self.witlyLoadingID) }
            await witlyLogoutCheck.ask(id: IdentityConfirmationScreenAlertType.logout) {
                self?.state.bindings.alertInfo = $0
            } logOut: {
                self?.actionsSubject.send(.logoutWithoutConfirmation)
            }
        }
    }
    
    private static let witlyLoadingID = "\(IdentityConfirmationScreenViewModel.self)-Loading"
    
    /// WITLY SEAM (log-out question): once the device is confirmed the next page comes, and "Loading…" would lie over it until the look is over.
    private func witlyStopAskingBeforeLogout() {
        guard witlyLogoutTask != nil else { return }
        witlyLogoutTask = nil
        witlyIndicators?.retractIndicatorWithId(Self.witlyLoadingID)
    }
    
    /// WITLY SEAM (saved-code): the actions stay hidden meanwhile. When it worked the flow moves on by itself, as it does
    /// after typing the code. If that doesn't happen in time, the user gets the actions back.
    private func witlyTrySavedCode() {
        guard let witlySavedCode, state.witlySavedCode != .trying else { return }
        state.witlySavedCode = .trying
        state.witlyIsSavedCodeOutdated = false
        state.witlyIsSavedCodeReplaced = false
        witlyCouldNotReadCode = false
        
        witlySavedCodeTask = Task { [weak self] in
            let outcome = await witlySavedCode.confirmDevice()
            guard !Task.isCancelled, outcome != .confirmed else { return }
            // A code can be useless without a newer one being there, and then the page must not say that the code has changed.
            let isReplaced = outcome == .failed ? await witlySavedCode.current() == .outdated : false
            let isOutdated = outcome == .failed && !isReplaced ? await witlySavedCode.currentToConfirm() == .outdated : isReplaced
            guard let self, !Task.isCancelled else { return }
            witlySavedCodeTimer = nil
            state.witlyIsSavedCodeOutdated = isOutdated
            state.witlyIsSavedCodeReplaced = isReplaced && witlySavedCode.hasAccountCode
            witlyCouldNotReadCode = outcome == .unreadable
            state.witlySavedCode = outcome == .notSaved ? .notSaved : .failed
        }
        witlySavedCodeTimer = Task { [weak self, witlySavedCodeTimeout] in
            try? await Task.sleep(for: witlySavedCodeTimeout)
            guard let self, !Task.isCancelled else { return }
            state.witlySavedCode = .failed
        }
    }
    
    /// WITLY SEAM (saved-code): a code that couldn't be read on the locked phone, or that iCloud Keychain brought since.
    /// One that already failed is only tried again when the user asks.
    private func witlyLookForSavedCodeAgain() {
        guard !witlyIsLookingForIdentity, [.notSaved, .failed].contains(state.witlySavedCode),
              witlyCouldNotReadCode || witlySavedCode?.hasUntriedCode == true else { return }
        witlyTrySavedCode()
    }
}

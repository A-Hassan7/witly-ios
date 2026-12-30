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
    private let userIndicatorController: UserIndicatorControllerProtocol
    
    // WITLY SEAM (saved-code)
    private let witlySavedCode: WitlySavedRecoveryCode?
    private let witlySavedCodeTimeout: Duration
    private var witlyCouldNotReadCode = false
    @CancellableTask private var witlySavedCodeTask: Task<Void, Never>?
    @CancellableTask private var witlySavedCodeTimer: Task<Void, Never>?
    
    // WITLY SEAM (identity-reset)
    private let witlyReplaceMissingIdentity: () async -> WitlyMissingIdentity
    private let witlyReplacedTimeout: Duration
    private var witlyHasLookedForIdentity = false
    
    private let actionsSubject: PassthroughSubject<IdentityConfirmationScreenViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<IdentityConfirmationScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(userSession: UserSessionProtocol, appSettings: AppSettings, userIndicatorController: UserIndicatorControllerProtocol,
         witlySavedCode: WitlySavedRecoveryCode? = nil, witlySavedCodeTimeout: Duration = .seconds(30),
         witlyNotificationCenter: NotificationCenter = .default,
         witlyReplaceMissingIdentity: @escaping () async -> WitlyMissingIdentity = { .notMissing }, witlyReplacedTimeout: Duration = .seconds(10)) {
        self.userSession = userSession
        self.userIndicatorController = userIndicatorController
        self.witlySavedCode = witlySavedCode
        self.witlySavedCodeTimeout = witlySavedCodeTimeout
        self.witlyReplaceMissingIdentity = witlyReplaceMissingIdentity
        self.witlyReplacedTimeout = witlyReplacedTimeout
        
        super.init(initialViewState: IdentityConfirmationScreenViewState(learnMoreURL: appSettings.deviceVerificationURL))
        
        Task { [weak self] in
            for await state in userSession.sessionSecurityStatePublisher.values {
                // We need to call this inside an AsyncSequence otherwise there's a race condition when the method suspends.
                await self?.updateWithSessionSecurityState(state)
            }
        }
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
            witlyTrySavedCode()
        case .skip:
            actionsSubject.send(.skip)
        case .witlyCheckAgain:
            witlyCheckAgain()
        case .reset:
            witlyReset()
        case .logout:
            confirmLogout()
        }
    }
    
    // MARK: - Private
    
    private func updateWithSessionSecurityState(_ sessionSecurityState: SessionSecurityState) async {
        if sessionSecurityState.verificationState == .unknown {
            showLoadingIndicator()
        } else {
            hideLoadingIndicator()
        }
        
        // Note: Until the actions are unset, there's a disabled action button with a loading spinner.
        
        guard sessionSecurityState.verificationState == .unverified else {
            return
        }
        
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
            guard userSession.sessionSecurityStatePublisher.value.verificationState == .unverified else { return }
        }
        
        state.availableActions = availableActions
    }
    
    /// WITLY SEAM (identity-reset): when it repaired the sign-up, the page goes on loading until the flow moves on by itself.
    private func witlyLookForIdentity() async {
        let outcome = await witlyReplaceMissingIdentity()
        state.witlyOffersReset = WitlyIdentityReset.isOffered || outcome == .needsReset
        if outcome == .replaced || outcome == .signedDevice {
            try? await Task.sleep(for: witlyReplacedTimeout)
        }
    }
    
    /// WITLY SEAM (identity-reset): looks once more first, as the reset is a trap as soon as the homeserver has an identity.
    private func witlyReset() {
        guard state.witlyOffersReset, let availableActions = state.availableActions else { return }
        state.availableActions = nil
        Task { [weak self] in
            await self?.witlyLookForIdentity()
            guard let self, userSession.sessionSecurityStatePublisher.value.verificationState == .unverified else { return }
            state.availableActions = availableActions
            if state.witlyOffersReset {
                actionsSubject.send(.reset)
            }
        }
    }
    
    /// WITLY SEAM (identity-reset): asks once more what the page asked when it opened. The button shows "Loading…" for at least
    /// a second. A device that is confirmed by then moves the flow on by itself.
    private func witlyCheckAgain() {
        guard state.witlyOffersCheckAgain else { return }
        state.availableActions = nil
        witlyHasLookedForIdentity = false
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self else { return }
            await updateWithSessionSecurityState(userSession.sessionSecurityStatePublisher.value)
        }
    }
    
    /// WITLY SEAM (saved-code): the actions stay hidden meanwhile. When it worked the flow moves on by itself, as it does
    /// after typing the code. If that doesn't happen in time, the user gets the actions back.
    private func witlyTrySavedCode() {
        guard let witlySavedCode, state.witlySavedCode != .trying else { return }
        state.witlySavedCode = .trying
        witlyCouldNotReadCode = false
        
        witlySavedCodeTask = Task { [weak self] in
            let outcome = await witlySavedCode.confirmDevice()
            guard let self, !Task.isCancelled, outcome != .confirmed else { return }
            witlySavedCodeTimer = nil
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
        guard [.notSaved, .failed].contains(state.witlySavedCode),
              witlyCouldNotReadCode || witlySavedCode?.hasUntriedCode == true else { return }
        witlyTrySavedCode()
    }
    
    private func confirmLogout() {
        // We need to show the confirmation within this flow as letting the UserSession flow do it results in the
        // onboarding flow's modal being dismissed (by SwiftUI, not us). However we don't need any of the additional
        // checks made in the UserSession flow as the user's account isn't verified so there's no much they can do unless
        // they complete verification.
        state.bindings.alertInfo = .init(id: .logout,
                                         title: L10n.screenSignoutConfirmationDialogTitle,
                                         message: L10n.screenSignoutConfirmationDialogContent,
                                         primaryButton: .init(title: L10n.screenSignoutConfirmationDialogSubmit, role: .destructive) { [weak self] in
                                             self?.actionsSubject.send(.logoutConfirmed)
                                         })
    }
    
    private static let loadingIndicatorIdentifier = "\(IdentityConfirmationScreenViewModel.self)-Loading"
    
    private func showLoadingIndicator() {
        userIndicatorController.submitIndicator(UserIndicator(id: Self.loadingIndicatorIdentifier,
                                                              type: .modal,
                                                              title: L10n.commonLoading,
                                                              persistent: true))
    }
    
    private func hideLoadingIndicator() {
        userIndicatorController.retractIndicatorWithId(Self.loadingIndicatorIdentifier)
    }
}

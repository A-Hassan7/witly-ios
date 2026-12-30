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
    
    private let actionsSubject: PassthroughSubject<IdentityConfirmationScreenViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<IdentityConfirmationScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(userSession: UserSessionProtocol, userSettings: UserSettings,
         witlySavedCode: WitlySavedRecoveryCode? = nil, witlySavedCodeTimeout: Duration = .seconds(30),
         witlyNotificationCenter: NotificationCenter = .default) {
        self.userSession = userSession
        self.witlySavedCode = witlySavedCode
        self.witlySavedCodeTimeout = witlySavedCodeTimeout
        
        super.init(initialViewState: IdentityConfirmationScreenViewState(isUnverified: userSession.sessionSecurityStatePublisher.value.verificationState == .unverified,
                                                                         learnMoreURL: userSettings.app.deviceVerificationURL,
                                                                         userProfile: userSession.clientProxy.userProfilePublisher.value),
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
            witlyTrySavedCode()
        case .skip:
            actionsSubject.send(.skip)
        case .reset:
            actionsSubject.send(.reset(hasConfirmationOptions: state.availableActions?.isEmpty == false))
        case .logout:
            // There's nothing to lose before the identity is confirmed, so there's no need to ask for confirmation.
            actionsSubject.send(.logoutWithoutConfirmation)
        }
    }
    
    // MARK: - Private
    
    private func updateWithSessionSecurityState(_ sessionSecurityState: SessionSecurityState) async {
        state.isUnverified = sessionSecurityState.verificationState == .unverified
        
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
        
        state.availableActions = availableActions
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
}

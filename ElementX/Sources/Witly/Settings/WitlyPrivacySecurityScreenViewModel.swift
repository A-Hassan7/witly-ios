//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

enum WitlyPrivacySecurityScreenViewModelAction {
    case recoveryCode
    case screenLock
    case shareAnalytics
}

enum WitlyPrivacySecurityScreenViewAction {
    case recoveryCode
    case screenLock
    case shareAnalytics
}

struct WitlyPrivacySecurityScreenViewState: BindableState {
    var showRecoveryCode = false
    var showRecoveryCodeBadge = false
    let showShareAnalytics: Bool
    
    /// Mirrors the guards the inherited Settings screen applied to its Encryption row.
    mutating func update(with securityState: SessionSecurityState) {
        switch (securityState.verificationState, securityState.recoveryState) {
        case (.unknown, _):
            showRecoveryCode = false
            showRecoveryCodeBadge = false
        case (.verified, .disabled), (.verified, .incomplete):
            showRecoveryCode = true
            showRecoveryCodeBadge = true
        default:
            showRecoveryCode = true
            showRecoveryCodeBadge = false
        }
    }
}

typealias WitlyPrivacySecurityScreenViewModelType = StateStoreViewModelV2<WitlyPrivacySecurityScreenViewState, WitlyPrivacySecurityScreenViewAction>

/// Only routes to the existing screens; it never touches recovery, app lock or analytics state.
class WitlyPrivacySecurityScreenViewModel: WitlyPrivacySecurityScreenViewModelType {
    private let actionsSubject: PassthroughSubject<WitlyPrivacySecurityScreenViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyPrivacySecurityScreenViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(userSession: UserSessionProtocol, appSettings: AppSettings) {
        super.init(initialViewState: .init(showShareAnalytics: appSettings.canPromptForAnalytics))
        
        userSession.sessionSecurityStatePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] securityState in
                self?.state.update(with: securityState)
            }
            .store(in: &cancellables)
    }
    
    override func process(viewAction: WitlyPrivacySecurityScreenViewAction) {
        switch viewAction {
        case .recoveryCode:
            actionsSubject.send(.recoveryCode)
        case .screenLock:
            actionsSubject.send(.screenLock)
        case .shareAnalytics:
            actionsSubject.send(.shareAnalytics)
        }
    }
}

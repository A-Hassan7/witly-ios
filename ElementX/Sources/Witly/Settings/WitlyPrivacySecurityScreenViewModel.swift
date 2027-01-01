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
    case useGeneralArea(Bool)
}

struct WitlyPrivacySecurityScreenViewState: BindableState {
    var showRecoveryCode = false
    var showRecoveryCodeBadge = false
    /// There is a code, but the user hasn't kept it yet.
    var isCodeNotKept = false
    let showShareAnalytics: Bool
    /// Ask Witly may send roughly where the user is with a question.
    var usesGeneralArea = false
    var isLocationRefused = false
    
    /// Mirrors the guards the inherited Settings screen applied to its Encryption row.
    mutating func update(with securityState: SessionSecurityState, codeReminder: WitlyCodeReminder.Status = .kept) {
        isCodeNotKept = securityState.recoveryState == .enabled && codeReminder.isKept == false
        switch (securityState.verificationState, securityState.recoveryState) {
        case (.unknown, _):
            showRecoveryCode = false
            showRecoveryCodeBadge = false
        case (.verified, .disabled), (.verified, .incomplete):
            showRecoveryCode = true
            showRecoveryCodeBadge = true
        default:
            showRecoveryCode = true
            showRecoveryCodeBadge = isCodeNotKept && codeReminder.isDue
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
    
    private let area: WitlyAskArea
    
    init(userSession: UserSessionProtocol, appSettings: AppSettings, area: WitlyAskArea, codeReminder: WitlyCodeReminder? = nil) {
        self.area = area
        super.init(initialViewState: .init(showShareAnalytics: appSettings.canPromptForAnalytics,
                                           usesGeneralArea: area.isOn,
                                           isLocationRefused: area.isRefused))
        
        userSession.sessionSecurityStatePublisher
            .combineLatest((codeReminder ?? userSession.clientProxy.witlyCodeReminder).statuses)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] securityState, codeReminder in
                self?.state.update(with: securityState, codeReminder: codeReminder)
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
        case .useGeneralArea(let isOn):
            if isOn {
                // Shows as on while the iPhone's own question is up.
                state.usesGeneralArea = true
                Task {
                    await area.turnOn()
                    showArea()
                }
            } else {
                area.turnOff()
                showArea()
            }
        }
    }
    
    private func showArea() {
        state.usesGeneralArea = area.isOn
        state.isLocationRefused = area.isRefused
    }
}

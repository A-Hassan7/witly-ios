//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Testing

@MainActor
struct WitlyPrivacySecurityScreenViewModelTests {
    @Test
    func rowsRouteToTheExistingScreens() async throws {
        let viewModel = makeViewModel()
        
        var deferred = deferFulfillment(viewModel.actionsPublisher) { $0 == .recoveryCode }
        viewModel.context.send(viewAction: .recoveryCode)
        try await deferred.fulfill()
        
        deferred = deferFulfillment(viewModel.actionsPublisher) { $0 == .screenLock }
        viewModel.context.send(viewAction: .screenLock)
        try await deferred.fulfill()
        
        deferred = deferFulfillment(viewModel.actionsPublisher) { $0 == .shareAnalytics }
        viewModel.context.send(viewAction: .shareAnalytics)
        try await deferred.fulfill()
    }
    
    @Test
    func recoveryCodeFollowsTheInheritedEncryptionGuards() {
        var state = WitlyPrivacySecurityScreenViewState(showShareAnalytics: true)
        
        state.update(with: .init(verificationState: .unknown, recoveryState: .enabled))
        #expect(!state.showRecoveryCode)
        #expect(!state.showRecoveryCodeBadge)
        
        state.update(with: .init(verificationState: .verified, recoveryState: .enabled))
        #expect(state.showRecoveryCode)
        #expect(!state.showRecoveryCodeBadge)
        
        state.update(with: .init(verificationState: .verified, recoveryState: .disabled))
        #expect(state.showRecoveryCode)
        #expect(state.showRecoveryCodeBadge)
        
        state.update(with: .init(verificationState: .verified, recoveryState: .incomplete))
        #expect(state.showRecoveryCodeBadge)
    }
    
    @Test
    func shareAnalyticsFollowsTheAnalyticsPromptAvailability() {
        let appSettings = AppSettings.volatile()
        let viewModel = WitlyPrivacySecurityScreenViewModel(userSession: UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: "@alice:example.com")))),
                                                            appSettings: appSettings,
                                                            area: .inert())
        #expect(viewModel.context.viewState.showShareAnalytics == appSettings.canPromptForAnalytics)
    }
    
    private func makeViewModel() -> WitlyPrivacySecurityScreenViewModel {
        WitlyPrivacySecurityScreenViewModel(userSession: UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: "@alice:example.com")))),
                                            appSettings: .volatile(),
                                            area: .inert())
    }
}

extension WitlyPrivacySecurityScreenViewModelAction: Equatable { }

//
// Copyright 2026 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
@testable import ElementX
import Testing

@MainActor
struct EncryptionResetScreenViewModelTests {
    @Test
    func resetWithConfirmationOptionsAsksForConfirmation() {
        let viewModel = makeViewModel(mode: .hasConfirmationOptions)
        
        viewModel.context.send(viewAction: .reset)
        
        #expect(viewModel.context.alertInfo != nil)
    }
    
    /// WITLY SEAM (identity-reset): Element doesn't ask here.
    @Test(arguments: [EncryptionResetScreenMode.noOptionsWithEncryptedRooms, .noOptionsWithoutEncryptedRooms])
    func resetWithoutOptionsAsksForConfirmation(mode: EncryptionResetScreenMode) async throws {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.resetIdentityReturnValue = .success(nil)
        let viewModel = makeViewModel(mode: mode, clientProxy: clientProxy)
        
        let notYet = deferFailure(viewModel.actionsPublisher, timeout: .milliseconds(300)) { _ in true }
        viewModel.context.send(viewAction: .reset)
        try await notYet.fulfill()
        #expect(!clientProxy.resetIdentityCalled)
        let alert = try #require(viewModel.context.alertInfo)
        #expect(alert.primaryButton.title == L10n.screenResetEncryptionConfirmationAlertAction)
        #expect(alert.secondaryButton?.title == L10n.actionCancel)
        #expect(alert.secondaryButton?.role == .cancel)
        
        let deferred = deferFulfillment(viewModel.actionsPublisher) {
            if case .resetFinished = $0 {
                true
            } else {
                false
            }
        }
        alert.primaryButton.action?()
        try await deferred.fulfill()
        
        #expect(clientProxy.resetIdentityCallsCount == 1)
    }
    
    /// WITLY SEAM (log-out question): Element signs out at once.
    @Test
    func signOutAsksFirst() async throws {
        let viewModel = makeViewModel(mode: .noOptionsWithEncryptedRooms)
        
        let notYet = deferFailure(viewModel.actionsPublisher, timeout: .milliseconds(300)) { _ in true }
        viewModel.context.send(viewAction: .signOut)
        try await notYet.fulfill()
        let alert = try #require(viewModel.context.alertInfo)
        #expect(alert.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        
        let deferred = deferFulfillment(viewModel.actionsPublisher) {
            if case .logoutWithoutConfirmation = $0 {
                true
            } else {
                false
            }
        }
        alert.primaryButton.action?()
        try await deferred.fulfill()
    }
    
    /// WITLY SEAM (unsent-messages)
    @Test(arguments: [2, nil] as [Int?])
    func signOutNamesUnsentMessages(unsent: Int?) async throws {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.witlyUnsentMessageCountReturnValue = unsent
        let viewModel = makeViewModel(mode: .noOptionsWithEncryptedRooms, clientProxy: clientProxy)
        
        let asked = deferFulfillment(viewModel.context.observe(\.viewState.bindings.alertInfo)) { $0 != nil }
        viewModel.context.send(viewAction: .signOut)
        try await asked.fulfill()
        let sentence = unsent == nil ? UntranslatedL10n.screenWitlyLogoutMaybeUnsent : UntranslatedL10n.screenWitlyLogoutUnsent(2)
        #expect(viewModel.context.alertInfo?.message == sentence)
        #expect(viewModel.context.alertInfo?.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
        #expect(viewModel.context.alertInfo?.secondaryButton?.title == L10n.actionCancel)
    }
    
    @Test
    func modeWithConfirmationOptionsIgnoresEncryptedRooms() async {
        // Encrypted rooms only choose between the no options modes, so skip going through every room when there are options.
        var checkedForRooms = false
        let mode = await EncryptionResetScreenMode(hasConfirmationOptions: true) {
            checkedForRooms = true
            return false
        }
        
        #expect(mode == .hasConfirmationOptions)
        #expect(!mode.isResetTheOnlyOption)
        #expect(!checkedForRooms)
    }
    
    @Test
    func modeWithoutOptions() async {
        let withEncryptedRooms = await EncryptionResetScreenMode(hasConfirmationOptions: false) { true }
        let withoutEncryptedRooms = await EncryptionResetScreenMode(hasConfirmationOptions: false) { false }
        
        #expect(withEncryptedRooms == .noOptionsWithEncryptedRooms)
        #expect(withEncryptedRooms.isResetTheOnlyOption)
        #expect(withoutEncryptedRooms == .noOptionsWithoutEncryptedRooms)
        #expect(withoutEncryptedRooms.isResetTheOnlyOption)
    }
    
    @Test
    func cancelIsForwarded() async throws {
        let viewModel = makeViewModel(mode: .hasConfirmationOptions)
        
        let deferred = deferFulfillment(viewModel.actionsPublisher) {
            if case .cancel = $0 {
                true
            } else {
                false
            }
        }
        viewModel.context.send(viewAction: .cancel)
        try await deferred.fulfill()
    }
    
    // MARK: - Helpers
    
    private func makeViewModel(mode: EncryptionResetScreenMode, clientProxy: ClientProxyMock = ClientProxyMock(.init())) -> EncryptionResetScreenViewModel {
        EncryptionResetScreenViewModel(clientProxy: clientProxy,
                                       mode: mode,
                                       userIndicatorController: UserIndicatorControllerMock()) { true } // WITLY SEAM (identity-reset): it may start
    }
}

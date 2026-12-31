//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

/// The page that switches the message backup off, when the backup turns out to be off already.
@MainActor
struct WitlyKeyBackupPageTests {
    private let backup = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.enabled)
    private let controller = SecureBackupControllerMock(.init())
    private let viewModel: SecureBackupKeyBackupScreenViewModel
    
    init() {
        controller.keyBackupState = backup.asCurrentValuePublisher()
        viewModel = SecureBackupKeyBackupScreenViewModel(secureBackupController: controller, userIndicatorController: nil)
    }
    
    @Test
    func thePageClosesWhenTheBackupIsOffAlready() async throws {
        let isDone = deferFulfillment(viewModel.actions) { $0 == .done }
        backup.send(.unknown)
        // A tap just before it closes.
        viewModel.context.send(viewAction: .toggleBackup)
        #expect(viewModel.context.alertInfo == nil)
        try await isDone.fulfill()
    }
    
    @Test
    func aTryThatFailedKeepsThePageAndCanBeRepeated() async throws {
        var closed = 0
        let cancellable = viewModel.actions.sink { _ in closed += 1 }
        controller.disableClosure = { [backup] in
            backup.send(.disabling)
            backup.send(.unknown)
            return .failure(.failedDisablingBackup)
        }
        
        for tries in 1...2 {
            viewModel.context.send(viewAction: .toggleBackup)
            let switchOff = try #require(viewModel.context.alertInfo?.primaryButton.action)
            switchOff()
            for _ in 0..<500 where controller.disableCallsCount < tries {
                try await Task.sleep(for: .milliseconds(10))
            }
            try await Task.sleep(for: .milliseconds(50))
            #expect(controller.disableCallsCount == tries)
            #expect(closed == 0)
        }
        cancellable.cancel()
    }
}

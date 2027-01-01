//
// Copyright 2026 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
@testable import ElementX
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

@MainActor
struct SecureBackupControllerTests {
    private struct TestError: Error { }
    
    private let encryption = EncryptionSDKMock()
    private let controller: SecureBackupController
    
    init() {
        encryption.backupStateListenerListenerReturnValue = TaskHandleSDKMock()
        encryption.recoveryStateListenerListenerReturnValue = TaskHandleSDKMock()
        encryption.recoveryStateReturnValue = .unknown // WITLY SEAM (log-out question)
        encryption.backupStateReturnValue = .unknown // WITLY SEAM (kept-code)
        encryption.restoreMissingBackupRecoveryKeyReturnValue = .backupExists // WITLY SEAM (kept-code)
        controller = SecureBackupController(encryption: encryption)
    }
    
    // MARK: - Generating and activating a recovery key
    
    @Test
    func generatingAKeyDoesNotActivateIt() {
        let key = controller.generateRecoveryKey()
        
        #expect(!key.isEmpty)
        #expect(!encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerCalled)
    }
    
    @Test
    func eachGeneratedKeyIsDifferent() {
        #expect(controller.generateRecoveryKey() != controller.generateRecoveryKey())
    }
    
    @Test
    func activatingWithoutAGeneratedKeyFails() async {
        let result = await controller.activateRecoveryKey()
        
        #expect(result.isFailure(.failedActivatingRecoveryKey))
        #expect(!encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerCalled)
    }
    
    @Test
    func activatingUsesTheGeneratedKey() async throws {
        let generatedKey = controller.generateRecoveryKey()
        var activatedKey: String?
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { _, key, progressListener in
            activatedKey = key?.toBase58()
            progressListener.onUpdate(status: .done(recoveryKey: generatedKey))
            return generatedKey
        }
        
        let deferred = deferFulfillment(controller.recoveryState) { $0 == .enabled }
        let result = await controller.activateRecoveryKey()
        try await deferred.fulfill()
        
        #expect(result.isSuccess)
        #expect(activatedKey == generatedKey)
    }
    
    @Test
    func aKeyCanOnlyBeActivatedOnce() async {
        _ = controller.generateRecoveryKey()
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerReturnValue = "key"
        
        #expect(await controller.activateRecoveryKey().isSuccess)
        #expect(await controller.activateRecoveryKey().isFailure(.failedActivatingRecoveryKey))
        #expect(encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerCallsCount == 1)
    }
    
    @Test
    func failingToActivateKeepsTheKeyForARetry() async {
        let generatedKey = controller.generateRecoveryKey()
        var activatedKeys = [String?]()
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { _, key, _ in
            activatedKeys.append(key?.toBase58())
            if activatedKeys.count == 1 {
                throw TestError()
            }
            return generatedKey
        }
        
        #expect(await controller.activateRecoveryKey().isFailure(.failedActivatingRecoveryKey))
        #expect(await controller.activateRecoveryKey().isSuccess)
        #expect(activatedKeys == [generatedKey, generatedKey])
    }
    
    @Test
    func roomKeyUploadErrorsFailTheActivation() async {
        _ = controller.generateRecoveryKey()
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { _, _, progressListener in
            progressListener.onUpdate(status: .roomKeyUploadError)
            // The listener hops to the main actor, so give it the chance to run before returning.
            for _ in 0..<10 {
                await Task.yield()
            }
            return "key"
        }
        
        #expect(await controller.activateRecoveryKey().isFailure(.failedActivatingRecoveryKey))
    }
    
    @Test
    func activatingMovesThroughTheSettingUpState() async throws {
        _ = controller.generateRecoveryKey()
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { _, _, progressListener in
            progressListener.onUpdate(status: .creatingRecoveryKey)
            return "key"
        }
        
        let deferred = deferFulfillment(controller.recoveryState) { $0 == .settingUp }
        _ = await controller.activateRecoveryKey()
        try await deferred.fulfill()
    }
    
    /// WITLY SEAM (log-out question): the SDK doesn't report it, and what it said before can arrive after the error.
    @Test("When a new key fails half-way the recovery is what it really is again, and no longer being set up",
          arguments: [(RecoveryState.disabled, SecureBackupRecoveryState.disabled), (.enabled, .enabled), (.incomplete, .incomplete)], [true, false])
    func failingHalfWayEndsTheSettingUpState(states: (RecoveryState, SecureBackupRecoveryState), arrivesBeforeTheError: Bool) async throws {
        encryption.recoveryStateReturnValue = states.0
        var seen = [SecureBackupRecoveryState]()
        let cancellable = controller.recoveryState.sink { seen.append($0) }
        defer { cancellable.cancel() }
        _ = controller.generateRecoveryKey()
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { _, _, progressListener in
            progressListener.onUpdate(status: .creatingRecoveryKey)
            if arrivesBeforeTheError {
                try await Task.sleep(for: .milliseconds(200))
            }
            throw TestError()
        }
        
        #expect(await controller.activateRecoveryKey().isFailure(.failedActivatingRecoveryKey))
        // Until what the SDK said before has arrived.
        try await Task.sleep(for: .milliseconds(200))
        #expect(controller.recoveryState.value == states.1)
        #expect(seen.contains(.settingUp) || !arrivesBeforeTheError, "Or this proves nothing.")
    }
    
    @Test
    func passphraseKeysAreActivatedStraightAway() async {
        var activatedKey: SecretStorageKey?
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { _, key, _ in
            activatedKey = key
            return "passphrase-key"
        }
        
        let result = await controller.generateRecoveryKey(withPassphrase: "a passphrase")
        
        guard case .success(let recoveryKey) = result else {
            Issue.record("Expected the key to be generated.")
            return
        }
        #expect(recoveryKey == "passphrase-key")
        #expect(activatedKey != nil)
    }
    
    @Test
    func withoutAPassphraseARandomKeyIsActivated() async {
        var activatedKey: SecretStorageKey?
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { _, key, _ in
            activatedKey = key
            return "random-key"
        }
        
        _ = await controller.generateRecoveryKey(withPassphrase: nil)
        
        #expect(activatedKey != nil)
    }
    
    @Test
    func failingToActivateAPassphraseKeyIsReported() async {
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerThrowableError = TestError()
        
        let result = await controller.generateRecoveryKey(withPassphrase: nil)
        
        #expect(result.isFailure(.failedGeneratingRecoveryKey))
    }
    
    // MARK: - Checking a recovery key
    
    @Test
    func checkingARecoveryKeyRecoversWithIt() async {
        var recoveredKey: String?
        encryption.recoverRecoveryKeyClosure = { recoveredKey = $0 }
        
        let result = await controller.checkRecoveryKey("the key")
        
        #expect(result.isSuccess)
        #expect(recoveredKey == "the key")
    }
    
    @Test
    func anIncorrectRecoveryKeyFailsTheCheck() async {
        encryption.recoverRecoveryKeyClosure = { _ in throw TestError() }
        
        #expect(await controller.checkRecoveryKey("not the key").isFailure(.failedConfirmingRecoveryKey))
    }
}

private extension Result where Failure == SecureBackupControllerError {
    var isSuccess: Bool {
        if case .success = self {
            true
        } else {
            false
        }
    }
    
    func isFailure(_ error: SecureBackupControllerError) -> Bool {
        if case .failure(let failure) = self {
            failure == error
        } else {
            false
        }
    }
}

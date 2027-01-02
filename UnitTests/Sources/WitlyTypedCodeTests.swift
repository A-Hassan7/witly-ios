//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// What a typed recovery code does with the message backup. A backup that the server has is never deleted or replaced. The server and the SDK are
/// stand-ins, and every code is invented.
@MainActor
final class WitlyTypedCodeTests {
    private let server = Server()
    
    /// Both pages where a code is typed.
    nonisolated enum Page: CaseIterable {
        case confirm, check
    }
    
    private func type(_ code: String, on page: Page, _ controller: SecureBackupController) async -> SecureBackupControllerError? {
        let result = page == .confirm ? await controller.confirmRecoveryKey(code) : await controller.checkRecoveryKey(code)
        return if case .failure(let error) = result { error } else { nil }
    }
    
    // MARK: - What the SDK is asked
    
    @Test("A right code is only read with at first, then a missing backup is looked for, and nothing that can replace one is called", arguments: Page.allCases)
    func rightCode(page: Page) async {
        let controller = server.controller()
        #expect(await type("right-code", on: page, controller) == nil)
        #expect(server.calls == ["recover", "restore"])
        #expect(server.kept == ["right-code"])
    }
    
    @Test("With a wrong code, or one that nobody could compare, nothing looks for a backup, and no code is saved",
          arguments: [(WitlyRecoveryCodeCheck.Result.outdated, SecureBackupControllerError.failedConfirmingRecoveryKey),
                      (.notConnected, .witlyNotConnected), (.unknown, .witlyCodeUnclear)], Page.allCases)
    func codeThatIsNotRight(answer: (result: WitlyRecoveryCodeCheck.Result, error: SecureBackupControllerError), page: Page) async {
        server.comparison = answer.result
        let controller = server.controller()
        #expect(await type("wrong-code", on: page, controller) == answer.error)
        #expect(server.calls == ["recover"])
        #expect(server.kept.isEmpty)
    }
    
    @Test("A wrong code is said to be replaced only if it was the account's. Without a clear answer nobody asks", arguments: Page.allCases, [true, false])
    func replacedCode(page: Page, wasTheAccounts: Bool) async {
        server.replaced = wasTheAccounts ? ["old-code"] : []
        server.comparison = .outdated
        let controller = server.controller()
        #expect(await type("old-code", on: page, controller) == (wasTheAccounts ? .witlyCodeReplaced : .failedConfirmingRecoveryKey))
        #expect(server.calls == ["recover"])
        #expect(server.kept.isEmpty)
        
        for (result, error) in [(WitlyRecoveryCodeCheck.Result.notConnected, SecureBackupControllerError.witlyNotConnected), (.unknown, .witlyCodeUnclear)] {
            server.comparison = result
            #expect(await type("old-code", on: page, controller) == error)
        }
    }
    
    // MARK: - The key of the backup is missing under a right code
    
    @Test("When the request for the key of the backup fails once the right code works all the same, and the backup stays", arguments: Page.allCases)
    func lostRequest(page: Page) async {
        server.failingRecoveries = 1
        let controller = server.controller()
        #expect(await type("right-code", on: page, controller) == nil)
        #expect(server.calls == ["recover", "restore", "recover"])
        #expect(server.kept == ["right-code"])
    }
    
    @Test("When it fails again the code isn't called wrong", arguments: Page.allCases)
    func lostRequestTwice(page: Page) async {
        server.failingRecoveries = 2
        let controller = server.controller()
        #expect(await type("right-code", on: page, controller) == .witlyCodeUnclear)
        #expect(server.kept.isEmpty)
    }
    
    @Test("A backup with a key that nobody here has stays as it is, and the page says that the code is right", arguments: Page.allCases, [0, 1])
    func unknownKey(page: Page, failingRecoveries: Int) async {
        server.failingRecoveries = failingRecoveries
        server.outcomes = [.keyUnknown]
        let controller = server.controller()
        #expect(await type("right-code", on: page, controller) == .witlyBackupStaysClosed)
        #expect(server.calls == ["recover", "restore"], "Another try wouldn't help.")
        
        controller.witlyConnectionIsBack()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(server.calls.count == 2)
    }
    
    // MARK: - Again
    
    @Test("After an error, or when the key wasn't stored, it is tried once more at once", arguments: [nil, .keyNotStored] as [MissingBackupOutcome?], Page.allCases)
    func triesAgain(first: MissingBackupOutcome?, page: Page) async {
        server.outcomes = [first, .restored]
        let controller = server.controller()
        #expect(await type("right-code", on: page, controller) == nil)
        #expect(server.calls == ["recover", "restore", "restore"])
    }
    
    @Test("If that doesn't help either, a code that works is still right, one whose backup it can't open yet isn't, and the connection brings another try",
          arguments: [(nil, nil), (.keyNotStored, .witlyCodeUnclear)] as [(MissingBackupOutcome?, SecureBackupControllerError?)])
    func triesAgainLater(outcome: MissingBackupOutcome?, error: SecureBackupControllerError?) async throws {
        server.outcomes = [outcome, outcome, .backupExists]
        let controller = server.controller()
        #expect(await type("right-code", on: .confirm, controller) == error)
        #expect(server.restores == 2)
        
        server.comparison = .notConnected
        controller.witlyConnectionIsBack()
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.restores == 2, "Nothing is sent before the server has said that the code still counts.")
        
        server.comparison = .works
        controller.witlyConnectionIsBack()
        try await waitUntil { server.restores == 3 }
        try await Task.sleep(for: .milliseconds(100))
        controller.witlyConnectionIsBack()
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.restores == 3, "Now it is in order.")
    }
    
    @Test("A code that was changed meanwhile isn't tried again")
    func changedMeanwhile() async throws {
        server.outcomes = [nil, nil]
        let controller = server.controller()
        _ = await controller.confirmRecoveryKey("right-code")
        server.comparison = .outdated
        controller.witlyConnectionIsBack()
        try await Task.sleep(for: .milliseconds(100))
        server.comparison = .works
        controller.witlyConnectionIsBack()
        try await Task.sleep(for: .milliseconds(100))
        #expect(server.restores == 2)
    }
    
    @Test("The same code typed twice at the same time is looked at once")
    func typedTwice() async {
        server.restoreTakes = .milliseconds(200)
        let controller = server.controller()
        async let first = controller.confirmRecoveryKey("right-code")
        async let second = controller.confirmRecoveryKey("right-code")
        _ = await (first, second)
        #expect(server.restores == 1)
    }
    
    // MARK: - Switched off
    
    @Test("With the backup switched off a right code is right, and no backup is made")
    func switchedOff() async {
        server.outcomes = [.backupsDisabled]
        let controller = server.controller()
        #expect(await type("right-code", on: .confirm, controller) == nil)
        #expect(server.calls == ["recover", "restore"])
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

@MainActor
private final class Server {
    /// How the code compares with the server's.
    var comparison = WitlyRecoveryCodeCheck.Result.works
    /// What was the account's code once.
    var replaced = [String]()
    /// How often `recover` fails before it works, as when a request gets lost. A code that isn't right always fails.
    var failingRecoveries = 0
    /// What `restoreMissingBackup` finds, one after the other. Nil is an error, and after the last one all is in order.
    var outcomes = [MissingBackupOutcome?]()
    var restoreTakes = Duration.zero
    private(set) var calls = [String]()
    private(set) var kept = [String]()
    
    var restores: Int {
        calls.filter { $0 == "restore" }.count
    }
    
    func controller() -> SecureBackupController {
        let encryption = EncryptionSDKMock(.init())
        encryption.backupStateReturnValue = .enabled
        encryption.backupExistsOnServerReturnValue = true
        encryption.recoverRecoveryKeyClosure = { [unowned self] _ in
            calls.append("recover")
            guard comparison == .works, failingRecoveries == 0 else {
                failingRecoveries = max(failingRecoveries - 1, 0)
                throw RecoveryError.SecretStorage(errorMessage: "invented")
            }
        }
        encryption.restoreMissingBackupRecoveryKeyClosure = { [unowned self] _ in
            calls.append("restore")
            try await Task.sleep(for: restoreTakes)
            let next: MissingBackupOutcome? = outcomes.isEmpty ? .backupExists : outcomes.removeFirst()
            guard let outcome = next else {
                throw RecoveryError.Client(source: .Generic(msg: "invented", details: nil))
            }
            return outcome
        }
        // What can delete or replace a backup.
        encryption.recoverAndFixBackupRecoveryKeyClosure = { [unowned self] _ in calls.append("recoverAndFixBackup") }
        encryption.enableBackupsClosure = { [unowned self] in calls.append("enableBackups") }
        encryption.disableRecoveryClosure = { [unowned self] in calls.append("disableRecovery") }
        return SecureBackupController(encryption: encryption, witlyKeepCode: { [unowned self] in kept.append($0) },
                                      witlyCheckCode: { [unowned self] _ in comparison },
                                      witlyIsReplaced: { [unowned self] in replaced.contains($0) })
    }
}

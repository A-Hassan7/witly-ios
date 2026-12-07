//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

private final class WitlyRecoveryCodeStoringMock: WitlyRecoveryCodeStoring, @unchecked Sendable {
    private var storedCodes: [String: WitlyRecoveryCode] = [:]
    /// Number of `saveCode` calls that should throw a transient, non-conflict error before
    /// succeeding — simulates a recoverable Keychain failure.
    var failingAttemptCount = 0
    private(set) var saveCallCount = 0
    
    func loadCode(for account: WitlyCanonicalAccount) throws -> WitlyRecoveryCode? {
        storedCodes[account.canonicalKey]
    }
    
    func saveCode(_ code: WitlyRecoveryCode, for account: WitlyCanonicalAccount) throws {
        saveCallCount += 1
        if saveCallCount <= failingAttemptCount {
            throw WitlyRecoveryCodeStoreError.writeFailed
        }
        if let existing = storedCodes[account.canonicalKey], existing != code {
            throw WitlyRecoveryCodeStoreError.conflict
        }
        storedCodes[account.canonicalKey] = code
    }
}

struct WitlyRecoveryCodePersisterTests {
    private let account = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com")
    private let code = WitlyRecoveryCode(rawValue: "fake-recovery-code-1234")
    
    @Test
    func persistsSuccessfully() async throws {
        let store = WitlyRecoveryCodeStoringMock()
        let persister = WitlyRecoveryCodePersister(store: store, retryCount: 3, retryDelay: .milliseconds(1))
        
        let result = await persister.persist(code, for: account)
        
        #expect(result == .persisted)
        #expect(try store.loadCode(for: account) == code)
    }
    
    @Test
    func retriesOnTransientFailureThenSucceeds() async {
        let store = WitlyRecoveryCodeStoringMock()
        store.failingAttemptCount = 2
        let persister = WitlyRecoveryCodePersister(store: store, retryCount: 3, retryDelay: .milliseconds(1))
        
        let result = await persister.persist(code, for: account)
        
        #expect(result == .persisted)
        #expect(store.saveCallCount == 3)
    }
    
    @Test
    func failsAfterExhaustingRetries() async {
        let store = WitlyRecoveryCodeStoringMock()
        store.failingAttemptCount = 5
        let persister = WitlyRecoveryCodePersister(store: store, retryCount: 3, retryDelay: .milliseconds(1))
        
        let result = await persister.persist(code, for: account)
        
        #expect(result == .failed)
        #expect(store.saveCallCount == 3)
    }
    
    @Test
    func conflictIsNeverRetried() async {
        let store = WitlyRecoveryCodeStoringMock()
        try? store.saveCode(WitlyRecoveryCode(rawValue: "fake-recovery-code-different"), for: account)
        let persister = WitlyRecoveryCodePersister(store: store, retryCount: 3, retryDelay: .milliseconds(1))
        
        let result = await persister.persist(code, for: account)
        
        #expect(result == .conflict)
        #expect(store.saveCallCount == 2) // one for the setup write, one for the attempted (rejected) persist.
    }
    
    @Test
    func persistingTheSameValueTwiceIsIdempotent() async {
        let store = WitlyRecoveryCodeStoringMock()
        let persister = WitlyRecoveryCodePersister(store: store, retryCount: 3, retryDelay: .milliseconds(1))
        
        let first = await persister.persist(code, for: account)
        let second = await persister.persist(code, for: account)
        
        #expect(first == .persisted)
        #expect(second == .persisted)
    }
}

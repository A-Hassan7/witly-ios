//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Security
import Testing

struct WitlyRecoveryCodeStoreTests {
    /// A fresh, uniquely-serviced store per test avoids any cross-test Keychain pollution without
    /// needing explicit teardown.
    private func makeStore() -> WitlyRecoveryCodeStore {
        WitlyRecoveryCodeStore(service: "uk.co.witly.tests.recoveryCode.\(UUID().uuidString)")
    }
    
    private let account = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com")
    
    @Test
    func loadCodeReturnsNilWhenNothingStored() throws {
        let store = makeStore()
        #expect(try store.loadCode(for: account) == nil)
    }
    
    @Test
    func saveThenLoadRoundTrips() throws {
        let store = makeStore()
        let code = WitlyRecoveryCode(rawValue: "fake-recovery-code-1234")
        
        try store.saveCode(code, for: account)
        
        #expect(try store.loadCode(for: account) == code)
    }
    
    @Test
    func savingTheSameValueTwiceIsIdempotent() throws {
        let store = makeStore()
        let code = WitlyRecoveryCode(rawValue: "fake-recovery-code-1234")
        
        try store.saveCode(code, for: account)
        // Then saving the identical value again never throws — a safe retry after an ambiguous
        // prior attempt must not be mistaken for a conflict.
        try store.saveCode(code, for: account)
        
        #expect(try store.loadCode(for: account) == code)
    }
    
    @Test
    func savingADifferentValueConflictsAndNeverOverwrites() throws {
        let store = makeStore()
        let original = WitlyRecoveryCode(rawValue: "fake-recovery-code-original")
        let different = WitlyRecoveryCode(rawValue: "fake-recovery-code-different")
        
        try store.saveCode(original, for: account)
        
        #expect(throws: WitlyRecoveryCodeStoreError.conflict) {
            try store.saveCode(different, for: account)
        }
        // Then the original value is still the one stored — never overwritten.
        #expect(try store.loadCode(for: account) == original)
    }
    
    @Test
    func accountsAreScopedIndependently() throws {
        let store = makeStore()
        let otherAccount = WitlyCanonicalAccount(userID: "@bob:example.com", homeserverURL: "https://example.com")
        let code = WitlyRecoveryCode(rawValue: "fake-recovery-code-1234")
        
        try store.saveCode(code, for: account)
        
        #expect(try store.loadCode(for: otherAccount) == nil)
    }
}

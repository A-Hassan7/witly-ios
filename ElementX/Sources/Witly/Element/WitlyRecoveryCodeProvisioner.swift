//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The result of a single `WitlyRecoveryCodePersister.persist(_:for:)` call.
nonisolated enum WitlyRecoveryCodePersistenceResult: Sendable, Equatable {
    /// `code` is now durably stored for this account (either freshly written, or an idempotent
    /// retry that found the same value already there).
    case persisted
    /// A *different* code is already stored for this account. `code` was never written — see
    /// `WitlyRecoveryCodeStoring.saveCode` for why this never overwrites.
    case conflict
    /// Persisting failed after retrying (a genuine, repeated Keychain error). Safe to retry this
    /// same call again later — nothing was partially written.
    case failed
}

/// Persistence-only helper for a Witly recovery code: stores an **already SDK-generated**
/// `WitlyRecoveryCode`, with bounded retries, and nothing else.
///
/// **Deliberately never calls `SecureBackupControllerProtocol.generateRecoveryKey` or any other
/// mutating SDK/backend API.** Generating a brand-new recovery code is irreversible (the SDK shows
/// the value exactly once) and this file intentionally does not decide *when* that should happen —
/// see `WitlyRecoveryCodeEligibilityGate` for the (necessary-but-not-sufficient) read-only policy
/// check, and `docs/witly-recovery-code-p1.md` for the missing first-device contract that a safe
/// automatic trigger would additionally require. No current onboarding/app-launch path calls this
/// type; wiring it up is out of scope for this pass.
///
/// **Deliberately a plain `struct`, not an `actor`.** An actor here would still be reentrant across
/// the `await Task.sleep` in a retry loop — a second concurrent call could observe the same
/// "nothing persisted yet" state in between the first call's awaits, which does not actually close
/// the race it looks like it closes. All real correctness instead comes from
/// `WitlyRecoveryCodeStore`'s atomic, insert-only `SecItemAdd` (see its own doc comment): two
/// concurrent `persist` calls for the same account are safe regardless of how their `await`s
/// interleave, because the Keychain itself serializes the actual write.
nonisolated struct WitlyRecoveryCodePersister: Sendable {
    private let store: WitlyRecoveryCodeStoring
    private let retryCount: Int
    private let retryDelay: Duration
    
    init(store: WitlyRecoveryCodeStoring = WitlyRecoveryCodeStore(),
         retryCount: Int = 3,
         retryDelay: Duration = .milliseconds(250)) {
        self.store = store
        self.retryCount = retryCount
        self.retryDelay = retryDelay
    }
    
    /// Persists `code` for `account`, retrying only on a genuine, transient store failure.
    func persist(_ code: WitlyRecoveryCode, for account: WitlyCanonicalAccount) async -> WitlyRecoveryCodePersistenceResult {
        for attempt in 1...retryCount {
            do {
                try store.saveCode(code, for: account)
                return .persisted
            } catch WitlyRecoveryCodeStoreError.conflict {
                WitlyLog.warning("A different Witly recovery code is already stored for this account; not overwriting")
                return .conflict
            } catch {
                WitlyLog.error("Failed persisting Witly recovery code on attempt \(attempt)/\(retryCount)")
                if attempt < retryCount {
                    try? await Task.sleep(for: retryDelay)
                }
            }
        }
        return .failed
    }
}

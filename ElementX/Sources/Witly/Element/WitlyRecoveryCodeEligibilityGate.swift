//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The outcome of checking whether this install should provision a Witly recovery code for an
/// account right now.
///
/// **`.eligible` requires an explicit external claim.** Every branch below is driven by two
/// independent signals: this install's own local/SDK state, *and* an explicit, server-verified
/// `isFirstInstallClaimed` input (the backend's additive `is_first_install` field from `POST
/// /provision/installation-sessions` — see `InstallationSessionResponse`/
/// `WitlyInstallationMatrixCredentials`), *and* a live, server-authoritative
/// `WitlyMatrix4SDefaultKeyRemoteState` (see `WitlyMatrix4SDefaultKeyRemoteProbe`). Local/SDK state
/// alone (no stored code, SDK reports `.disabled`) is **never** sufficient on its own — two genuine
/// devices of the same account can both observe exactly that at the same moment, which is precisely
/// the ambiguity `docs/witly-recovery-code-p1.md` documents as the missing first-device contract.
/// `.eligible` is returned *only* when the backend has also atomically attested this specific
/// installation as the one authorized first-install claim *and* a dedicated, live remote probe has
/// positively confirmed (genuine `M_NOT_FOUND`, not a cached/failed read) that no 4S default key
/// already exists for this account; otherwise the otherwise-fresh-looking state is reported as
/// `.requiresFirstInstallProof` or `.indeterminate`, never silently upgraded to `.eligible`.
nonisolated enum WitlyRecoveryCodeEligibility: Equatable, Sendable {
    /// Nothing known to this install rules out generating a code, **and** the backend has
    /// atomically attested this installation as the account's authorized first-install claim,
    /// **and** a live remote probe has positively confirmed no 4S default key already exists.
    case eligible
    /// This install already has a locally-stored code for this account. Never regenerate.
    case alreadyStored
    /// The SDK reports recovery as already configured (`.enabled`) or needing repair
    /// (`.incomplete`) — i.e. *some* device already bootstrapped recovery for this account, even
    /// though this install has no local record of it (e.g. a reinstall, or another device/process
    /// got there first) — **or** the local SDK state looked fresh but the live remote probe found
    /// an existing 4S default key anyway (e.g. this install's own local recovery-state listener
    /// hasn't caught up yet with another device's genuinely earlier setup). Never treated as
    /// "fresh account".
    case recoveryAlreadyConfigured
    /// The SDK hasn't yet settled on a definite recovery state (`.unknown`/`.settingUp` — e.g. the
    /// client is still syncing, or there's no network), **or** the local SDK state and backend
    /// claim both looked fresh but the live remote 4S-default-key probe came back
    /// `.indeterminate` (offline, network failure, or an unparseable response — never treated as
    /// proof of absence). Not proof of anything either way — never treated as eligible.
    case indeterminate
    /// Every local/SDK signal this install can see is consistent with a fresh account (no stored
    /// code, SDK reports `.disabled`) — but no backend first-install claim has (yet) attested this
    /// installation specifically. **Never treat this the same as `.eligible`** — a second genuine
    /// device reaching this exact state at the same moment must never also start recovery. A caller
    /// seeing this should request/await the backend's claim (e.g. via a fresh
    /// `POST /provision/installation-sessions` call) rather than proceeding.
    case requiresFirstInstallProof
}

/// Pure decision logic for `WitlyRecoveryCodeEligibility` — no I/O, fully unit-testable without a
/// Keychain, a real `SecureBackupControllerProtocol`, or a real network call (the live remote-probe
/// *result* is passed in already resolved; this type never performs the network call itself — see
/// `WitlyMatrix4SDefaultKeyRemoteProbe` for that). Fail-closed: every branch that isn't a definite
/// "nothing stored anywhere, the backend has explicitly attested this installation, and the
/// homeserver has confirmed no 4S key already exists" returns a non-`.eligible` case.
nonisolated enum WitlyRecoveryCodeEligibilityGate {
    /// - Parameters:
    ///   - isFirstInstallClaimed: the backend's additive `is_first_install` field for
    ///     *this* installation (see `WitlyInstallationMatrixCredentials.isFirstInstall`). Must come
    ///     from a fresh, successful `POST /provision/installation-sessions` call for this account —
    ///     never cached/assumed `true` from a prior call, and never used as any form of device
    ///     verification (it answers "is this row/installation new enough to claim", nothing about
    ///     whether the device itself is genuine).
    ///   - remote4SDefaultKeyState: the result of a live `WitlyMatrix4SDefaultKeyProbing` call made
    ///     for *this* evaluation — never a cached/earlier result. Only consulted when local/SDK
    ///     state and the first-install claim both otherwise look fresh (`recoveryState == .disabled`
    ///     and `isFirstInstallClaimed == true`); ignored for every other branch so callers aren't
    ///     forced to make a network call before this function can decide, for example,
    ///     `.alreadyStored`.
    static func evaluate(hasStoredCodeLocally: Bool,
                         recoveryState: SecureBackupRecoveryState,
                         isFirstInstallClaimed: Bool,
                         remote4SDefaultKeyState: WitlyMatrix4SDefaultKeyRemoteState) -> WitlyRecoveryCodeEligibility {
        guard !hasStoredCodeLocally else { return .alreadyStored }
        
        switch recoveryState {
        case .disabled:
            guard isFirstInstallClaimed else { return .requiresFirstInstallProof }
            switch remote4SDefaultKeyState {
            case .absent:
                return .eligible
            case .present:
                return .recoveryAlreadyConfigured
            case .removed, .indeterminate:
                return .indeterminate
            }
        case .enabled, .incomplete:
            return .recoveryAlreadyConfigured
        case .unknown, .settingUp:
            return .indeterminate
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The single Matrix account recovery code (the Rust SDK's own recovery key, e.g.
/// `"EsTM njec uHYA yHmh ..."`) for one `WitlyCanonicalAccount`.
///
/// `description`/`debugDescription` are redacted — mirrors `WitlyInstallationSecret`'s convention —
/// so an accidental `print`/string-interpolation into a log line can never leak the raw code. Never
/// pass `rawValue` to `WitlyLog`/`MXLog` directly.
///
/// Deliberately **not** `Codable` — a secret-carrying type must never be eligible for incidental
/// JSON encoding (e.g. nested inside some future loggable/encodable request body) that would bypass
/// the redacted `description` above entirely.
nonisolated struct WitlyRecoveryCode: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let rawValue: String
    
    init(rawValue: String) {
        self.rawValue = rawValue
    }
    
    var description: String { "WitlyRecoveryCode(redacted)" }
    var debugDescription: String { description }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The (Matrix user ID, homeserver URL) pair a Witly recovery code is scoped to.
///
/// Matrix user IDs already embed a server name (`@user:server`), but `homeserverURL` is included
/// explicitly too: "once per canonical account and homeserver" (not just per account) is a literal
/// product requirement, and nothing here assumes the two can never diverge (e.g. a homeserver
/// reachable at a different base URL than its own server name, a reverse-proxy migration, etc).
nonisolated struct WitlyCanonicalAccount: Equatable, Sendable {
    let userID: String
    let homeserverURL: String
    
    /// A stable, order-independent storage key for this pair.
    ///
    /// **Case is preserved** for the user ID and for the homeserver URL's path — lowercasing either
    /// in full would risk aliasing two genuinely distinct accounts/paths onto the same Keychain
    /// entry (Matrix user IDs are compared byte-for-byte by homeservers; URL paths are
    /// case-sensitive per RFC 3986). Only the URL's scheme and host are lowercased, since those
    /// components are explicitly case-insensitive by RFC 3986/DNS.
    ///
    /// Versioned (`v1:`) and base64url-encoded per component so the encoding is unambiguous: the
    /// encoded alphabet can never contain the `:` separator, so no user ID or URL could ever be
    /// crafted to collide with a different (user ID, URL) pair, and the version prefix lets a
    /// future format change coexist with (rather than silently alias) existing entries.
    var canonicalKey: String {
        "v1:\(Self.base64URLEncode(userID)):\(Self.base64URLEncode(Self.normalizedHomeserverURL(homeserverURL)))"
    }
    
    private static func normalizedHomeserverURL(_ rawValue: String) -> String {
        guard var components = URLComponents(string: rawValue) else { return rawValue }
        components.scheme = components.scheme?.lowercased()
        components.host = components.host?.lowercased()
        // Trim a trailing slash via `percentEncodedPath`, never the decoded `path`. Writing to
        // `.path` round-trips through percent-*decoding* then re-*encoding* using
        // `URLComponents`'s own rules, which is not guaranteed to reproduce the original encoding
        // byte-for-byte (e.g. a path segment containing a percent-encoded `/` as `%2F` could be
        // re-encoded differently) — that would silently change this account's canonical key.
        // `percentEncodedPath` is the wire-exact string; trimming it directly preserves every other
        // byte of the original encoding untouched.
        if components.percentEncodedPath.hasSuffix("/") {
            components.percentEncodedPath.removeLast()
        }
        return components.string ?? rawValue
    }
    
    private static func base64URLEncode(_ string: String) -> String {
        Data(string.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

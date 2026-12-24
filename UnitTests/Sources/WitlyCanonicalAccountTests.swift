//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

struct WitlyCanonicalAccountTests {
    @Test
    func userIDCaseIsPreservedNotAliased() {
        // Given two accounts differing only by user ID case.
        let lowercase = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com")
        let mixedCase = WitlyCanonicalAccount(userID: "@Alice:example.com", homeserverURL: "https://example.com")
        
        // Then their keys must never collide — lowercasing the full user ID would alias them.
        #expect(lowercase.canonicalKey != mixedCase.canonicalKey)
    }
    
    @Test
    func urlPathCaseIsPreservedNotAliased() {
        // Given two accounts differing only by URL path case.
        let lowercasePath = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com/Matrix")
        let mixedCasePath = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com/matrix")
        
        // Then their keys must never collide — lowercasing the full URL would alias them.
        #expect(lowercasePath.canonicalKey != mixedCasePath.canonicalKey)
    }
    
    @Test
    func hostCaseIsNormalized() {
        // Given two accounts differing only by homeserver host case.
        let lowercaseHost = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com")
        let mixedCaseHost = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://Example.COM")
        
        // Then they're treated as the same account — DNS hosts are case-insensitive.
        #expect(lowercaseHost.canonicalKey == mixedCaseHost.canonicalKey)
    }
    
    @Test
    func trailingSlashIsNormalized() {
        let withSlash = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com/")
        let withoutSlash = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com")
        
        #expect(withSlash.canonicalKey == withoutSlash.canonicalKey)
    }
    
    @Test
    func percentEncodedPathIsPreservedByteForByteExceptTrailingSlash() {
        // A path segment containing a percent-encoded `/` (`%2F`) must never be re-encoded/decoded
        // away when trimming a trailing slash — doing so via `URLComponents.path` (decoded) instead
        // of `.percentEncodedPath` could silently change the canonical key for this exact URL.
        let withTrailingSlash = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com/a%2Fb/")
        let withoutTrailingSlash = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com/a%2Fb")
        
        #expect(withTrailingSlash.canonicalKey == withoutTrailingSlash.canonicalKey)
        
        // And it must never alias onto a URL whose path differs only by using a literal `/` instead
        // of the percent-encoded form — these are two distinct path strings on the wire.
        let withLiteralSlash = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com/a/b")
        #expect(withoutTrailingSlash.canonicalKey != withLiteralSlash.canonicalKey)
    }
    
    @Test
    func keyIsVersionedAndDoesNotContainUnencodedSeparatorAmbiguity() {
        let account = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://example.com")
        
        // Then the key starts with an explicit version tag and has exactly 3 colon-delimited parts
        // (version, base64url user ID, base64url homeserver) — the base64url alphabet can never
        // itself contain ':', so this split is always unambiguous.
        let parts = account.canonicalKey.split(separator: ":", omittingEmptySubsequences: false)
        #expect(account.canonicalKey.hasPrefix("v1:"))
        #expect(parts.count == 3)
    }
    
    @Test
    func differentUserIDsNeverProduceTheSameKeyViaSeparatorInjection() {
        // Given a crafted user ID that would have collided with the old "|"-joined format.
        let crafted = WitlyCanonicalAccount(userID: "@alice:example.com|https://evil.example.com", homeserverURL: "unused")
        let genuine = WitlyCanonicalAccount(userID: "@alice:example.com", homeserverURL: "https://evil.example.com")
        
        #expect(crafted.canonicalKey != genuine.canonicalKey)
    }
}

struct WitlyConfigTests {
    /// The addresses in Info.plist are empty except in the Witly Dev variant.
    @Test
    func usesProductionUnlessTheBuildSetsAnotherServer() {
        #expect(WitlyConfig.apiBase == "https://api.agchat.uk")
        #expect(WitlyConfig.supabaseURL == "https://supabase.agchat.uk")
        #expect(WitlyConfig.supabaseKey.hasPrefix("sb_publishable_"))
    }
}

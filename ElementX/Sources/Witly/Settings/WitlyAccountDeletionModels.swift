//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Server-issued, single-use challenge from `POST /account/deletion-challenge`.
nonisolated struct WitlyDeletionChallenge: Equatable, Sendable {
    let challengeID: String
    let expiresAt: Date
    let ttlSeconds: Int
    let maxAuthAgeSeconds: Int
}

/// The explicit re-authentication methods that are already supported by Witly sign-in. Only the
/// method matching the account's linked provider is ever offered.
nonisolated enum WitlyReauthMethod: Hashable, Sendable {
    case google
    case apple
    case microsoft
    case password(email: String)
    case emailCode(email: String)
    case phoneCode(phone: String)
    
    var isOAuth: Bool {
        switch self {
        case .google, .apple, .microsoft: true
        case .password, .emailCode, .phoneCode: false
        }
    }
    
    var isCode: Bool {
        switch self {
        case .emailCode, .phoneCode: true
        default: false
        }
    }
    
    /// Methods that can prove control of the account's *actual* linked provider. Nothing is guessed:
    /// an unknown or missing provider yields no methods, so deletion is unavailable in the app.
    static func methods(for identity: WitlyAccountIdentity,
                        isAppleEnabled: Bool,
                        isMicrosoftEnabled: Bool) -> [WitlyReauthMethod] {
        switch identity.provider {
        case .google:
            return [.google]
        case .apple:
            return isAppleEnabled ? [.apple] : []
        case .other(let rawValue) where rawValue.lowercased() == "azure":
            return isMicrosoftEnabled ? [.microsoft] : []
        case .email:
            guard let email = identity.verifiedEmail else { return [] }
            return [.password(email: email), .emailCode(email: email)]
        case .phone:
            guard let phone = identity.verifiedPhone else { return [] }
            return [.phoneCode(phone: phone)]
        case .other, nil:
            return []
        }
    }
}

/// A fresh Supabase access token obtained only to authorise one deletion. It is held in memory, is
/// never installed in `WitlySession` or persisted, and its refresh token is dropped immediately.
nonisolated struct WitlyFreshCredential: Sendable, CustomStringConvertible {
    let accessToken: String
    let userID: String
    let obtainedAt: Date
    
    var description: String {
        "WitlyFreshCredential(redacted)"
    }
}

nonisolated enum WitlyAccountDeletionError: Error, Equatable, Sendable {
    /// Capability off, legacy backend, or the challenge endpoint is absent.
    case unavailable
    case networkUnavailable
    case notSignedIn
    case reauthCancelled
    case reauthFailed
    case differentAccount
    case challengeRequired
    case challengeInvalid
    case challengeExpired
    case freshAuthRequired
    case invalidSessionClaims
    case reauthUnavailable
    /// A definitive rejection: the server answered and did not delete anything.
    case rejected
    /// The destructive request may or may not have completed. Never retried automatically.
    case outcomeUnknown
}

/// Pure parsing of the backend contract so it can be tested without networking.
nonisolated enum WitlyAccountDeletionResponses {
    private struct ChallengeBody: Decodable {
        let challengeID: String?
        let expiresAt: String?
        let ttlSeconds: Int?
        let maxAuthAgeSeconds: Int?
        
        enum CodingKeys: String, CodingKey {
            case challengeID = "challenge_id"
            case expiresAt = "expires_at"
            case ttlSeconds = "ttl_seconds"
            case maxAuthAgeSeconds = "max_auth_age_seconds"
        }
    }
    
    static func challenge(status: Int, data: Data, now: Date) throws -> WitlyDeletionChallenge {
        switch status {
        case 200, 201:
            break
        case 401:
            throw WitlyAccountDeletionError.notSignedIn
        case 500...:
            throw WitlyAccountDeletionError.networkUnavailable
        default:
            // 404/405/501 and every other rejection: the backend doesn't offer deletion.
            throw WitlyAccountDeletionError.unavailable
        }
        
        guard let body = try? JSONDecoder().decode(ChallengeBody.self, from: data),
              let challengeID = body.challengeID, !challengeID.isEmpty,
              let ttl = body.ttlSeconds, ttl > 0,
              let maxAuthAge = body.maxAuthAgeSeconds, maxAuthAge > 0
        else {
            throw WitlyAccountDeletionError.unavailable
        }
        
        let expiresAt = body.expiresAt.flatMap(parseDate) ?? now.addingTimeInterval(TimeInterval(ttl))
        return WitlyDeletionChallenge(challengeID: challengeID, expiresAt: expiresAt, ttlSeconds: ttl, maxAuthAgeSeconds: maxAuthAge)
    }
    
    /// Maps the answer to `DELETE /account`. Only a 204 is success; anything that doesn't prove the
    /// request was rejected is reported as an uncertain outcome.
    static func deletionFailure(status: Int, data: Data) -> WitlyAccountDeletionError? {
        if status == 204 {
            return nil
        }
        
        if let code = errorCode(in: data) {
            switch code {
            case "challenge_required": return .challengeRequired
            case "challenge_invalid": return .challengeInvalid
            case "fresh_auth_required": return .freshAuthRequired
            case "invalid_session_claims": return .invalidSessionClaims
            case "reauth_unavailable": return .reauthUnavailable
            default: break
            }
        }
        
        switch status {
        case 404, 405, 501: return .unavailable
        case 408: return .outcomeUnknown
        case 400..<500: return .rejected
        default: return .outcomeUnknown
        }
    }
    
    static func errorCode(in data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let code = object["code"] as? String {
            return code
        }
        if let detail = object["detail"] as? [String: Any], let code = detail["code"] as? String {
            return code
        }
        return nil
    }
    
    private static func parseDate(_ string: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        
        if let date = withFraction.date(from: string) ?? plain.date(from: string) {
            return date
        }
        // Python's naive-UTC timestamps carry no zone suffix.
        let hasZone = string.hasSuffix("Z") || string.range(of: #"[+-]\d{2}:?\d{2}$"#, options: .regularExpression) != nil
        guard !hasZone else { return nil }
        return withFraction.date(from: string + "Z") ?? plain.date(from: string + "Z")
    }
}

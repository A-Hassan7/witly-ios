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

/// A fresh Supabase access token obtained only to authorise one deletion or one fresh start. It is held in memory, is
/// never persisted here, and its refresh token is dropped immediately. "Start fresh" keeps the whole session in memory too:
/// when somebody takes their account back, it takes the place of the old one (`WitlyOtherDevices`).
nonisolated struct WitlyFreshCredential: Sendable, CustomStringConvertible {
    let accessToken: String
    let userID: String
    let obtainedAt: Date
    /// Nil where nothing may be installed.
    var session: SupabaseSession?
    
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
    /// The server accepted the request (structured 503 `deletion_pending`) but hasn't completed it.
    case deletionPending
    /// The challenge service is temporarily down; nothing was sent that could delete anything.
    case challengeUnavailable
    /// The account's homeserver has to be updated first. Only "Start fresh" gets this answer.
    case homeserverOutdated
}

/// What the server says about a deletion it accepted.
nonisolated enum WitlyDeletionProgress: Equatable, Sendable {
    case running
    /// A step failed. The server tries again by itself.
    case failed
    /// Complete, or the call was refused: the login goes last, and without it nobody can ask any more.
    case done
    /// The server knows of no deletion of this account.
    case notRequested
    /// Offline, a timeout or a server error. It says nothing about the deletion.
    case unknown
}

/// Remembers that the server accepted the deletion of an account, so that the app can go on with it after it was closed.
struct WitlyAcceptedDeletion {
    private static let key = "witly.acceptedAccountDeletion"
    
    /// The Matrix ID, which is there without asking anybody.
    let userID: String
    var defaults: UserDefaults? = .standard
    
    /// When it was accepted, or `nil` when no deletion of this account is remembered.
    var date: Date? {
        guard let saved = defaults?.dictionary(forKey: Self.key), saved["userID"] as? String == userID else { return nil }
        return saved["date"] as? Date
    }
    
    func remember(_ date: Date) {
        defaults?.set(["userID": userID, "date": date], forKey: Self.key)
    }
    
    func forget() {
        guard date != nil else { return }
        defaults?.removeObject(forKey: Self.key)
    }
}

/// Pure parsing of the backend contract so it can be tested without networking.
nonisolated enum WitlyAccountDeletionResponses {
    private struct ChallengeBody: Decodable {
        let challengeID: String?
        let expiresAt: ExpiryValue?
        let ttlSeconds: Int?
        let maxAuthAgeSeconds: Int?
        
        enum CodingKeys: String, CodingKey {
            case challengeID = "challenge_id"
            case expiresAt = "expires_at"
            case ttlSeconds = "ttl_seconds"
            case maxAuthAgeSeconds = "max_auth_age_seconds"
        }
    }
    
    /// The deployed API sends integer Unix seconds; ISO 8601 strings are accepted for compatibility.
    private enum ExpiryValue: Decodable {
        case epochSeconds(Double)
        case text(String)
        
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(Double.self) {
                self = .epochSeconds(value)
            } else {
                self = try .text(container.decode(String.self))
            }
        }
    }
    
    static func challenge(status: Int, data: Data, now: Date) throws -> WitlyDeletionChallenge {
        switch status {
        case 200, 201:
            break
        case 401, 403 where isSignInRefused(data):
            throw WitlyAccountDeletionError.notSignedIn
        case 409 where errorCode(in: data) == "homeserver_outdated":
            throw WitlyAccountDeletionError.homeserverOutdated
        case 503:
            throw errorCode(in: data) == "deletion_pending" ? WitlyAccountDeletionError.deletionPending : .challengeUnavailable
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
        
        // A present but unparseable or already-past expiry is never replaced by a default.
        let expiresAt: Date
        switch body.expiresAt {
        case nil:
            expiresAt = now.addingTimeInterval(TimeInterval(ttl))
        case .epochSeconds(let seconds):
            guard seconds.isFinite, seconds > 0, seconds < 253_402_300_800 else { throw WitlyAccountDeletionError.unavailable }
            expiresAt = Date(timeIntervalSince1970: seconds)
        case .text(let string):
            guard let date = parseDate(string) else { throw WitlyAccountDeletionError.unavailable }
            expiresAt = date
        }
        guard expiresAt > now else { throw WitlyAccountDeletionError.challengeExpired }
        return WitlyDeletionChallenge(challengeID: challengeID, expiresAt: expiresAt, ttlSeconds: ttl, maxAuthAgeSeconds: maxAuthAge)
    }
    
    /// Maps the answer to `DELETE /account`. Only a 204 is success; anything that doesn't prove the
    /// request was rejected is reported as an uncertain outcome.
    static func deletionFailure(status: Int, data: Data) -> WitlyAccountDeletionError? {
        if status == 204 {
            return nil
        }
        
        if status == 503, errorCode(in: data) == "deletion_pending" {
            return .deletionPending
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
    
    /// That says nothing about the account.
    private static func isSignInRefused(_ data: Data) -> Bool {
        ["device_signed_out", "sign_in_required"].contains(errorCode(in: data))
    }
    
    private struct ProgressBody: Decodable {
        let status: String?
        let complete: Bool?
    }
    
    /// Maps the answer to `GET /account/deletion`. Only `complete`, or a refusal because the account is gone, is the end.
    static func progress(status: Int, data: Data) -> WitlyDeletionProgress {
        switch status {
        case 200:
            let body = try? JSONDecoder().decode(ProgressBody.self, from: data)
            if body?.complete == true {
                return .done
            }
            switch body?.status {
            case "PARTIAL_FAILURE": return .failed
            case nil: return .unknown
            default: return .running
            }
        case 401: return .done
        // Signed out from another device, which leaves the account as it is.
        case 403: return isSignInRefused(data) ? .unknown : .done
        // The API answers in JSON. Anything else comes from the server in front of it, which does this during a restart.
        case 404: return (try? JSONSerialization.jsonObject(with: data)) == nil ? .unknown : .notRequested
        default: return .unknown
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

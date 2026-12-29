//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The result of a single, live remote check for whether a Matrix account already has a 4S
/// (`m.secret_storage.default_key`) default key.
///
/// **`.absent` is proof; everything else is not.** This deliberately has no "probably not set up"
/// case — a caller deciding whether it's safe to call a mutating recovery-setup API must treat any
/// outcome other than a positively-confirmed `M_NOT_FOUND` as "don't know", never as "assume
/// absent". See `WitlyMatrix4SDefaultKeyRemoteProbe` for why a cached/local read (e.g. the SDK's own
/// `Client.accountData(eventType:)`, which this type deliberately never uses) can't provide this
/// proof.
nonisolated enum WitlyMatrix4SDefaultKeyRemoteState: Equatable, Sendable {
    /// The homeserver's own authoritative response for *this* request was a genuine Matrix
    /// `M_NOT_FOUND` for `m.secret_storage.default_key` — no device has ever set up 4S for this
    /// account, confirmed live, right now, directly from the server.
    case absent
    /// The homeserver returned the event — some device already has a 4S default key. Never
    /// treated as "safe to enable fresh recovery".
    case present
    /// The homeserver returned the event without a key in it. Account data can't be deleted, so this is what is left after the
    /// identity was reset or recovery was switched off: there is no recovery that could be replaced. On its own it doesn't
    /// say which of the two happened, so it is no permission to set recovery up.
    case removed
    /// Anything else: a network/offline failure, a non-200/404 status, a 404 whose body isn't a
    /// genuine `M_NOT_FOUND` Matrix error, or a response this type couldn't parse. **Not proof of
    /// anything** — a caller must treat this exactly like `.present` for safety (fail closed).
    case indeterminate
}

/// Proves (or fails to prove) that a Matrix account has no 4S default key, via a dedicated,
/// authenticated HTTPS GET directly against the account's own homeserver — never via any local
/// Rust SDK cache.
///
/// **Why not `Client.accountData(eventType:)`:** the Rust SDK's own account-data accessor can
/// legitimately return a cached/locally-persisted value (e.g. from an earlier sync that hasn't
/// been invalidated, or before the very first sync has completed), and a cached `nil` is
/// indistinguishable from "genuinely never set" from the caller's side — exactly the ambiguity a
/// first-device safety check cannot tolerate. Querying the homeserver's own
/// `GET /_matrix/client/v3/user/{userId}/account_data/{type}` endpoint directly, authenticated with
/// this installation's own freshly-issued access token, is the only way to get a live,
/// server-authoritative answer for *this exact moment*.
///
/// **Only a genuine `M_NOT_FOUND` counts as absence.** Per the Matrix spec, this endpoint returns
/// `404 M_NOT_FOUND` when the account data event has never been set, and `200` with the event body
/// when it has. Any other outcome — a network error, a timeout, offline, a non-200/404 status, or a
/// 404 whose body isn't a parseable `M_NOT_FOUND` Matrix error — is `.indeterminate`, never
/// `.absent`. A caller must never fall back to treating a failed/ambiguous probe as proof of
/// absence.
nonisolated protocol WitlyMatrix4SDefaultKeyProbing: Sendable {
    /// - Parameters:
    ///   - homeserverURL: this installation's own homeserver base URL (from
    ///     `WitlyInstallationMatrixCredentials.homeserverURL` — never a cached/legacy value).
    ///   - userID: the full Matrix user ID (`@user:server`) this probe checks.
    ///   - accessToken: this installation's own freshly-issued Matrix access token. Never logged.
    func fetchDefaultKeyRemoteState(homeserverURL: String, userID: String, accessToken: String) async -> WitlyMatrix4SDefaultKeyRemoteState
}

struct WitlyMatrix4SDefaultKeyRemoteProbe: WitlyMatrix4SDefaultKeyProbing {
    /// The Matrix account-data event type for the 4S (secret storage) default key pointer. See
    /// https://spec.matrix.org/latest/client-server-api/#key-storage — `m.secret_storage.default_key`
    /// is itself only a pointer to the key's own event ID, but its mere *presence* is sufficient
    /// proof that some device has already bootstrapped 4S for this account; this probe never needs
    /// to read the key event itself.
    private static let eventType = "m.secret_storage.default_key"
    
    private let urlSession: URLSession
    
    init(urlSession: URLSession = URLSession(configuration: .ephemeral)) {
        self.urlSession = urlSession
    }
    
    func fetchDefaultKeyRemoteState(homeserverURL: String, userID: String, accessToken: String) async -> WitlyMatrix4SDefaultKeyRemoteState {
        guard !accessToken.isEmpty, let url = Self.accountDataURL(homeserverURL: homeserverURL, userID: userID) else {
            return .indeterminate
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30 // Like the SDK's own requests, or a slow homeserver never gets past this check.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request, delegate: RejectRedirects())
        } catch {
            // Offline/network failure is never proof of anything — fail closed.
            return .indeterminate
        }
        
        guard let http = response as? HTTPURLResponse, http.url == url else {
            return .indeterminate
        }
        
        return Self.remoteState(statusCode: http.statusCode, body: data)
    }
    
    static func remoteState(statusCode: Int, body data: Data) -> WitlyMatrix4SDefaultKeyRemoteState {
        switch statusCode {
        case 200:
            guard let content = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .present }
            return content["key"] == nil ? .removed : .present
        case 404:
            // Only a genuine `M_NOT_FOUND` Matrix error body counts — a 404 from, say, a
            // misconfigured proxy or a wrong path must never be mistaken for proof of absence.
            guard let errorBody = try? JSONDecoder().decode(MatrixErrorBody.self, from: data),
                  errorBody.errcode == "M_NOT_FOUND"
            else {
                return .indeterminate
            }
            return .absent
        default:
            return .indeterminate
        }
    }
    
    private static func accountDataURL(homeserverURL: String, userID: String) -> URL? {
        guard var components = URLComponents(string: homeserverURL),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              userID.hasPrefix("@") else { return nil }
        let pathSegmentCharacters = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/%?#"))
        guard let encodedUserID = userID.addingPercentEncoding(withAllowedCharacters: pathSegmentCharacters) else { return nil }
        let existingPath = components.percentEncodedPath.hasSuffix("/") ? String(components.percentEncodedPath.dropLast()) : components.percentEncodedPath
        components.percentEncodedPath = "\(existingPath)/_matrix/client/v3/user/\(encodedUserID)/account_data/\(eventType)"
        return components.url
    }
    
    private final class RejectRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession,
                        task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
    
    private struct MatrixErrorBody: Decodable {
        let errcode: String
    }
}

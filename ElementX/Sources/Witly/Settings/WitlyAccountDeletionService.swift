//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

protocol WitlyAccountDeletionServiceProtocol {
    /// `POST /account/deletion-challenge` with the current session's bearer.
    func requestChallenge() async throws -> WitlyDeletionChallenge
    /// Sends the one-time code for the email/phone methods; a no-op for the others.
    func startReauthentication(_ method: WitlyReauthMethod) async throws
    /// Obtains a fresh session for the same account without touching `WitlySession`.
    func completeReauthentication(_ method: WitlyReauthMethod, secret: String) async throws -> WitlyFreshCredential
    /// `DELETE /account`. Throws only `WitlyAccountDeletionError`; never retries.
    func deleteAccount(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge) async throws
    /// `GET /account/deletion`: how far the deletion of this account is, if there is one.
    func deletionProgress() async -> WitlyDeletionProgress
}

final class WitlyAccountDeletionService: WitlyAccountDeletionServiceProtocol {
    typealias OAuthSignIn = (WitlySupportedOAuthProvider) async -> Result<SupabaseSession, SupabaseAuthError>
    
    private let session: WitlySession
    private let authService: SupabaseAuthService
    private let urlSession: URLSession
    private let challengePath: String
    private let keepsSession: Bool
    private let oauthSignIn: OAuthSignIn
    private let isEnabled: () -> Bool
    private let now: () -> Date
    
    /// `oauthSignIn` must present an *ephemeral* browser session and return the resulting Supabase
    /// session without installing it anywhere. With `keepsSession` the credential holds that session, for whoever has to install it.
    init(session: WitlySession,
         authService: SupabaseAuthService = SupabaseAuthService(),
         urlSession: URLSession = .witly,
         challengePath: String = "/account/deletion-challenge",
         keepsSession: Bool = false,
         oauthSignIn: @escaping OAuthSignIn,
         isEnabled: @escaping () -> Bool = { WitlyConfig.isAccountDeletionEnabled },
         now: @escaping () -> Date = Date.init) {
        self.session = session
        self.authService = authService
        self.urlSession = urlSession
        self.challengePath = challengePath
        self.keepsSession = keepsSession
        self.oauthSignIn = oauthSignIn
        self.isEnabled = isEnabled
        self.now = now
    }
    
    func requestChallenge() async throws -> WitlyDeletionChallenge {
        guard isEnabled() else { throw WitlyAccountDeletionError.unavailable }
        
        let token: String
        do {
            token = try await session.validToken()
        } catch let error as SupabaseAuthError where error.status == 400 || error.status == 401 {
            throw WitlyAccountDeletionError.notSignedIn
        } catch {
            throw WitlyAccountDeletionError.networkUnavailable
        }
        
        var request = makeRequest(path: challengePath, method: "POST", bearer: token)
        request.httpBody = Data("{}".utf8)
        
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                throw CancellationError()
            }
            throw WitlyAccountDeletionError.networkUnavailable
        }
        guard let http = response as? HTTPURLResponse else { throw WitlyAccountDeletionError.unavailable }
        return try WitlyAccountDeletionResponses.challenge(status: http.statusCode, data: data, now: now())
    }
    
    func startReauthentication(_ method: WitlyReauthMethod) async throws {
        do {
            switch method {
            case .emailCode(let email):
                try await authService.sendEmailOTP(email: email, redirectTo: nil, createUser: false)
            case .phoneCode(let phone):
                try await authService.sendPhoneOTP(phone: phone, createUser: false)
            case .google, .apple, .microsoft, .password:
                break
            }
        } catch {
            throw Self.reauthError(error)
        }
    }
    
    func completeReauthentication(_ method: WitlyReauthMethod, secret: String) async throws -> WitlyFreshCredential {
        let fresh: SupabaseSession
        do {
            switch method {
            case .google: fresh = try await oauth(.google)
            case .apple: fresh = try await oauth(.apple)
            case .microsoft: fresh = try await oauth(.microsoft)
            case .password(let email): fresh = try await authService.signInWithPassword(email: email, password: secret)
            case .emailCode(let email): fresh = try await authService.verifyEmailOTP(email: email, token: secret)
            case .phoneCode(let phone): fresh = try await authService.verifyPhoneOTP(phone: phone, token: secret)
            }
        } catch {
            throw Self.reauthError(error)
        }
        
        // The fresh session must belong to the account being deleted. It is discarded otherwise.
        guard let expectedUserID = await session.userID, fresh.user.id == expectedUserID else {
            throw WitlyAccountDeletionError.differentAccount
        }
        return WitlyFreshCredential(accessToken: fresh.accessToken, userID: fresh.user.id, obtainedAt: now(), session: keepsSession ? fresh : nil)
    }
    
    func deleteAccount(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge) async throws {
        guard isEnabled() else { throw WitlyAccountDeletionError.unavailable }
        
        var request = makeRequest(path: "/account", method: "DELETE", bearer: credential.accessToken)
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["confirm": "DELETE", "challenge_id": challenge.challengeID])
        
        // Exactly one attempt. Any transport failure (including cancellation) after sending may have
        // reached the server, so it is reported as uncertain and never retried.
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw WitlyAccountDeletionError.outcomeUnknown
        }
        guard let http = response as? HTTPURLResponse else { throw WitlyAccountDeletionError.outcomeUnknown }
        if let failure = WitlyAccountDeletionResponses.deletionFailure(status: http.statusCode, data: data) {
            throw failure
        }
    }
    
    func deletionProgress() async -> WitlyDeletionProgress {
        let token: String
        do {
            token = try await session.validToken()
        } catch let error as SupabaseAuthError where error.status == 400 || error.status == 401 {
            return .done
        } catch {
            return .unknown
        }
        
        var request = makeRequest(path: "/account/deletion", method: "GET", bearer: token)
        request.timeoutInterval = 10
        do {
            let (data, response) = try await urlSession.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .unknown }
            return WitlyAccountDeletionResponses.progress(status: http.statusCode, data: data)
        } catch {
            return .unknown
        }
    }
    
    // MARK: - Private
    
    private func oauth(_ provider: WitlySupportedOAuthProvider) async throws -> SupabaseSession {
        try await oauthSignIn(provider).get()
    }
    
    private func makeRequest(path: String, method: String, bearer: String) -> URLRequest {
        var request = URLRequest(url: URL(string: WitlyConfig.apiBase + path)!)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        return request
    }
    
    private static func reauthError(_ error: Error) -> WitlyAccountDeletionError {
        if error is CancellationError {
            return .reauthCancelled
        }
        guard let authError = error as? SupabaseAuthError else { return .networkUnavailable }
        if authError.status == -1, authError.message == "cancelled" {
            return .reauthCancelled
        }
        if authError.status == SupabaseAuthError.oauthCallbackTimeoutStatus || authError.status >= 500 {
            return .networkUnavailable
        }
        return .reauthFailed
    }
}

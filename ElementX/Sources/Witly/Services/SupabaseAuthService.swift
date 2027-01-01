//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// A Supabase auth session, matching the Supabase Auth REST response.
nonisolated struct SupabaseSession: Sendable, Codable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int
    let user: SupabaseUser
    
    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case user
    }
}

nonisolated struct SupabaseUser: Sendable, Codable {
    let id: String
    let email: String?
    let phone: String?
    // Optional so sessions decoded from older payloads and existing call sites are unaffected.
    var emailConfirmedAt: String?
    var phoneConfirmedAt: String?
    var appMetadata: SupabaseAppMetadata?
    
    enum CodingKeys: String, CodingKey {
        case id, email, phone
        case emailConfirmedAt = "email_confirmed_at"
        case phoneConfirmedAt = "phone_confirmed_at"
        case appMetadata = "app_metadata"
    }
}

nonisolated struct SupabaseAppMetadata: Sendable, Codable, Equatable {
    let provider: String?
    let providers: [String]?
}

/// Carries the HTTP status so callers can distinguish a definitive rejection (400/401 — the session
/// is truly dead) from a transient network/server error that must NOT destroy the session.
nonisolated struct SupabaseAuthError: Error, Sendable {
    static let oauthCallbackTimeoutStatus = -2
    
    let message: String
    let status: Int
    /// GoTrue's machine-readable `error_code`, when the response carried one.
    var errorCode: String?
    
    /// Documented GoTrue codes proving the session (or its refresh token) no longer exists, as opposed
    /// to a generic 401/403/404 from a proxy, gateway or misconfiguration.
    var provesSessionIsGone: Bool {
        guard let errorCode else { return false }
        return ["session_not_found", "refresh_token_not_found", "refresh_token_already_used"].contains(errorCode)
    }
    
    /// Whether a password or a code was looked at and is wrong, as opposed to a fault or too many attempts.
    ///
    /// A blocked account counts too: GoTrue says so before it looks at the password, so other words would tell anyone that the email
    /// has an account. `validation_failed` is the answer to an empty code. Older answers have no code, only the 400.
    var refusesPasswordOrCode: Bool {
        guard let errorCode else { return status == 400 }
        return ["invalid_credentials", "otp_expired", "user_banned", "validation_failed"].contains(errorCode)
    }
    
    /// Whether a sign-up was refused because of its email, mistyped ones aside. Mostly the email has an account already.
    var refusesEmail: Bool {
        guard let errorCode else { return false }
        return ["user_already_exists", "email_exists", "identity_already_exists", "user_banned", "email_not_confirmed",
                "email_address_not_authorized"].contains(errorCode)
    }
    
    /// Whether no more emails are sent for now, to this address or by the whole project. That says nothing about the email.
    var refusesMoreEmails: Bool {
        errorCode == "over_email_send_rate_limit"
    }
    
    /// Whether no other code is sent for now, mostly because one was sent less than a minute ago.
    var refusesMoreCodes: Bool {
        refusesMoreEmails || errorCode == "over_sms_send_rate_limit"
    }
    
    /// Whether a new password is too weak for the server. It looks at that before it looks for an account.
    var refusesPasswordAsWeak: Bool {
        errorCode == "weak_password"
    }
    
    /// Whether the email isn't one.
    var refusesEmailAsMistyped: Bool {
        guard let errorCode else { return false }
        return ["email_address_invalid", "validation_failed"].contains(errorCode)
    }
}

/// Result of an email + password sign-up attempt. See `SupabaseAuthService.signUpWithPassword`.
nonisolated enum SupabaseSignUpOutcome: Sendable {
    /// A session was established immediately (project auto-confirms new emails).
    case session(SupabaseSession)
    /// The account was created but needs email confirmation before a session exists; nothing has
    /// been provisioned and no Matrix/backend work should start yet.
    case confirmationRequired
}

/// Result of revoking the *current* Supabase session server-side.
nonisolated enum SupabaseRevocationResult: Sendable, Equatable {
    /// GoTrue confirmed (2xx) the session was revoked.
    case revoked
    /// GoTrue rejected the access token (401/403/404): the session no longer exists or was already revoked.
    case alreadyInvalid
    /// Transport failure, timeout or server error: revocation is unconfirmed.
    case failed
}

/// Thin wrappers around the Supabase Auth REST API (no Supabase SDK), ported 1:1 from the web fork's
/// `supabaseAuth.ts`. Google OAuth is handled separately by `SupabaseOAuthSession`
/// (`ASWebAuthenticationSession`); this type covers email/phone OTP + the token lifecycle.
nonisolated struct SupabaseAuthService: Sendable {
    private let urlSession: URLSession
    private let baseURLOverride: String?
    private let apiKeyOverride: String?
    private var baseURL: String {
        baseURLOverride ?? WitlyConfig.supabaseURL
    }
    
    private var apiKey: String {
        apiKeyOverride ?? WitlyConfig.supabaseKey
    }
    
    /// Upper bound for the revocation call so an offline logout never hangs the UI.
    static let revocationTimeout: TimeInterval = 10
    
    init(urlSession: URLSession = .witly, baseURL: String? = nil, apiKey: String? = nil) {
        self.urlSession = urlSession
        baseURLOverride = baseURL
        apiKeyOverride = apiKey
    }
    
    // MARK: - Token lifecycle
    
    func refreshSession(refreshToken: String) async throws -> SupabaseSession {
        try await postForSession("/auth/v1/token?grant_type=refresh_token", body: ["refresh_token": refreshToken])
    }
    
    func currentUser(accessToken: String) async throws -> SupabaseUser {
        try await get("/auth/v1/user", accessToken: accessToken)
    }
    
    // MARK: - Email magic-link / OTP
    
    /// Send a passwordless email OTP (also creates the account on first use).
    func sendEmailOTP(email: String, redirectTo: String?, createUser: Bool) async throws {
        var body: [String: Any] = ["email": email, "create_user": createUser]
        if let redirectTo {
            body["options"] = ["email_redirect_to": redirectTo]
        }
        try await postVoid("/auth/v1/otp", body: body)
    }
    
    func verifyEmailOTP(email: String, token: String) async throws -> SupabaseSession {
        try await postForSession("/auth/v1/verify", body: ["type": "email", "email": email, "token": token])
    }
    
    // MARK: - Email + password
    
    /// Creates an account with an email + password, mirroring `POST /auth/v1/signup`.
    ///
    /// Supabase's response shape is the *only* reliable signal for which branch happened (the HTTP
    /// status is 200 either way): when the project requires email confirmation the response is a
    /// bare user object with **no** `access_token`, and no session is established yet; when
    /// confirmation isn't required (or the project auto-confirms), the response carries a full
    /// session, same shape as the OTP/OAuth flows.
    ///
    /// The password is sent exactly once, directly to this configured Supabase endpoint over HTTPS,
    /// and is never logged, persisted or returned — only the resulting outcome is.
    func signUpWithPassword(email: String, password: String) async throws -> SupabaseSignUpOutcome {
        let data = try await post("/auth/v1/signup", body: ["email": email, "password": password])
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SupabaseAuthError(message: "Invalid signup response", status: -1)
        }
        let decoder = JSONDecoder()
        if object["access_token"] != nil {
            let session = try decoder.decode(SupabaseSession.self, from: data)
            guard !session.accessToken.isEmpty, !session.refreshToken.isEmpty else {
                throw SupabaseAuthError(message: "Invalid signup session", status: -1)
            }
            return .session(session)
        }
        _ = try decoder.decode(SupabaseUser.self, from: data)
        return .confirmationRequired
    }
    
    /// Signs in an existing account with email + password, mirroring
    /// `POST /auth/v1/token?grant_type=password`. Unlike `signUpWithPassword`, this never creates an
    /// account — a non-existent email or wrong password both surface as the same generic
    /// `SupabaseAuthError` (400/401), deliberately not distinguished so sign-in failures never leak
    /// which emails are registered.
    ///
    /// The password is sent exactly once, directly to this configured Supabase endpoint over HTTPS,
    /// and is never logged, persisted or returned.
    func signInWithPassword(email: String, password: String) async throws -> SupabaseSession {
        try await postForSession("/auth/v1/token?grant_type=password", body: ["email": email, "password": password])
    }
    
    // MARK: - Phone / SMS OTP (account sign-in — NOT the WhatsApp pairing flow)
    
    func sendPhoneOTP(phone: String, createUser: Bool) async throws {
        try await postVoid("/auth/v1/otp", body: ["phone": phone, "create_user": createUser])
    }
    
    func verifyPhoneOTP(phone: String, token: String) async throws -> SupabaseSession {
        try await postForSession("/auth/v1/verify", body: ["type": "sms", "phone": phone, "token": token])
    }
    
    // MARK: - Sign out
    
    /// Revokes only the session identified by `accessToken` (`POST /auth/v1/logout?scope=local`).
    /// GoTrue's default scope is `global` (every session of the user), so the scope is always explicit
    /// here; `global` and `others` are deliberately not exposed.
    func revokeCurrentSession(accessToken: String) async -> SupabaseRevocationResult {
        var request = URLRequest(url: url("/auth/v1/logout?scope=local"))
        request.httpMethod = "POST"
        request.timeoutInterval = Self.revocationTimeout
        applyHeaders(&request)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        guard let (data, response) = try? await urlSession.data(for: request),
              let http = response as? HTTPURLResponse else {
            return .failed
        }
        if (200..<300).contains(http.statusCode) {
            return .revoked
        }
        // A bare 401/403/404 is ambiguous (gateway, proxy, bad key, expired JWT); only GoTrue's own
        // error code proves the session is already gone.
        return errorCode(in: data) == "session_not_found" ? .alreadyInvalid : .failed
    }
    
    // MARK: - Request helpers
    
    private func url(_ path: String) -> URL {
        // Paths may include a query string; URL(string:) handles that.
        URL(string: baseURL + path)!
    }
    
    private func applyHeaders(_ request: inout URLRequest) {
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The publishable key identifies the project; it's public by design (RLS gates data).
        request.setValue(apiKey, forHTTPHeaderField: "apikey")
    }
    
    private func postForSession(_ path: String, body: [String: Any]) async throws -> SupabaseSession {
        let data = try await post(path, body: body)
        return try JSONDecoder().decode(SupabaseSession.self, from: data)
    }
    
    private func postVoid(_ path: String, body: [String: Any]) async throws {
        _ = try await post(path, body: body)
    }
    
    @discardableResult
    private func post(_ path: String, body: [String: Any]) async throws -> Data {
        var request = URLRequest(url: url(path))
        request.httpMethod = "POST"
        applyHeaders(&request)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await urlSession.data(for: request)
        try validate(response, data: data)
        return data
    }
    
    private func get<T: Decodable>(_ path: String, accessToken: String) async throws -> T {
        var request = URLRequest(url: url(path))
        applyHeaders(&request)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await urlSession.data(for: request)
        try validate(response, data: data)
        return try JSONDecoder().decode(T.self, from: data)
    }
    
    private func validate(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw SupabaseAuthError(message: "No HTTP response", status: -1)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SupabaseAuthError(message: extractError(data, fallback: "\(http.statusCode)"),
                                    status: http.statusCode,
                                    errorCode: errorCode(in: data))
        }
    }
    
    private func errorCode(in data: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error_code"] as? String
    }
    
    private func extractError(_ data: Data, fallback: String) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return fallback
        }
        for key in ["error_description", "msg", "error", "message"] {
            if let value = object[key] as? String {
                return value
            }
        }
        return fallback
    }
}

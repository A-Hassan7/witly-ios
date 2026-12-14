//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import AuthenticationServices
import UIKit

/// A sign-up/sign-in provider that goes through Supabase's generic `/auth/v1/authorize` OAuth
/// redirect (as opposed to the handrolled email/phone OTP + password endpoints in
/// `SupabaseAuthService`). Each case is a thin, explicit mapping to the exact Supabase provider ID —
/// never guessed or derived — so adding a route here does nothing on its own; the *caller* is still
/// responsible for only invoking `apple`/`microsoft` once `WitlyConfig`'s corresponding capability
/// flag confirms the provider is actually configured server-side (see `WitlyAuthCapabilities`).
enum WitlySupportedOAuthProvider: Equatable {
    case google
    case apple
    case microsoft
    
    /// The exact Supabase provider ID (`/auth/v1/authorize?provider=…`).
    var supabaseProviderID: String {
        switch self {
        case .google: "google"
        case .apple: "apple"
        case .microsoft: "azure"
        }
    }
    
    /// Explicit scope requested, where one is needed. Apple/Microsoft (Azure) both require an
    /// explicit `email` scope to get the user's email address back; Google's default scopes already
    /// include it, so this deliberately stays `nil` for `.google` — unchanged from before this type
    /// existed.
    var scopes: String? {
        switch self {
        case .google: nil
        case .apple, .microsoft: "email"
        }
    }
}

/// Presents a Supabase OAuth consent screen via `ASWebAuthenticationSession`, mirroring the pattern
/// already used for Matrix OAuth in `OAuthAuthenticationPresenter`. Google, Apple and Microsoft
/// (Supabase's "azure" provider) all go through the same `/auth/v1/authorize` redirect — only the
/// provider ID and requested scopes differ (see `WitlySupportedOAuthProvider`).
///
/// The callback carries the session in the URL **fragment**, e.g.
/// `witly://auth-callback#access_token=…&refresh_token=…&expires_in=…` (same shape Supabase uses for
/// the web fork, for every provider). Requires the `witly` URL scheme to be registered in
/// `ElementX/SupportingFiles/target.yml`.
final class SupabaseOAuthPresenter: NSObject {
    private let authService: SupabaseAuthService
    private let presentationAnchor: UIWindow
    /// Re-authentication must not reuse or leave behind browser cookies/SSO state.
    private let prefersEphemeralSession: Bool
    
    static let redirectURL = URL(string: "witly://auth-callback")!
    
    init(authService: SupabaseAuthService = SupabaseAuthService(), presentationAnchor: UIWindow, prefersEphemeralSession: Bool = false) {
        self.authService = authService
        self.presentationAnchor = presentationAnchor
        self.prefersEphemeralSession = prefersEphemeralSession
    }
    
    /// Presents the given provider's consent screen and, on success, resolves the Supabase session.
    /// Callers (see `WitlyOnboardingAuthViewModel`) must only invoke this for `.apple`/`.microsoft`
    /// once `WitlyConfig.isAppleSignInEnabled`/`isMicrosoftSignInEnabled` is `true` — this method
    /// itself has no knowledge of capability flags, it only builds the correct Supabase request.
    func signIn(with provider: WitlySupportedOAuthProvider) async -> Result<SupabaseSession, SupabaseAuthError> {
        var components = URLComponents(string: "\(WitlyConfig.supabaseURL)/auth/v1/authorize")!
        var queryItems = [
            URLQueryItem(name: "provider", value: provider.supabaseProviderID),
            URLQueryItem(name: "redirect_to", value: Self.redirectURL.absoluteString)
        ]
        if let scopes = provider.scopes {
            queryItems.append(.init(name: "scopes", value: scopes))
        }
        components.queryItems = queryItems
        
        let callbackURL: URL?
        do {
            callbackURL = try await authorize(at: components.url!)
        } catch {
            if let failure = error as? CallbackFailure, failure == .timedOut {
                return .failure(SupabaseAuthError(message: "OAuth callback timed out",
                                                  status: SupabaseAuthError.oauthCallbackTimeoutStatus))
            }
            if error.isOAuthUserCancellation {
                return .failure(SupabaseAuthError(message: "cancelled", status: -1))
            }
            // Never log the raw error (may embed request/response detail) — just that this
            // provider's session failed.
            WitlyLog.error("\(provider.supabaseProviderID) sign-in session failed")
            return .failure(SupabaseAuthError(message: "OAuth session failed", status: -1))
        }
        
        guard let callbackURL, let tokens = Self.parseFragmentTokens(from: callbackURL) else {
            return .failure(SupabaseAuthError(message: "Missing tokens in OAuth callback", status: -1))
        }
        
        do {
            let user = try await authService.currentUser(accessToken: tokens.accessToken)
            return .success(SupabaseSession(accessToken: tokens.accessToken,
                                            refreshToken: tokens.refreshToken,
                                            expiresIn: tokens.expiresIn,
                                            user: user))
        } catch let error as SupabaseAuthError {
            return .failure(error)
        } catch {
            return .failure(SupabaseAuthError(message: "OAuth session failed", status: -1))
        }
    }
    
    // MARK: - Private
    
    private enum CallbackFailure: Error {
        case couldNotStart, timedOut
    }
    
    private var activeSession: ASWebAuthenticationSession?
    private var callbackID: UUID?
    private var callbackTimeout: Task<Void, Never>?
    private var callbackContinuation: CheckedContinuation<URL?, any Error>?
    
    private func authorize(at url: URL) async throws -> URL? {
        guard callbackContinuation == nil else { throw CallbackFailure.couldNotStart }
        return try await withCheckedThrowingContinuation { continuation in
            let id = UUID()
            callbackID = id
            callbackContinuation = continuation
            
            let session = ASWebAuthenticationSession(url: url, callback: .customScheme("witly")) {
                [weak self] url, error in
                Task { @MainActor in
                    let result: Result<URL?, any Error> =
                        error.map { .failure($0) } ?? .success(url)
                    self?.finishCallback(id: id, with: result)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = prefersEphemeralSession
            activeSession = session
            
            guard session.start() else {
                finishCallback(id: id, with: .failure(CallbackFailure.couldNotStart))
                return
            }
            
            // The callback can fail to return at all. Leave time for provider sign-in and MFA.
            callbackTimeout = Task { [weak self] in
                do {
                    try await Task.sleep(for: .seconds(300))
                } catch {
                    return
                }
                self?.finishCallback(id: id, with: .failure(CallbackFailure.timedOut), cancelSession: true)
            }
        }
    }
    
    private func finishCallback(id: UUID, with result: Result<URL?, any Error>, cancelSession: Bool = false) {
        guard callbackID == id, let continuation = callbackContinuation else { return }
        callbackID = nil
        callbackContinuation = nil
        callbackTimeout?.cancel()
        callbackTimeout = nil
        let session = activeSession
        activeSession = nil
        if cancelSession {
            session?.cancel()
        }
        continuation.resume(with: result)
    }
    
    /// Google/magic-link redirects carry the session in the URL **fragment**, e.g.
    /// `witly://auth-callback#access_token=…&refresh_token=…&expires_in=…`.
    private static func parseFragmentTokens(from url: URL) -> (accessToken: String, refreshToken: String, expiresIn: Int)? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == redirectURL.scheme, components.host == redirectURL.host,
              components.port == nil, components.user == nil, components.password == nil,
              components.path.isEmpty, components.query == nil,
              let fragment = components.percentEncodedFragment
        else { return nil }
        let params = fragment.split(separator: "&").reduce(into: [String: String]()) {
            result, pair in
            let parts = pair.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { return }
            result[String(parts[0])] = String(parts[1]).removingPercentEncoding
        }
        guard let accessToken = params["access_token"], !accessToken.isEmpty,
              let refreshToken = params["refresh_token"], !refreshToken.isEmpty
        else {
            return nil
        }
        return (accessToken, refreshToken, Int(params["expires_in"] ?? "3600") ?? 3600)
    }
}

extension SupabaseOAuthPresenter: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        presentationAnchor
    }
}

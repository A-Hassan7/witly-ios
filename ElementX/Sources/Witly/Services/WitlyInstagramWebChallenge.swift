//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// One cookie the bridge asked the browser step to hand back.
nonisolated struct WitlyWebChallengeCookie: Equatable, Sendable {
    let id: String
    let name: String
    let domain: String
    let isRequired: Bool
}

/// A verification Instagram wants done in a browser (CAPTCHA, checkpoint, a fresh sign-in): the bridge
/// returns a `cookies` step, the app loads the trusted `url` in an in-app browser, and once the page
/// reaches a logged-in URL (`doneURLPattern`) the cookies the bridge listed are submitted to resume the
/// same login. Only built for URLs that pass `isTrustedPageURL`.
nonisolated struct WitlyWebChallenge: Equatable, Sendable, Identifiable {
    let loginId: String
    let stepId: String
    let url: URL
    let userAgent: String?
    let doneURLPattern: String
    let cookies: [WitlyWebChallengeCookie]
    
    var id: String {
        "\(loginId)/\(stepId)"
    }
    
    /// Instagram's own pages, plus Facebook's for Meta's sign-in redirects. Subframes (e.g. the CAPTCHA
    /// widget) aren't restricted — only top-level navigation.
    static func isTrustedPageURL(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443,
              let host = url.host?.lowercased()
        else {
            return false
        }
        return ["instagram.com", "facebook.com"].contains { host == $0 || host.hasSuffix(".\($0)") }
    }
    
    /// Builds the challenge from a `cookies` step, refusing anything that isn't a trusted URL with a valid
    /// logged-in pattern and at least one required cookie.
    static func make(from step: LoginStep, loginId: String) throws -> WitlyWebChallenge {
        guard let params = step.cookies, let rawURL = params.url, let url = URL(string: rawURL),
              isTrustedPageURL(url),
              let pattern = params.waitForURLPattern,
              (try? NSRegularExpression(pattern: pattern)) != nil,
              let fields = params.fields, !fields.isEmpty
        else {
            throw WitlyInstagramLoginError.unsupportedStep
        }
        
        let cookies = fields.map { field -> WitlyWebChallengeCookie in
            let source = field.sources?.first { $0.type == "cookie" }
            return WitlyWebChallengeCookie(id: field.id, name: source?.name ?? field.id,
                                           domain: source?.cookieDomain ?? "instagram.com",
                                           isRequired: field.required ?? true)
        }
        guard cookies.contains(where: \.isRequired) else {
            throw WitlyInstagramLoginError.unsupportedStep
        }
        return WitlyWebChallenge(loginId: loginId, stepId: step.stepId, url: url, userAgent: params.userAgent,
                                 doneURLPattern: pattern, cookies: cookies)
    }
    
    /// Whether `url` is the page the bridge says a finished login lands on. Reaching it isn't enough on its
    /// own — `values(from:)` must also find the session cookies.
    func isDone(_ url: URL?) -> Bool {
        guard let url, Self.isTrustedPageURL(url),
              let regex = try? NSRegularExpression(pattern: doneURLPattern)
        else {
            return false
        }
        let string = url.absoluteString
        return regex.firstMatch(in: string, range: NSRange(string.startIndex..., in: string)) != nil
    }
    
    /// The cookie values to submit, or `nil` while any required one is still missing (the user hasn't
    /// finished signing in). Optional cookies are included when present.
    func values(from jar: [HTTPCookie], now: Date = Date()) -> [String: String]? {
        var values: [String: String] = [:]
        for cookie in cookies {
            let match = jar.first {
                $0.name == cookie.name && Self.domain($0.domain, matches: cookie.domain)
                    && !$0.value.isEmpty && ($0.expiresDate.map { $0 > now } ?? true)
            }
            if let match {
                values[cookie.id] = match.value
            } else if cookie.isRequired {
                return nil
            }
        }
        return values
    }
    
    private static func domain(_ cookieDomain: String, matches wanted: String) -> Bool {
        let cookieDomain =
            cookieDomain.hasPrefix(".") ? String(cookieDomain.dropFirst()) : cookieDomain
        let wanted = wanted.hasPrefix(".") ? String(wanted.dropFirst()) : wanted
        return cookieDomain == wanted || cookieDomain.hasSuffix(".\(wanted)")
    }
}

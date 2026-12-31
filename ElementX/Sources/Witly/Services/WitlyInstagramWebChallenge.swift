//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// One value the bridge asked the browser step to hand back, and where it may come from.
nonisolated struct WitlyWebChallengeField: Equatable, Sendable {
    let id: String
    let isRequired: Bool
    /// The cookie to read it from, if it can come from a cookie.
    let cookieName: String?
    let cookieDomain: String?
    /// Whether the bridge's `extractJS` result may supply it (sources `special` / `local_storage` / …).
    let fromScript: Bool
}

/// A verification Instagram wants done in a browser — a reCAPTCHA, a checkpoint, or a fresh sign-in —
/// handed over by the bridge as a bridgev2 `cookies` step. The app loads the trusted `url`, collects each
/// field (from cookies, or from the bridge's `extractJS` snippet, which for Instagram's CAPTCHA draws the
/// reCAPTCHA over instagram.com and resolves with the solved token) and submits them to resume the same
/// login. Only built for URLs that pass `isTrustedPageURL`.
nonisolated struct WitlyWebChallenge: Equatable, Sendable, Identifiable {
    let loginId: String
    let stepId: String
    let url: URL
    let userAgent: String?
    /// When set, the browser only closes itself once the page reaches this URL (and all fields exist).
    let doneURLPattern: String?
    let fields: [WitlyWebChallengeField]
    /// Bridge-supplied scripts, run only on trusted top-level pages.
    let extractJS: String?
    let initJS: String?
    let initialCookies: [LoginStepInitialCookie]
    
    var id: String {
        "\(loginId)/\(stepId)"
    }
    
    /// What Instagram wants to be done in the window, as far as it is known.
    nonisolated enum Kind: Equatable, Sendable {
        /// A sign-in or a check of the account, after which Witly takes the cookies of the session.
        case signIn
        /// "I'm not a robot". Witly takes its result and sends it on.
        case captcha
        case unknown
        
        /// What the user is told before the window opens. Each says only what is true of its kind.
        var explanation: String {
            switch self {
            case .signIn:
                "Instagram wants to check it’s you. What you type in the window that opens goes straight to Instagram. From this check, Witly only gets the sign-in that connects your chats."
            case .captcha:
                "Instagram wants to check you’re a real person. Do the check in the window that opens. Witly passes the result on to Instagram."
            case .unknown:
                "Instagram wants to check it’s you. Do the check in the window that opens."
            }
        }
    }
    
    /// By the bridge's name for the step, and only if it also asks for what that kind is known to need.
    var kind: Kind {
        let takesScriptResult = fields.contains(where: \.fromScript)
        let takesCookies = fields.contains { $0.cookieName != nil }
        return switch stepId {
        case "fi.mau.meta.instagram.web_challenge" where !takesScriptResult: .signIn
        case "fi.mau.meta.instagram.web_captcha" where !takesCookies: .captcha
        default: .unknown
        }
    }
    
    static func == (lhs: WitlyWebChallenge, rhs: WitlyWebChallenge) -> Bool {
        lhs.loginId == rhs.loginId && lhs.stepId == rhs.stepId && lhs.url == rhs.url
            && lhs.doneURLPattern == rhs.doneURLPattern && lhs.fields == rhs.fields
            && lhs.extractJS == rhs.extractJS && lhs.initJS == rhs.initJS
    }
    
    /// Instagram's own pages, plus Facebook's for Meta's sign-in redirects. Subframes (e.g. the reCAPTCHA
    /// iframe on fbsbx.com) aren't restricted — only top-level navigation.
    static func isTrustedPageURL(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443,
              let host = url.host?.lowercased()
        else {
            return false
        }
        return ["instagram.com", "facebook.com"].contains { host == $0 || host.hasSuffix(".\($0)") }
    }
    
    /// Builds the challenge from a `cookies` step. Refuses untrusted URLs, hidden steps, invalid patterns,
    /// fields that can't be collected here, and steps with no required field.
    static func make(from step: LoginStep, loginId: String) throws -> WitlyWebChallenge {
        guard let params = step.cookies, params.hidden != true,
              let rawURL = params.url, let url = URL(string: rawURL), isTrustedPageURL(url),
              let rawFields = params.fields, !rawFields.isEmpty
        else {
            throw WitlyInstagramLoginError.unsupportedStep
        }
        if let pattern = params.waitForURLPattern, (try? NSRegularExpression(pattern: pattern)) == nil {
            throw WitlyInstagramLoginError.unsupportedStep
        }
        let extractJS = params.extractJS.flatMap { $0.isEmpty ? nil : $0 }
        
        let fields = rawFields.map { field -> WitlyWebChallengeField in
            let sources = field.sources ?? []
            let cookie = sources.first { $0.type == "cookie" }
            let fromScript = extractJS != nil && sources.contains { $0.type != "cookie" }
            return WitlyWebChallengeField(id: field.id, isRequired: field.required ?? true,
                                          cookieName: cookie?.name ?? (sources.isEmpty ? field.id : nil),
                                          cookieDomain: cookie?.cookieDomain,
                                          fromScript: fromScript)
        }
        guard fields.contains(where: \.isRequired),
              fields.allSatisfy({ !$0.isRequired || $0.cookieName != nil || $0.fromScript })
        else {
            throw WitlyInstagramLoginError.unsupportedStep
        }
        
        let initialCookies = (params.initialCookies ?? []).filter { cookie in
            URL(string: "https://\(cookie.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")))").map(isTrustedPageURL) ?? false
        }
        return WitlyWebChallenge(loginId: loginId, stepId: step.stepId, url: url, userAgent: params.userAgent,
                                 doneURLPattern: params.waitForURLPattern, fields: fields,
                                 extractJS: extractJS, initJS: params.initJS.flatMap { $0.isEmpty ? nil : $0 },
                                 initialCookies: initialCookies)
    }
    
    /// Whether `url` satisfies the bridge's "finished" page, if it named one. Never true off trusted hosts.
    func isAtDoneURL(_ url: URL?) -> Bool {
        guard let url, Self.isTrustedPageURL(url) else { return false }
        guard let doneURLPattern else { return true }
        guard let regex = try? NSRegularExpression(pattern: doneURLPattern) else { return false }
        let string = url.absoluteString
        return regex.firstMatch(in: string, range: NSRange(string.startIndex..., in: string)) != nil
    }
    
    /// The values to submit, or `nil` while any required one is still missing. Script results win over
    /// cookies for fields the script may supply; anything the bridge didn't ask for is dropped.
    func values(cookies jar: [HTTPCookie], scriptResult: [String: String] = [:], now: Date = Date()) -> [String: String]? {
        var values: [String: String] = [:]
        for field in fields {
            if field.fromScript, let value = scriptResult[field.id]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                values[field.id] = value
            } else if let name = field.cookieName,
                      let match = jar.first(where: {
                          $0.name == name && Self.domain($0.domain, matches: field.cookieDomain ?? url.host ?? "")
                              && !$0.value.isEmpty && ($0.expiresDate.map { $0 > now } ?? true)
                      }) {
                values[field.id] = match.value
            } else if field.isRequired {
                return nil
            }
        }
        return values
    }
    
    private static func domain(_ cookieDomain: String, matches wanted: String) -> Bool {
        let trim = CharacterSet(charactersIn: ".")
        let cookieDomain = cookieDomain.trimmingCharacters(in: trim).lowercased()
        let wanted = wanted.trimmingCharacters(in: trim).lowercased()
        return cookieDomain == wanted || cookieDomain.hasSuffix(".\(wanted)") || wanted.hasSuffix(".\(cookieDomain)")
    }
}

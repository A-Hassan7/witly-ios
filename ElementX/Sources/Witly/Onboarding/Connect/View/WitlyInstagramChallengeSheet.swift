//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI
import WebKit

/// The in-app browser for an Instagram verification the bridge hands to a browser (bridgev2 `cookies`
/// step) — the same mechanism Beeper uses. It loads the bridge's trusted instagram.com URL in a throwaway
/// (non-persistent) web view, runs the bridge's own scripts on trusted pages (for Instagram's CAPTCHA,
/// `extractJS` draws the reCAPTCHA over instagram.com and resolves with the solved token), and closes
/// itself as soon as every requested value has been collected (and the bridge's "finished" URL, if any,
/// is reached). Only the values the bridge asked for are handed back; Cancel returns nothing.
struct WitlyInstagramChallengeSheet: View {
    let challenge: WitlyWebChallenge
    let onFinished: ([String: String]) -> Void
    let onCancel: () -> Void
    
    @State private var loadFailed = false
    @State private var reloadToken = 0
    
    var body: some View {
        ElementNavigationStack {
            ZStack {
                WitlyChallengeWebView(challenge: challenge, reloadToken: reloadToken,
                                      onFinished: onFinished,
                                      onLoadFailed: { loadFailed = true },
                                      onLoadStarted: { loadFailed = false })
                    .ignoresSafeArea(edges: .bottom)
                if loadFailed {
                    VStack(spacing: 12) {
                        Text("Couldn't load Instagram. Check your connection and try again.")
                            .font(.compound.bodyMD)
                            .foregroundColor(.compound.textSecondary)
                            .multilineTextAlignment(.center)
                        Button(L10n.actionTryAgain) {
                            reloadToken += 1
                        }
                        .buttonStyle(.compound(.primary))
                        .accessibilityIdentifier("witlyInstagramChallengeRetry")
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.compound.bgCanvasDefault)
                }
            }
            .background(Color.compound.bgCanvasDefault)
            .navigationTitle("Verify with Instagram")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.actionCancel, action: onCancel)
                        .accessibilityIdentifier("witlyInstagramChallengeCancel")
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

private struct WitlyChallengeWebView: UIViewRepresentable {
    let challenge: WitlyWebChallenge
    let reloadToken: Int
    let onFinished: ([String: String]) -> Void
    let onLoadFailed: () -> Void
    let onLoadStarted: () -> Void
    
    func makeCoordinator() -> Coordinator {
        Coordinator(challenge: challenge, onFinished: onFinished, onLoadFailed: onLoadFailed, onLoadStarted: onLoadStarted)
    }
    
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        if let initJS = challenge.initJS {
            configuration.userContentController.addUserScript(WKUserScript(source: Coordinator.guarded(initJS),
                                                                           injectionTime: .atDocumentStart,
                                                                           forMainFrameOnly: true))
        }
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        if let userAgent = challenge.userAgent, !userAgent.isEmpty {
            webView.customUserAgent = userAgent
        }
        context.coordinator.attach(webView)
        context.coordinator.load(webView)
        return webView
    }
    
    func updateUIView(_ webView: WKWebView, context: Context) {
        guard context.coordinator.lastReloadToken != reloadToken else { return }
        context.coordinator.lastReloadToken = reloadToken
        context.coordinator.load(webView)
    }
    
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let challenge: WitlyWebChallenge
        private let onFinished: ([String: String]) -> Void
        private let onLoadFailed: () -> Void
        private let onLoadStarted: () -> Void
        private var urlObservation: NSKeyValueObservation?
        private var hasFinished = false
        /// Values the bridge's `extractJS` resolved with so far; never logged.
        private var scriptResult: [String: String] = [:]
        private var scriptRunningFor: URL?
        private var cookieRecheckTask: Task<Void, Never>?
        var lastReloadToken = 0
        
        init(challenge: WitlyWebChallenge, onFinished: @escaping ([String: String]) -> Void,
             onLoadFailed: @escaping () -> Void, onLoadStarted: @escaping () -> Void) {
            self.challenge = challenge
            self.onFinished = onFinished
            self.onLoadFailed = onLoadFailed
            self.onLoadStarted = onLoadStarted
        }
        
        /// The bridge's scripts only ever run on a trusted Instagram/Facebook origin.
        static func guarded(_ source: String) -> String {
            """
            (() => { if (!/(^|\\.)(instagram|facebook)\\.com$/.test(location.hostname) || location.protocol !== 'https:') return; \(source)\n })();
            """
        }
        
        func attach(_ webView: WKWebView) {
            // Instagram is a single-page app: sign-in can change the URL without a navigation event.
            urlObservation = webView.observe(\.url, options: [.new]) { [weak self] webView, _ in
                MainActor.assumeIsolated { self?.checkCompletion(webView) }
            }
        }
        
        func load(_ webView: WKWebView) {
            scriptRunningFor = nil
            let store = webView.configuration.websiteDataStore.httpCookieStore
            let cookies = challenge.initialCookies.compactMap { cookie -> HTTPCookie? in
                var properties: [HTTPCookiePropertyKey: Any] = [.name: cookie.name, .value: cookie.value,
                                                                .domain: cookie.domain, .path: cookie.path ?? "/"]
                if cookie.secure == true {
                    properties[.secure] = "TRUE"
                }
                return HTTPCookie(properties: properties)
            }
            Task { @MainActor in
                for cookie in cookies {
                    await store.setCookie(cookie)
                }
                webView.load(URLRequest(url: challenge.url))
            }
        }
        
        // MARK: Navigation
        
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            // Only top-level navigation is restricted; the reCAPTCHA iframe (fbsbx.com) lives in a subframe.
            if navigationAction.targetFrame?.isMainFrame == false || url.absoluteString == "about:blank" {
                decisionHandler(.allow)
            } else if WitlyWebChallenge.isTrustedPageURL(url) {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
            }
        }
        
        /// `target=_blank` links open in the same view (still subject to the policy above).
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url, WitlyWebChallenge.isTrustedPageURL(url) {
                webView.load(navigationAction.request)
            }
            return nil
        }
        
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            onLoadStarted()
        }
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            runExtractScript(webView)
            checkCompletion(webView)
        }
        
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            report(error)
        }
        
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            report(error)
        }
        
        private func report(_ error: Error) {
            let code = (error as NSError).code
            // Cancelled navigations, and "frame load interrupted" when a policy decision blocks one, aren't failures.
            guard code != NSURLErrorCancelled, code != 102 else { return }
            onLoadFailed()
        }
        
        // MARK: Collecting values
        
        /// Runs the bridge's `extractJS` once per document. It returns a promise (for the CAPTCHA: resolved
        /// with `{captcha_token}` once solved); the resolved object is kept and completion re-checked.
        private func runExtractScript(_ webView: WKWebView) {
            guard let extractJS = challenge.extractJS, let url = webView.url,
                  WitlyWebChallenge.isTrustedPageURL(url), scriptRunningFor != url
            else {
                return
            }
            scriptRunningFor = url
            let body = "const p = await (\(extractJS));\nreturn (p && typeof p === 'object') ? JSON.stringify(p) : null;"
            Task { @MainActor [weak self, weak webView] in
                guard let webView else { return }
                let result = try? await webView.callAsyncJavaScript(body, contentWorld: .page)
                guard let self, !hasFinished else { return }
                if let json = result as? String, let data = json.data(using: .utf8),
                   let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    for (key, value) in object {
                        if let string = value as? String {
                            scriptResult[key] = string
                        }
                    }
                } else if scriptRunningFor == webView.url {
                    // The page replaced its document before the promise settled; allow a re-run.
                    scriptRunningFor = nil
                }
                checkCompletion(webView)
            }
        }
        
        /// Finishes once the bridge's "finished" URL (if any) is reached and every required value exists.
        /// Cookies can land a moment after the URL changes, so a few short re-checks are made.
        private func checkCompletion(_ webView: WKWebView, attempt: Int = 0) {
            guard !hasFinished, challenge.isAtDoneURL(webView.url) else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self, weak webView] cookies in
                guard let self, !hasFinished else { return }
                if let values = challenge.values(cookies: cookies, scriptResult: scriptResult) {
                    hasFinished = true
                    cookieRecheckTask?.cancel()
                    onFinished(values)
                } else if attempt < 6, let webView {
                    cookieRecheckTask?.cancel()
                    cookieRecheckTask = Task { @MainActor [weak self, weak webView] in
                        try? await Task.sleep(for: .seconds(1))
                        guard !Task.isCancelled, let webView else { return }
                        self?.checkCompletion(webView, attempt: attempt + 1)
                    }
                }
            }
        }
    }
}

// MARK: - Slack human check

/// The Slack-only sheet for the human check Slack raises before it emails a sign-in code. It loads an empty
/// app-owned page whose base URL is `https://slack.com/signin` in a throwaway (non-persistent) web view and draws
/// Google's reCAPTCHA over it with app-owned code. Slack's own page is never fetched, the bridge's script is never run,
/// no cookie is read or set, and nothing but the widget's pass result (after the user completes it) is handed back.
/// Cancel returns nothing.
struct WitlySlackCaptchaSheet: View {
    let siteKey: String
    let onFinished: (String) -> Void
    let onCancel: () -> Void
    
    @State private var loadFailed = false
    @State private var reloadToken = 0
    
    var body: some View {
        ElementNavigationStack {
            ZStack {
                WitlySlackCaptchaWebView(siteKey: siteKey, reloadToken: reloadToken,
                                         onFinished: onFinished,
                                         onFailed: { loadFailed = true },
                                         onLoadStarted: { loadFailed = false })
                    .ignoresSafeArea(edges: .bottom)
                if loadFailed {
                    VStack(spacing: 12) {
                        Text(UntranslatedL10n.screenWitlySlackCaptchaFailed)
                            .font(.compound.bodyMD)
                            .foregroundColor(.compound.textSecondary)
                            .multilineTextAlignment(.center)
                        Button(L10n.actionTryAgain) {
                            reloadToken += 1
                        }
                        .buttonStyle(.compound(.primary))
                        .accessibilityIdentifier("witlySlackCaptchaRetry")
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.compound.bgCanvasDefault)
                }
            }
            .background(Color.compound.bgCanvasDefault)
            .navigationTitle(UntranslatedL10n.screenWitlySlackCaptchaSheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.actionCancel, action: onCancel)
                        .accessibilityIdentifier("witlySlackCaptchaCancel")
                }
            }
        }
        .interactiveDismissDisabled()
        .presentationDetents([.large])
    }
}

private struct WitlySlackCaptchaWebView: UIViewRepresentable {
    let siteKey: String
    let reloadToken: Int
    let onFinished: (String) -> Void
    let onFailed: () -> Void
    let onLoadStarted: () -> Void
    
    func makeCoordinator() -> Coordinator {
        Coordinator(siteKey: siteKey, onFinished: onFinished, onFailed: onFailed, onLoadStarted: onLoadStarted)
    }
    
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        context.coordinator.load(webView)
        return webView
    }
    
    func updateUIView(_ webView: WKWebView, context: Context) {
        guard context.coordinator.lastReloadToken != reloadToken else { return }
        context.coordinator.lastReloadToken = reloadToken
        context.coordinator.load(webView)
    }
    
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.invalidate(uiView)
    }
    
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        /// App-owned. Draws Google's widget and resolves with the user's own pass result. It only reads `siteKey`.
        private static let widgetScript = """
        const host = document.createElement('div');
        host.style.cssText = 'position:fixed;inset:0;z-index:1999999999;background:#fff;display:flex;align-items:center;justify-content:center;padding:2rem';
        const box = document.createElement('div');
        host.append(box);
        document.body.append(host);
        return await new Promise((resolve, reject) => {
          window.__witlyRecaptchaLoaded = () => {
            try {
              grecaptcha.render(box, {
                sitekey: siteKey,
                callback: token => resolve(String(token)),
                'error-callback': () => reject(new Error('error')),
                'expired-callback': () => reject(new Error('expired'))
              });
            } catch (error) {
              reject(error);
            }
          };
          const script = document.createElement('script');
          script.src = 'https://www.google.com/recaptcha/api.js?render=explicit&onload=__witlyRecaptchaLoaded';
          script.async = true;
          script.onerror = () => reject(new Error('load'));
          document.head.append(script);
        });
        """
        
        private static let blankPage = "<!doctype html><html><head><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"></head><body></body></html>"
        
        private let siteKey: String
        private let onFinished: (String) -> Void
        private let onFailed: () -> Void
        private let onLoadStarted: () -> Void
        private var hasFinished = false
        /// Set by `load` and used up by the one main-frame navigation it starts; any other main-frame load is refused.
        private var allowsOwnPageLoad = false
        /// Counts main-frame navigations so a result from an earlier page load is never accepted.
        private var navigationGeneration = 0
        private var scriptStartedForGeneration: Int?
        var lastReloadToken = 0
        
        init(siteKey: String, onFinished: @escaping (String) -> Void,
             onFailed: @escaping () -> Void, onLoadStarted: @escaping () -> Void) {
            self.siteKey = siteKey
            self.onFinished = onFinished
            self.onFailed = onFailed
            self.onLoadStarted = onLoadStarted
        }
        
        /// Slack's own sign-in page is never fetched (it sends mobile browsers to /download). An empty app-owned page
        /// is loaded with Slack's origin as its base URL, which is what the widget's site key is bound to.
        func load(_ webView: WKWebView) {
            guard let url = URL(string: WitlySlackCaptchaChallenge.pageURLString) else { return }
            navigationGeneration += 1
            allowsOwnPageLoad = true
            webView.loadHTMLString(Self.blankPage, baseURL: url)
        }
        
        func invalidate(_ webView: WKWebView) {
            navigationGeneration += 1
            hasFinished = true
            webView.navigationDelegate = nil
            webView.uiDelegate = nil
            webView.stopLoading()
        }
        
        // MARK: Navigation
        
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let isSubframe = navigationAction.targetFrame?.isMainFrame == false
            let isAllowed: Bool
            if isSubframe {
                isAllowed = WitlySlackCaptchaChallenge.isProviderFrameURL(url)
            } else {
                isAllowed = allowsOwnPageLoad && WitlySlackCaptchaChallenge.isCaptchaPageURL(url)
                allowsOwnPageLoad = false
                if !isAllowed {
                    onFailed()
                }
            }
            decisionHandler(isAllowed ? .allow : .cancel)
        }
        
        /// Nothing ever opens a second window.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            nil
        }
        
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            navigationGeneration += 1
            scriptStartedForGeneration = nil
            onLoadStarted()
        }
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            showWidget(in: webView)
        }
        
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            report(error)
        }
        
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            report(error)
        }
        
        private func report(_ error: Error) {
            let code = (error as NSError).code
            // Cancelled navigations, and "frame load interrupted" when a policy decision blocks one, aren't failures.
            guard code != NSURLErrorCancelled, code != 102, !hasFinished else { return }
            onFailed()
        }
        
        // MARK: Widget
        
        /// Evaluated once per page load, and only while the top-level page is exactly Slack's sign-in URL.
        private func showWidget(in webView: WKWebView) {
            guard !hasFinished, scriptStartedForGeneration != navigationGeneration,
                  WitlySlackCaptchaChallenge.isCaptchaPageURL(webView.url) else { return }
            let generation = navigationGeneration
            let siteKey = siteKey
            scriptStartedForGeneration = generation
            Task { @MainActor [weak self, weak webView] in
                guard let webView, let self, !hasFinished, generation == navigationGeneration,
                      WitlySlackCaptchaChallenge.isCaptchaPageURL(webView.url) else { return }
                let result: Any?
                do {
                    result = try await webView.callAsyncJavaScript(Self.widgetScript, arguments: ["siteKey": siteKey],
                                                                   contentWorld: .page)
                } catch {
                    guard !hasFinished, generation == navigationGeneration else { return }
                    onFailed()
                    return
                }
                guard !hasFinished, generation == navigationGeneration,
                      WitlySlackCaptchaChallenge.isCaptchaPageURL(webView.url) else { return }
                guard let token = (result as? String).flatMap(WitlySlackCaptchaChallenge.validToken) else {
                    onFailed()
                    return
                }
                hasFinished = true
                onFinished(token)
            }
        }
    }
}

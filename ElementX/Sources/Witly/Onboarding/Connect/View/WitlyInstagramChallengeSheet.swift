//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI
import WebKit

/// The in-app browser for an Instagram verification the bridge hands to a browser. It loads the bridge's
/// trusted instagram.com URL in a throwaway (non-persistent) web view so nothing from the user's Safari
/// session leaks in or is left behind, lets the user sign in and solve the CAPTCHA / checkpoint on
/// Instagram's own pages, and only once the page reaches the logged-in URL the bridge named *and* the
/// session cookies it asked for exist does it hand exactly those cookies back. Nothing is captured
/// before that, and Cancel returns nothing.
struct WitlyInstagramChallengeSheet: View {
    let challenge: WitlyWebChallenge
    let onFinished: ([String: String]) -> Void
    let onCancel: () -> Void
    
    @State private var loadFailed = false
    @State private var reloadToken = 0
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text("Complete the check on Instagram. Witly continues automatically once you're signed in.")
                    .font(.compound.bodySM)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                
                ZStack {
                    WitlyChallengeWebView(challenge: challenge, reloadToken: reloadToken,
                                          onFinished: onFinished,
                                          onLoadFailed: { loadFailed = true },
                                          onLoadStarted: { loadFailed = false })
                    if loadFailed {
                        VStack(spacing: 12) {
                            Text("Couldn't load Instagram. Check your connection and try again.")
                                .font(.compound.bodyMD)
                                .foregroundColor(.compound.textSecondary)
                                .multilineTextAlignment(.center)
                            Button(L10n.actionRetry) {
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
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        if let userAgent = challenge.userAgent {
            webView.customUserAgent = userAgent
        }
        context.coordinator.attach(webView)
        webView.load(URLRequest(url: challenge.url))
        return webView
    }
    
    func updateUIView(_ webView: WKWebView, context: Context) {
        guard context.coordinator.lastReloadToken != reloadToken else { return }
        context.coordinator.lastReloadToken = reloadToken
        webView.load(URLRequest(url: challenge.url))
    }
    
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let challenge: WitlyWebChallenge
        private let onFinished: ([String: String]) -> Void
        private let onLoadFailed: () -> Void
        private let onLoadStarted: () -> Void
        private var urlObservation: NSKeyValueObservation?
        private var hasFinished = false
        private var recheckCount = 0
        var lastReloadToken = 0
        
        init(challenge: WitlyWebChallenge, onFinished: @escaping ([String: String]) -> Void,
             onLoadFailed: @escaping () -> Void, onLoadStarted: @escaping () -> Void) {
            self.challenge = challenge
            self.onFinished = onFinished
            self.onLoadFailed = onLoadFailed
            self.onLoadStarted = onLoadStarted
        }
        
        func attach(_ webView: WKWebView) {
            // Instagram is a single-page app: sign-in can change the URL without a navigation event.
            urlObservation = webView.observe(\.url, options: [.new]) { [weak self] webView, _ in
                MainActor.assumeIsolated { self?.checkCompletion(webView) }
            }
        }
        
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            // Only top-level navigation is restricted; the CAPTCHA widget lives in subframes.
            if navigationAction.targetFrame?.isMainFrame == false || url.absoluteString == "about:blank" {
                decisionHandler(.allow)
            } else if WitlyWebChallenge.isTrustedPageURL(url) {
                if navigationAction.targetFrame == nil {
                    webView.load(navigationAction.request)
                    decisionHandler(.cancel)
                } else {
                    decisionHandler(.allow)
                }
            } else {
                decisionHandler(.cancel)
            }
        }
        
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            onLoadStarted()
        }
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            checkCompletion(webView)
        }
        
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            report(error)
        }
        
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            report(error)
        }
        
        private func report(_ error: Error) {
            guard (error as NSError).code != NSURLErrorCancelled else { return }
            onLoadFailed()
        }
        
        /// Done only when the page is the bridge's logged-in URL *and* every required cookie exists; the
        /// cookie can land a moment after the URL changes, so a few short re-checks are made.
        private func checkCompletion(_ webView: WKWebView) {
            guard !hasFinished, challenge.isDone(webView.url) else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self, weak webView] cookies in
                guard let self, !hasFinished else { return }
                if let values = challenge.values(from: cookies) {
                    hasFinished = true
                    onFinished(values)
                } else if recheckCount < 6, let webView {
                    recheckCount += 1
                    Task { @MainActor [weak self, weak webView] in
                        try? await Task.sleep(for: .seconds(1))
                        if let webView {
                            self?.checkCompletion(webView)
                        }
                    }
                }
            }
        }
    }
}

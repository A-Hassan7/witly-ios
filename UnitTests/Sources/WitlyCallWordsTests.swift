//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing
import WebKit

/// The words of an error on Element's page for a call. The pages here are made up.
@MainActor
struct WitlyCallWordsTests {
    private static let error = "The server is not configured to work with Element Call. (Domain: hs-0.example.com, Error Code: MISSING_MATRIX_RTC_TRANSPORT)."
    /// Keeps what the script logs, for `logged()`.
    private static let log = "window.logged = []; console.error = (line) => window.logged.push(line);"
    
    @Test
    func aServerWithoutCallsShowsNoID() async throws {
        let page = try await makePage("<h1>Call is not supported</h1><p>\(Self.error)</p><button>Close</button>")
        #expect(try await page.text("h1") == "Call is not supported")
        #expect(try await page.text("p") == "This call can’t be opened in Witly.")
        #expect(try await page.text("button") == "Close")
    }
    
    @Test
    func anyOtherErrorSaysToTryAgain() async throws {
        let page = try await makePage("<div></div>")
        _ = try await page.evaluateJavaScript("document.querySelector('div').innerHTML = '<p>An error (<b>Error Code:</b> <code>OPEN_ID_ERROR</code>).</p>'; true")
        // The page is told of it right after.
        for _ in 0..<50 where try await page.text("p") != "That didn’t work. Try again." {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(try await page.text("p") == "That didn’t work. Try again.")
    }
    
    /// The page is in the phone's language.
    @Test(arguments: ["Bitte den Server Admin kontaktieren (Domain: hs-0.example.com, Fehlercode: MISSING_MATRIX_RTC_TRANSPORT).",
                      "Contacta al administrador (Dominio:hs-0.example.com Código de error:MISSING_MATRIX_RTC_TRANSPORT ).",
                      "请联系服务器管理员（域名：hs-0.example.com，错误代码：MISSING_MATRIX_RTC_TRANSPORT ）。"])
    func everyLanguageShowsNoID(text: String) async throws {
        let page = try await makePage("<p>\(text)</p>")
        #expect(try await page.text("p") == "This call can’t be opened in Witly.")
    }
    
    @Test("Every code of the page is known", arguments: WitlyCallWords.codes)
    func everyCode(code: String) async throws {
        let page = try await makePage("<p>An error (<b>Error Code:</b> <code> \(code)</code>).</p>", before: Self.log)
        #expect(try await !(page.text("p") ?? "").contains(code))
        #expect(try await page.logged() == "The page shows an error: \(code)")
    }
    
    @Test(arguments: ["You were disconnected from the call.", "BIG_SAM", "SFU_ERROR", "Sam (BIG_SAM)", "(Error Code: BIG_SAM)"])
    func anythingElseStays(text: String) async throws {
        let page = try await makePage("<p>\(text)</p>", before: Self.log)
        #expect(try await page.text("p") == text)
        #expect(try await page.logged() == "")
    }
    
    /// Whoever removes somebody from a call can type a reason, which the page shows under its own words.
    @Test(arguments: ["SPAM_BOT", "SFU_ERROR", "(Error Code: SFU_ERROR)", "(Error Code: MISSING_MATRIX_RTC_TRANSPORT)."])
    func aTypedReasonStaysAndIsNotLogged(reason: String) async throws {
        let page = try await makePage("<h1>Removed</h1><p>You have been removed from the call.</p><p id='reason'>Reason: \(reason)</p>", before: Self.log)
        #expect(try await page.text("#reason") == "Reason: \(reason)")
        #expect(try await page.logged() == "")
    }
    
    @Test
    func theCodeGoesToTheLog() async throws {
        let page = try await makePage("<p>\(Self.error)</p>", before: Self.log)
        #expect(try await page.logged() == "The page shows an error: MISSING_MATRIX_RTC_TRANSPORT")
    }
    
    // MARK: - Private
    
    private func makePage(_ body: String, before: String? = nil) async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        if let before {
            configuration.userContentController.addUserScript(.init(source: before, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        configuration.userContentController.addUserScript(WitlyCallWords.userScript)
        let page = WKWebView(frame: CGRect(x: 0, y: 0, width: 300, height: 300), configuration: configuration)
        page.loadHTMLString("<html><body>\(body)<i id='end'></i></body></html>", baseURL: nil)
        for _ in 0..<250 {
            if !page.isLoading, try await page.evaluateJavaScript("document.readyState == 'complete' && !!document.getElementById('end')") as? Bool == true {
                return page
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("The page didn't load.")
        return page
    }
}

private extension WKWebView {
    func text(_ element: String) async throws -> String? {
        try await evaluateJavaScript("document.querySelector('\(element)')?.textContent ?? ''") as? String
    }
    
    func logged() async throws -> String? {
        try await evaluateJavaScript("window.logged.join()") as? String
    }
}

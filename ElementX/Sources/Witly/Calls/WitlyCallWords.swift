//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import WebKit

/// Element's page for a call is a web page, and some of its errors show the address of the user's own server, with the ID in it, and a code.
/// They get words of ours. The page's own title stays, and the code goes to the log.
enum WitlyCallWords {
    static var userScript: WKUserScript {
        WKUserScript(source: script(notSupported: UntranslatedL10n.screenWitlyChatCallNotSupported, other: UntranslatedL10n.screenWitlyInboxActionFailed),
                     injectionTime: .atDocumentEnd, forMainFrameOnly: true)
    }
    
    /// The page's own codes (`ErrorCode` in its `src/utils/errors.ts`). Only these are looked for and logged, as the page also shows
    /// what people typed: their names, and the reason for removing somebody.
    nonisolated static let codes = ["MISSING_MATRIX_RTC_TRANSPORT", "CONNECTION_LOST_ERROR", "FAILED_TO_START_LIVEKIT", "INSUFFICIENT_CAPACITY_ERROR",
                                    "E2EE_NOT_SUPPORTED", "STICKY_EVENTS_NOT_SUPPORTED", "OPEN_ID_ERROR", "NO_MATRIX_2_0_AUTHORIZATION_SERVICE",
                                    "SFU_ERROR", "UNKNOWN_ERROR"]
    
    /// An error has its code in a `code` element, or as the last thing in brackets, in every language of the page. The reason somebody
    /// typed is the second of two paragraphs and is never looked at.
    /// - Parameters:
    ///   - notSupported: Under "Call is not supported": the server has no calls, so trying again doesn't help.
    ///   - other: For every other error with a code.
    static func script(notSupported: String, other: String) -> String {
        """
        (function() {
            const notSupported = \(literal(notSupported));
            const other = \(literal(other));
            const codes = \(literal(codes));
            function codeIn(paragraph) {
                if (paragraph.previousElementSibling?.tagName === 'P') { return undefined; }
                const marked = paragraph.querySelector('code');
                if (marked) { return codes.find((code) => code === marked.textContent.trim()); }
                return codes.find((code) => new RegExp('[^A-Z0-9_]' + code + ' *[)）]').test(paragraph.textContent));
            }
            function replace() {
                for (const paragraph of document.querySelectorAll('p')) {
                    const code = codeIn(paragraph);
                    if (code) {
                        console.error('The page shows an error: ' + code);
                        paragraph.textContent = code === 'MISSING_MATRIX_RTC_TRANSPORT' ? notSupported : other;
                    }
                }
            }
            new MutationObserver(replace).observe(document.documentElement, { childList: true, subtree: true, characterData: true });
            replace();
        })();
        """
    }
    
    /// As JSON it is a literal of JavaScript, whatever is in it.
    private static func literal(_ words: some Encodable) -> String {
        (try? JSONEncoder().encode(words)).flatMap { String(bytes: $0, encoding: .utf8) } ?? "\"\""
    }
}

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
    
    /// A paragraph with a code among other words is one of those errors. A name in a call that only looks like a code stands alone.
    /// - Parameters:
    ///   - notSupported: Under "Call is not supported": the server has no calls, so trying again doesn't help.
    ///   - other: For every other error with a code.
    static func script(notSupported: String, other: String) -> String {
        """
        (function() {
            const notSupported = \(literal(notSupported));
            const other = \(literal(other));
            const code = /\\b[A-Z0-9]+(?:_[A-Z0-9]+)+\\b/;
            function replace() {
                for (const paragraph of document.querySelectorAll('p')) {
                    const text = paragraph.textContent.trim();
                    const found = text.match(code);
                    if (found && found[0] !== text) {
                        console.error('The page shows an error: ' + found[0]);
                        paragraph.textContent = found[0] === 'MISSING_MATRIX_RTC_TRANSPORT' ? notSupported : other;
                    }
                }
            }
            new MutationObserver(replace).observe(document.documentElement, { childList: true, subtree: true, characterData: true });
            replace();
        })();
        """
    }
    
    /// As JSON it is a literal of JavaScript, whatever is in it.
    private static func literal(_ words: String) -> String {
        (try? JSONEncoder().encode(words)).flatMap { String(bytes: $0, encoding: .utf8) } ?? "\"\""
    }
}

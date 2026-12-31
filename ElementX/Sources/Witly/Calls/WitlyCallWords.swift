//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import WebKit

/// Element's page for a call is a web page, and some of its errors show the address of the user's own server, with the ID in it, and a code
/// such as `MISSING_MATRIX_RTC_TRANSPORT`. They say what to do instead. The page's own title stays, and the code goes to the log.
enum WitlyCallWords {
    static var userScript: WKUserScript {
        WKUserScript(source: script(words: UntranslatedL10n.screenWitlyInboxActionFailed), injectionTime: .atDocumentEnd, forMainFrameOnly: true)
    }
    
    /// A paragraph with a code among other words is one of those errors. A name in a call that only looks like a code stands alone.
    static func script(words: String) -> String {
        // As JSON it is a literal of JavaScript, whatever is in it.
        let words = (try? JSONEncoder().encode(words)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
        return """
        (function() {
            const words = \(words);
            const code = /\\b[A-Z0-9]+(?:_[A-Z0-9]+)+\\b/;
            function replace() {
                for (const paragraph of document.querySelectorAll('p')) {
                    const text = paragraph.textContent.trim();
                    const found = text.match(code);
                    if (found && found[0] !== text) {
                        console.error('The page shows an error: ' + found[0]);
                        paragraph.textContent = words;
                    }
                }
            }
            new MutationObserver(replace).observe(document.documentElement, { childList: true, subtree: true, characterData: true });
            replace();
        })();
        """
    }
}

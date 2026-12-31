//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Element's sentences that end with "Learn more", without it: it opens Element's website, which doesn't describe Witly.
nonisolated enum WitlyWithoutLink {
    /// - Parameter text: The sentence for what to put in place of the link.
    static func sentence(_ text: (String) -> String) -> String {
        let link = "{link}"
        let whole = text(link)
        // The last one, as a name in the sentence can be anything.
        guard let range = whole.range(of: link, options: .backwards) else { return whole }
        
        var before = String(whole[..<range.lowerBound])
        while before.last?.isWhitespace == true {
            before.removeLast()
        }
        let after = whole[range.upperBound...].filter { !$0.isWhitespace }
        // Some languages have a full stop after the link too.
        guard after.allSatisfy(\.isPunctuation) else { return before + whole[range.upperBound...] }
        return before.last?.isPunctuation == true ? before : before + after
    }
}

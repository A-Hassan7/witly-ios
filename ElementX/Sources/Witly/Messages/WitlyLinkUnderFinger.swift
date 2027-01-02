//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension UIGestureRecognizer {
    /// Whether the finger is on a link in the text of a message. iOS has a menu of its own for that.
    var witlyIsOnLink: Bool {
        guard let window = view?.window, let found = window.hitTest(location(in: window), with: nil),
              let text = sequence(first: found, next: \.superview).first(where: { $0 is MessageTextView }) as? MessageTextView else { return false }
        return text.witlyHasLink(at: location(in: text))
    }
}

extension MessageTextView {
    /// Also a little beside it, as iOS takes that for the link too.
    func witlyHasLink(at point: CGPoint) -> Bool {
        guard textStorage.length > 0 else { return false }
        let point = CGPoint(x: point.x - textContainerInset.left, y: point.y - textContainerInset.top)
        let glyph = layoutManager.glyphIndex(for: point, in: textContainer)
        let place = layoutManager.boundingRect(forGlyphRange: .init(location: glyph, length: 1), in: textContainer)
        guard place.insetBy(dx: -WitlyFinger.slack, dy: -WitlyFinger.slack).contains(point) else { return false }
        return textStorage.attribute(.link, at: layoutManager.characterIndexForGlyph(at: glyph), effectiveRange: nil) != nil
    }
}

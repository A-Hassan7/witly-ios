//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Text that scrolls in the message field and on the idea card never shows a line that is cut.
nonisolated enum WitlyWholeLines {
    /// Of the lines that fit, and of one if none does.
    static func height(in room: CGFloat, line: CGFloat) -> CGFloat {
        guard line > 0, room.isFinite else { return room }
        return ceil(max(1, (room / line).rounded(.down)) * line)
    }
    
    /// The place nearest to this one that text can be scrolled to with a whole line at the top.
    /// - Parameters:
    ///   - offset: Where it would stop.
    ///   - line: About as high as a line is. What it really is comes from the height of the text.
    ///   - textHeight: Of all of it.
    ///   - visibleHeight: Of what can be seen at once.
    static func offset(_ offset: CGFloat, line: CGFloat, textHeight: CGFloat, visibleHeight: CGFloat) -> CGFloat {
        guard line > 0, textHeight > visibleHeight else { return 0 }
        let line = textHeight / max(1, (textHeight / line).rounded())
        return min(max(0, (offset / line).rounded() * line), textHeight - visibleHeight)
    }
}

/// Stops with a whole line at the top.
nonisolated struct WitlyWholeLinesBehavior: ScrollTargetBehavior {
    let line: CGFloat
    
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.y = WitlyWholeLines.offset(target.rect.minY, line: line, textHeight: context.contentSize.height,
                                                      visibleHeight: context.containerSize.height)
    }
}

// MARK: - The message field

extension EnvironmentValues {
    /// The highest that the text in the field may be in this room: as many whole lines as fit. No limit with smaller text, or
    /// while the field has a line of its own.
    func witlyFieldTextHeight(in room: CGFloat?) -> CGFloat {
        guard witlyHasLargeText, !witlyHasButtonRow, let room else { return .infinity }
        // Two lines at AX1 need a little of the space around them, which is 11 above and below.
        return WitlyWholeLines.height(in: room + 14, line: UIFont.preferredFont(forTextStyle: .body).lineHeight)
    }
}

extension UITextView {
    /// The place nearest to this one with a whole line at the top. A line with a mention may be higher than others.
    func witlyWholeLine(at offset: CGFloat) -> CGFloat {
        let end = contentSize.height - bounds.height
        guard end > 0, textStorage.length > 0 else { return 0 }
        let glyph = layoutManager.glyphIndex(for: .init(x: 0, y: offset), in: textContainer)
        let line = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        return min(max(0, offset < line.midY ? line.minY : line.maxY), end)
    }
    
    /// After the field got another height, such as with the keyboard: the line with the cursor is in it, as a whole.
    func witlyShowCursorLine() {
        var offset = contentOffset.y
        if isFirstResponder, let position = selectedTextRange?.end {
            let cursor = caretRect(for: position)
            if cursor.minY < offset {
                offset = cursor.minY
            } else if cursor.maxY > offset + bounds.height {
                offset = cursor.maxY - bounds.height
            }
        }
        offset = witlyWholeLine(at: offset)
        if abs(offset - contentOffset.y) > 0.5 {
            contentOffset.y = offset
        }
    }
}

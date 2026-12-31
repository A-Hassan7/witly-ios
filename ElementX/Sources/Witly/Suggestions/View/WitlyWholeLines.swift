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
        // SwiftUI rounds heights to pixels, and a line mustn't be lost for that.
        return max(1, ((room + 0.5) / line).rounded(.down)) * line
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

/// Text that stops at whole lines and ends in a short fade while there is more.
struct WitlyWholeLinesScrollView<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasMoreBelow = true
    
    let line: CGFloat
    @ViewBuilder let content: Content
    
    var body: some View {
        ScrollView { content }
            .scrollTargetBehavior(WitlyWholeLinesBehavior(line: line))
            .scrollBounceBehavior(.basedOnSize) // swiftlint:disable:this witly_sheet_bounce
            .onScrollGeometryChange(for: Bool.self) { [line] geometry in
                geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height - line / 2
            } action: { _, isMoreBelow in
                withElementAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle) { hasMoreBelow = isMoreBelow }
            }
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: hasMoreBelow ? line / 2 : 0)
                }
            }
    }
}

/// Gives a view that scrolls the height of the lines that fit in what is offered, and never less than one.
struct WitlyWholeLinesHigh: Layout {
    let line: CGFloat
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        guard let room = proposal.height else { return view.sizeThatFits(proposal) }
        return .init(width: view.sizeThatFits(proposal).width, height: WitlyWholeLines.height(in: room, line: line))
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(bounds.size))
    }
}

extension UIFont {
    /// From one line of a `Text` to the next. The largest text sizes have the lines closer than the font is high.
    var witlyTextLine: CGFloat {
        lineHeight + leading
    }
    
    /// The same in a text view, where they are never closer than that.
    var witlyFieldLine: CGFloat {
        lineHeight + max(0, leading)
    }
}

// MARK: - The message field

extension EnvironmentValues {
    /// Whether the field shows only whole lines and scrolls line by line: with large text, and on an iPhone on its side.
    var witlyShowsWholeLines: Bool {
        witlyMessageField?.ideaCard != nil && (dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact)
    }
    
    /// The highest that the text in the field may be in this room on an iPhone on its side: as many whole lines as fit. No limit
    /// anywhere else.
    func witlyFieldTextHeight(in room: CGFloat?) -> CGFloat {
        guard witlyShowsWholeLines, verticalSizeClass == .compact, let room else { return .infinity }
        // Two lines at AX1 need a little of the space around them, which is 11 above and below.
        return WitlyWholeLines.height(in: min(room + (witlyHasLargeText ? 14 : 0), ComposerConstant.maxHeight),
                                      line: UIFont.preferredFont(forTextStyle: .body).witlyFieldLine)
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
    
    /// After the text changed, or the field got another height, such as with the keyboard: the line with the cursor is in it, as a whole.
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

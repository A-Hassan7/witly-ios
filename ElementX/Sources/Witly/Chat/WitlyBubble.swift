//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension WitlyRedesign {
    /// The colour for the new look of an open chat: its top bar, bubbles, mentions and wallpaper. Nil with today's themes, and also
    /// without the idea card, as such a chat would have Element's message field and today's suggestions below it.
    static func chatAccent(_ accent: WitlyAccent? = WitlyBrand.colorScheme.redesign, showsIdeaCard: Bool = WitlyRedesign.showsIdeaCard) -> WitlyAccent? {
        showsIdeaCard ? accent : nil
    }
}

/// The look of a message's bubble with one of the redesign's colours. Nil without the new look of a chat, which keeps Element's bubble.
///
/// The fill isn't here: Element takes it from `WitlyColorScheme`, as with today's themes.
struct WitlyBubble: Equatable {
    let accent: WitlyAccent
    let isOutgoing: Bool
    
    init(accent: WitlyAccent, isOutgoing: Bool) {
        self.accent = accent
        self.isOutgoing = isOutgoing
    }
    
    init?(isOutgoing: Bool) {
        guard let accent = WitlyRedesign.chatAccent() else { return nil }
        self.init(accent: accent, isOutgoing: isOutgoing)
    }
    
    var text: Color {
        isOutgoing ? accent.onBubble : WitlyTokens.ink
    }
    
    /// `text` for an attributed string, and always the same object: a new one counts as another colour, and Element would then
    /// make the whole text again.
    var textColor: UIColor {
        isOutgoing ? Self.ownTextColor : Self.theirTextColor
    }
    
    /// Of a quote. Nil where Element's grey is dark enough.
    var quoteColor: UIColor? {
        isOutgoing ? Self.ownQuoteColor : nil
    }
    
    private static let ownTextColor = UIColor(WitlyTokens.onBubble)
    private static let theirTextColor = UIColor(WitlyTokens.ink)
    private static let ownQuoteColor = UIColor(WitlyTokens.onBubbleQuiet)
    
    /// Always underlined as well, as in the user's own bubble it has the colour of the text.
    var link: Color {
        isOutgoing ? accent.onBubble : accent.text
    }
    
    /// Of the time and of whatever else is quieter than the text, such as "Message removed". Element's grey is too weak in the
    /// user's own bubble.
    var time: Color {
        text.opacity(0.78)
    }
    
    /// The small corner is at the bottom on the sender's side, whether or not another message of theirs follows.
    var shape: UnevenRoundedRectangle {
        let radius = WitlyTokens.Radius.bubble
        let tail = WitlyTokens.Radius.bubbleTail
        return UnevenRoundedRectangle(topLeadingRadius: radius, bottomLeadingRadius: isOutgoing ? radius : tail,
                                      bottomTrailingRadius: isOutgoing ? tail : radius, topTrailingRadius: radius)
    }
    
    /// What Element leaves around a text is 8, and 4 more at its sides.
    func insets(_ insets: EdgeInsets) -> EdgeInsets {
        insets == EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8) ? EdgeInsets(top: 10, leading: 9, bottom: 10, trailing: 9) : insets
    }
    
    /// Around a message in the list: 12 to the edge of the screen, together with the 8 that Element's bubble has itself, and
    /// 5 to the next message. Nil with today's themes.
    static var spacing: EdgeInsets? {
        guard WitlyRedesign.chatAccent() != nil else { return nil }
        let between = WitlyTokens.Space.betweenBubbles / 2
        let side = WitlyTokens.Space.chatEdge - 8
        return EdgeInsets(top: between, leading: side, bottom: between, trailing: side)
    }
    
    /// The fill of a message that the user was brought to, such as from a note of Witly's. Nil with today's themes.
    static var focusFill: Color? {
        WitlyRedesign.chatAccent()?.tint
    }
    
    /// On an iPad or in a wide window.
    static let maxWidth: CGFloat = 560
    
    /// What stays free on the other side: 72, together with the 12 at the edge and, for the user's own, the 8 that Element's
    /// `Spacer` takes at least. With it a bubble takes at most 81% on an iPhone.
    static func farSide(isOutgoing: Bool, showsLook: Bool = WitlyRedesign.chatAccent() != nil) -> CGFloat? {
        guard showsLook else { return nil }
        return 72 - WitlyTokens.Space.chatEdge - (isOutgoing ? 8 : 0)
    }
    
    /// Of the date between two days. On the wallpaper it is quieter than the messages.
    static var dateColor: Color? {
        WitlyRedesign.chatAccent() == nil ? nil : WitlyTokens.muted
    }
}

extension EnvironmentValues {
    /// Of the bubble that a view is in.
    @Entry var witlyBubble: WitlyBubble?
}

private struct WitlyFocusLine: ViewModifier {
    let isMarked: Bool
    let isOutgoing: Bool
    let isPicture: Bool
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    func body(content: Content) -> some View {
        content
            .overlay {
                if isMarked, let bubble = WitlyBubble(isOutgoing: isOutgoing) {
                    let corner = WitlyTokens.Picture.corner
                    let shape = isPicture ? UnevenRoundedRectangle(topLeadingRadius: corner, bottomLeadingRadius: corner, bottomTrailingRadius: corner, topTrailingRadius: corner) : bubble.shape
                    shape.strokeBorder(bubble.accent.text, lineWidth: 2)
                }
            }
            .animation(isMarked || reduceMotion ? nil : .easeOut(duration: 0.4).disabledDuringTests(), value: isMarked)
    }
}

extension View {
    /// Puts the content into the bubble and tells it which one it is in.
    /// - Parameters:
    ///   - bubble: Its look.
    ///   - insets: As Element has them.
    ///   - color: Nil for a picture, which has no bubble around it.
    ///   - borderColor: Only for something that can't be shown.
    func witlyBubble(_ bubble: WitlyBubble, insets: EdgeInsets, color: Color?, borderColor: Color?) -> some View {
        environment(\.witlyBubble, bubble)
            .padding(color == nil ? insets : bubble.insets(insets))
            .frame(minHeight: color == nil ? nil : WitlyTokens.tapSize)
            .background(color)
            .clipShape(bubble.shape)
            .overlay {
                if let borderColor {
                    bubble.shape.stroke(borderColor)
                }
            }
            .witlyWidthLimit(WitlyBubble.maxWidth)
    }
    
    /// The line around a message that the user was brought to. It comes at once and fades with the fill, or just goes with Reduce Motion.
    /// Nothing with today's themes, which mark the whole row.
    /// - Parameters:
    ///   - isMarked: Whether it shows.
    ///   - isOutgoing: Whether the user wrote it.
    ///   - isPicture: Without a bubble, whose corners are all the same.
    func witlyFocusLine(_ isMarked: Bool, isOutgoing: Bool, isPicture: Bool) -> some View {
        modifier(WitlyFocusLine(isMarked: isMarked, isOutgoing: isOutgoing, isPicture: isPicture))
    }
    
    /// Never wider than this, and otherwise as wide as without it. A `maxWidth` in a frame would take up all of it.
    func witlyWidthLimit(_ limit: CGFloat) -> some View {
        WitlyWidthLimit(limit: limit) { self }
    }
}

private struct WitlyWidthLimit: Layout {
    let limit: CGFloat
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(limited(proposal)) ?? .zero
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: limited(proposal))
    }
    
    private func limited(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width.map { min($0, limit) }, height: proposal.height)
    }
}

extension AttributedString {
    /// The text in the bubble's own colour, and with its links underlined. A mention is a link as well, but has a look of its own.
    func witlyStyled(for bubble: WitlyBubble?) -> AttributedString {
        guard let bubble else { return self }
        var styled = self
        // A mention stands in the text as one sign for its attachment.
        for (link, range) in runs[\.link] where link != nil && !self[range].characters.contains("\u{FFFC}") {
            styled[range].uiKit.underlineStyle = .single
        }
        var container = AttributeContainer()
        container.uiKit.foregroundColor = bubble.textColor
        return styled.mergingAttributes(container, mergePolicy: .keepCurrent)
    }
}

/// The time of a message, or that it wasn't sent, with a sign if there is something to know about it.
struct WitlySendInfo: View {
    let text: String
    let icon: KeyPath<CompoundIcons, Image>?
    let iconLabel: String?
    /// Something is wrong, and not only worth knowing.
    let isWarning: Bool
    let isFailed: Bool
    /// Nil on a picture, where it stands on a small plate of its own.
    let bubble: WitlyBubble?
    /// On the dark fade of a picture.
    var isOnFade = false
    /// Of the user's own, beside the time.
    var tick: TimelineDeliveryStatusView.Status?
    
    private var color: Color {
        guard !isOnFade else { return .white }
        guard let bubble else { return isFailed ? WitlyTokens.ink : WitlyTokens.muted }
        return isFailed ? bubble.text : bubble.time
    }
    
    var body: some View {
        HStack(spacing: 4) {
            Text(text)
                // A text leaves room for one line of it, so a second would lie on the text. With the largest text "(edited)" and
                // the time are wider than a bubble.
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            if let icon {
                CompoundIcon(icon, size: .xSmall, relativeTo: .compound.bodyXS)
                    .foregroundStyle(isWarning && !isOnFade ? WitlyTokens.danger : color)
                    .accessibilityLabel(iconLabel ?? "")
                    // "Not sent" says it already.
                    .accessibilityHidden(iconLabel == nil || isFailed)
            }
            if let tick {
                CompoundIcon(tick == .sent ? \.checkCircle : \.circle, size: .xSmall, relativeTo: .compound.bodyXS)
                    .accessibilityLabel(tick == .sent ? L10n.commonSent : L10n.commonSending)
            }
        }
        .font(WitlyTokens.Fonts.smallest)
        .foregroundStyle(color)
    }
}

nonisolated extension TimelineItemDeliveryStatus? {
    /// Takes the place of the time in the redesign, for the eye and for VoiceOver.
    func witlyNotSent(showsLook: Bool = WitlyRedesign.showsLook && WitlyRedesign.showsIdeaCard) -> String? {
        self?.isSendingFailed == true && showsLook ? UntranslatedL10n.screenWitlyChatNotSent : nil
    }
}

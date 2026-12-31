//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Moves the idea card aside for a moment, so that some of the next one shows, or puts an arrow beside it. Nothing below or above it moves.
struct WitlySwipeHintLook: ViewModifier {
    static let distance: CGFloat = 21
    
    @Environment(\.layoutDirection) private var layoutDirection
    
    let phase: WitlySwipeHint.Phase
    /// Of the next idea. Nil without one.
    let emoji: String?
    
    func body(content: Content) -> some View {
        content
            .overlay {
                if let emoji {
                    // Always there, or it couldn't fade in.
                    WitlyNextCardEdge(emoji: emoji)
                        .animation(edgeAnimation) { $0.opacity(phase == .aside ? 1 : 0) }
                }
            }
            .overlay {
                if phase == .still {
                    WitlySwipeCue()
                }
            }
            .animation(cardAnimation) { $0.offset(x: phase == .aside ? offset : 0) }
    }
    
    private var offset: CGFloat {
        layoutDirection == .rightToLeft ? Self.distance : -Self.distance
    }
    
    private var cardAnimation: Animation {
        // A touch ends it sooner, and then it doesn't take its time.
        phase == .hidden ? .easeOut(duration: 0.15) : .timingCurve(0.32, 0, 0.18, 1, duration: 0.527)
    }
    
    private var edgeAnimation: Animation {
        switch phase {
        case .aside: .timingCurve(0.25, 0.1, 0.25, 1, duration: 0.341)
        // At four fifths of the whole time, when the card is on its way already.
        case .back: .timingCurve(0.25, 0.1, 0.25, 1, duration: 0.31).delay(0.217)
        case .hidden, .still: .easeOut(duration: 0.15)
        }
    }
}

/// The start of the next card, beyond the trailing side of this one. The end of the screen cuts it.
private struct WitlyNextCardEdge: View {
    private static let width: CGFloat = 80
    private static let space: CGFloat = 5
    
    @Environment(\.witlyAccent) private var accent
    
    let emoji: String
    
    var body: some View {
        // Not larger with the text, as only 28 points of it show.
        Text(emoji)
            .font(.system(size: 17))
            .fixedSize()
            // The border and 4 more.
            .padding(.leading, 6)
            .frame(width: Self.width, alignment: .leading)
            .frame(maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 18)
                    .fill(WitlyTokens.Chat.paper)
                    .strokeBorder(accent.text, style: .init(lineWidth: 2, dash: [5, 4]))
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, -Self.width - Self.space)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct WitlySwipeCue: View {
    private static let width: CGFloat = 44
    private static let space: CGFloat = 9
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        VStack(spacing: 0) {
            WitlySwipeArrow()
                .stroke(style: .init(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                .frame(width: 38, height: 20)
                .flipsForRightToLeftLayoutDirection(true)
            Text(UntranslatedL10n.screenWitlyDubSwipe)
                .font(WitlyTokens.Fonts.smallest.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .foregroundStyle(accent.text)
        // There is no more room beside the card.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: Self.width)
        .fixedSize()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, -Self.width - Self.space)
        .allowsHitTesting(false)
        // The card says it to VoiceOver.
        .accessibilityHidden(true)
    }
}

/// To the left, drawn for 38 by 20.
private nonisolated struct WitlySwipeArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .init(x: rect.minX + 10, y: rect.midY - 7))
        path.addLine(to: .init(x: rect.minX + 3, y: rect.midY))
        path.addLine(to: .init(x: rect.minX + 10, y: rect.midY + 7))
        path.move(to: .init(x: rect.minX + 3, y: rect.midY))
        path.addLine(to: .init(x: rect.minX + 33, y: rect.midY))
        return path
    }
}

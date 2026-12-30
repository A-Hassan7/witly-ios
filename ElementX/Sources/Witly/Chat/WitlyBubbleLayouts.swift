//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// At the accessibility text sizes two things beside each other don't fit into a bubble, so one goes below the other. Never
    /// with today's themes, which keep Element's bubble.
    var witlyStacksInBubble: Bool {
        witlyBubble != nil && dynamicTypeSize.isAccessibilitySize
    }
}

extension View {
    /// The look of a file in a bubble: a name that is too long is shortened in the middle, so that its ending stays, and at the
    /// accessibility text sizes the icon stands above it. Goes on the label, before the style that it has with today's themes.
    func witlyFileInBubble() -> some View {
        modifier(WitlyFileInBubble())
    }
}

private struct WitlyFileInBubble: ViewModifier {
    @Environment(\.witlyBubble) private var bubble
    @Environment(\.witlyStacksInBubble) private var isStacked
    
    func body(content: Content) -> some View {
        if bubble == nil {
            content
        } else if isStacked {
            content
                .labelStyle(WitlyIconAboveLabelStyle())
                .truncationMode(.middle)
        } else {
            content
                .truncationMode(.middle)
        }
    }
}

private struct WitlyIconAboveLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            configuration.icon
            configuration.title
        }
    }
}

/// The time of a message at the right on a line of its own, below what the message holds.
struct WitlyTimeBelowLayout: Layout {
    private let spacing: CGFloat = 4
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.init(width: proposal.width, height: nil)) }
        return CGSize(width: sizes.map(\.width).max() ?? 0,
                      height: sizes.map(\.height).reduce(0, +) + spacing * CGFloat(max(sizes.count - 1, 0)))
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let proposal = ProposedViewSize(width: bounds.width, height: nil)
        subviews.first?.place(at: bounds.origin, proposal: proposal)
        subviews.dropFirst().last?.place(at: CGPoint(x: bounds.maxX, y: bounds.maxY), anchor: .bottomTrailing, proposal: proposal)
    }
}

/// A voice message: the play button and the wave on one line, and below it what comes second, its speed and length.
struct WitlyVoiceMessageLayout: Layout {
    private let spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        let button = subviews[0].sizeThatFits(.unspecified)
        let details = subviews[1].sizeThatFits(.init(width: proposal.width, height: nil))
        // The wave takes what is left.
        return CGSize(width: max(proposal.width ?? 240, button.width),
                      height: button.height + spacing + details.height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let button = subviews[0].sizeThatFits(.unspecified)
        let waveStart = button.width + spacing
        subviews[0].place(at: bounds.origin, proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + button.height + spacing),
                          proposal: .init(width: bounds.width, height: nil))
        subviews[2].place(at: CGPoint(x: bounds.minX + waveStart, y: bounds.minY),
                          proposal: .init(width: max(bounds.width - waveStart, 0), height: button.height))
    }
}

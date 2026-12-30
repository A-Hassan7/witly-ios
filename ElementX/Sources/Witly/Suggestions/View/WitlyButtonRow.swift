//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

// The message field at the accessibility text sizes. It has a line of its own, and under it are the buttons in a row, with the
// mascot among them. Beside the buttons a long word would be broken into pieces.

extension EnvironmentValues {
    /// Whether the buttons are in a row under the field of this chat. Only with the idea card.
    var witlyHasButtonRow: Bool {
        witlyMessageField?.ideaCard != nil && dynamicTypeSize.isAccessibilitySize
    }
    
    /// Of the text in the field, before it scrolls: three lines there. Nil for Element's.
    var witlyFieldTextHeight: CGFloat? {
        witlyHasButtonRow ? ceil(UIFont.preferredFont(forTextStyle: .body).lineHeight * 3) : nil
    }
}

enum WitlyComposerLayout {
    /// Around the field with the button at its left, and the button at its right.
    static func outer(_ element: some Layout, hasRow: Bool) -> AnyLayout {
        hasRow ? AnyLayout(ZStackLayout(alignment: .bottomTrailing)) : AnyLayout(element)
    }
    
    /// Around the button at the left and the field.
    static func inner(_ element: some Layout, hasRow: Bool) -> AnyLayout {
        hasRow ? AnyLayout(WitlyFieldAboveButtons()) : AnyLayout(element)
    }
}

/// The last view over the full width, and the one before it under it.
struct WitlyFieldAboveButtons: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let field = subviews.last else { return .zero }
        let size = field.sizeThatFits(.init(width: proposal.width, height: nil))
        let row = subviews.dropLast().map { $0.sizeThatFits(.unspecified) }
        return .init(width: proposal.width ?? max(size.width, row.map(\.width).max() ?? 0),
                     height: size.height + row.map { $0.height + spacing }.reduce(0, +))
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.last?.place(at: bounds.origin, proposal: .init(width: bounds.width, height: nil))
        for button in subviews.dropLast() {
            button.place(at: .init(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading, proposal: .unspecified)
        }
    }
}

extension View {
    /// A round button of the composer. In the row it is never larger than 52.
    func witlyRoundButton() -> some View {
        modifier(WitlyRoundButtonModifier(isRowStart: false))
    }
    
    /// The first round button of the row, with the mascot after it.
    func witlyButtonRowStart() -> some View {
        modifier(WitlyRoundButtonModifier(isRowStart: true))
    }
}

private struct WitlyRoundButtonModifier: ViewModifier {
    @Environment(\.witlyHasButtonRow) private var hasRow
    @Environment(\.witlyMessageField) private var viewModel
    
    let isRowStart: Bool
    
    /// The last text size at which Element's buttons are no larger than 52. Before iOS 26 they are smaller.
    private var limit: DynamicTypeSize {
        guard hasRow else { return .accessibility5 }
        return Compound.supportsGlass ? .xxLarge : .accessibility1
    }
    
    func body(content: Content) -> some View {
        HStack(spacing: 12) {
            content.dynamicTypeSize(...limit)
            if isRowStart, hasRow, let viewModel, let card = viewModel.ideaCard {
                WitlyRowMascot(viewModel: viewModel, card: card)
            }
        }
    }
}

private struct WitlyRowMascot: View {
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    
    var body: some View {
        if viewModel.hasFieldMascot {
            WitlyFieldMascotButton(viewModel: viewModel, card: card, isInRow: true)
        }
    }
}

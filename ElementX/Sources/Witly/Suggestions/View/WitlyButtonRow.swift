//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

// The message field at the accessibility text sizes. It has a line of its own, and under it are the buttons in a row, with the
// mascot among them. Beside the buttons a long word would be broken into pieces. An iPhone on its side has the width for them
// beside the field, but not the height for a row.

extension EnvironmentValues {
    /// Whether the text is that large in this chat. Only with the idea card.
    var witlyHasLargeText: Bool {
        witlyMessageField?.ideaCard != nil && dynamicTypeSize.isAccessibilitySize
    }
    
    /// Whether the buttons are in a row under the field.
    var witlyHasButtonRow: Bool {
        witlyHasLargeText && witlyNeedsButtonRow
    }
    
    /// The same for a chat that is known to have the idea card.
    var witlyNeedsButtonRow: Bool {
        dynamicTypeSize.isAccessibilitySize && verticalSizeClass != .compact
    }
    
    /// Of the text in the field, before it scrolls: three lines, or two on an iPhone on its side, where there may be room for
    /// only one (`witlyFieldTextHeight(in:)`). Nil for Element's.
    var witlyFieldTextHeight: CGFloat? {
        guard witlyHasLargeText else { return nil }
        return ceil(UIFont.preferredFont(forTextStyle: .body).lineHeight * (witlyHasButtonRow ? 3 : 2))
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
    /// A round button of the composer. At the accessibility text sizes it is between 44 and 52.
    /// - Parameter isSmall: Element has it at 30 and not at 36 before iOS 26.
    func witlyRoundButton(isSmall: Bool = false) -> some View {
        modifier(WitlyRoundButtonModifier(isSmall: isSmall, isRowStart: false))
    }
    
    /// The first round button of the row, with the mascot after it.
    func witlyButtonRowStart() -> some View {
        modifier(WitlyRoundButtonModifier(isSmall: true, isRowStart: true))
    }
}

private struct WitlyRoundButtonModifier: ViewModifier {
    @Environment(\.witlyHasLargeText) private var hasLargeText
    @Environment(\.witlyHasButtonRow) private var hasRow
    @Environment(\.witlyMessageField) private var viewModel
    
    let isSmall: Bool
    let isRowStart: Bool
    
    /// The button is drawn as at one text size, the last at which it is no larger than 52.
    private var textSizes: ClosedRange<DynamicTypeSize> {
        guard hasLargeText else { return .xSmall ... .accessibility5 }
        let size: DynamicTypeSize = if Compound.supportsGlass {
            .xxLarge
        } else {
            isSmall ? .accessibility2 : .accessibility1
        }
        return size...size
    }
    
    func body(content: Content) -> some View {
        HStack(spacing: 12) {
            content
                .dynamicTypeSize(textSizes)
                // One height, so that their middles are on one line.
                .frame(height: hasLargeText ? WitlyFieldMascotButton.sizeInRow : nil)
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What the + beside the field of Ask Witly offers, in this order.
enum WitlyAskAddItem: CaseIterable {
    /// The Make sheet with nothing filled in.
    case make
    /// A photo to make something from. It isn't for a question.
    case photo
    case creations
    
    static func items(canMake: Bool, hasCreations: Bool) -> [Self] {
        canMake ? allCases : hasCreations ? [.creations] : []
    }
    
    var title: String {
        switch self {
        case .make: UntranslatedL10n.screenWitlyCreateMakeSomething
        case .photo: UntranslatedL10n.screenWitlyCreateAddPhoto
        case .creations: UntranslatedL10n.screenWitlyCreationsTitle
        }
    }
    
    fileprivate var icon: KeyPath<CompoundIcons, Image> {
        switch self {
        case .make: \.favourite
        case .photo: \.image
        case .creations: \.grid
        }
    }
}

/// The menu of the +, above the field, over the whole page of Ask Witly. A tap beside it closes it.
///
/// It has the sizes of the menus in a chat and in Chats. Once `WitlyMenuCard` of those is there, it belongs in here.
struct WitlyAskAddMenu: View {
    private static let radius: CGFloat = 22
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    let isShown: Bool
    let items: [WitlyAskAddItem]
    /// How high the part with the field is.
    let footHeight: CGFloat
    let onChoose: (WitlyAskAddItem) -> Void
    let onClose: () -> Void
    
    @AccessibilityFocusState private var focusedItem: WitlyAskAddItem?
    
    var body: some View {
        // The stack is there without the menu too, so that it can unfold.
        ZStack(alignment: .bottomLeading) {
            if isShown {
                WitlyTokens.scrim.opacity(0.5)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                card
                    .padding(.top, WitlyTokens.Space.screenEdge)
                    .padding(.horizontal, WitlyTokens.Space.screenEdge)
                    .padding(.bottom, footHeight + WitlyTokens.Space.screenEdge)
                    .transition(reduceMotion ? .identity : .asymmetric(insertion: .scale(scale: 0.87, anchor: .bottomLeading).combined(with: .opacity),
                                                                       removal: .identity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
    
    private var card: some View {
        // The largest text can need more than a small iPhone has.
        ViewThatFits(in: .vertical) {
            rows
            ScrollView { rows }
        }
        .witlySteadyButtons()
        .padding(7)
        // Large words need more than the card has, or they would break within a word.
        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? 420 : 328)
        .background {
            RoundedRectangle(cornerRadius: Self.radius)
                .fill(WitlyTokens.input)
                .shadow(color: .black.opacity(0.07), radius: 6, y: 3)
                .shadow(color: .black.opacity(0.09), radius: 15, y: 12)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Self.radius)
                .strokeBorder(Color.gray.opacity(0.13), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .background { escape }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyAskMakeAndPhotos)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("witly-ask-add_menu")
        .accessibilityAction(.escape, onClose)
        .task {
            // Until the menu stands, or VoiceOver stays where it was.
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled {
                focusedItem = items.first
            }
        }
    }
    
    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                WitlyAskAddRow(item: item, isFirst: item == items.first) { onChoose(item) }
                    .accessibilityFocused($focusedItem, equals: item)
            }
        }
    }
    
    /// For a keyboard with that key.
    private var escape: some View {
        Button(action: onClose) { Color.clear }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct WitlyAskAddRow: View {
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric(relativeTo: .body) private var firstTextSize: CGFloat = 18
    @ScaledMetric(relativeTo: .body) private var textSize: CGFloat = 17
    
    let item: WitlyAskAddItem
    let isFirst: Bool
    let action: () -> Void
    
    private var height: CGFloat {
        if WitlyAskScreenSize.isShort {
            isFirst ? 48 : WitlyTokens.tapSize
        } else {
            isFirst ? 58 : 49
        }
    }
    
    var body: some View {
        WitlySteadyButton(action: action) {
            HStack(spacing: 12) {
                CompoundIcon(item.icon, size: .medium, relativeTo: WitlyTokens.Fonts.body)
                    // The words need the room when they are large.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(isFirst ? accent.onFill : accent.text)
                    .frame(minWidth: 32)
                    .accessibilityHidden(true)
                Text(item.title)
                    .font(.system(size: isFirst ? firstTextSize : textSize, weight: isFirst ? .semibold : .medium))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 13)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        }
        .buttonStyle(WitlyAskAddRowStyle(accent: accent, isFirst: isFirst))
    }
}

private struct WitlyAskAddRowStyle: ButtonStyle {
    let accent: WitlyAccent
    let isFirst: Bool
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isFirst ? accent.onFill : configuration.isPressed ? accent.text : WitlyTokens.ink)
            .background(isFirst ? accent.fill : configuration.isPressed ? accent.tint : .clear, in: .rect(cornerRadius: 16))
            .opacity(isFirst && configuration.isPressed ? 0.75 : 1)
            .contentShape(.rect)
    }
}

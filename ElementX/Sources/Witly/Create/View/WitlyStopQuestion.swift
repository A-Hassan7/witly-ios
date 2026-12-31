//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// The button that `witlyStopQuestion(about:named:onStop:)` stands beside.
    func witlyAsksToStop() -> some View {
        anchorPreference(key: WitlyStopButtonKey.self, value: .bounds) { $0 }
    }
    
    /// Asks before something that is being made is stopped, in a small card beside the button. Goes on the page and not on the button. If the
    /// button goes, as the creation is ready, so does the question.
    /// - Parameter name: "picture", as it stands in the title.
    func witlyStopQuestion(about creation: Binding<WitlyCreation?>, named name: @escaping (WitlyCreation) -> String,
                           onStop: @escaping (WitlyCreation) -> Void) -> some View {
        overlayPreferenceValue(WitlyStopButtonKey.self) { button in
            if let asked = creation.wrappedValue, let button {
                GeometryReader { geometry in
                    WitlyStopQuestion(name: name(asked), button: geometry[button]) {
                        creation.wrappedValue = nil
                    } onStop: {
                        creation.wrappedValue = nil
                        onStop(asked)
                    }
                }
            }
        }
    }
}

private struct WitlyStopButtonKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Not an `alert`, which can't stand beside a button, lets the page shine through, and fills only one of its buttons.
private struct WitlyStopQuestion: View {
    let name: String
    let button: CGRect
    let onKeep: () -> Void
    let onStop: () -> Void
    
    @AccessibilityFocusState private var isKeepFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        ZStack {
            // Keeps every finger off the page. A tap beside the card changes nothing, as "Keep going".
            Color(witlyHex: 0x11131A).opacity(0.125)
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture(perform: onKeep)
                .accessibilityHidden(true)
            WitlyStopQuestionLayout(button: button) {
                // Only the largest text on a small phone has to scroll.
                ViewThatFits(in: .vertical) {
                    card
                    ScrollView { card }
                }
                .background(WitlyTokens.input, in: .rect(cornerRadius: WitlyTokens.Radius.group))
                .clipShape(.rect(cornerRadius: WitlyTokens.Radius.group))
                .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(title)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape, onKeep)
                .accessibilityIdentifier("witly-stop-question")
            }
        }
        .background { keys }
        .onAppear { isKeepFocused = true }
    }
    
    // MARK: - Private
    
    private var title: String {
        UntranslatedL10n.screenWitlyCreationsStopTitle(name)
    }
    
    private var card: some View {
        VStack(spacing: 8) {
            VStack(spacing: 6) {
                Text(title)
                    .font(WitlyTokens.Fonts.barTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(UntranslatedL10n.screenWitlyCreationsStopMessage)
                    .font(WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.muted)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
            layout {
                answer(UntranslatedL10n.screenWitlyCreationsStopKeep, color: WitlyTokens.ink, action: onKeep)
                    // Return never stops anything.
                    .keyboardShortcut(.defaultAction)
                    .accessibilityFocused($isKeepFocused)
                answer(L10n.actionStop, color: WitlyTokens.danger, action: onStop)
            }
        }
        .padding(.top, 14)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }
    
    private func answer(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(color)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                .background(WitlyTokens.quietButton, in: .rect(cornerRadius: 22))
                .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(WitlyBoardPressedStyle())
    }
    
    /// An alert closes with these by itself.
    private var keys: some View {
        ZStack {
            Button("", action: onKeep).keyboardShortcut(.cancelAction)
            Button("", action: onKeep).keyboardShortcut(".", modifiers: .command)
        }
        .opacity(0)
        .accessibilityHidden(true)
    }
}

/// Puts the card below the button, or above it if there is no room.
nonisolated struct WitlyStopQuestionLayout: Layout {
    /// Between the button and the card.
    static let gap: CGFloat = 6
    /// Left free at the bottom and at the top of the page.
    static let edges = (top: CGFloat(8), bottom: CGFloat(12))
    
    let button: CGRect
    
    static func width(on page: CGSize) -> CGFloat {
        min(288, page.width * 0.94)
    }
    
    /// Where neither side has room, it stands at the bottom of the page and may cover the button.
    static func origin(of card: CGSize, beside button: CGRect, on page: CGSize) -> CGPoint {
        let lowest = page.height - edges.bottom - card.height
        let below = button.maxY + gap
        let above = button.minY - gap - card.height
        let y = if below <= lowest {
            below
        } else if above >= edges.top {
            above
        } else {
            max(edges.top, lowest)
        }
        return .init(x: (page.width - card.width) / 2, y: y)
    }
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = Self.width(on: bounds.size)
        let most = bounds.height - Self.edges.top - Self.edges.bottom
        for card in subviews {
            let height = card.sizeThatFits(.init(width: width, height: most)).height
            let origin = Self.origin(of: .init(width: width, height: height), beside: button, on: bounds.size)
            card.place(at: .init(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .init(width: width, height: height))
        }
    }
}

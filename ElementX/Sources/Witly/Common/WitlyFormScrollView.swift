//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// Scrolls the form around a view until the view with this ID is in sight, and not at all if it is already.
    @Entry var witlyScrollTo: (UUID) -> Void = { _ in }
    /// How much of the form around a view the keyboard covers.
    @Entry var witlyFormBottomInset: CGFloat = 0
}

/// A form with a text field that can grow, which stays above the keyboard with `witlyKeepsAboveKeyboard`.
struct WitlyFormScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    
    @State private var bottomInset: CGFloat = 0
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.bottom } action: { bottomInset = $1 }
            .environment(\.witlyScrollTo) { proxy.scrollTo($0) }
            .environment(\.witlyFormBottomInset, bottomInset)
        }
    }
}

extension View {
    /// SwiftUI scrolls to a field when it gets the focus, but not when it grows under the keyboard while typing.
    func witlyKeepsAboveKeyboard(text: String, isFocused: Bool) -> some View {
        modifier(WitlyKeepsAboveKeyboardModifier(text: text, isFocused: isFocused))
    }
}

private struct WitlyKeepsAboveKeyboardModifier: ViewModifier {
    private static let gap: CGFloat = 12
    
    let text: String
    let isFocused: Bool
    
    @State private var id = UUID()
    @State private var height: CGFloat = 0
    @Environment(\.witlyScrollTo) private var scrollTo
    @Environment(\.witlyFormBottomInset) private var bottomInset
    
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .padding(.bottom, Self.gap)
            .id(id)
            .padding(.bottom, -Self.gap)
            .onChange(of: height) { scroll() }
            .onChange(of: text) { scroll() }
            .onChange(of: bottomInset) { old, new in
                // The room for the keyboard can come after the text that needs it.
                if new > old {
                    scroll()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in scroll() }
    }
    
    private func scroll() {
        guard isFocused else { return }
        withAnimation(.easeOut(duration: 0.2)) { scrollTo(id) }
    }
}

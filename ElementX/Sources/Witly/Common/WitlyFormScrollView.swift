//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// Scrolls the form around a view until the view with this ID is in sight.
    @Entry var witlyScrollTo: (UUID) -> Void = { _ in }
}

/// A form with a text field that can grow, which stays above the keyboard with `witlyKeepsAboveKeyboard`.
struct WitlyFormScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
            }
            .scrollDismissesKeyboard(.interactively)
            .environment(\.witlyScrollTo) { proxy.scrollTo($0, anchor: .bottom) }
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
    
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .padding(.bottom, Self.gap)
            .id(id)
            .padding(.bottom, -Self.gap)
            .onChange(of: height) { scroll() }
            .onChange(of: text) { scroll() }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in scroll() }
    }
    
    private func scroll() {
        guard isFocused else { return }
        withAnimation(.easeOut(duration: 0.2)) { scrollTo(id) }
    }
}

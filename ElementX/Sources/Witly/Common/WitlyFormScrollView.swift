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
    /// The height of the form around a view that nothing covers.
    @Entry var witlyFormRoom: CGFloat = .infinity
}

/// A form with a text field that can grow, which stays above the keyboard with `witlyKeepsAboveKeyboard`.
struct WitlyFormScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    
    @State private var bottomInset: CGFloat = 0
    @State private var room: CGFloat = .infinity
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.bottom } action: { bottomInset = $1 }
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height - $0.contentInsets.top - $0.contentInsets.bottom } action: { room = $1 }
            .environment(\.witlyScrollTo) { proxy.scrollTo($0) }
            .environment(\.witlyFormBottomInset, bottomInset)
            .environment(\.witlyFormRoom, room)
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
    @Environment(\.witlyFormRoom) private var room
    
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
        guard height + Self.gap > room else {
            withAnimation(.easeOut(duration: 0.2)) { scrollTo(id) }
            return
        }
        // It doesn't fit as a whole, so the line that is typed in has to be in sight. SwiftUI doesn't say where that is.
        Task { UIApplication.shared.witlyScrollToCursor(in: text, gap: Self.gap) }
    }
}

private extension UIApplication {
    /// Scrolls what is around the field that is typed in, and not at all if the cursor is in sight already.
    /// - Parameter text: what is in the field. Another window can have a field with a cursor too.
    func witlyScrollToCursor(in text: String, gap: CGFloat) {
        let windows = connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let field = windows.flatMap(textViews).first(where: { $0.isFirstResponder && $0.text == text }),
              let selection = field.selectedTextRange else { return }
        let cursor = field.caretRect(for: selection.end)
        guard !cursor.isNull, !cursor.isInfinite else { return }
        var around = field.superview
        while let view = around, !(view is UIScrollView) {
            around = view.superview
        }
        guard let form = around as? UIScrollView else { return }
        form.scrollRectToVisible(field.convert(cursor.insetBy(dx: 0, dy: -gap), to: form), animated: true)
    }
    
    func textViews(in view: UIView) -> [UITextView] {
        [view as? UITextView].compactMap(\.self) + view.subviews.flatMap(textViews)
    }
}

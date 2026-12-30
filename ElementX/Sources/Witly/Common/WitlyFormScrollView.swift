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
    /// Longer than the scrolling takes.
    private static let ticksPerCheck = 4
    private static let checks = 3
    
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
            .task(id: isFocused && isTooHigh ? text : nil) { await followCursor() }
    }
    
    /// Then the line that is typed in has to be in sight, and not the whole field.
    private var isTooHigh: Bool {
        height + Self.gap > room
    }
    
    private func scroll() {
        guard isFocused else { return }
        guard isTooHigh else {
            withAnimation(.easeOut(duration: 0.2)) { scrollTo(id) }
            return
        }
        Task { UITextView.witlyFocused(with: text)?.witlyScrollToCursor(gap: Self.gap) }
    }
    
    /// The arrow keys, or a finger on the space bar, move the cursor without typing. iOS scrolls along to the left and right, but not
    /// up and down. SwiftUI's field says nothing about it, so this looks. It starts anew with each other text.
    private func followCursor() async {
        guard isFocused, isTooHigh else { return }
        var field: UITextView?
        var last = NSRange()
        var isStartMoving = false
        // In a long text the place of a cursor far away is only a guess until it is near, so it is looked at again after each scrolling.
        var checksLeft = Self.checks
        var ticksToCheck = Self.ticksPerCheck
        while !Task.isCancelled {
            if let field, field.isFirstResponder {
                let selection = field.selectedRange
                if selection != last {
                    // Of a selection, the end that moved.
                    isStartMoving = selection.location != last.location && selection.upperBound == last.upperBound
                    last = selection
                    checksLeft = Self.checks
                    ticksToCheck = field.witlyScrollToCursor(atStart: isStartMoving, gap: Self.gap) ? Self.ticksPerCheck : 0
                } else if field.witlyForm?.isDragging == true || field.witlyForm?.isDecelerating == true {
                    // Someone reads elsewhere.
                    ticksToCheck = 0
                } else if ticksToCheck > 0 {
                    ticksToCheck -= 1
                    if ticksToCheck == 0, checksLeft > 0, field.witlyScrollToCursor(atStart: isStartMoving, gap: Self.gap) {
                        checksLeft -= 1
                        ticksToCheck = Self.ticksPerCheck
                    }
                }
            } else if field == nil {
                field = UITextView.witlyFocused(with: text)
                last = field?.selectedRange ?? last
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}

private extension UITextView {
    /// The one with the cursor. Another window can have one too, so it also has to have this text.
    static func witlyFocused(with text: String) -> UITextView? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).flatMap(textViews)
            .first { $0.isFirstResponder && $0.text == text }
    }
    
    /// Scrolls the form around it, and not at all if the cursor is in sight already. Whether it did.
    @discardableResult
    func witlyScrollToCursor(atStart: Bool = false, gap: CGFloat) -> Bool {
        guard let selection = selectedTextRange else { return false }
        let cursor = caretRect(for: atStart ? selection.start : selection.end)
        guard !cursor.isNull, !cursor.isInfinite else { return false }
        guard let form = witlyForm else { return false }
        let wanted = convert(cursor.insetBy(dx: 0, dy: -gap), to: form)
        // In the first and the last line the gap can be outside of the form, where nothing can be scrolled to.
        let inside = wanted.intersection(.init(origin: .zero, size: form.contentSize))
        let target = inside.isNull ? wanted : inside
        let visible = form.bounds.inset(by: form.adjustedContentInset)
        guard target.minY < visible.minY - 1 || target.maxY > visible.maxY + 1 else { return false }
        form.scrollRectToVisible(target, animated: true)
        return true
    }
    
    var witlyForm: UIScrollView? {
        var around = superview
        while let view = around, !(view is UIScrollView) {
            around = view.superview
        }
        return around as? UIScrollView
    }
    
    private static func textViews(in view: UIView) -> [UITextView] {
        [view as? UITextView].compactMap(\.self) + view.subviews.flatMap(textViews)
    }
}

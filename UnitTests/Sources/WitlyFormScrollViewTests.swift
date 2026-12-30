//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// A field that is higher than the room it has. The text that is typed in stays in sight.
@MainActor
struct WitlyFormScrollViewTests {
    /// As with Up and Down, or Command with them.
    @Test
    func theFormFollowsACursorThatMovesWithoutTyping() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        for position in [0, shown.length, shown.length / 2, 0] {
            shown.field.selectedRange = .init(location: position, length: 0)
            try await waitUntil { shown.isInSight(shown.field.selectedTextRange?.end) }
        }
    }
    
    /// As with Left and Right held down, or a finger on the space bar: many small steps, past the edge of what is shown.
    @Test(arguments: [-15, 15])
    func theFormFollowsACursorThatMovesInSmallSteps(step: Int) async throws {
        let shown = try await Shown()
        defer { shown.close() }
        var position = step < 0 ? shown.length : 0
        shown.field.selectedRange = .init(location: position, length: 0)
        try await waitUntil { shown.isInSight(shown.field.selectedTextRange?.end) }
        // The scrolling ends first.
        try await Task.sleep(for: .seconds(1))
        let offset = shown.form.contentOffset.y
        for _ in 0..<80 {
            position += step
            shown.field.selectedRange = .init(location: position, length: 0)
            try await Task.sleep(for: .milliseconds(20))
        }
        try await waitUntil { shown.isInSight(shown.field.selectedTextRange?.end) }
        #expect(step < 0 ? shown.form.contentOffset.y < offset : shown.form.contentOffset.y > offset)
    }
    
    @Test
    func theFormFollowsTheEndOfTheSelectionThatMoves() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        shown.field.selectedRange = .init(location: shown.length, length: 0)
        try await waitUntil { shown.isInSight(shown.field.selectedTextRange?.end) }
        shown.field.selectedRange = .init(location: 0, length: shown.length)
        try await waitUntil { shown.isInSight(shown.field.selectedTextRange?.start) }
    }
    
    /// Else the form can't be scrolled from there.
    @Test
    func aFieldThatShowsAllOfItsTextLeavesDragsToTheForm() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        #expect(!shown.field.isScrollEnabled)
    }
    
    /// Someone reads what is above while the cursor stays at the end.
    @Test
    func theFormStaysWhereItIsScrolledByHand() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        shown.field.selectedRange = .init(location: 0, length: 0)
        try await waitUntil { shown.isInSight(shown.field.selectedTextRange?.end) }
        shown.field.selectedRange = .init(location: shown.length, length: 0)
        try await waitUntil { shown.isInSight(shown.field.selectedTextRange?.end) }
        // The scrolling ends first.
        try await Task.sleep(for: .seconds(1))
        let top = -shown.form.adjustedContentInset.top
        shown.form.setContentOffset(.init(x: 0, y: top), animated: false)
        try await Task.sleep(for: .milliseconds(500))
        #expect(abs(shown.form.contentOffset.y - top) < 1)
    }
}

/// The form in a window, with the cursor in its field.
@MainActor
private final class Shown {
    let field: UITextView
    let form: UIScrollView
    private let window: UIWindow
    
    var length: Int {
        (field.text as NSString).length
    }
    
    init() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: LongForm())
        window.makeKeyAndVisible()
        self.window = window
        var found: UITextView?
        try await waitUntil {
            window.layoutIfNeeded()
            found = Self.views(in: window).compactMap { $0 as? UITextView }.first
            return found != nil
        }
        let field = try #require(found)
        var around = field.superview
        while let view = around, !(view is UIScrollView) {
            around = view.superview
        }
        self.field = field
        form = try #require(around as? UIScrollView)
        try #require(field.becomeFirstResponder())
        // The keyboard comes up, and the form finds the field.
        try await Task.sleep(for: .seconds(1))
        try #require(field.bounds.height > form.bounds.height)
    }
    
    func isInSight(_ position: UITextPosition?) -> Bool {
        guard let position else { return false }
        let cursor = field.convert(field.caretRect(for: position), to: form)
        let visible = form.bounds.inset(by: form.adjustedContentInset)
        return cursor.minY >= visible.minY - 1 && cursor.maxY <= visible.maxY + 1
    }
    
    func close() {
        field.resignFirstResponder()
        window.isHidden = true
    }
    
    private static func views(in view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap(views)
    }
}

private struct LongForm: View {
    @State private var text = (1...120).map { "Line \($0) of a long description." }.joined(separator: " ")
    @FocusState private var isFocused: Bool
    
    var body: some View {
        WitlyFormScrollView {
            TextField("", text: $text, axis: .vertical)
                .witlyMakeLines(3...8)
                .font(.title)
                .focused($isFocused)
                .witlyKeepsAboveKeyboard(text: text, isFocused: isFocused)
        }
        .dynamicTypeSize(.accessibility1)
    }
}

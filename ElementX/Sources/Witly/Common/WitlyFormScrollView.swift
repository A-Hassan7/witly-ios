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
    /// Where the note of the form around a view is.
    @Entry var witlyFormNote: WitlyFormNote?
}

/// The note of a form that must never be half behind the keyboard, such as the price, and what scrolls it.
/// Not observed, as nothing is drawn from it.
final class WitlyFormNote {
    nonisolated static let space = "witly-form"
    
    /// In the content of the form.
    var frame: CGRect?
    /// Known once a field of the form had the keyboard.
    weak var form: UIScrollView?
}

/// A form with a text field that can grow, which stays above the keyboard with `witlyKeepsAboveKeyboard`. With a `witlyFormNote` its content
/// has to be a single view.
struct WitlyFormScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    
    @State private var bottomInset: CGFloat = 0
    @State private var room: CGFloat = .infinity
    @State private var note = WitlyFormNote()
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
                    .coordinateSpace(.named(WitlyFormNote.space))
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.bottom } action: { bottomInset = $1 }
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height - $0.contentInsets.top - $0.contentInsets.bottom } action: { room = $1 }
            .environment(\.witlyScrollTo) { proxy.scrollTo($0) }
            .environment(\.witlyFormBottomInset, bottomInset)
            .environment(\.witlyFormRoom, room)
            .environment(\.witlyFormNote, note)
        }
    }
}

extension View {
    /// SwiftUI scrolls to a field when it gets the focus, but not when it grows under the keyboard while typing.
    func witlyKeepsAboveKeyboard(text: String, isFocused: Bool) -> some View {
        modifier(WitlyKeepsAboveKeyboardModifier(text: text, isFocused: isFocused))
    }
    
    /// What has to be read before the form is sent, below its fields. It comes into view together with the field that is typed in. If there
    /// is no room for both, the field stays and the note is behind the keyboard, whole.
    /// - Parameter news: what it says. If that changes while it is half behind the keyboard, it comes into view.
    func witlyFormNote(news: some Equatable) -> some View {
        modifier(WitlyFormNoteModifier(news: news))
    }
}

/// How far a form is scrolled for a field with the keyboard and the note below it. All in the content of the form.
nonisolated enum WitlyFormReach {
    /// - Parameters:
    ///   - now: where the part of the form that is in sight starts.
    ///   - room: the height of that part, which has to be enough for the field.
    ///   - length: of the whole form.
    /// - Returns: where that part should start. The same as now if nothing has to move.
    static func start(now: CGFloat, room: CGFloat, length: CGFloat, field: CGRect, note: CGRect, gap: CGFloat) -> CGFloat {
        let last = max(0, length - room)
        // No further than it takes.
        func scrolled(toShow top: CGFloat, to bottom: CGFloat) -> CGFloat {
            min(max(min(now, top), bottom - room, 0), last)
        }
        
        if note.maxY + gap - field.minY <= room {
            return scrolled(toShow: field.minY, to: note.maxY + gap)
        }
        let start = scrolled(toShow: field.minY, to: field.maxY + gap)
        guard isCut(note, at: start + room) else { return start }
        let startWithoutNote = note.minY - room
        // Too near to the top to be left out: then as much of it as there is room for.
        return startWithoutNote >= 0 ? startWithoutNote : min(field.minY, last)
    }
    
    static func isCut(_ note: CGRect, at bottom: CGFloat) -> Bool {
        note.minY < bottom - 1 && note.maxY > bottom + 1
    }
}

private struct WitlyFormNoteModifier<News: Equatable>: ViewModifier {
    let news: News
    
    @Environment(\.witlyFormNote) private var note
    
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WitlyFormNote.space)) } action: { note?.frame = $0 }
            .onDisappear { note?.frame = nil }
            .task(id: news) {
                // It has its new place first.
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled, let frame = note?.frame else { return }
                note?.form?.witlyShowIfCut(frame, gap: WitlyKeepsAboveKeyboardModifier.gap)
            }
    }
}

private struct WitlyKeepsAboveKeyboardModifier: ViewModifier {
    static let gap: CGFloat = 12
    /// Longer than the scrolling takes.
    private static let ticksPerCheck = 4
    private static let checks = 3
    
    let text: String
    let isFocused: Bool
    
    @State private var id = UUID()
    @State private var height: CGFloat = 0
    /// In the content of the form.
    @State private var frame: CGRect = .zero
    @Environment(\.witlyScrollTo) private var scrollTo
    @Environment(\.witlyFormBottomInset) private var bottomInset
    @Environment(\.witlyFormRoom) private var room
    @Environment(\.witlyFormNote) private var note
    
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WitlyFormNote.space)) } action: { frame = $0 }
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
            .onChange(of: isFocused) {
                // From one field to the next, when the keyboard is up already.
                if note?.frame != nil, bottomInset > UIScrollView.witlyLeastKeyboard {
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
            if note?.frame != nil {
                // Once the note has its new place too.
                Task { scrollWithNote() }
            } else {
                scrollToField()
            }
            return
        }
        Task {
            guard let field = UITextView.witlyFocused(with: text), !field.witlyScrollToCursor(gap: Self.gap), isFocused,
                  let cursor = field.witlyCursor(), let form = field.witlyForm else { return }
            show(cursor, in: form)
        }
    }
    
    private func scrollToField() {
        withAnimation(.easeOut(duration: 0.2)) { scrollTo(id) }
    }
    
    private func scrollWithNote() {
        guard isFocused else { return }
        guard let form = UITextView.witlyFocused(with: text)?.witlyForm else {
            scrollToField()
            return
        }
        show(frame, in: form)
    }
    
    /// - Parameter typed: the field, or the line with the cursor in one that is higher than the room.
    private func show(_ typed: CGRect, in form: UIScrollView) {
        guard let note, let noteFrame = note.frame else { return }
        note.form = form
        form.witlyShow(typed, note: noteFrame, gap: Self.gap)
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

private extension UIScrollView {
    /// Lower than any keyboard, and higher than the room for the home indicator.
    static let witlyLeastKeyboard: CGFloat = 100
    
    private var witlyVisible: CGRect {
        bounds.inset(by: adjustedContentInset)
    }
    
    func witlyShow(_ field: CGRect, note: CGRect, gap: CGFloat) {
        let visible = witlyVisible
        witlyStart(at: WitlyFormReach.start(now: visible.minY, room: visible.height, length: contentSize.height, field: field, note: note, gap: gap))
    }
    
    /// Only while the keyboard is up, and if it isn't behind it anyway.
    func witlyShowIfCut(_ note: CGRect, gap: CGFloat) {
        let visible = witlyVisible
        guard adjustedContentInset.bottom > Self.witlyLeastKeyboard, note.height + gap <= visible.height, WitlyFormReach.isCut(note, at: visible.maxY) else { return }
        witlyStart(at: min(note.maxY + gap, contentSize.height) - visible.height)
    }
    
    private func witlyStart(at start: CGFloat) {
        guard abs(start - witlyVisible.minY) > 1 else { return }
        setContentOffset(.init(x: contentOffset.x, y: start - adjustedContentInset.top), animated: true)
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
        guard let form = witlyForm, let wanted = witlyCursor(atStart: atStart)?.insetBy(dx: 0, dy: -gap) else { return false }
        // In the first and the last line the gap can be outside of the form, where nothing can be scrolled to.
        let inside = wanted.intersection(.init(origin: .zero, size: form.contentSize))
        let target = inside.isNull ? wanted : inside
        let visible = form.bounds.inset(by: form.adjustedContentInset)
        guard target.minY < visible.minY - 1 || target.maxY > visible.maxY + 1 else { return false }
        form.scrollRectToVisible(target, animated: true)
        return true
    }
    
    /// In the content of the form around it.
    func witlyCursor(atStart: Bool = false) -> CGRect? {
        guard let selection = selectedTextRange, let form = witlyForm else { return nil }
        let cursor = caretRect(for: atStart ? selection.start : selection.end)
        return cursor.isNull || cursor.isInfinite ? nil : convert(cursor, to: form)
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

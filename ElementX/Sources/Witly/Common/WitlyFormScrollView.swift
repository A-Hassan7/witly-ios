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
@Observable
final class WitlyFormNote {
    nonisolated static let space = "witly-form"
    
    /// How often it said something else.
    fileprivate var changes = 0
    /// In the content of the form. Nothing is drawn from it.
    @ObservationIgnored fileprivate var frame: CGRect?
    /// Known once a field of the form had the keyboard.
    @ObservationIgnored fileprivate weak var form: UIScrollView?
    
    /// Whether the keyboard hides a part of it now.
    var isCut: Bool {
        guard let frame, let form else { return false }
        return form.witlyCuts(frame)
    }
}

/// A form with a text field that can grow, which stays above the keyboard with `witlyKeepsAboveKeyboard`. With a `witlyFormNote` its content
/// has to be a single view.
struct WitlyFormScrollView<Content: View>: View {
    /// How a drag puts the keyboard away.
    var dismissesKeyboard: ScrollDismissesKeyboardMode = .interactively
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
            .scrollDismissesKeyboard(dismissesKeyboard)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.bottom } action: { bottomInset = $1 }
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height - $0.contentInsets.top - $0.contentInsets.bottom } action: { room = $1 }
            .environment(\.witlyScrollTo) { proxy.scrollTo($0) }
            .environment(\.witlyFormBottomInset, bottomInset)
            .environment(\.witlyFormRoom, room)
            .environment(\.witlyFormNote, note)
        }
    }
}

/// The last field of a form with the button that sends it, in a `WitlyFormScrollView`. Both stay above the keyboard while the field is typed in,
/// with what stands between them, such as why a password was refused, and so does what stands below the button, if there is room. Without room for
/// both the field stays, with what belongs to it.
struct WitlyFormLastField<Field: View, Send: View, More: View>: View {
    let text: String
    let isFocused: Bool
    let spacing: CGFloat
    /// With its title, and what is wrong with it.
    @ViewBuilder let field: Field
    @ViewBuilder let button: Send
    /// Such as a second button.
    @ViewBuilder let more: More
    
    /// All in the content of the form.
    @State private var placeWithMore: CGRect = .zero
    @State private var wholePlace: CGRect = .zero
    @State private var fieldPlace: CGRect = .zero
    /// How often something changed that can need scrolling.
    @State private var changes = 0
    @Environment(\.witlyFormBottomInset) private var bottomInset
    
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: spacing) {
                field
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WitlyFormNote.space)) } action: { fieldPlace = $0 }
                button
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WitlyFormNote.space)) } action: { wholePlace = $0 }
            more
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WitlyFormNote.space)) } action: { placeWithMore = $0 }
        .onChange(of: placeWithMore) { changes += 1 }
        .onChange(of: wholePlace) { changes += 1 }
        .onChange(of: fieldPlace) { changes += 1 }
        .onChange(of: text) { changes += 1 }
        .onChange(of: isFocused) { changes += 1 }
        .onChange(of: bottomInset) { old, new in
            if new > old {
                changes += 1
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in changes += 1 }
        .task(id: changes) {
            show()
            // iOS scrolls to the field alone when it gets the keyboard, which can end later.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            show()
        }
    }
    
    private func show() {
        guard isFocused, let form = UITextField.witlyFocused(with: text)?.witlyForm else { return }
        form.witlyShow([placeWithMore, wholePlace, fieldPlace], gap: WitlyKeepsAboveKeyboardModifier.gap)
    }
}

extension WitlyFormLastField where More == EmptyView {
    init(text: String, isFocused: Bool, spacing: CGFloat, @ViewBuilder field: () -> Field, @ViewBuilder button: () -> Send) {
        self.init(text: text, isFocused: isFocused, spacing: spacing, field: field, button: button) { EmptyView() }
    }
}

extension View {
    /// SwiftUI scrolls to a field when it gets the focus, but not when it grows under the keyboard while typing.
    func witlyKeepsAboveKeyboard(text: String, isFocused: Bool) -> some View {
        modifier(WitlyKeepsAboveKeyboardModifier(text: text, isFocused: isFocused))
    }
    
    /// For a page whose field iOS scrolls to by itself. It doesn't when the page moves down for the message about the connection, or the iPhone is
    /// turned, and then the line with the cursor can be behind the keyboard. Nor does it always when somebody types in a line that is out of sight.
    /// - Parameter text: what the field has in it now.
    func witlyKeepsCursorInSight(text: @escaping () -> String) -> some View {
        modifier(WitlyKeepsCursorInSightModifier(text: text))
    }
    
    /// What has to be read before the form is sent, below its fields. It comes into view together with the field that is typed in. If there
    /// is no room for both, the field stays and the note is behind the keyboard, whole.
    /// - Parameters:
    ///   - news: what it says, and what moves it. If that changes, the same counts again.
    ///   - isOpen: whether a tap on it made it say more. Then it comes into view itself, as that is what was asked for.
    func witlyFormNote(news: some Equatable, isOpen: Bool = false) -> some View {
        modifier(WitlyFormNoteModifier(news: news, isOpen: isOpen))
    }
}

/// How far a form is scrolled for a field with the keyboard and the note below it. All in the content of the form.
nonisolated enum WitlyFormReach {
    /// - Parameters:
    ///   - now: where the part of the form that is in sight starts.
    ///   - room: the height of that part, which has to be enough for the field.
    ///   - length: of the whole form.
    ///   - line: the one with the cursor, in the field.
    /// - Returns: where that part should start. The same as now if nothing has to move.
    static func start(now: CGFloat, room: CGFloat, length: CGFloat, field: CGRect, line: CGRect, note: CGRect, gap: CGFloat) -> CGFloat {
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
        guard startWithoutNote < 0 else { return startWithoutNote }
        // Too near to the top to be left out. Then the other lines of the field give way to it.
        if note.maxY + gap - line.minY <= room {
            return scrolled(toShow: line.minY, to: note.maxY + gap)
        }
        // As much of it as there is room for.
        return min(field.minY, last)
    }
    
    static func isCut(_ note: CGRect, at bottom: CGFloat) -> Bool {
        note.minY < bottom - 1 && note.maxY > bottom + 1
    }
}

private struct WitlyFormNoteModifier<News: Equatable>: ViewModifier {
    let news: News
    let isOpen: Bool
    
    @Environment(\.witlyFormNote) private var note
    
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WitlyFormNote.space)) } action: { note?.frame = $0 }
            .onDisappear { note?.frame = nil }
            .task(id: news) {
                guard await hasNewPlace() else { return }
                note?.changes += 1
            }
            .task(id: isOpen) {
                guard isOpen, await hasNewPlace(), let frame = note?.frame else { return }
                note?.form?.witlyShowIfCut(frame, gap: WitlyKeepsAboveKeyboardModifier.gap)
            }
    }
    
    /// Only then is it known whether the keyboard cuts it. False if there is something newer.
    private func hasNewPlace() async -> Bool {
        try? await Task.sleep(for: .milliseconds(50))
        return !Task.isCancelled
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
            .onChange(of: note?.changes) {
                if note?.isCut == true {
                    scroll()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in scroll() }
            .task(id: isFocused && canLoseCursor ? text : nil) { await followCursor() }
    }
    
    /// Then the line that is typed in has to be in sight, and not the whole field.
    private var isTooHigh: Bool {
        height + Self.gap > room
    }
    
    /// With a note some lines of a lower field can go out of sight too.
    private var canLoseCursor: Bool {
        isTooHigh || note?.frame != nil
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
            guard let field = UITextView.witlyFocused(with: text), let form = field.witlyForm else { return }
            // Also when only the cursor is scrolled to, as the note asks the form whether the keyboard cuts it.
            note?.form = form
            guard !field.witlyScrollToCursor(gap: Self.gap), isFocused, let cursor = field.witlyCursor() else { return }
            show(cursor, line: cursor, in: form)
        }
    }
    
    private func scrollToField() {
        withAnimation(.easeOut(duration: 0.2)) { scrollTo(id) }
    }
    
    private func scrollWithNote() {
        guard isFocused else { return }
        guard let field = UITextView.witlyFocused(with: text), let form = field.witlyForm else {
            scrollToField()
            return
        }
        show(frame, line: field.witlyCursor() ?? frame, in: form)
    }
    
    /// - Parameter typed: the field, or the line with the cursor in one that is higher than the room.
    private func show(_ typed: CGRect, line: CGRect, in form: UIScrollView) {
        guard let note, let noteFrame = note.frame else { return }
        note.form = form
        form.witlyShow(typed, line: line, note: noteFrame, gap: Self.gap)
    }
    
    /// The arrow keys, or a finger on the space bar, move the cursor without typing. iOS scrolls along to the left and right, but not
    /// up and down. SwiftUI's field says nothing about it, so this looks. It starts anew with each other text.
    private func followCursor() async {
        guard isFocused, canLoseCursor else { return }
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

private struct WitlyKeepsCursorInSightModifier: ViewModifier {
    /// Longer than the page or the scrolling takes.
    private static let ticksPerCheck = 6
    
    let text: () -> String
    
    @State private var moves = 0
    @State private var changes = 0
    @Environment(\.witlyNoticeRoomHeight) private var noticeRoom
    
    func body(content: Content) -> some View {
        content
            // For a turn. The height also changes with the room for the message, which has its own line.
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in moves += 1 }
            .onChange(of: noticeRoom) {
                // Someone who has scrolled to the buttons stays there.
                if UITextView.witlyFocused(with: text())?.witlyIsCursorInSight == true {
                    moves += 1
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in moves += 1 }
            .task(id: moves) { await showCursor() }
            .onChange(of: text()) { changes += 1 }
            .task(id: changes) { await showTypedLine() }
            .overlay(alignment: .topLeading) {
                if ProcessInfo.isRunningUITests {
                    WitlyCursorForTests(text: text)
                }
            }
    }
    
    private func showTypedLine() async {
        guard changes > 0 else { return }
        // Until the field has its new height.
        try? await Task.sleep(for: .milliseconds(50))
        guard !Task.isCancelled, let field = UITextView.witlyFocused(with: text()), let form = field.witlyForm,
              // Someone reads elsewhere.
              !form.isDragging, !form.isDecelerating else { return }
        field.witlyScrollToCursor(gap: WitlyKeepsAboveKeyboardModifier.gap)
    }
    
    private func showCursor() async {
        // The place of a cursor far away is only a guess until it is near.
        for tick in 1...3 * Self.ticksPerCheck {
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            guard let field = UITextView.witlyFocused(with: text()), let form = field.witlyForm else { continue }
            // Someone reads elsewhere.
            guard !form.isDragging, !form.isDecelerating else { return }
            if tick.isMultiple(of: Self.ticksPerCheck), !field.witlyScrollToCursor(gap: WitlyKeepsAboveKeyboardModifier.gap) { return }
        }
    }
}

/// Where the cursor is, which a UI test can't ask a field.
private struct WitlyCursorForTests: View {
    let text: () -> String
    
    @State private var origin = CGPoint.zero
    @State private var cursor = CGRect.zero
    
    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { origin = $0 }
            .overlay(alignment: .topLeading) {
                Color.clear
                    .frame(width: 4, height: cursor.height)
                    .accessibilityElement()
                    .accessibilityIdentifier("witly-cursor")
                    .offset(x: cursor.minX - origin.x, y: cursor.minY - origin.y)
            }
            .allowsHitTesting(false)
            .task {
                while !Task.isCancelled {
                    if let field = UITextView.witlyFocused(with: text()), let form = field.witlyForm, let new = field.witlyCursor() {
                        cursor = form.convert(new, to: nil)
                    }
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
    }
}

private extension UIScrollView {
    /// Lower than any keyboard, and higher than the room for the home indicator.
    static let witlyLeastKeyboard: CGFloat = 100
    
    var witlyVisible: CGRect {
        bounds.inset(by: adjustedContentInset)
    }
    
    func witlyShow(_ field: CGRect, line: CGRect, note: CGRect, gap: CGFloat) {
        let visible = witlyVisible
        witlyStart(at: WitlyFormReach.start(now: visible.minY, room: visible.height, length: contentSize.height, field: field, line: line, note: note, gap: gap))
    }
    
    /// The first of the parts that there is room for, or the start of the last one.
    func witlyShow(_ parts: [CGRect], gap: CGFloat) {
        let visible = witlyVisible
        if let part = parts.first(where: { $0.height + gap <= visible.height }) {
            witlyShow(part, line: part, note: part, gap: gap)
        } else if let part = parts.last {
            witlyStart(at: min(part.minY, max(0, contentSize.height - visible.height)))
        }
    }
    
    /// Whether the keyboard does.
    func witlyCuts(_ note: CGRect) -> Bool {
        adjustedContentInset.bottom > Self.witlyLeastKeyboard && WitlyFormReach.isCut(note, at: witlyVisible.maxY)
    }
    
    func witlyShowIfCut(_ note: CGRect, gap: CGFloat) {
        let visible = witlyVisible
        guard witlyCuts(note), note.height + gap <= visible.height else { return }
        witlyStart(at: min(note.maxY + gap, contentSize.height) - visible.height)
    }
    
    private func witlyStart(at start: CGFloat) {
        guard abs(start - witlyVisible.minY) > 1 else { return }
        setContentOffset(.init(x: contentOffset.x, y: start - adjustedContentInset.top), animated: true)
    }
}

private extension UIView {
    /// The form around it.
    var witlyForm: UIScrollView? {
        var around = superview
        while let view = around, !(view is UIScrollView) {
            around = view.superview
        }
        return around as? UIScrollView
    }
}

private extension UITextField {
    /// The one with the cursor, as in `UITextView`. A field of a single line, or for a password, is one of these.
    static func witlyFocused(with text: String) -> UITextField? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).flatMap(textFields)
            .first { $0.isFirstResponder && $0.text == text }
    }
    
    private static func textFields(in view: UIView) -> [UITextField] {
        [view as? UITextField].compactMap(\.self) + view.subviews.flatMap(textFields)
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
        guard let form = witlyForm, let cursor = witlyCursor(atStart: atStart) else { return false }
        let visible = form.witlyVisible
        // On an iPhone on its side there can be room for little more than a line.
        let wanted = cursor.insetBy(dx: 0, dy: -min(gap, max(0, (visible.height - cursor.height) / 2)))
        // In the first and the last line the gap can be outside of the form, where nothing can be scrolled to.
        let inside = wanted.intersection(.init(origin: .zero, size: form.contentSize))
        var target = inside.isNull ? wanted : inside
        if target.height > visible.height, visible.height > 0 {
            // Its lower part, where there isn't even room for that.
            target = CGRect(x: target.minX, y: target.maxY - visible.height, width: target.width, height: visible.height)
        }
        guard target.minY < visible.minY - 1 || target.maxY > visible.maxY + 1 else { return false }
        form.scrollRectToVisible(target, animated: true)
        return true
    }
    
    var witlyIsCursorInSight: Bool {
        guard let form = witlyForm, let cursor = witlyCursor() else { return false }
        return cursor.minY >= form.witlyVisible.minY - 1 && cursor.maxY <= form.witlyVisible.maxY + 1
    }
    
    /// In the content of the form around it.
    func witlyCursor(atStart: Bool = false) -> CGRect? {
        guard let selection = selectedTextRange, let form = witlyForm else { return nil }
        let cursor = caretRect(for: atStart ? selection.start : selection.end)
        return cursor.isNull || cursor.isInfinite ? nil : convert(cursor, to: form)
    }
    
    private static func textViews(in view: UIView) -> [UITextView] {
        [view as? UITextView].compactMap(\.self) + view.subviews.flatMap(textViews)
    }
}

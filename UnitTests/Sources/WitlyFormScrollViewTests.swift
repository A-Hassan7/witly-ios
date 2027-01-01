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
    /// As with Up and Down, or Command with them. In the longer text the end is far beyond what is laid out.
    @Test(arguments: [30, 120])
    func theFormFollowsACursorThatMovesWithoutTyping(sentences: Int) async throws {
        let shown = try await Shown(sentences: sentences)
        defer { shown.close() }
        for position in [0, shown.length, shown.length / 2, 0] {
            shown.field.selectedRange = .init(location: position, length: 0)
            try await shown.waitForCursor()
        }
    }
    
    /// As with Left and Right held down, or a finger on the space bar: many small steps, past the edge of what is shown.
    @Test(arguments: [-15, 15])
    func theFormFollowsACursorThatMovesInSmallSteps(step: Int) async throws {
        let shown = try await Shown()
        defer { shown.close() }
        var position = step < 0 ? shown.length : 0
        shown.field.selectedRange = .init(location: position, length: 0)
        try await shown.waitForCursor()
        // The scrolling ends first.
        try await Task.sleep(for: .seconds(1))
        let offset = shown.form.contentOffset.y
        for _ in 0..<80 {
            position += step
            shown.field.selectedRange = .init(location: position, length: 0)
            try await Task.sleep(for: .milliseconds(20))
        }
        try await shown.waitForCursor()
        #expect(step < 0 ? shown.form.contentOffset.y < offset : shown.form.contentOffset.y > offset)
    }
    
    @Test
    func theFormFollowsTheEndOfTheSelectionThatMoves() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        shown.field.selectedRange = .init(location: shown.length, length: 0)
        try await shown.waitForCursor()
        shown.field.selectedRange = .init(location: 0, length: shown.length)
        try await shown.waitForCursor(atStart: true)
    }
    
    /// Else the form can't be scrolled from there.
    @Test
    func aFieldThatShowsAllOfItsTextLeavesDragsToTheForm() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        #expect(!shown.field.panGestureRecognizer.isEnabled)
        shown.field.insertText(" More.")
        try await Task.sleep(for: .milliseconds(300))
        #expect(!shown.field.panGestureRecognizer.isEnabled)
    }
    
    /// Someone reads what is above while the cursor stays at the end.
    @Test
    func theFormStaysWhereItIsScrolledByHand() async throws {
        let shown = try await Shown()
        defer { shown.close() }
        shown.field.selectedRange = .init(location: 0, length: 0)
        try await shown.waitForCursor()
        shown.field.selectedRange = .init(location: shown.length, length: 0)
        try await shown.waitForCursor()
        // The scrolling ends first, and the form has looked at the cursor for the last time.
        try await Task.sleep(for: .seconds(2))
        let top = -shown.form.adjustedContentInset.top
        shown.form.setContentOffset(.init(x: 0, y: top), animated: false)
        try await Task.sleep(for: .milliseconds(500))
        #expect(abs(shown.form.contentOffset.y - top) < 1)
    }
}

/// How far a form is scrolled for a field and the note below it.
struct WitlyFormReachTests {
    private let field = CGRect(x: 0, y: 100, width: 300, height: 60)
    
    @Test
    func bothComeIntoViewWhenThereIsRoom() {
        #expect(start(now: 0, room: 300, note: 250...330) == 42, "to 12 below the note")
        #expect(start(now: 200, room: 300, note: 250...330) == 100, "back to the field")
        #expect(start(now: 60, room: 300, note: 250...330) == 60, "both are in sight already")
        #expect(start(now: 0, room: 242, note: 250...330) == 100, "it just fits")
    }
    
    @Test
    func theFieldStaysAndTheNoteIsNeverCut() {
        #expect(start(now: 80, room: 241, note: 250...330) == 9, "the note starts where the keyboard does")
        #expect(start(now: 0, room: 200, note: 250...330) == 0, "it is behind the keyboard anyway")
        #expect(start(now: 0, room: 150, note: 250...330) == 22, "only the field")
        for room in stride(from: 80.0, through: 500, by: 7) {
            for now in stride(from: 0.0, through: 400, by: 13) {
                let start = start(now: now, room: room, note: 500...580)
                #expect(!WitlyFormReach.isCut(.init(x: 0, y: 500, width: 300, height: 80), at: start + room))
                #expect(start <= field.minY && start + room >= field.maxY)
            }
        }
    }
    
    /// The form can't go down any further then, so the first lines of the field go out at the top. As on an iPhone SE with large text.
    @Test
    func aNoteThatCannotBeLeftOutComesWithTheLineWithTheCursor() {
        let note = CGRect(x: 0, y: 150, width: 300, height: 90)
        let last = start(line: 60...80, note: note)
        #expect(last == 52, "to 12 below the note")
        #expect(!WitlyFormReach.isCut(note, at: last + 200))
        #expect(start(line: 52...72, note: note) == 52, "it just fits")
        #expect(start(now: 90, line: 60...80, note: note) == 60, "back to the line")
        #expect(start(line: 40...60, note: note) == 20, "Without room for the line either, as much of the note as fits.")
    }
    
    @Test
    func theFormStaysWithinItsEnds() {
        #expect(start(now: -30, room: 300, length: 335, note: 250...330) == 35)
        #expect(start(now: 0, room: 400, length: 335, note: 250...330) == 0)
    }
    
    /// Of a field from 20 to 80, with 200 above the keyboard.
    private func start(now: CGFloat = 0, line: ClosedRange<CGFloat>, note: CGRect) -> CGFloat {
        WitlyFormReach.start(now: now, room: 200, length: 800, field: .init(x: 0, y: 20, width: 300, height: 60),
                             line: .init(x: 0, y: line.lowerBound, width: 2, height: line.upperBound - line.lowerBound), note: note, gap: 12)
    }
    
    private func start(now: CGFloat, room: CGFloat, length: CGFloat = 800, note: ClosedRange<CGFloat>) -> CGFloat {
        WitlyFormReach.start(now: now, room: room, length: length, field: field, line: field,
                             note: .init(x: 0, y: note.lowerBound, width: 300, height: note.upperBound - note.lowerBound), gap: 12)
    }
}

/// A form with a note below its field, in a window.
@MainActor
struct WitlyFormNoteTests {
    @Test
    func typingBringsTheNoteToo() async throws {
        let shown = try await ShownNote(noteTop: 220)
        defer { shown.close() }
        #expect(shown.isNoteCut, "it is before anything is typed")
        shown.field.insertText("a")
        try await shown.wait { !shown.isNoteCut && shown.note.maxY <= shown.visible.maxY && shown.isFieldInSight }
    }
    
    /// The note is too near to the top to be left out.
    @Test
    func theFirstLinesGiveWayToTheNote() async throws {
        let shown = try await ShownNote(above: 20, noteTop: 270, text: (1...8).map { "Line \($0)" }.joined(separator: "\n"))
        defer { shown.close() }
        shown.field.selectedRange = .init(location: (shown.field.text as NSString).length, length: 0)
        #expect(shown.isNoteCut, "it is before anything is typed")
        shown.field.insertText("a")
        try await shown.wait { !shown.isNoteCut && shown.note.maxY <= shown.visible.maxY && shown.isCursorInSight }
        #expect(!shown.isFieldInSight)
    }
    
    @Test
    func withoutRoomForBothTheNoteIsLeftOut() async throws {
        let shown = try await ShownNote(noteTop: 360)
        defer { shown.close() }
        // By hand, until the start of the note is in sight and the field still is.
        shown.form.setContentOffset(.init(x: 0, y: 95 - shown.form.adjustedContentInset.top), animated: false)
        try await shown.wait { shown.isNoteCut && shown.isFieldInSight }
        shown.field.insertText("a")
        try await shown.wait { !shown.isNoteCut && shown.note.minY >= shown.visible.maxY - 1 && shown.isFieldInSight }
    }
}

/// The last field of a form with the button that sends it, in a window.
@MainActor
struct WitlyFormLastFieldTests {
    @Test("The button comes into view together with the field that gets the cursor")
    func theButtonComesToo() async throws {
        let shown = try await ShownLastField(fieldHeight: 60)
        defer { shown.close() }
        #expect(shown.visible.maxY < shown.button.maxY, "it is below what is in sight at first")
        try #require(shown.field.becomeFirstResponder())
        try await shown.wait { shown.visible.minY <= shown.fieldPart.minY + 1 && shown.button.maxY <= shown.visible.maxY + 1 }
    }
    
    @Test("Without room for both, the field stays with all that belongs to it")
    func withoutRoomTheFieldStays() async throws {
        let shown = try await ShownLastField(fieldHeight: 240)
        defer { shown.close() }
        try #require(shown.field.becomeFirstResponder())
        try await shown.wait { shown.visible.minY <= shown.fieldPart.minY + 1 && shown.fieldPart.maxY <= shown.visible.maxY + 1 }
    }
}

@MainActor
private final class ShownLastField {
    let field: UITextField
    let fieldPart: CGRect
    let button: CGRect
    private let form: UIScrollView
    private let window: UIWindow
    
    init(fieldHeight: CGFloat) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: LastFieldForm(fieldHeight: fieldHeight))
        window.makeKeyAndVisible()
        self.window = window
        var found: UITextField?
        try await waitUntil {
            window.layoutIfNeeded()
            found = Self.textFields(in: window).first
            return found != nil
        }
        let field = try #require(found)
        var around = field.superview
        while let view = around, !(view is UIScrollView) {
            around = view.superview
        }
        self.field = field
        form = try #require(around as? UIScrollView)
        // As `LastFieldForm` places them.
        fieldPart = .init(x: 0, y: LastFieldForm.above, width: 100, height: fieldHeight)
        button = .init(x: 0, y: fieldPart.maxY + LastFieldForm.spacing, width: 100, height: LastFieldForm.buttonHeight)
    }
    
    var visible: CGRect {
        form.bounds.inset(by: form.adjustedContentInset)
    }
    
    /// Until it is so and stays so, as iOS scrolls too.
    func wait(sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool) async throws {
        var inARow = 0
        for _ in 0..<500 where inARow < 80 {
            inARow = condition() ? inARow + 1 : 0
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(inARow == 80, "field \(fieldPart), button \(button), visible \(visible), content \(form.contentSize)", sourceLocation: sourceLocation)
    }
    
    func close() {
        field.resignFirstResponder()
        window.isHidden = true
    }
    
    private static func textFields(in view: UIView) -> [UITextField] {
        [view as? UITextField].compactMap(\.self) + view.subviews.flatMap(textFields)
    }
}

private struct LastFieldForm: View {
    static let above: CGFloat = 250
    static let spacing: CGFloat = 16
    static let buttonHeight: CGFloat = 50
    
    let fieldHeight: CGFloat
    
    @State private var text = "Words"
    @FocusState private var isFocused: Bool
    
    var body: some View {
        WitlyFormScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: Self.above)
                WitlyFormLastField(text: text, isFocused: isFocused, spacing: Self.spacing) {
                    TextField("", text: $text)
                        .focused($isFocused)
                        .frame(height: fieldHeight)
                } button: {
                    Color.red.frame(height: Self.buttonHeight)
                }
                Color.clear.frame(height: 400)
            }
        }
        // Room for one of the two fields with the button, and well above any keyboard.
        .frame(height: 280)
        .frame(maxHeight: .infinity, alignment: .top)
        .dynamicTypeSize(.large)
    }
}

@MainActor
private final class ShownNote {
    let field: UITextView
    let form: UIScrollView
    private let noteTop: CGFloat
    private let window: UIWindow
    
    init(above: CGFloat = 100, noteTop: CGFloat, text: String = "Words") async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: NoteForm(above: above, noteTop: noteTop, text: text))
        window.makeKeyAndVisible()
        self.window = window
        self.noteTop = noteTop
        var found: UITextView?
        try await waitUntil {
            window.layoutIfNeeded()
            found = Self.textViews(in: window).first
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
        // A keyboard that comes up scrolls it already.
        try await Task.sleep(for: .seconds(1))
        form.setContentOffset(.init(x: 0, y: -form.adjustedContentInset.top), animated: false)
        try await Task.sleep(for: .milliseconds(300))
    }
    
    var visible: CGRect {
        form.bounds.inset(by: form.adjustedContentInset)
    }
    
    /// As `NoteForm` places it.
    var note: CGRect {
        .init(x: 0, y: noteTop, width: 100, height: NoteForm.noteHeight)
    }
    
    var isNoteCut: Bool {
        WitlyFormReach.isCut(note, at: visible.maxY)
    }
    
    var isFieldInSight: Bool {
        fieldFrame.minY >= visible.minY - 1 && fieldFrame.maxY <= visible.maxY + 1
    }
    
    var isCursorInSight: Bool {
        guard let end = field.selectedTextRange?.end else { return false }
        let cursor = field.convert(field.caretRect(for: end), to: form)
        return cursor.minY >= visible.minY - 1 && cursor.maxY <= visible.maxY + 1
    }
    
    func wait(sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition(), "field \(fieldFrame), note \(note), visible \(visible), content \(form.contentSize)", sourceLocation: sourceLocation)
    }
    
    func close() {
        field.resignFirstResponder()
        window.isHidden = true
    }
    
    private var fieldFrame: CGRect {
        field.convert(field.bounds, to: form)
    }
    
    private static func textViews(in view: UIView) -> [UITextView] {
        [view as? UITextView].compactMap(\.self) + view.subviews.flatMap(textViews)
    }
}

private struct NoteForm: View {
    static let noteHeight: CGFloat = 80
    
    let above: CGFloat
    /// Not a distance to the field: a line of text is higher on some phones, as on Xcode Cloud, and the note would have another place there.
    let noteTop: CGFloat
    
    @State var text: String
    @FocusState private var isFocused: Bool
    
    var body: some View {
        WitlyFormScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: above)
                    TextField("", text: $text, axis: .vertical)
                        .focused($isFocused)
                        .witlyKeepsAboveKeyboard(text: text, isFocused: isFocused)
                }
                .frame(height: noteTop, alignment: .top)
                Color.red.frame(height: Self.noteHeight)
                    .witlyFormNote(news: 0)
                Color.clear.frame(height: 400)
            }
        }
        // High enough for the field with one of the notes, and well above any keyboard.
        .frame(height: 280)
        .frame(maxHeight: .infinity, alignment: .top)
        .dynamicTypeSize(.large)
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
    
    init(sentences: Int = 120) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: LongForm(sentences: sentences))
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
    
    func waitForCursor(atStart: Bool = false, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        for _ in 0..<500 where !isInSight(atStart: atStart) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(isInSight(atStart: atStart), """
        cursor \(cursorFrame(atStart: atStart)), visible \(visible), content \(form.contentSize), field \(field.convert(field.bounds, to: form)), \
        text \(field.contentSize) at \(field.contentOffset), has the focus: \(field.isFirstResponder)
        """, sourceLocation: sourceLocation)
    }
    
    func close() {
        field.resignFirstResponder()
        window.isHidden = true
    }
    
    private var visible: CGRect {
        form.bounds.inset(by: form.adjustedContentInset)
    }
    
    private func isInSight(atStart: Bool) -> Bool {
        let cursor = cursorFrame(atStart: atStart)
        return cursor.minY >= visible.minY - 1 && cursor.maxY <= visible.maxY + 1
    }
    
    private func cursorFrame(atStart: Bool) -> CGRect {
        guard let selection = field.selectedTextRange else { return .null }
        return field.convert(field.caretRect(for: atStart ? selection.start : selection.end), to: form)
    }
    
    private static func views(in view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap(views)
    }
}

private struct LongForm: View {
    @State private var text: String
    @FocusState private var isFocused: Bool
    
    init(sentences: Int) {
        text = (1...sentences).map { "Line \($0) of a long description." }.joined(separator: " ")
    }
    
    var body: some View {
        WitlyFormScrollView {
            TextField("", text: $text, axis: .vertical)
                .witlyMakeLines(3, upTo: 8)
                .font(.title)
                .focused($isFocused)
                .witlyKeepsAboveKeyboard(text: text, isFocused: isFocused)
        }
        .dynamicTypeSize(.accessibility1)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// A finger that pulls a sheet of full height up over the status bar stopped the app on an iPhone SE with iOS 27.3. What a real pull does there
/// is in `WitlySheetHeightUITests`.
struct WitlySheetPullTests {
    private let window: UIWindow
    private let behind = UIViewController()
    private let pull = WitlySheetPull()
    private let bar = UIView()
    private let row = UIView()
    private let field = UITextField()
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.rootViewController = behind
        window.isHidden = false
    }
    
    @Test("A finger that goes up from a bar turns off the sheet's own pull, until it lifts")
    func upFromABar() async throws {
        defer { window.isHidden = true }
        let sheet = try await present(.large())
        let pulls = WitlySheetPull.pulls(at: sheet)
        #expect(!pulls.isEmpty, "Without one nothing here has an effect")
        #expect(isOn(pulls))
        pull.touched(bar, at: 60)
        pull.moved(to: 57)
        #expect(isOn(pulls), "Not yet a pull")
        pull.moved(to: 55)
        #expect(pulls.allSatisfy { !$0.isEnabled })
        pull.lifted()
        #expect(isOn(pulls))
    }
    
    @Test("A finger that goes down moves the sheet, and no longer once it comes back up")
    func downAndUp() async throws {
        defer { window.isHidden = true }
        let sheet = try await present(.large())
        let pulls = WitlySheetPull.pulls(at: sheet)
        pull.touched(bar, at: 60)
        pull.moved(to: 200)
        #expect(isOn(pulls))
        pull.moved(to: 90)
        #expect(isOn(pulls), "The sheet is still below its place")
        pull.moved(to: 62)
        #expect(pulls.allSatisfy { !$0.isEnabled })
        pull.lifted()
        #expect(isOn(pulls))
    }
    
    @Test("What scrolls keeps its finger, but a text field in it doesn't give it back")
    func whatScrolls() async throws {
        defer { window.isHidden = true }
        let sheet = try await present(.large())
        let pulls = WitlySheetPull.pulls(at: sheet)
        pull.touched(row, at: 200)
        pull.moved(to: 100)
        #expect(isOn(pulls))
        pull.touched(field, at: 200)
        pull.moved(to: 100)
        #expect(pulls.allSatisfy { !$0.isEnabled })
        pull.lifted()
        #expect(isOn(pulls))
    }
    
    @Test("A scroll view that can't scroll would hand its pull on to the sheet, so that is turned off too, and what scrolls around it is not")
    func whatCanNotScroll() async throws {
        defer { window.isHidden = true }
        let sheet = try await present(.large())
        let pulls = WitlySheetPull.pulls(at: sheet)
        let list = try #require(row.superview as? UIScrollView)
        let inside = UIScrollView()
        inside.frame = .init(x: 0, y: 0, width: 200, height: 50)
        inside.contentSize = inside.bounds.size
        list.addSubview(inside)
        pull.touched(inside, at: 200)
        pull.moved(to: 180)
        #expect(!inside.panGestureRecognizer.isEnabled)
        #expect(list.panGestureRecognizer.isEnabled)
        #expect(isOn(pulls), "The list takes the finger")
        pull.lifted()
        #expect(inside.panGestureRecognizer.isEnabled)
        
        // iOS doesn't let one that scrolls sideways move the sheet.
        inside.contentSize.width = 400
        #expect(WitlySheetPull.pullsHandedOn(from: inside).isEmpty)
        inside.contentSize.width = 200
        inside.alwaysBounceVertical = true
        #expect(WitlySheetPull.pullsHandedOn(from: inside).isEmpty)
    }
    
    @Test("A finger that goes up as far as a pull is no tap on what it is on, such as the grey handle, but one on what scrolls is left alone")
    func noTap() async throws {
        defer { window.isHidden = true }
        _ = try await present(.large())
        pull.touched(bar, at: 60)
        pull.moved(to: 52)
        #expect(!pull.takesFinger, "A tap isn't always still")
        pull.moved(to: 49)
        #expect(pull.takesFinger)
        pull.moved(to: 60)
        #expect(pull.takesFinger, "Also if it comes back")
        pull.lifted()
        #expect(!pull.takesFinger)
        
        pull.touched(bar, at: 60)
        pull.moved(to: 100)
        #expect(!pull.takesFinger, "The sheet's own pull has it")
        pull.touched(row, at: 200)
        pull.moved(to: 100)
        #expect(!pull.takesFinger)
        pull.lifted()
    }
    
    @Test("A finger that is taken stops the gestures of buttons until it lifts, but not what scrolls, has text or only watches")
    func otherGestures() async throws {
        defer { window.isHidden = true }
        _ = try await present(.large())
        let list = try #require(row.superview as? UIScrollView)
        let button = UITapGestureRecognizer()
        let off = UITapGestureRecognizer()
        off.isEnabled = false
        bar.addGestureRecognizer(button)
        bar.addGestureRecognizer(off)
        let others = [list, field, window].map { view in
            let gesture = UITapGestureRecognizer()
            view.addGestureRecognizer(gesture)
            return gesture
        }
        pull.touched(bar, at: 60)
        pull.moved(to: 40)
        pull.stop([button, off] + others + [list.panGestureRecognizer])
        #expect(!button.isEnabled)
        #expect(isOn(others))
        #expect(list.panGestureRecognizer.isEnabled)
        pull.lifted()
        #expect(button.isEnabled)
        #expect(!off.isEnabled, "It was off before")
    }
    
    @Test("A finger on text is never taken, as it may be moving the cursor, but the sheet stays where it is")
    func text() async throws {
        defer { window.isHidden = true }
        let sheet = try await present(.large())
        let pulls = WitlySheetPull.pulls(at: sheet)
        let textView = UITextView()
        textView.isScrollEnabled = false
        let page = try #require(bar.superview)
        page.addSubview(textView)
        let inside = UIView()
        field.addSubview(inside)
        for view in [field, inside, textView] {
            pull.touched(view, at: 200)
            pull.moved(to: 100)
            #expect(pulls.allSatisfy { !$0.isEnabled })
            #expect(!pull.takesFinger)
            pull.lifted()
        }
        
        let clear = UIButton()
        field.addSubview(clear)
        pull.touched(clear, at: 200)
        pull.moved(to: 100)
        #expect(pull.takesFinger, "A button in the field can be pressed")
        pull.lifted()
    }
    
    @Test("What counts is whether something scrolls when the finger goes up, not when it went down")
    func contentThatChanges() async throws {
        defer { window.isHidden = true }
        _ = try await present(.large())
        let list = try #require(row.superview as? UIScrollView)
        let inside = UIScrollView()
        inside.frame = .init(x: 0, y: 0, width: 200, height: 50)
        inside.contentSize = .init(width: 200, height: 100)
        list.addSubview(inside)
        pull.touched(inside, at: 200)
        inside.contentSize.height = 50
        pull.moved(to: 180)
        #expect(!inside.panGestureRecognizer.isEnabled)
        pull.lifted()
        
        pull.touched(inside, at: 200)
        inside.contentSize.height = 100
        pull.moved(to: 180)
        #expect(inside.panGestureRecognizer.isEnabled)
        pull.lifted()
    }
    
    @Test("While somebody types, the text field's own scroll view doesn't hand a pull on to the sheet")
    func fieldInUse() async throws {
        defer { window.isHidden = true }
        window.makeKey()
        _ = try await present(.large())
        field.frame = .init(x: 0, y: 0, width: 200, height: 40)
        #expect(WitlySheetPull.pullsHandedOn(from: field).isEmpty)
        try #require(field.becomeFirstResponder())
        defer { field.resignFirstResponder() }
        for _ in 0..<300 where scrollViews(in: field).isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        let editor = try #require(scrollViews(in: field).first, "iOS has the text elsewhere now, so look at a pull at a field in use again")
        for _ in 0..<100 where !editor.panGestureRecognizer.isEnabled {
            try await Task.sleep(for: .milliseconds(10))
        }
        // iOS 27.0 has it off, so there is nothing to hand on. 27.3 has it on.
        guard editor.panGestureRecognizer.isEnabled else { return }
        #expect(WitlySheetPull.pullsHandedOn(from: field).contains(editor.panGestureRecognizer))
        pull.touched(field, at: 200)
        pull.moved(to: 180)
        #expect(!editor.panGestureRecognizer.isEnabled)
        pull.lifted()
        #expect(editor.panGestureRecognizer.isEnabled)
    }
    
    @Test("A low sheet can still be pulled up")
    func lowSheet() async throws {
        defer { window.isHidden = true }
        let sheet = try await present(.medium())
        pull.touched(bar, at: 400)
        pull.moved(to: 300)
        #expect(isOn(WitlySheetPull.pulls(at: sheet)))
    }
    
    @Test("A pull that brings a low sheet to its full height ends there, though the finger goes on")
    func lowSheetThatComesUp() async throws {
        defer { window.isHidden = true }
        let sheet = try await present(.medium(), .large())
        let pulls = WitlySheetPull.pulls(at: sheet)
        pull.touched(bar, at: 400)
        pull.moved(to: 300)
        #expect(isOn(pulls))
        try #require(sheet.sheetPresentationController).selectedDetentIdentifier = .large
        window.layoutIfNeeded()
        for _ in 0..<300 where !WitlySheetPull.hasFullHeight(sheet) {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(WitlySheetPull.hasFullHeight(sheet))
        pull.moved(to: 50)
        #expect(!pulls.isEmpty && pulls.allSatisfy { !$0.isEnabled })
        pull.lifted()
        #expect(isOn(pulls))
    }
    
    @Test("What iOS puts around the page, such as the grey handle, counts as the sheet")
    func handle() async throws {
        defer { window.isHidden = true }
        let sheet = try await present(.large())
        let pulls = WitlySheetPull.pulls(at: sheet)
        let around = try #require(sheet.presentationController?.presentedView)
        try #require(around !== sheet.view, "Else this proves nothing")
        // Beside the page and on no page, as the handle is.
        let handle = UIView()
        around.addSubview(handle)
        #expect(WitlySheetPull.sheet(around: handle) === sheet)
        pull.touched(handle, at: 40)
        pull.moved(to: 30)
        #expect(!pulls.isEmpty && pulls.allSatisfy { !$0.isEnabled })
        pull.lifted()
        #expect(isOn(pulls))
    }
    
    @Test("What is behind the sheet doesn't count as in it")
    func behindTheSheet() async throws {
        defer { window.isHidden = true }
        let sheet = try await present(.large())
        #expect(WitlySheetPull.sheet(around: bar) === sheet)
        #expect(WitlySheetPull.sheet(around: behind.view) == nil)
    }
    
    // MARK: - Helpers
    
    private func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { [$0 as? UIScrollView].compactMap(\.self) + scrollViews(in: $0) }
    }
    
    /// A bar, and below it a list with a row and a field.
    private func present(_ detents: UISheetPresentationController.Detent...) async throws -> UIViewController {
        let page = UIViewController()
        let list = UIScrollView()
        list.alwaysBounceVertical = true
        list.addSubview(row)
        list.addSubview(field)
        page.view.addSubview(bar)
        page.view.addSubview(list)
        // In a page of its own, as SwiftUI's are.
        let sheet = UINavigationController(rootViewController: page)
        sheet.modalPresentationStyle = .pageSheet
        try #require(sheet.sheetPresentationController).detents = detents
        behind.present(sheet, animated: false)
        for _ in 0..<300 where sheet.isBeingPresented || sheet.view.window == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(sheet.view.window === window)
        return sheet
    }
    
    private func isOn(_ pulls: [UIGestureRecognizer]) -> Bool {
        pulls.allSatisfy(\.isEnabled)
    }
}

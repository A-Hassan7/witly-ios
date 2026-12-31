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

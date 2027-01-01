//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Before iOS 26 the window of the notices can be told its own root view for a tap on "Undo". That tap must not go to the page below.
@MainActor
struct WitlyNoticeTapsTests {
    private let window: UIWindow
    private let inside = CGPoint(x: 150, y: 420)
    private let beside = CGPoint(x: 150, y: 300)
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
    }
    
    @Test("In the frame of a notice the tap stays with it, whatever UIKit found")
    func inNotice() {
        defer { window.isHidden = true }
        let root = showRoot(with: WitlyNoticeMarkView())
        let button = UIView()
        #expect(WitlyNoticeTaps.target(at: inside, in: window, hit: root) === root)
        #expect(WitlyNoticeTaps.target(at: inside, in: window, hit: button) === button)
        #expect(WitlyNoticeTaps.target(at: inside, in: window, hit: nil) === root)
        #expect(WitlyNoticeTaps.target(at: inside, in: window, hit: window) === root)
    }
    
    @Test("Beside it Element's rule goes on, which lets the tap through")
    func besideNotice() {
        defer { window.isHidden = true }
        let root = showRoot(with: WitlyNoticeMarkView())
        #expect(WitlyNoticeTaps.target(at: beside, in: window, hit: root) == nil)
        #expect(WitlyNoticeTaps.target(at: beside, in: window, hit: nil) == nil)
    }
    
    @Test("UIKit is asked once in a notice, and not at all beside it, where Element asks it")
    func asksOnlyInNotice() {
        defer { window.isHidden = true }
        let root = showRoot(with: WitlyNoticeMarkView())
        var questions = 0
        func find() -> UIView? {
            questions += 1
            return root
        }
        // Not inside `#expect`, which may call `find()` by itself.
        let besideIt = WitlyNoticeTaps.target(at: beside, in: window, hit: find())
        #expect(besideIt == nil)
        #expect(questions == 0)
        let inIt = WitlyNoticeTaps.target(at: inside, in: window, hit: find())
        #expect(inIt === root)
        #expect(questions == 1)
    }
    
    @Test("Where a notice with a button stood, the tap stays for a moment too")
    func afterNotice() {
        defer { window.isHidden = true }
        let root = showRoot(with: WitlyTapStopView())
        #expect(WitlyNoticeTaps.target(at: inside, in: window, hit: root) === root)
        #expect(WitlyNoticeTaps.target(at: beside, in: window, hit: root) == nil)
    }
    
    @Test("Without a notice, or with one that is hidden, nothing stays")
    func noNotice() {
        defer { window.isHidden = true }
        let mark = WitlyNoticeMarkView()
        let root = showRoot(with: mark)
        mark.superview?.isHidden = true
        #expect(WitlyNoticeTaps.target(at: inside, in: window, hit: root) == nil)
        mark.superview?.removeFromSuperview()
        #expect(WitlyNoticeTaps.target(at: inside, in: window, hit: root) == nil)
    }
    
    @Test("SwiftUI puts the mark where the notice is")
    func mark() async throws {
        defer { window.isHidden = true }
        let controller = UIHostingController(rootView: Color.clear
            .overlay { Color.black.frame(width: 200, height: 50).background { WitlyNoticeMark() } }
            .ignoresSafeArea())
        window.rootViewController = controller
        window.isHidden = false
        let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        for _ in 0..<300 where WitlyNoticeTaps.target(at: center, in: window, hit: controller.view) == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(WitlyNoticeTaps.target(at: center, in: window, hit: controller.view) === controller.view)
        #expect(WitlyNoticeTaps.target(at: .init(x: center.x, y: center.y + 40), in: window, hit: controller.view) == nil)
    }
    
    // MARK: - Helpers
    
    /// The view stands at 400 to 450 from the top, in another one.
    private func showRoot(with view: UIView) -> UIView {
        let controller = UIViewController()
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
        let container = UIView(frame: .init(x: 0, y: 380, width: 300, height: 100))
        view.frame = .init(x: 50, y: 20, width: 200, height: 50)
        container.addSubview(view)
        controller.view.addSubview(container)
        return controller.view
    }
}

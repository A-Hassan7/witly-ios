//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Where a notice above every page stands. `WitlyInboxUITests` and `WitlyChatTapsUITests` look at the pages themselves.
@Suite(.serialized)
struct WitlyFootTests {
    private let window: UIWindow
    private let center = NotificationCenter()
    private let foot: WitlyFoot
    private let page = UIViewController()
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        foot = WitlyFoot(notificationCenter: center)
    }
    
    private var endWithoutFoot: CGFloat {
        window.bounds.maxY - window.safeAreaInsets.bottom - 24
    }
    
    @Test("12 above the message field, the highest of what is fixed counts, and nothing that can't be seen does")
    func field() {
        show(page)
        defer { window.isHidden = true }
        #expect(foot.endOfNotice(in: window) == endWithoutFoot)
        
        let field = mark(on: page, top: 500)
        #expect(foot.endOfNotice(in: window) == 488)
        let card = mark(on: page, top: 400)
        #expect(foot.endOfNotice(in: window) == 388)
        card.isHidden = true
        #expect(foot.endOfNotice(in: window) == 488)
        // An empty row.
        card.isHidden = false
        card.frame.size.height = 0
        #expect(foot.endOfNotice(in: window) == 488)
        field.removeFromSuperview()
        #expect(foot.endOfNotice(in: window) == endWithoutFoot)
    }
    
    @Test("12 above the bar with the tabs, and above the button of a sheet that lies over it")
    func barAndSheet() async throws {
        let tabs = UITabBarController()
        page.tabBarItem = .init(title: "Chats", image: nil, tag: 0)
        tabs.viewControllers = [page]
        // As on an iPhone. An iPad has them at the top.
        tabs.traitOverrides.horizontalSizeClass = .compact
        show(tabs)
        defer { window.isHidden = true }
        let bar = tabs.tabBar.convert(tabs.tabBar.bounds, to: window)
        try #require(bar.midY > window.bounds.midY)
        #expect(foot.endOfNotice(in: window) == bar.minY - 12)
        mark(on: page, top: 300)
        #expect(foot.endOfNotice(in: window) == 288)
        
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .pageSheet
        tabs.present(sheet, animated: false)
        try await waitUntil { sheet.view.window != nil && !sheet.isBeingPresented }
        #expect(foot.endOfNotice(in: window) == endWithoutFoot, "What the sheet covers doesn't count")
        let button = mark(on: sheet, top: 350)
        #expect(foot.endOfNotice(in: window) == button.convert(button.bounds, to: window).minY - 12)
    }
    
    @Test("12 above the keyboard, or above a field that stands on it, but not above one that floats or has closed")
    func keyboard() {
        show(page)
        defer { window.isHidden = true }
        let screen = window.screen.bounds
        keyboard(.init(x: 0, y: screen.maxY - 300, width: screen.width, height: 300))
        #expect(foot.endOfNotice(in: window) == screen.maxY - 312)
        let field = mark(on: page, top: screen.maxY - 360)
        #expect(foot.endOfNotice(in: window) == screen.maxY - 372)
        field.removeFromSuperview()
        
        keyboard(.init(x: 20, y: screen.maxY - 500, width: 300, height: 250))
        #expect(foot.endOfNotice(in: window) == endWithoutFoot)
        keyboard(.init(x: 0, y: screen.maxY, width: screen.width, height: 300))
        #expect(foot.endOfNotice(in: window) == endWithoutFoot)
    }
    
    @Test("In a small window of an iPad a keyboard that begins below it counts for nothing")
    func keyboardBelowTheWindow() {
        let screen = window.screen.bounds
        window.frame = .init(x: 0, y: 0, width: screen.width, height: screen.height - 400)
        show(page)
        defer { window.isHidden = true }
        keyboard(.init(x: 0, y: screen.maxY - 300, width: screen.width, height: 300))
        #expect(foot.endOfNotice(in: window) == endWithoutFoot)
    }
    
    @Test("A message field that is hidden while messages are selected doesn't count, as its place is still there")
    func switchedOff() {
        show(page)
        defer { window.isHidden = true }
        let button = mark(on: page, top: 600)
        let field = mark(on: page, top: 500)
        field.isOn = false
        #expect(foot.endOfNotice(in: window) == 588)
        button.isOn = false
        #expect(foot.endOfNotice(in: window) == endWithoutFoot)
    }
    
    @Test("A notice stands there as it is drawn, follows when the field moves, and never leaves the screen at the top")
    func notice() async throws {
        show(page)
        let field = mark(on: page, top: 500)
        let notices = try UIWindow(windowScene: #require(window.windowScene))
        let place = WitlyNoticePlace()
        notices.rootViewController = UIHostingController(rootView: WitlyUndoIndicatorView(indicator: .init(text: "Muted in Witly") { }, foot: foot) { [window] in window }
            .environment(\.witlyNoticePlace, place))
        notices.isHidden = false
        defer {
            notices.isHidden = true
            window.isHidden = true
        }
        func ends(at y: CGFloat) -> Bool {
            place.frame.map { abs($0.maxY - y) < 1 } == true
        }
        try await waitUntil { ends(at: 488) }
        field.frame.origin.y = 300
        try await waitUntil { ends(at: 288) }
        field.frame.origin.y = 10
        try await waitUntil { place.frame.map { abs($0.minY - notices.safeAreaInsets.top) < 1 } == true }
        field.removeFromSuperview()
        try await waitUntil { ends(at: endWithoutFoot) }
    }
    
    // MARK: - Helpers
    
    private func show(_ controller: UIViewController) {
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
    }
    
    /// As wide as the page.
    @discardableResult
    private func mark(on controller: UIViewController, top: CGFloat) -> WitlyFootMark.MarkView {
        let mark = WitlyFootMark.MarkView(frame: .init(x: 0, y: top, width: controller.view.bounds.width, height: 50))
        controller.view.addSubview(mark)
        foot.add(mark)
        return mark
    }
    
    private func keyboard(_ frame: CGRect) {
        center.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [UIResponder.keyboardFrameEndUserInfoKey: frame])
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}

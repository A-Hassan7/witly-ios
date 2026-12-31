//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Element's message about the connection stands below the top bar of what lies over an open chat, and says "No signal" there.
struct WitlyConnectionNoticeTests {
    private let chats = WitlyInboxesOnScreen(pause: .milliseconds(20))
    private let call: Call
    private let place: WitlyInboxPlace
    private let window: UIWindow
    private let pages = UINavigationController()
    private let name: WitlyChatPlaceView.PlaceView
    
    init() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        let call = Call()
        self.call = call
        place = WitlyInboxPlace(noticesPages: true) { call.fillsScreen }
        name = .init(place: place, places: chats)
        name.frame = CGRect(x: 0, y: 0, width: 150, height: 44)
        let chat = UIViewController()
        chat.navigationItem.titleView = name
        pages.viewControllers = [chat]
        window.rootViewController = pages
        window.isHidden = false
        place.page = chat.view
        try await waitUntil { place.isSeen }
    }
    
    // MARK: - What it says
    
    @Test("While the chat says it itself, and without a chat, the message is as Element has it")
    func nothingOverTheChat() {
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: chats) == nil)
        #expect(WitlyConnectionNotice.offlineTitle(in: .init()) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: .init()) == nil)
    }
    
    @Test("A chat with today's top bar never tells where its name is, so nothing changes over it")
    func todaysLook() async throws {
        let chats = WitlyInboxesOnScreen()
        pages.pushViewController(UIViewController(), animated: false)
        try await waitUntil { place.cover != nil }
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: chats) == nil)
    }
    
    // MARK: - Where it stands
    
    @Test("On a page from the chat it says \"No signal\" 8 below the top bar, and is as before once the chat is back")
    func nextPage() async throws {
        pages.pushViewController(UIViewController(), animated: false)
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "No signal")
        try await waitUntil { WitlyConnectionNotice.Spot(in: chats) != nil }
        let spot = try #require(WitlyConnectionNotice.Spot(in: chats))
        let bar = pages.navigationBar.convert(pages.navigationBar.bounds, to: window)
        #expect(abs(spot.down + window.safeAreaInsets.top - bar.maxY - 8) < 1)
        #expect(spot.sideways == 0)
        
        pages.popViewController(animated: false)
        try await waitUntil { place.isSeen }
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: chats) == nil)
    }
    
    @Test("On a page over everything it stands below the bar of that page, also over chat info")
    func pageOverEverything() async throws {
        pages.pushViewController(UIViewController(), animated: false)
        let page = UINavigationController(rootViewController: UIViewController())
        page.modalPresentationStyle = .overFullScreen
        pages.present(page, animated: false)
        try await waitUntil { place.cover === page.view && page.view.window != nil }
        page.view.layoutIfNeeded()
        
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "No signal")
        let spot = try #require(WitlyConnectionNotice.Spot(in: chats))
        let bar = page.navigationBar.convert(page.navigationBar.bounds, to: window)
        #expect(abs(spot.down + window.safeAreaInsets.top - bar.maxY - 8) < 1)
    }
    
    @Test("A page with a bar of its own has it below that, however high it is")
    func ownBar() async throws {
        let page = UIViewController()
        page.modalPresentationStyle = .overFullScreen
        pages.present(page, animated: false)
        try await waitUntil { place.cover === page.view && page.view.window != nil }
        let top = window.safeAreaInsets.top
        // Without any bar it leaves the room of a usual one.
        #expect(try #require(WitlyConnectionNotice.Spot(in: chats)).down == 62)
        
        let bar = WitlyTopBarMark.MarkView(frame: CGRect(x: 0, y: top, width: 300, height: 90))
        page.view.addSubview(bar)
        #expect(try #require(WitlyConnectionNotice.Spot(in: chats)).down == 98)
        bar.isHidden = true
        #expect(try #require(WitlyConnectionNotice.Spot(in: chats)).down == 62)
    }
    
    @Test("A low sheet leaves the message below the bar of the page behind it, and takes it once it is pulled up", arguments: [true, false])
    func lowSheet(isOverPresentedPage: Bool) async throws {
        // A photo or Ask Witly, or else chat info.
        let page = UINavigationController(rootViewController: UIViewController())
        if isOverPresentedPage {
            page.modalPresentationStyle = .overFullScreen
            pages.present(page, animated: false)
            try await waitUntil { place.cover === page.view && page.view.window != nil }
        } else {
            pages.pushViewController(UIViewController(), animated: false)
            try await waitUntil { place.cover === pages.view }
        }
        let behind: UIView? = place.cover
        behind?.layoutIfNeeded()
        let before = try #require(WitlyConnectionNotice.Spot(in: chats))
        
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .pageSheet
        sheet.sheetPresentationController?.detents = [.custom { _ in 200 }]
        // Higher than the bar behind it. A full sheet can start as high as that page, and with a usual bar both places would be the same.
        let bar = WitlyTopBarMark.MarkView(frame: CGRect(x: 0, y: 0, width: 300, height: 90))
        sheet.view.addSubview(bar)
        (isOverPresentedPage ? page : pages).present(sheet, animated: false)
        try await waitUntil { sheet.view.window != nil && top(of: sheet.view) > window.bounds.midY }
        #expect(place.cover === behind)
        #expect(WitlyConnectionNotice.Spot(in: chats) == before)
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "No signal")
        
        sheet.sheetPresentationController?.detents = [.large()]
        try await waitUntil { place.cover === sheet.view }
        let pulledUp = try #require(WitlyConnectionNotice.Spot(in: chats))
        #expect(abs(pulledUp.down + window.safeAreaInsets.top - bar.convert(bar.bounds, to: window).maxY - 8) < 1)
        #expect(pulledUp != before)
    }
    
    @Test("During a call over chat info the message is as Element has it, and is back below the bar after it")
    func callOverChatInfo() async throws {
        pages.pushViewController(UIViewController(), animated: false)
        try await waitUntil { WitlyConnectionNotice.Spot(in: chats) != nil }
        call.fillsScreen = true
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "Offline")
        #expect(WitlyConnectionNotice.Spot(in: chats) == nil)
        call.fillsScreen = false
        #expect(WitlyConnectionNotice.offlineTitle(in: chats) == "No signal")
        #expect(WitlyConnectionNotice.Spot(in: chats) != nil)
    }
    
    // MARK: - While it shows
    
    @Test("Another short message stands at the top as before, and the one about the connection is back in its place after it")
    func anotherMessage() async throws {
        let shown = try await showOverChatInfo()
        shown.show(.init(title: "Copied"))
        try await waitUntil { shown.toast.title == "Copied" && abs(shown.down) < 1 }
        // Longer than between two looks for the bar.
        try await Task.sleep(for: .milliseconds(300))
        #expect(abs(shown.down) < 1)
        
        shown.show(offline)
        try await waitUntil { shown.toast.title == "No signal" && abs(shown.down - shown.lowered) < 1 }
    }
    
    @Test("A call that opens while it shows gives it Element's word and place, and both change back after the call")
    func callWhileItShows() async throws {
        let shown = try await showOverChatInfo()
        call.fillsScreen = true
        try await waitUntil { shown.toast.title == "Offline" && abs(shown.down) < 1 }
        call.fillsScreen = false
        try await waitUntil { shown.toast.title == "No signal" && abs(shown.down - shown.lowered) < 1 }
    }
    
    @Test("Only \"Offline\" changes its word over a chat")
    func words() {
        let id = "io.element.elementx.reachability.notification"
        #expect(WitlyConnectionNotice.worded(.init(id: id, title: "Offline"), isOverChat: true).title == "No signal")
        #expect(WitlyConnectionNotice.worded(.init(id: id, title: "No signal"), isOverChat: false).title == "Offline")
        #expect(WitlyConnectionNotice.worded(.init(id: id, title: "Server unreachable"), isOverChat: true).title == "Server unreachable")
        #expect(WitlyConnectionNotice.worded(.init(title: "Offline"), isOverChat: true).title == "Offline")
    }
    
    // MARK: - The two lines in a chat's top bar
    
    @Test("Both lines grow with the text, the name up to 19, and where not both have room the second one stops first")
    func titleSizes() {
        // Not a fixed height: the lines are taller if the iPhone also has a language such as Thai or Hindi, and less fits then.
        let height = WitlyChatTitleSizes.height(name: .xLarge, line: .xLarge)
        #expect(WitlyChatTitleSizes(for: .large, height: height) == .init(name: .large, line: .large))
        #expect(WitlyChatTitleSizes(for: .xLarge, height: height) == .init(name: .xLarge, line: .xLarge))
        #expect(WitlyChatTitleSizes(for: .xxxLarge, height: height) == .init(name: .xLarge, line: .xLarge))
        let full = WitlyChatTitleSizes.height(name: .xLarge, line: .large)
        #expect(WitlyChatTitleSizes(for: .xLarge, height: full) == .init(name: .xLarge, line: .large))
    }
    
    @Test("They never get smaller than usual or higher than the bar, and don't grow on at the accessibility sizes")
    func titleSizesFit() {
        #expect(WitlyChatTitleSizes(for: .xSmall, height: 50) == .init(name: .large, line: .large))
        #expect(WitlyChatTitleSizes(for: .accessibility5, height: 50) == WitlyChatTitleSizes(for: .xxxLarge, height: 50))
        #expect(WitlyChatTitleSizes(for: .xxxLarge, height: 10) == .init(name: .large, line: .large))
        for height in [44, 50] as [CGFloat] {
            for size in DynamicTypeSize.allCases {
                let sizes = WitlyChatTitleSizes(for: size, height: height)
                #expect(WitlyChatTitleSizes.height(name: sizes.name, line: sizes.line) <= height)
                #expect(sizes.line <= sizes.name)
            }
        }
    }
    
    // MARK: - Helpers
    
    private let offline = UserIndicator(id: "io.element.elementx.reachability.notification", title: "Offline", persistent: true)
    
    private final class Call {
        var fillsScreen = false
    }
    
    /// Stands for the message, and knows where it is.
    private struct Toast: UIViewRepresentable {
        final class ToastView: UIView {
            var title = ""
        }
        
        let title: String
        let view: ToastView
        
        func makeUIView(context: Context) -> ToastView {
            view
        }
        
        func updateUIView(_ uiView: ToastView, context: Context) {
            uiView.title = title
        }
    }
    
    private struct Page: View {
        let indicator: UserIndicator
        let chats: WitlyInboxesOnScreen
        let toast: Toast.ToastView
        
        var body: some View {
            WitlyConnectionNoticeView(indicator: indicator, in: chats) { Toast(title: $0.title, view: toast).frame(width: 100, height: 40) }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
    
    /// A message in a window over the app, as Element shows it.
    private final class Shown {
        let toast = Toast.ToastView()
        /// Where it stands below the bar.
        let lowered: CGFloat
        private let chats: WitlyInboxesOnScreen
        private let window: UIWindow
        private let page: UIHostingController<Page>
        
        /// How far it is from where Element has it.
        var down: CGFloat {
            toast.convert(toast.bounds, to: window).minY - window.safeAreaInsets.top
        }
        
        init(_ indicator: UserIndicator, in chats: WitlyInboxesOnScreen, lowered: CGFloat, scene: UIWindowScene) {
            self.chats = chats
            self.lowered = lowered
            page = .init(rootView: Page(indicator: indicator, chats: chats, toast: toast))
            window = UIWindow(windowScene: scene)
            window.windowLevel = .statusBar
            window.rootViewController = page
            window.isHidden = false
        }
        
        func show(_ indicator: UserIndicator) {
            page.rootView = Page(indicator: indicator, chats: chats, toast: toast)
        }
    }
    
    private func showOverChatInfo() async throws -> Shown {
        chats.isOffline = true
        pages.pushViewController(UIViewController(), animated: false)
        try await waitUntil { !chats.isShown.value && WitlyConnectionNotice.Spot(in: chats) != nil }
        pages.view.layoutIfNeeded()
        let lowered = try #require(WitlyConnectionNotice.Spot(in: chats)).down
        #expect(lowered > 40)
        let shown = try Shown(offline, in: chats, lowered: lowered, scene: #require(window.windowScene))
        try await waitUntil { shown.toast.window != nil && shown.toast.title == "No signal" && abs(shown.down - lowered) < 1 }
        return shown
    }
    
    private func top(of view: UIView) -> CGFloat {
        view.convert(view.bounds, to: window).minY
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

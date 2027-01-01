//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Wherever a finger pulls at the Make sheet something has to scroll, or it pulls at the sheet itself, which stopped the app on an iPhone SE
/// with iOS 27.3. What the pull does there is in `WitlySheetHeightUITests`.
struct WitlyMakeFrameTests {
    private let window: UIWindow
    /// The top of the sheet, below the status bar.
    private let sheet = UIView()
    private let head = UIView()
    private let foot = UIView()
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
    }
    
    @Test("A finger finds something that scrolls and bounces everywhere, also on the title and on the foot", arguments: [100, 1500] as [CGFloat])
    func everywhere(contentHeight: CGFloat) async throws {
        defer { window.isHidden = true }
        try await show(contentHeight: contentHeight)
        for y in stride(from: frame(of: head).minY + 2, to: frame(of: foot).maxY, by: 8) {
            let scrollView = scrollView(around: window.hitTest(.init(x: window.bounds.midX, y: y), with: nil))
            #expect(scrollView?.isScrollEnabled == true, "at \(y)")
            #expect(scrollView?.alwaysBounceVertical == true, "at \(y)")
        }
    }
    
    @Test("The title and the foot stay where they are while a finger pulls at them")
    func stays() async throws {
        defer { window.isHidden = true }
        try await show(contentHeight: 1500)
        // Before any pull they are at the edges of the sheet, so nothing holds them in a wrong place.
        #expect(abs(frame(of: head).minY - frame(of: sheet).minY) < 1)
        #expect(abs(frame(of: foot).maxY - (frame(of: sheet).maxY - 24)) < 1)
        for part in [head, foot] {
            let before = frame(of: part)
            let scrollView = try #require(scrollView(around: part))
            #expect(abs(scrollView.bounds.height - scrollView.contentSize.height) < 1)
            scrollView.contentOffset.y = 40
            // Only what isn't held in its place moves, and at once.
            try await Task.sleep(for: .milliseconds(200))
            #expect(scrollView.contentOffset.y == 40)
            #expect(abs(frame(of: part).minY - before.minY) < 1)
        }
    }
    
    @Test("The sheet is as high as all of it")
    func height() async throws {
        defer { window.isHidden = true }
        let heights = Heights()
        try await show(contentHeight: 100) { heights.last = $0 }
        // With the 8 above and the 24 below the foot. iOS adds the room of the home indicator itself.
        try await waitUntil { abs(heights.last - (54 + 100 + 8 + 60 + 24 - 34)) < 1 }
    }
    
    @Test("The page is a new one once the typing ends, and never when it begins, as the field would lose the focus")
    func newAfterTyping() {
        let turns = WitlyMakeTurns()
        let counts = [false, true, true, false, false, true, false].map { turns.count(isEditing: $0, isNewAfterTyping: true) }
        #expect(counts == [0, 0, 0, 1, 1, 1, 2])
    }
    
    @Test("The page stays where the sheet has all of the height, and with VoiceOver or a hardware keyboard, also if that is switched on or off later")
    func sameAfterTyping() {
        let turns = WitlyMakeTurns()
        let counts = [true, false, true, false].map { turns.count(isEditing: $0, isNewAfterTyping: false) }
        #expect(counts == [0, 0, 0, 0])
        #expect(turns.count(isEditing: false, isNewAfterTyping: true) == 0)
    }
    
    @Test("What is on the page is made anew once the typing ends, and the height it asks for never falls below that of its parts")
    func newPage() async throws {
        defer { window.isHidden = true }
        let made = Made()
        let heights = Heights()
        func page(isEditing: Bool, hasKeyboard: Bool = true) -> some View {
            WitlyMakeFrame(isEditing: isEditing, hasKeyboard: hasKeyboard) { heights.all.append($0) } head: {
                Color.red.frame(height: 54)
            } content: {
                Counted(made: made).frame(height: 100)
            } foot: {
                Color.red.frame(height: 60)
            }
            .environment(\.witlyMakeRoom, .init())
            .environment(\.verticalSizeClass, .regular)
            .dynamicTypeSize(.large)
        }
        let host = UIHostingController(rootView: page(isEditing: false))
        try await place(host)
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 24 - 34)) < 1 } == true }
        #expect(made.count == 1)
        host.rootView = page(isEditing: true)
        // The 24 below the foot are 10 then, and the home indicator has no room.
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 10)) < 1 } == true }
        #expect(made.count == 1)
        heights.all = []
        host.rootView = page(isEditing: false)
        try await waitUntil { made.count == 2 }
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 24 - 34)) < 1 } == true }
        #expect(heights.all.allSatisfy { $0 > 190 })
        
        // With a hardware keyboard it stays, so that Tab goes on from where it is.
        host.rootView = page(isEditing: true, hasKeyboard: false)
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 10)) < 1 } == true }
        host.rootView = page(isEditing: false, hasKeyboard: false)
        try await waitUntil { heights.all.last.map { abs($0 - (54 + 100 + 8 + 60 + 24 - 34)) < 1 } == true }
        #expect(made.count == 2)
    }
    
    @Test("The height it starts with leaves out the room of the home indicator too, or the sheet is too high should it stay at that",
          arguments: [0, 34] as [CGFloat])
    func startHeight(bottomInset: CGFloat) {
        #expect(WitlyMakeSheet.startHeight(in: .init(bottomInset: bottomInset)) + bottomInset == 497)
    }
    
    // MARK: - Helpers
    
    private final class Heights {
        var last: CGFloat = 0
        var all: [CGFloat] = []
    }
    
    private final class Made {
        var count = 0
    }
    
    /// Counts how often it is made.
    private struct Counted: UIViewRepresentable {
        let made: Made
        
        func makeUIView(context: Context) -> UIView {
            made.count += 1
            return UIView()
        }
        
        func updateUIView(_ uiView: UIView, context: Context) { }
    }
    
    private struct Part: UIViewRepresentable {
        let view: UIView
        
        func makeUIView(context: Context) -> UIView {
            view
        }
        
        func updateUIView(_ uiView: UIView, context: Context) { }
    }
    
    private func show(contentHeight: CGFloat, onHeight: @escaping (CGFloat) -> Void = { _ in }) async throws {
        let page = WitlyMakeFrame(onHeight: onHeight) {
            Part(view: head).frame(height: 54)
        } content: {
            Color.red.frame(height: contentHeight)
        } foot: {
            Part(view: foot).frame(height: 60)
        }
        .environment(\.witlyMakeRoom, .init())
        .environment(\.verticalSizeClass, .regular)
        .dynamicTypeSize(.large)
        try await place(UIHostingController(rootView: page))
        try await waitUntil { head.window != nil && foot.window != nil && frame(of: head).height == 54 && frame(of: foot).height == 60 }
    }
    
    private func place(_ host: UIViewController) async throws {
        let behind = UIViewController()
        window.rootViewController = behind
        window.isHidden = false
        try await waitUntil { window.safeAreaInsets.top > 0 }
        // As a sheet, which starts below the status bar. In a page over all of the window the scroll view of the title would also take the room
        // behind the status bar, 62 on an iPhone 17. No user sees that: the Make sheet is never such a page while its title stays in its place.
        sheet.frame = behind.view.bounds.inset(by: .init(top: window.safeAreaInsets.top, left: 0, bottom: 0, right: 0))
        behind.view.addSubview(sheet)
        behind.addChild(host)
        host.view.frame = sheet.bounds
        sheet.addSubview(host.view)
        host.didMove(toParent: behind)
        try await waitUntil { host.view.safeAreaInsets.top == 0 }
    }
    
    private func frame(of view: UIView) -> CGRect {
        view.convert(view.bounds, to: window)
    }
    
    private func scrollView(around view: UIView?) -> UIScrollView? {
        var around = view
        while let view = around, !(view is UIScrollView) {
            around = view.superview
        }
        return around as? UIScrollView
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

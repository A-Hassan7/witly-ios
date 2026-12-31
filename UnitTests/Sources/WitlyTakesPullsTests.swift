//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// What stays where it is in a sheet of full height has to take a finger that pulls at it, or that pulls at the sheet itself. On an iPhone SE
/// with iOS 27.3 this stopped the app. What a pull does there is in `WitlySheetHeightUITests`.
struct WitlyTakesPullsTests {
    private let window: UIWindow
    /// The top of the sheet, below the status bar.
    private let sheet = UIView()
    private let part = UIView()
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
    }
    
    @Test("What stays is as high as before, and scrolls only while the sheet has its full height", arguments: [true, false])
    func height(isFull: Bool) async throws {
        defer { window.isHidden = true }
        try await show(VStack(spacing: 0) {
            Part(view: part).frame(height: 54).witlyTakesPulls(isFull)
            Color.red
        })
        try await waitUntil { frame(of: part).height == 54 }
        #expect(abs(frame(of: part).minY - frame(of: sheet).minY) < 1)
        let scrollView = try #require(scrollView(around: part))
        #expect(abs(scrollView.bounds.height - 54) < 1)
        #expect(scrollView.isScrollEnabled == isFull)
        #expect(scrollView.alwaysBounceVertical)
    }
    
    @Test("A page on which nothing scrolls fills the sheet, takes a pull and stays where it is")
    func page() async throws {
        defer { window.isHidden = true }
        try await show(Part(view: part).witlyPageTakesPulls())
        let room = frame(of: sheet).height - window.safeAreaInsets.bottom
        try await waitUntil { abs(frame(of: part).height - room) < 1 }
        let before = frame(of: part)
        #expect(abs(before.minY - frame(of: sheet).minY) < 1)
        let scrollView = try #require(scrollView(around: part))
        #expect(scrollView.isScrollEnabled)
        #expect(scrollView.alwaysBounceVertical)
        scrollView.contentOffset.y = 40
        // Only what isn't held in its place moves, and at once.
        try await Task.sleep(for: .milliseconds(200))
        #expect(scrollView.contentOffset.y == 40)
        #expect(abs(frame(of: part).minY - before.minY) < 1)
    }
    
    @Test("On popular memes and GIFs a finger finds something that scrolls and bounces everywhere, also on the field")
    func popular() async throws {
        defer { window.isHidden = true }
        // With this text the sheet only has its full height, on every iPhone.
        try await show(WitlyPopularSheet(assistant: .preview(), roomID: nil).dynamicTypeSize(.xxxLarge))
        // The field, and the results below it.
        try await waitUntil { scrollViews(in: window).count { $0.isScrollEnabled && $0.bounds.height > 0 } >= 2 }
        let area = frame(of: sheet)
        for y in stride(from: area.minY + 2, to: area.maxY - window.safeAreaInsets.bottom, by: 8) {
            let scrollView = scrollView(around: window.hitTest(.init(x: area.midX, y: y), with: nil))
            #expect(scrollView?.isScrollEnabled == true, "at \(y)")
            #expect(scrollView?.alwaysBounceVertical == true, "at \(y)")
        }
    }
    
    // MARK: - Helpers
    
    private struct Part: UIViewRepresentable {
        let view: UIView
        
        func makeUIView(context: Context) -> UIView {
            view
        }
        
        func updateUIView(_ uiView: UIView, context: Context) { }
    }
    
    private func show(_ page: some View) async throws {
        let host = UIHostingController(rootView: page)
        let behind = UIViewController()
        window.rootViewController = behind
        window.isHidden = false
        try await waitUntil { window.safeAreaInsets.top > 0 }
        // Below the status bar, as a sheet is. At the very top a scroll view would also take the room behind it.
        sheet.frame = behind.view.bounds.inset(by: .init(top: window.safeAreaInsets.top, left: 0, bottom: 0, right: 0))
        behind.view.addSubview(sheet)
        behind.addChild(host)
        host.view.frame = sheet.bounds
        sheet.addSubview(host.view)
        host.didMove(toParent: behind)
        try await waitUntil { host.view.safeAreaInsets.top == 0 && host.view.window != nil }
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
    
    private func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { [$0 as? UIScrollView].compactMap(\.self) + scrollViews(in: $0) }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

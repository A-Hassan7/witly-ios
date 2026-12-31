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
    
    // MARK: - Helpers
    
    private final class Heights {
        var last: CGFloat = 0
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
        window.rootViewController = UIHostingController(rootView: page)
        window.isHidden = false
        try await waitUntil { head.window != nil && foot.window != nil && frame(of: head).height == 54 && frame(of: foot).height == 60 }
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

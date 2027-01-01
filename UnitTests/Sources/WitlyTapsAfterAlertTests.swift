//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The second of two quick taps on a button of an alert must not press what lies below. Two real taps are in `WitlyBlockUITests`.
struct WitlyTapsAfterAlertTests {
    private let window: UIWindow
    private let page = UIViewController()
    private let taps = WitlyTapsAfterAlert()
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.rootViewController = page
        window.isHidden = false
    }
    
    @Test("Once the alert has gone, the page takes no tap for a moment")
    func alert() async throws {
        defer { window.isHidden = true }
        let alert = UIAlertController(title: "Block?", message: nil, preferredStyle: .alert)
        alert.addAction(.init(title: "Block", style: .destructive))
        await withCheckedContinuation { done in
            page.present(alert, animated: false) { done.resume() }
        }
        taps.touched(alert.view)
        let inAlert = alert.view.convert(CGPoint(x: alert.view.bounds.midX, y: alert.view.bounds.midY), to: window)
        #expect(!isStopped(at: inAlert), "Its own buttons still work")
        
        await withCheckedContinuation { done in
            alert.dismiss(animated: false) { done.resume() }
        }
        #expect(isStopped(at: inAlert))
        let start = ContinuousClock.now
        taps.lifted()
        for _ in 0..<300 where isStopped(at: inAlert) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!isStopped(at: inAlert))
        #expect(start.duration(to: .now) >= WitlyTapsAfterAlert.stay)
    }
    
    @Test("A tap on the page itself stops nothing")
    func onThePage() {
        defer { window.isHidden = true }
        taps.touched(page.view)
        #expect(!isStopped(at: .init(x: window.bounds.midX, y: window.bounds.midY)))
    }
    
    private func isStopped(at point: CGPoint) -> Bool {
        window.hitTest(point, with: nil) is WitlyTapStopView
    }
}

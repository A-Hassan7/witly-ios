//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Without a connection "No signal" in Chats keeps Element's "Offline" away, so it must only do that while it can be seen.
@MainActor
struct WitlyInboxesOnScreenTests {
    private let inboxes = WitlyInboxesOnScreen(pause: .milliseconds(20))
    private let window: UIWindow
    private let column = UIView()
    
    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.isHidden = false
        column.frame = CGRect(x: 0, y: 0, width: 300, height: 400)
        window.addSubview(column)
    }
    
    @Test
    func aColumnThatIsHiddenDoesNotCount() async throws {
        inboxes.update(UUID(), at: addInbox(to: column), isOffline: true)
        #expect(inboxes.isShown.value)
        try await settle()
        #expect(inboxes.isShown.value)
        
        column.frame.origin.x = -300
        try await waitUntil(isShown: false)
        column.frame.origin.x = 0
        try await waitUntil(isShown: true)
        
        column.isHidden = true
        try await waitUntil(isShown: false)
        column.isHidden = false
        try await waitUntil(isShown: true)
        
        column.removeFromSuperview()
        try await waitUntil(isShown: false)
    }
    
    /// As when a phone is turned to its side and its list is hidden: SwiftUI says that the new inbox appeared.
    @Test
    func aHiddenInboxThatTakesTheOldOnesPlaceDoesNotCount() async throws {
        let old = UUID()
        inboxes.update(old, at: addInbox(to: window), isOffline: true)
        
        column.frame.origin.x = -300
        inboxes.update(UUID(), at: addInbox(to: column), isOffline: true)
        inboxes.remove(old)
        try await waitUntil(isShown: false)
    }
    
    /// The old one may go last, and doesn't speak for the new one.
    @Test
    func anInboxThatTakesTheOldOnesPlaceCounts() async throws {
        let old = UUID()
        inboxes.update(old, at: addInbox(to: column), isOffline: true)
        inboxes.update(UUID(), at: addInbox(to: window), isOffline: true)
        inboxes.remove(old)
        try await settle()
        #expect(inboxes.isShown.value)
    }
    
    /// Nobody looks while there is a connection, so losing it has to look at once.
    @Test
    func losingTheConnectionLooksAtOnce() async throws {
        let id = UUID()
        let place = addInbox(to: column)
        inboxes.update(id, at: place, isOffline: false)
        column.frame.origin.x = -300
        try await settle()
        #expect(inboxes.isShown.value)
        
        inboxes.update(id, at: place, isOffline: true)
        #expect(!inboxes.isShown.value)
    }
    
    // MARK: - Helpers
    
    private func addInbox(to parent: UIView) -> WitlyInboxPlace {
        let view = InboxView(frame: parent.bounds)
        parent.addSubview(view)
        view.place.view = view
        return view.place
    }
    
    /// Longer than an inbox that has just appeared counts in any case.
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(100))
    }
    
    private func waitUntil(isShown: Bool) async throws {
        for _ in 0..<200 where inboxes.isShown.value != isShown {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(inboxes.isShown.value == isShown)
    }
}

/// Keeps its place, as the state of the inbox does.
private final class InboxView: UIView {
    let place = WitlyInboxPlace()
}

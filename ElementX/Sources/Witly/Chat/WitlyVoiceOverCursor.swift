//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// Puts VoiceOver's cursor on a message that the list went to. The message's own row does it, with SwiftUI's focus.
///
/// A notification with the cell, as Element does it, isn't taken: the cursor stays on the back button while the chat opens.
///
/// On a page that has just come in VoiceOver first puts the cursor on a place of its own, most often "Back", about 0.1 s after the page is there,
/// and that overrules whatever was asked for before. So the row is asked only after that, and once more if the cursor doesn't come.
///
/// The element that the cursor is on has to stay until the cursor has left it (`onEnd`). Otherwise VoiceOver asks the list for its first element,
/// which takes the list to its newest messages.
@Observable
final class WitlyVoiceOverCursor {
    nonisolated struct Request: Equatable {
        let eventID: String
        /// The same message can be asked for again.
        private let id = UUID()
        
        init(eventID: String) {
            self.eventID = eventID
        }
    }
    
    /// Until the row has taken it, so that a row that comes in later doesn't take the cursor.
    private(set) var request: Request?
    
    /// Whether nothing moves the page or is over it. The list sets it.
    @ObservationIgnored var isPageClear: () -> Bool = { true }
    /// Whether the cursor is on that message, and no longer on the element that it was on before. The list sets it.
    @ObservationIgnored var isOnMessage: (_ eventID: String, _ before: NSObject?) -> Bool = { _, _ in false }
    /// The cursor is there, or nobody asks for it any longer. The list sets it. Not called if another message is asked for meanwhile.
    @ObservationIgnored var onEnd: () -> Void = { }
    /// Only tests set it: a row was asked.
    @ObservationIgnored var onTaken: (String) -> Void = { _ in }
    /// How long VoiceOver has for its own first place on a page that has come in. Only tests change it.
    @ObservationIgnored var timeForFirstPlace = Duration.seconds(2)
    
    /// Nil while the page isn't there.
    @ObservationIgnored private var pageCameAt: ContinuousClock.Instant?
    @ObservationIgnored private var lastPlacedAt: ContinuousClock.Instant?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    init() {
        NotificationCenter.default.publisher(for: UIAccessibility.elementFocusedNotification)
            .filter { $0.userInfo?[UIAccessibility.focusedElementUserInfoKey] != nil }
            .sink { [weak self] _ in self?.lastPlacedAt = .now }
            .store(in: &cancellables)
    }
    
    /// The row has to be on the page.
    func move(to eventID: String) {
        task?.cancel()
        task = Task { [weak self] in
            await self?.bringCursor(to: eventID)
            guard !Task.isCancelled else { return }
            self?.request = nil
            self?.onEnd()
        }
    }
    
    func pageCame() {
        pageCameAt = .now
    }
    
    func pageGoes() {
        pageCameAt = nil
        task?.cancel()
        request = nil
        onEnd()
    }
    
    /// What the cursor is on.
    static var element: NSObject? {
        UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject
    }
    
    fileprivate func take(_ request: Request) {
        self.request = nil
        onTaken(request.eventID)
    }
    
    // MARK: - Private
    
    private static let step = Duration.milliseconds(100)
    
    private func bringCursor(to eventID: String) async {
        guard await waitForPage() else { return }
        let before = Self.element
        for _ in 1...2 {
            // Somebody who has started to write keeps the cursor.
            guard !(Self.element is UITextInput) else { return }
            request = .init(eventID: eventID)
            // VoiceOver can take most of a second.
            for _ in 1...15 {
                try? await Task.sleep(for: Self.step)
                if Task.isCancelled || isOnMessage(eventID, before) { return }
            }
        }
    }
    
    /// False if the page doesn't come, or something stays over it. A page that has been there for a while needs no waiting.
    private func waitForPage() async -> Bool {
        for _ in 1...100 {
            if pageCameAt != nil, !isPageClear() {
                // It comes once what is over it has gone.
                pageCameAt = .now
            } else if let pageCameAt, hasFirstPlace(since: pageCameAt) {
                return true
            }
            try? await Task.sleep(for: Self.step)
            if Task.isCancelled { return false }
        }
        return false
    }
    
    /// VoiceOver has put its cursor somewhere on the page and left it there for half a second, or it has had its time.
    private func hasFirstPlace(since pageCameAt: ContinuousClock.Instant) -> Bool {
        if pageCameAt.duration(to: .now) >= timeForFirstPlace {
            return true
        }
        guard let lastPlacedAt, lastPlacedAt > pageCameAt else { return false }
        return lastPlacedAt.duration(to: .now) >= .milliseconds(500)
    }
}

extension EnvironmentValues {
    /// The one of the list that the row is in.
    @Entry var witlyVoiceOverCursor: WitlyVoiceOverCursor?
}

extension View {
    /// Goes on the element that VoiceOver reads the message as.
    func witlyTakesVoiceOverCursor(_ eventID: String?) -> some View {
        modifier(WitlyVoiceOverCursorModifier(eventID: eventID))
    }
}

private struct WitlyVoiceOverCursorModifier: ViewModifier {
    let eventID: String?
    @Environment(\.witlyVoiceOverCursor) private var cursor
    @AccessibilityFocusState private var isFocused: Bool
    
    func body(content: Content) -> some View {
        content
            .accessibilityFocused($isFocused)
            .onChange(of: cursor?.request) { _, request in
                // In an open group two rows can have the same event. The first one takes it.
                guard let cursor, let request, request.eventID == eventID, cursor.request == request else { return }
                cursor.take(request)
                if isFocused {
                    // Asked before, and VoiceOver didn't come. Without a change it wouldn't hear of it again.
                    isFocused = false
                    Task { isFocused = true }
                } else {
                    isFocused = true
                }
            }
    }
}

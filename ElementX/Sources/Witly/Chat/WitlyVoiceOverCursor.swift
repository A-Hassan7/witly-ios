//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Puts VoiceOver's cursor on a message that the list went to. The message's own row does it, with SwiftUI's focus.
///
/// A notification with the cell, as Element does it, isn't taken: the cursor stays on the back button while the chat opens, and after the arrow up,
/// which goes with the cursor on it, VoiceOver takes the list to its newest messages.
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
    /// Only tests set it.
    @ObservationIgnored var onTaken: (String) -> Void = { _ in }
    
    /// The row has to be on the page.
    func move(to eventID: String) {
        request = .init(eventID: eventID)
    }
    
    fileprivate func take(_ request: Request) {
        self.request = nil
        onTaken(request.eventID)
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
                guard let cursor, let request, request.eventID == eventID else { return }
                isFocused = true
                cursor.take(request)
            }
    }
}

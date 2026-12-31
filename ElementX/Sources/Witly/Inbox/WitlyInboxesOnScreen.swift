//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// Knows whether an inbox can really be seen, so that either its "No signal" or Element's "Offline" shows, never neither. An open
/// chat with the new top bar says "No signal" too, and counts like an inbox (`WitlyChatPlace`).
///
/// `onAppear` and `onDisappear` don't tell: on its side, a large phone may hide the list next to a chat, and SwiftUI still
/// counts the inbox in it as shown.
final class WitlyInboxesOnScreen {
    private struct Inbox {
        weak var place: WitlyInboxPlace?
        let appeared: ContinuousClock.Instant
    }
    
    let isShown = CurrentValueSubject<Bool, Never>(false)
    /// Not told by the inbox: SwiftUI may put off what a hidden one hears.
    var isOffline = false {
        didSet {
            if isOffline != oldValue {
                look()
            }
        }
    }
    
    private let pause: Duration
    private var inboxes: [UUID: Inbox] = [:]
    /// Only runs without a connection. Nothing tells when a column is hidden or comes back.
    private var looking: Task<Void, Never>?
    
    /// - Parameter pause: between two looks, and how long an inbox that has just appeared counts as seen. It may still be moving in.
    init(pause: Duration = .milliseconds(500)) {
        self.pause = pause
    }
    
    /// How far the top bar of an open chat reaches below the edge at which messages over the app start. 0 while none can be seen.
    var chatBarHeight: CGFloat {
        inboxes.values.compactMap { ($0.place as? WitlyChatPlace)?.barHeight }.max() ?? 0
    }
    
    /// Nothing covers this inbox, as far as it knows.
    func add(_ id: UUID, at place: WitlyInboxPlace) {
        inboxes[id] = .init(place: place, appeared: inboxes[id]?.appeared ?? .now)
        look()
    }
    
    /// This inbox disappeared, or something covers it.
    func remove(_ id: UUID) {
        inboxes[id] = nil
        look()
    }
    
    private func look() {
        inboxes = inboxes.filter { $0.value.place != nil }
        let isShownNow = inboxes.values.contains { $0.appeared.duration(to: .now) < pause || $0.place?.isSeen == true }
        if isShownNow != isShown.value {
            isShown.send(isShownNow)
        }
        
        if !isOffline || inboxes.isEmpty {
            looking?.cancel()
            looking = nil
        } else if looking == nil {
            looking = Task { [weak self, pause] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: pause)
                    guard !Task.isCancelled, let self else { return }
                    look()
                }
            }
        }
    }
}

/// Where an inbox is in the window.
class WitlyInboxPlace {
    weak var view: UIView?
    
    /// Whether at least half of its width is on the screen.
    var isSeen: Bool {
        guard let view, let window = view.window else { return false }
        var seen = view.convert(view.bounds, to: window)
        let width = seen.width
        var next: UIView? = view
        while let current = next {
            if current.isHidden || current.alpha < 0.01 {
                return false
            }
            if current.clipsToBounds || current === window {
                seen = seen.intersection(current.convert(current.bounds, to: window))
            }
            next = current.superview
        }
        return !seen.isEmpty && seen.width >= width / 2
    }
}

/// Goes behind the inbox, and is as large.
struct WitlyInboxPlaceView: UIViewRepresentable {
    let place: WitlyInboxPlace
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        place.view = uiView
    }
}

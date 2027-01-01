//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import os
import SwiftUI

/// Not for merging. A log of what VoiceOver does on a made-up chat, with the app's own way to put its cursor on a message. It changes nothing.
/// Only on made-up data, with `WITLY_VOICEOVER=app`. The log: `log stream --level debug --predicate 'category == "votrial"'`.
final class WitlyVoiceOverTrial {
    /// Nil without the setting.
    static let current: WitlyVoiceOverTrial? = {
        guard ProcessInfo.showsWitlyMadeUp, let name = ProcessInfo.witlySetting("WITLY_VOICEOVER") else { return nil }
        guard name == "app" else { fatalError("There is no way \(name)") }
        return .init()
    }()
    
    /// With `WITLY_ARROW=0` the arrow up goes at once, as before, to see whether that is what moves the list.
    let keepsArrow = ProcessInfo.witlySetting("WITLY_ARROW") != "0"
    private let logger = Logger(subsystem: "witly", category: "votrial")
    private let start = Date()
    private weak var table: UITableView?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var lastFocus = ""
    private var lastOffset: CGFloat = 0
    private var stacksLeft = 30
    
    private init() {
        log("way app, VoiceOver \(UIAccessibility.isVoiceOverRunning), keeps the arrow \(keepsArrow)")
        NotificationCenter.default.publisher(for: UIAccessibility.elementFocusedNotification)
            .sink { [weak self] notification in
                guard let self else { return }
                let element = notification.userInfo?[UIAccessibility.focusedElementUserInfoKey]
                log("NOTIFIED \(describe(element))")
            }
            .store(in: &cancellables)
        // Ten times a second: where the cursor is, whether VoiceOver has said so or not.
        timer = .scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let focus = self.describe(UIAccessibility.focusedElement(using: .notificationVoiceOver))
                if focus != self.lastFocus {
                    self.lastFocus = focus
                    self.log("CURSOR \(focus)")
                }
            }
        }
    }
    
    func watch(_ table: UITableView) {
        self.table = table
    }
    
    /// Once a page or sheet has come in, or is gone.
    func page(_ kind: TimelineKind, isThere: Bool) {
        log("\(kind == .pinned ? "the sheet with the pins" : "the chat") \(isThere ? "is there" : "is gone")")
    }
    
    /// For a big step also who made it.
    func scrolled() {
        guard let table else { return }
        let offset = table.contentOffset.y
        let step = abs(offset - lastOffset)
        lastOffset = offset
        guard step > 0 else { return }
        log("offset \(offset) height \(table.contentSize.height)")
        guard step > 60, stacksLeft > 0, UIAccessibility.isVoiceOverRunning else { return }
        stacksLeft -= 1
        for frame in Thread.callStackSymbols.dropFirst(2).prefix(30) {
            log("  by \(frame)")
        }
    }
    
    func taken(_ eventID: String) {
        log("asked for \(eventID), by its row")
    }
    
    // MARK: - Private
    
    /// The words are made up.
    private func describe(_ element: Any?) -> String {
        guard let element = element as? NSObject else { return "nothing" }
        let label = element is UITableViewCell ? "" : element.accessibilityLabel ?? ""
        return "\(type(of: element)) \(ObjectIdentifier(element).hashValue) '\(label)' \(element.accessibilityFrame)"
    }
    
    func log(_ words: String) {
        let time = String(format: "%.3f", Date().timeIntervalSince(start))
        logger.notice("\(time, privacy: .public) \(words, privacy: .public)")
    }
}

extension View {
    /// The list of pinned messages goes to the message by itself, as with "Message actions" and "View in timeline".
    @ViewBuilder
    func witlyTrialOpensInChat(_ itemID: TimelineItemIdentifier, in context: TimelineViewModel.Context) -> some View {
        if WitlyVoiceOverTrial.current != nil, context.viewState.timelineKind == .pinned {
            task {
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled else { return }
                WitlyVoiceOverTrial.current?.log("the sheet goes to the song")
                context.send(viewAction: .handleTimelineItemMenuAction(itemID: itemID, action: .viewInRoomTimeline))
            }
        } else {
            self
        }
    }
}
#endif

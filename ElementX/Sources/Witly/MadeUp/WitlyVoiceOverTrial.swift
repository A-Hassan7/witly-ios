//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import os
import SwiftUI

/// Not for merging. Several ways to put VoiceOver's cursor on the message that a chat went to, side by side, with a log of what VoiceOver does.
/// Only on made-up data, with `WITLY_VOICEOVER=<way>`. With `WITLY_JUMP=before` the list jumps as before 405 and 413. The log: `log stream --level debug --predicate 'category == "votrial"'`.
final class WitlyVoiceOverTrial: ObservableObject {
    enum Way: String {
        /// Asks for nothing.
        case none
        /// As in the app today: `.layoutChanged` with the cell.
        case cell
        /// `.layoutChanged` with the element inside the cell.
        case element
        /// `.screenChanged` with the element inside the cell.
        case screen
        /// As `element`, once the list has been at rest for 0.3 seconds.
        case rest
        /// As `element`, and again every 0.4 seconds until the cursor is there, ten times at most.
        case again
        /// `AccessibilityFocusState` in the row.
        case state
        /// As `element`, and the arrow up never goes.
        case arrow
        /// As `element`, and VoiceOver doesn't see the empty row for who is typing, which is the first of the list.
        case typing
    }
    
    /// Nil without the setting.
    static let current: WitlyVoiceOverTrial? = {
        guard ProcessInfo.showsWitlyMadeUp, let name = ProcessInfo.witlySetting("WITLY_VOICEOVER") else { return nil }
        guard let way = Way(rawValue: name) else { fatalError("There is no way \(name)") }
        return .init(way: way)
    }()
    
    let way: Way
    /// A message is put in place one turn after its rows, and the arrow up moves the line to the middle and asks for no cursor.
    let jumpsAsBefore = ProcessInfo.witlySetting("WITLY_JUMP") == "before"
    /// For `state`: the message that should have the cursor.
    @Published private(set) var focusedEventID: String?
    
    private let logger = Logger(subsystem: "witly", category: "votrial")
    private let start = Date()
    private weak var table: UITableView?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var lastFocus = ""
    private var lastOffset: CGFloat = 0
    private var stacksLeft = 30
    
    private init(way: Way) {
        self.way = way
        log("way \(way.rawValue), jump \(jumpsAsBefore ? "before" : "now"), VoiceOver \(UIAccessibility.isVoiceOverRunning)")
        NotificationCenter.default.publisher(for: UIAccessibility.elementFocusedNotification)
            .sink { [weak self] notification in
                guard let self else { return }
                let element = notification.userInfo?[UIAccessibility.focusedElementUserInfoKey]
                log("NOTIFIED \(describe(element))")
            }
            .store(in: &cancellables)
    }
    
    /// Ten times a second: where the cursor is, whether VoiceOver has said so or not.
    func watch(_ table: UITableView) {
        self.table = table
        timer?.invalidate()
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
    
    func putCursor(on cell: UITableViewCell) {
        guard let eventID = (cell as? TimelineItemCell)?.item?.identifier.eventID else { return }
        log("asked for \(eventID), cell \(describe(cell)), element \(describe(element(in: cell)))")
        switch way {
        case .none:
            break
        case .cell:
            UIAccessibility.post(notification: .layoutChanged, argument: cell)
        case .element, .arrow, .typing:
            UIAccessibility.post(notification: .layoutChanged, argument: element(in: cell) ?? cell)
        case .screen:
            UIAccessibility.post(notification: .screenChanged, argument: element(in: cell) ?? cell)
        case .rest:
            Task { await askAtRest(eventID) }
        case .again:
            Task { await askAgain(eventID) }
        case .state:
            focusedEventID = eventID
        }
    }
    
    // MARK: - Private
    
    private func askAtRest(_ eventID: String) async {
        var last = CGPoint.zero
        var quiet = 0
        for _ in 0..<60 where quiet < 6 {
            try? await Task.sleep(for: .milliseconds(50))
            guard let table else { return }
            let now = CGPoint(x: table.contentSize.height, y: table.contentOffset.y)
            quiet = now == last ? quiet + 1 : 0
            last = now
        }
        ask(eventID)
    }
    
    private func askAgain(_ eventID: String) async {
        for _ in 0..<10 {
            guard let cell = cell(of: eventID) else {
                log("\(eventID) isn't on the page any more")
                return
            }
            if let element = element(in: cell), let focused = UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject,
               focused === element || focused.accessibilityLabel == element.accessibilityLabel {
                log("the cursor is on \(eventID)")
                return
            }
            ask(eventID)
            try? await Task.sleep(for: .milliseconds(400))
        }
    }
    
    private func ask(_ eventID: String) {
        guard let cell = cell(of: eventID) else { return log("\(eventID) isn't on the page any more") }
        let element = element(in: cell)
        log("asks for \(describe(element))")
        UIAccessibility.post(notification: .layoutChanged, argument: element ?? cell)
    }
    
    /// Looked up anew each time, as the list may have given the message another cell.
    private func cell(of eventID: String) -> UITableViewCell? {
        table?.visibleCells.first { ($0 as? TimelineItemCell)?.item?.identifier.eventID == eventID }
    }
    
    private func element(in cell: UITableViewCell) -> NSObject? {
        firstElement(in: cell.contentView, depth: 0)
    }
    
    private func firstElement(in object: NSObject, depth: Int) -> NSObject? {
        guard depth < 15 else { return nil }
        if object.isAccessibilityElement {
            return object
        }
        let view = object as? UIView
        guard view?.isHidden != true, !object.accessibilityElementsHidden else { return nil }
        var children = (object.accessibilityElements ?? []).compactMap { $0 as? NSObject }
        if children.isEmpty {
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                children = (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
            }
        }
        children += view?.subviews ?? []
        return children.lazy.compactMap { self.firstElement(in: $0, depth: depth + 1) }.first
    }
    
    /// The words are made up.
    private func describe(_ element: Any?) -> String {
        guard let element = element as? NSObject else { return "nothing" }
        let label = element is UITableViewCell ? "" : element.accessibilityLabel ?? ""
        return "\(type(of: element)) \(ObjectIdentifier(element).hashValue) '\(label)' \(element.accessibilityFrame)"
    }
    
    private func log(_ words: String) {
        let time = String(format: "%.3f", Date().timeIntervalSince(start))
        logger.notice("\(time, privacy: .public) \(words, privacy: .public)")
    }
}

extension View {
    /// Goes on the message's own element.
    @ViewBuilder
    func witlyVoiceOverTrial(_ eventID: String?) -> some View {
        if let trial = WitlyVoiceOverTrial.current, trial.way == .state {
            modifier(WitlyVoiceOverTrialFocus(eventID: eventID, trial: trial))
        } else {
            self
        }
    }
}

private struct WitlyVoiceOverTrialFocus: ViewModifier {
    let eventID: String?
    @ObservedObject var trial: WitlyVoiceOverTrial
    @AccessibilityFocusState private var isFocused: Bool
    
    func body(content: Content) -> some View {
        content
            .accessibilityFocused($isFocused)
            .onChange(of: trial.focusedEventID) { _, focusedEventID in
                if focusedEventID != nil, focusedEventID == eventID {
                    isFocused = true
                }
            }
    }
}
#endif

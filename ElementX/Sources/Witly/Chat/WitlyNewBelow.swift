//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import MatrixRustSDK
import SwiftUI

/// Whether there is a message below that the user hasn't seen, for the dot on the arrow: one from somebody else that came after
/// the newest entry that has been in view.
///
/// It looks at the live timeline, also while the chat shows an older part of it, which knows nothing of new messages.
nonisolated struct WitlyNewBelow {
    private let ownUserID: String
    /// Whether the chat opened at an older message. Otherwise it opens at its newest one.
    private let opensAtMessage: Bool
    
    private var liveItems = [TimelineItemProxy]()
    /// The newest entry that has been in view or, until one has, the one that was there when the chat opened.
    private var seenEventID: String?
    private var hasBeenAtNewest = false
    /// The newest entry in view of a timeline that isn't live, until the live one has it too.
    private var seenElsewhere: String?
    private var wasUnread = false
    
    private(set) var isThere = false
    
    init(ownUserID: String, opensAtMessage: Bool) {
        self.ownUserID = ownUserID
        self.opensAtMessage = opensAtMessage
    }
    
    /// What Chats says. It only matters for a chat that opened at an older message, until the newest one has been in view.
    mutating func update(unreadCount: UInt) {
        guard opensAtMessage, !hasBeenAtNewest, unreadCount > 0 else { return }
        wasUnread = true
        update()
    }
    
    mutating func update(liveItems: [TimelineItemProxy]) {
        self.liveItems = liveItems
        if !hasBeenAtNewest, seenEventID == nil {
            seenEventID = liveItems.last { Self.eventID(of: $0) != nil }.flatMap(Self.eventID)
        }
        takeSeenElsewhere()
        update()
    }
    
    /// The end of a timeline that isn't live is in view. The chat may have opened at its newest message before the live timeline
    /// has loaded that one, so it is looked for again with each update.
    mutating func sawEndElsewhere(eventID: String) {
        seenElsewhere = eventID
        takeSeenElsewhere()
    }
    
    /// The newest entry is in view.
    /// - Parameter eventID: Nil if nothing in the chat has one, as in an empty chat.
    mutating func sawNewest(eventID: String?) {
        hasBeenAtNewest = true
        wasUnread = false
        seenElsewhere = nil
        seenEventID = eventID ?? seenEventID
        // What follows without a row can't be seen, and must not leave the dot there for ever.
        for item in newItems.reversed() {
            guard case .event(let event) = item, case .msgLike(let content) = event.content, case .message(let message) = content.kind,
                  case .other = message.msgType, let eventID = Self.eventID(of: item) else { break }
            seenEventID = eventID
        }
        update()
    }
    
    /// The user said that all of it is read.
    mutating func markAsRead() {
        sawNewest(eventID: liveItems.last { Self.eventID(of: $0) != nil }.flatMap(Self.eventID))
    }
    
    // MARK: - Private
    
    /// An entry older than what was seen says nothing. What came after it in the live timeline is still new.
    private mutating func takeSeenElsewhere() {
        guard let eventID = seenElsewhere, eventID == seenEventID || newItems.contains(where: { Self.eventID(of: $0) == eventID }) else { return }
        sawNewest(eventID: eventID)
    }
    
    private mutating func update() {
        // An unread chat without a message from somebody else, such as an empty one, has nothing to show below.
        isThere = newItems.contains(where: counts) || wasUnread && liveItems.reversed().contains(where: counts)
    }
    
    private func counts(_ item: TimelineItemProxy) -> Bool {
        guard case .event(let event) = item, event.id.eventID != nil else { return false }
        return WitlyLastMessage.counts(event.content, from: event.sender.id, ownUserID: ownUserID)
    }
    
    /// Newest first. All of them if the one that was seen has gone, as a list that is loaded anew may start after it.
    private var newItems: ArraySlice<TimelineItemProxy> {
        ArraySlice(liveItems.reversed().prefix { Self.eventID(of: $0) != seenEventID || seenEventID == nil })
    }
    
    private static func eventID(of item: TimelineItemProxy) -> String? {
        if case .event(let event) = item { event.id.eventID } else { nil }
    }
}

nonisolated extension WitlyLastMessage {
    /// Whether it is a message from somebody else, by the rule that puts a chat in its place in Chats.
    /// The SDK has that rule (`filter_timeline_event` in our fork), so keep the two the same.
    static func counts(_ content: TimelineItemContent, from senderID: String, ownUserID: String) -> Bool {
        guard senderID != ownUserID else { return false }
        switch content {
        case .msgLike(let message):
            switch message.kind {
            case .message(let content): return counts(content.msgType, from: senderID, ownUserID: ownUserID)
            case .sticker, .poll, .unableToDecrypt, .liveLocation: return true
            case .redacted, .other: return false
            }
        case .callInvite, .rtcNotification:
            return true
        case .roomMembership, .profileChange, .state, .failedToParseMessageLike, .failedToParseState:
            return false
        }
    }
    
    private static func counts(_ type: MessageType, from senderID: String, ownUserID: String) -> Bool {
        switch type {
        case .notice:
            !WitlyBridgeIdentity.isOwnBridgeBot(senderID, ownUserID: ownUserID)
        case .other(let type, _):
            // Without the prefix it has no row, so there is nothing to see.
            type.hasPrefix(noticePrefix) && countedNotices.contains { kind in
                let name = type.dropFirst(noticePrefix.count)
                return name == kind || name.hasPrefix(kind + ".")
            }
        default:
            true
        }
    }
}

extension TimelineViewState {
    /// Only together with the arrow, in every kind of chat and in every build.
    var witlyShowsNewBelow: Bool {
        witlyHasNewBelow && shouldShowScrollToBottomButton
    }
}

extension View {
    /// The dot for a new message below, on the arrow that leads there.
    func witlyNewBelowDot(isShown: Bool) -> some View {
        modifier(WitlyNewBelowDot(isShown: isShown))
    }
}

private struct WitlyNewBelowDot: ViewModifier {
    private static let size: CGFloat = 8
    
    let isShown: Bool
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// As wide as the circle of `TimelineScrollButton`: its icon is 24, with 6 around it.
    @ScaledMetric(relativeTo: .compound.headingLG) private var arrowSize: CGFloat = 36
    
    /// From the corner to where the middle of the dot is on the edge of the circle.
    private var inset: CGFloat {
        arrowSize / 2 * (1 - CGFloat(0.5).squareRoot()) - Self.size / 2
    }
    
    func body(content: Content) -> some View {
        content
            .accessibilityValue(isShown ? L10n.a11yNotificationsNewMessages : "")
            .overlay(alignment: .topTrailing) {
                ZStack {
                    if isShown {
                        Circle()
                            .fill(WitlyBrand.colorScheme.accentText)
                            .frame(width: Self.size, height: Self.size)
                            .background { Circle().fill(Color.compound.bgCanvasDefault).padding(-2) }
                            .transition(.opacity)
                    }
                }
                .padding(.top, inset)
                .padding(.trailing, inset)
                .animation(reduceMotion ? nil : WitlyTokens.Motion.dot, value: isShown)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}

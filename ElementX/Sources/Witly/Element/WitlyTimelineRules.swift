//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// Which events of Matrix a chat doesn't show, as no other chat app has them. The timeline and the preview in the inbox ask the same.
///
/// Never hides what a person wrote. What somebody must see always stays: a person who leaves or is removed, and encryption that is
/// switched on.
nonisolated struct WitlyTimelineRules {
    /// Rows that stay until the owner decides otherwise. To hide one, add it to `alsoHidden`.
    enum OpenRow {
        case encryption
        /// Somebody joins, is added, or accepts an invitation.
        case personJoins
        /// Somebody leaves by themselves.
        case personLeaves
    }
    
    let ownUserID: String
    var alsoHidden: Set<OpenRow> = []
    
    /// - Parameter isDM: false where it isn't known, which only shows more.
    func hides(_ content: TimelineItemContent, from senderID: String, isDM: Bool = false) -> Bool {
        switch content {
        case .state(_, let state):
            hides(state, from: senderID)
        case .roomMembership(let memberID, _, let change, _):
            hides(change, of: memberID, from: senderID, isDM: isDM)
        case .profileChange:
            true
        case .failedToParseState(let eventType, _, _):
            // Its row only says "Unsupported event". Somebody may have been removed, so that one stays.
            eventType != "m.room.member"
        case .msgLike(let message):
            hides(message, from: senderID)
        case .failedToParseMessageLike, .callInvite, .rtcNotification:
            false
        }
    }
    
    /// The closest event with a row, at or before the given one. The given one when it hasn't loaded, nil when none before it has a row.
    /// - Parameter alsoHidden: Events that only have no row in this chat, by what else is in it.
    func shownEventID(at eventID: String, in itemProxies: [TimelineItemProxy], isDM: Bool, alsoHidden: Set<String> = []) -> String? {
        let events = itemProxies.compactMap { itemProxy -> EventTimelineItemProxy? in
            if case .event(let event) = itemProxy { event } else { nil }
        }
        guard let index = events.lastIndex(where: { $0.id.eventID == eventID }) else { return eventID }
        return events[...index].last { event in
            event.id.eventID.map { !alsoHidden.contains($0) } == true && !hides(event.content, from: event.sender.id, isDM: isDM)
        }?.id.eventID
    }
    
    /// Those of the bridge's changes of people that have no row because of what is around them or in them. The bridge's bot invites everybody
    /// and then they join, which is one line. While a chat is first brought into Witly, nobody was added to it. And where the bridge only
    /// puts its own list in order, a line could be untrue.
    /// - Parameter itemProxies: The oldest first.
    func hiddenChangesByBot(in itemProxies: [TimelineItemProxy]) -> Set<String> {
        var hidden = Set<String>()
        var invitedByBot = Set<String>()
        var createdAt: Date?
        // The bridge brings everybody in before the first message. Until the start of the chat or a message has loaded, nobody knows which it is.
        var isSettingUp = true
        for case .event(let event) in itemProxies {
            switch event.content {
            case .state(_, .roomCreate):
                createdAt = event.timestamp
                // An import puts old messages before it.
                isSettingUp = true
            case .roomMembership(let memberID, _, let change, _):
                switch change {
                case .invited, .knockAccepted:
                    guard isOwnBridgeBot(event.sender.id) else {
                        invitedByBot.remove(memberID)
                        continue
                    }
                    invitedByBot.insert(memberID)
                    // A new group in which nobody has written yet can still get somebody new.
                    if let createdAt, event.timestamp.timeIntervalSince(createdAt) > Self.setUpLimit {
                        isSettingUp = false
                    }
                    if isSettingUp || !WitlyBridgeEvent(json: event.item.lazyProvider.latestJson()).saysWasAdded(isYou: memberID == ownUserID),
                       let eventID = event.id.eventID { hidden.insert(eventID) }
                case .joined, .invitationAccepted:
                    if invitedByBot.remove(memberID) != nil, let eventID = event.id.eventID { hidden.insert(eventID) }
                default:
                    invitedByBot.remove(memberID)
                    if isOwnBridgeBot(event.sender.id), change?.witlyWithoutActor == .gone,
                       !WitlyBridgeEvent(json: event.item.lazyProvider.latestJson()).saysIsGone, let eventID = event.id.eventID { hidden.insert(eventID) }
                }
            case .msgLike, .failedToParseMessageLike, .callInvite, .rtcNotification:
                if !isOwnBridgeBot(event.sender.id) { isSettingUp = false }
            default:
                break
            }
        }
        return hidden
    }
    
    /// Leaves out a day without a row, and the line for new messages when nothing comes after it.
    static func withoutEmptyDays(_ items: [RoomTimelineItemProtocol]) -> [RoomTimelineItemProtocol] {
        var kept = [RoomTimelineItemProtocol]()
        var dayHasRows = false
        for item in items.reversed() {
            switch item {
            case is SeparatorRoomTimelineItem:
                if dayHasRows {
                    kept.append(item)
                }
                dayHasRows = false
            case is ReadMarkerRoomTimelineItem:
                if !kept.isEmpty {
                    kept.append(item)
                }
            default:
                kept.append(item)
                dayHasRows = true
            }
        }
        return kept.reversed()
    }
    
    // MARK: - Private
    
    /// Long enough for a group with very many people.
    private static let setUpLimit: TimeInterval = 60 * 60
    
    /// What a bridge says that shows elsewhere or not at all. It takes back a notice that isn't true any more, which isn't "Message removed".
    private func hides(_ message: MsgLikeContent, from senderID: String) -> Bool {
        switch message.kind {
        case .redacted:
            isOwnBridgeBot(senderID)
        case .message(let content):
            switch content.msgType {
            case .other(let type, _): WitlyNotice.hasNoRow(type: type) || isOwnBridgeBot(senderID) && WitlyNotice.kind(of: type) == nil
            case .notice: WitlyNotice(content.msgType, from: senderID, ownUserID: ownUserID, roomPlatform: .unknown)?.kind == .album
            default: false
            }
        default:
            false
        }
    }
    
    private func hides(_ state: OtherState, from senderID: String) -> Bool {
        switch state {
        case .roomCreate:
            true
        case .roomEncryption:
            alsoHidden.contains(.encryption)
        case .roomName, .roomAvatar, .roomTopic:
            // The bridge sets them up. When a person changes one, it is from that person.
            isOwnBridgeBot(senderID)
        default:
            false
        }
    }
    
    private func hides(_ change: MembershipChange?, of memberID: String, from senderID: String, isDM: Bool) -> Bool {
        if isOwnBridgeBot(senderID), let change {
            return isDM || isOwnBridgeBot(memberID) || change.witlyWithoutActor == nil || change.witlyWithoutActor == .added && alsoHidden.contains(.personJoins)
        }
        return switch change {
        case .joined, .invited, .invitationAccepted:
            memberID == ownUserID
                || isOwnBridgeBot(memberID)
                || isDM && isOnOwnServer(memberID) && WitlyBridgeIdentity.isBridgeGhost(userID: memberID)
                || alsoHidden.contains(.personJoins)
        case .left:
            isOwnBridgeBot(memberID) || alsoHidden.contains(.personLeaves)
        default:
            false
        }
    }
    
    /// Nobody else's bot, as it must not join unseen.
    private func isOwnBridgeBot(_ userID: String) -> Bool {
        WitlyBridgeIdentity.isOwnBridgeBot(userID, ownUserID: ownUserID)
    }
    
    private func isOnOwnServer(_ userID: String) -> Bool {
        WitlyBridgeIdentity.isOnOwnServer(userID, ownUserID: ownUserID)
    }
}

nonisolated extension MembershipChange {
    nonisolated enum WitlyWithoutActor {
        case added
        case gone
    }
    
    /// What is said of a change that the bridge's bot made, as then nobody knows who did it. Nil for what isn't said.
    var witlyWithoutActor: WitlyWithoutActor? {
        switch self {
        case .invited, .knockAccepted: .added
        case .kicked, .banned, .kickedAndBanned: .gone
        default: nil
        }
    }
    
    /// - Parameter platform: Slack has channels, the others have groups.
    func witlyLineWithoutActor(memberName: String?, memberID: String, isYou: Bool, platform: WitlyPlatformIdentity) -> String? {
        let name = WitlyPersonName.shown(memberName, of: memberID)
        return switch (witlyWithoutActor, platform) {
        case (.added?, .slack): isYou ? UntranslatedL10n.screenWitlyChatYouHereChannel : UntranslatedL10n.screenWitlyChatPersonHereChannel(name)
        case (.added?, _): isYou ? UntranslatedL10n.screenWitlyChatYouHereGroup : UntranslatedL10n.screenWitlyChatPersonHereGroup(name)
        case (.gone?, .slack): isYou ? UntranslatedL10n.screenWitlyChatYouGoneChannel : UntranslatedL10n.screenWitlyChatPersonGoneChannel(name)
        case (.gone?, _): isYou ? UntranslatedL10n.screenWitlyChatYouGoneGroup : UntranslatedL10n.screenWitlyChatPersonGoneGroup(name)
        case (.none, _): nil
        }
    }
}

nonisolated extension TimelineItemContent {
    /// Whether this is a change of the chat or of who is in it, whose sentence starts with who did it.
    var witlyIsAboutTheChat: Bool {
        switch self {
        case .state, .roomMembership, .profileChange: true
        default: false
        }
    }
}

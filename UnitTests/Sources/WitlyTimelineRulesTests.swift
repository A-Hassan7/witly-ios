//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import Testing

struct WitlyTimelineRulesTests {
    private let me = "@sam:example.com"
    private let bot = "@whatsappbot-1a2b3c4d:example.com"
    private let tess = "@whatsapp_447700900001:example.com"
    private let jonah = "@whatsapp_447700900002:example.com"
    
    private var rules: WitlyTimelineRules {
        .init(ownUserID: me)
    }
    
    @Test("What the bridge's bot does to set up a chat is hidden")
    func botSetsUpChat() {
        #expect(rules.hides(membership(.joined, of: bot), from: bot))
        #expect(rules.hides(membership(.invited, of: bot), from: me))
        #expect(rules.hides(.state(stateKey: "", content: .roomCreate(federate: true)), from: bot))
        #expect(rules.hides(.state(stateKey: "", content: .roomName(name: "Flat 4")), from: bot))
        #expect(rules.hides(.state(stateKey: "", content: .roomAvatar(url: "mxc://a/b")), from: bot))
        #expect(rules.hides(.state(stateKey: "", content: .roomTopic(topic: "Bins")), from: bot))
        #expect(rules.hides(membership(.joined, of: "@slackbot:example.com"), from: "@slackbot:example.com"), "A bot from before each bridge had its own")
    }
    
    @Test("A notice that the bridge took back is hidden, and a message that a person removed isn't")
    func removedMessages() {
        let removed = TimelineItemContent.msgLike(content: .init(kind: .redacted, inReplyTo: nil, threadRoot: nil, threadSummary: nil))
        #expect(rules.hides(removed, from: bot))
        #expect(!rules.hides(removed, from: tess))
        #expect(!rules.hides(removed, from: me))
        #expect(!rules.hides(removed, from: "@whatsappbot:elsewhere.com"))
    }
    
    @Test("Two kinds of notice have no row, whoever sent them", arguments: [("album", true), ("not_delivered", true), ("view_once", false), ("something_new", false)])
    func noticesWithoutRow(kind: String, isHidden: Bool) {
        let notice = TimelineItemContent.msgLike(content: .init(kind: .message(content: .init(msgType: .other(msgtype: "com.witly.notice.\(kind)", body: ""),
                                                                                              body: "", isEdited: false, mentions: nil)),
                                                                inReplyTo: nil, threadRoot: nil, threadSummary: nil))
        #expect(rules.hides(notice, from: bot) == isHidden)
        #expect(rules.hides(notice, from: tess) == isHidden)
    }
    
    @Test("A type of message that the app doesn't know has no row, so the bot's has no preview either")
    func unknownTypeFromTheBot() {
        let message = TimelineItemContent.msgLike(content: .init(kind: .message(content: .init(msgType: .other(msgtype: "com.example.status", body: ""),
                                                                                               body: "", isEdited: false, mentions: nil)),
                                                                 inReplyTo: nil, threadRoot: nil, threadSummary: nil))
        #expect(rules.hides(message, from: bot))
        #expect(!rules.hides(message, from: tess))
    }
    
    @Test("A bot's name on another server hides nothing", arguments: ["@whatsappbot:elsewhere.com", "@whatsappbot-1a2b3c4d:elsewhere.com"])
    func botNameOnOtherServer(stranger: String) {
        #expect(!rules.hides(membership(.joined, of: stranger), from: stranger))
        #expect(!rules.hides(membership(.invited, of: stranger), from: tess))
        #expect(!rules.hides(membership(.invited, of: tess), from: stranger))
        #expect(!rules.hides(.state(stateKey: "", content: .roomName(name: "Flat 4")), from: stranger))
    }
    
    @Test("The user's own arrival is hidden, whoever invited them")
    func ownArrival() {
        #expect(rules.hides(membership(.joined, of: me), from: me))
        #expect(rules.hides(membership(.invited, of: me), from: jonah))
        #expect(rules.hides(membership(.invitationAccepted, of: me), from: me))
    }
    
    @Test("New names and pictures of people are hidden, and so is a state event that can't be read")
    func profilesAndUnreadableState() {
        for sender in [tess, me] {
            #expect(rules.hides(.profileChange(displayName: "T", prevDisplayName: "Tess", avatarUrl: nil, prevAvatarUrl: nil), from: sender))
            #expect(rules.hides(.profileChange(displayName: nil, prevDisplayName: nil, avatarUrl: "mxc://a/b", prevAvatarUrl: nil), from: sender))
        }
        #expect(rules.hides(.failedToParseState(eventType: "m.bridge", stateKey: "", error: ""), from: bot))
        #expect(!rules.hides(.failedToParseState(eventType: "m.room.member", stateKey: tess, error: ""), from: bot), "Tess may have been removed")
    }
    
    @Test("The bot's own leaving is hidden, but not that somebody removed it")
    func botLeaves() {
        #expect(rules.hides(membership(.left, of: bot), from: bot))
        #expect(!rules.hides(membership(.kicked, of: bot), from: me))
        #expect(!rules.hides(membership(.left, of: "@whatsappbot:elsewhere.com"), from: "@whatsappbot:elsewhere.com"))
    }
    
    @Test("Somebody who leaves or is removed stays visible, whoever did it and in every chat")
    func departures() {
        let changes: [MembershipChange] = [.left, .kicked, .banned, .kickedAndBanned, .unbanned, .invitationRejected, .invitationRevoked,
                                           .knocked, .knockAccepted, .knockRetracted, .knockDenied]
        for change in changes {
            for member in [tess, me] {
                for sender in [tess, me] {
                    #expect(!rules.hides(membership(change, of: member), from: sender), "\(change) of \(member) by \(sender)")
                    #expect(!rules.hides(membership(change, of: member), from: sender, isDM: true), "\(change) of \(member) by \(sender)")
                }
            }
        }
    }
    
    @Test("What the bridge's bot did to a person shows only if they came or went, and never in a chat with one person")
    func changesByBot() {
        for member in [tess, me] {
            for change in [MembershipChange.invited, .knockAccepted, .kicked, .banned, .kickedAndBanned] {
                #expect(!rules.hides(membership(change, of: member), from: bot), "\(change) of \(member)")
                #expect(rules.hides(membership(change, of: member), from: bot, isDM: true), "\(change) of \(member)")
            }
            for change in [MembershipChange.unbanned, .invitationRevoked, .knockDenied] {
                #expect(rules.hides(membership(change, of: member), from: bot), "\(change) of \(member)")
            }
        }
        #expect(rules.hides(membership(.invited, of: "@slackbot:example.com"), from: bot))
        #expect(WitlyTimelineRules(ownUserID: me, alsoHidden: [.personJoins]).hides(membership(.invited, of: tess), from: bot))
    }
    
    @Test("Somebody that the bot invites and who then joins is one line")
    func addedAndJoined() {
        let itemProxies = [created, message, event("$invited", membership(.invited, of: jonah), from: bot), event("$joined", membership(.invitationAccepted, of: jonah), from: jonah)]
        #expect(rules.hiddenChangesByBot(in: itemProxies) == ["$joined"])
        #expect(rules.shownEventID(at: "$joined", in: itemProxies, isDM: false, alsoHidden: ["$joined"]) == "$invited")
        
        let again = itemProxies + [event("$left", membership(.left, of: jonah), from: jonah), event("$back", membership(.joined, of: jonah), from: jonah)]
        #expect(rules.hiddenChangesByBot(in: again) == ["$joined"], "Jonah came back alone")
    }
    
    @Test("A person's invitation and the answer to it both stay", arguments: ["@whatsapp_447700900001:example.com", "@whatsappbot:elsewhere.com"])
    func addedByPerson(sender: String) {
        let itemProxies = [created, message, event("$invited", membership(.invited, of: jonah), from: sender), event("$joined", membership(.invitationAccepted, of: jonah), from: jonah)]
        #expect(rules.hiddenChangesByBot(in: itemProxies).isEmpty)
    }
    
    @Test("Nobody was added while the chat was brought into Witly")
    func broughtIn() {
        let people = [event("$me", membership(.invited, of: me), from: bot), event("$tess", membership(.invited, of: tess), from: bot),
                      event("$tess joined", membership(.invitationAccepted, of: tess), from: tess)]
        let later = event("$jonah", membership(.invited, of: jonah), from: bot)
        #expect(rules.hiddenChangesByBot(in: [created] + people + [message, later]) == ["$me", "$tess", "$tess joined"])
        #expect(rules.hiddenChangesByBot(in: people + [message, later]) == ["$me", "$tess", "$tess joined"], "The start of the chat hasn't loaded")
        #expect(rules.hiddenChangesByBot(in: [message, later]).isEmpty)
        #expect(rules.hiddenChangesByBot(in: [event("$old", hello), created] + people + [message, later]) == ["$me", "$tess", "$tess joined"],
                "An import puts old messages before the creation")
    }
    
    @Test("An invitation has a row only if its marks say that somebody was added", arguments: [
        (#""displayname":"Jonah""#, true),
        (#""displayname":"Jonah","fi.mau.will_auto_accept":true,"com.beeper.exclude_from_timeline":true"#, true),
        (#""displayname":"Jonah","fi.mau.will_auto_accept":true,"com.beeper.exclude_from_timeline":false"#, false),
        (#""fi.mau.will_auto_accept":true"#, false)
    ])
    func invitationToWrite(marks: String, isHidden: Bool) {
        let itemProxies = [created, message, event("$invited", membership(.invited, of: jonah), from: bot, marks: marks),
                           event("$joined", membership(.invitationAccepted, of: jonah), from: jonah)]
        #expect(rules.hiddenChangesByBot(in: itemProxies) == (isHidden ? ["$invited", "$joined"] : ["$joined"]))
    }
    
    @Test("The user was only added if the invitation has their name, as the bridge also lets them in to write")
    func invitationOfUser() {
        #expect(rules.hiddenChangesByBot(in: [message, event("$me", membership(.invited, of: me), from: bot)]).isEmpty)
        #expect(rules.hiddenChangesByBot(in: [message, event("$me", membership(.invited, of: me), from: bot, marks: #""fi.mau.will_auto_accept":true"#)]) == ["$me"])
    }
    
    @Test("Nobody is gone when the bridge only puts its list of people in order", arguments: [
        (#""displayname":"Jonah""#, false),
        (#""com.beeper.exclude_from_timeline":true"#, true),
        (#""com.beeper.exclude_from_timeline":false,"reason":"User is not in remote chat""#, true)
    ])
    func removalBySync(marks: String, isHidden: Bool) {
        for change in [MembershipChange.kicked, .banned, .kickedAndBanned] {
            #expect(rules.hiddenChangesByBot(in: [message, event("$gone", membership(change, of: jonah), from: bot, marks: marks)]) == (isHidden ? ["$gone"] : []))
            #expect(rules.hiddenChangesByBot(in: [message, event("$gone", membership(change, of: jonah), from: tess, marks: marks)]).isEmpty, "A person did it")
        }
    }
    
    @Test("In a new group in which nobody has written, somebody can be added later")
    func addedToSilentGroup() {
        let soon = event("$soon", membership(.invited, of: tess), from: bot, at: 60)
        let later = event("$later", membership(.invited, of: jonah), from: bot, at: 24 * 60 * 60)
        #expect(rules.hiddenChangesByBot(in: [created, soon, later]) == ["$soon"])
    }
    
    @Test("Encryption, and what a person changes about a group, stay visible")
    func changesToChat() {
        #expect(!rules.hides(.state(stateKey: "", content: .roomEncryption), from: bot))
        for sender in [tess, me] {
            #expect(!rules.hides(.state(stateKey: "", content: .roomEncryption), from: sender))
            #expect(!rules.hides(.state(stateKey: "", content: .roomName(name: "Flat 4")), from: sender))
            #expect(!rules.hides(.state(stateKey: "", content: .roomAvatar(url: nil)), from: sender))
            #expect(!rules.hides(.state(stateKey: "", content: .roomTopic(topic: "Bins")), from: sender))
        }
        #expect(!rules.hides(.state(stateKey: "", content: .roomPinnedEvents(change: .added)), from: bot), "Pins are decided elsewhere")
    }
    
    @Test("Somebody who joins is visible in a group, but not in a chat with only them from another app")
    func arrivals() {
        for change in [MembershipChange.joined, .invitationAccepted] {
            #expect(!rules.hides(membership(change, of: tess), from: tess))
            #expect(rules.hides(membership(change, of: tess), from: tess, isDM: true))
            #expect(!rules.hides(membership(change, of: "@kofi:elsewhere.com"), from: "@kofi:elsewhere.com", isDM: true), "Somebody on Witly said yes")
            #expect(!rules.hides(membership(change, of: "@whatsapp_1:elsewhere.com"), from: "@whatsapp_1:elsewhere.com", isDM: true))
        }
        #expect(!rules.hides(membership(.invited, of: tess), from: jonah), "Jonah added Tess")
    }
    
    @Test("Each open row can be hidden by itself")
    func openRows() {
        let contents: [(WitlyTimelineRules.OpenRow, TimelineItemContent)] = [(.encryption, .state(stateKey: "", content: .roomEncryption)),
                                                                             (.personJoins, membership(.joined, of: tess)),
                                                                             (.personLeaves, membership(.left, of: tess))]
        for (row, _) in contents {
            let rules = WitlyTimelineRules(ownUserID: me, alsoHidden: [row])
            for (other, content) in contents {
                #expect(rules.hides(content, from: tess) == (row == other))
            }
            #expect(!rules.hides(membership(.kicked, of: tess), from: jonah), "No switch hides that somebody was removed")
        }
    }
    
    @Test("Messages and bridge notices are never hidden, not even from the bot")
    func messages() {
        let types: [MessageType] = [.text(content: .init(body: "Hi", formatted: nil)),
                                    .notice(content: .init(body: "Hi", formatted: nil)),
                                    .other(msgtype: "com.witly.notice.media_failed.photo", body: "")]
        for type in types {
            let content = TimelineItemContent.msgLike(content: .init(kind: .message(content: .init(msgType: type, body: "Hi", isEdited: false, mentions: nil)),
                                                                     inReplyTo: nil, threadRoot: nil, threadSummary: nil))
            #expect(!rules.hides(content, from: tess))
            #expect(!rules.hides(content, from: bot, isDM: true))
        }
        #expect(!rules.hides(.failedToParseMessageLike(eventType: "m.room.message", error: ""), from: bot))
        #expect(!rules.hides(.callInvite, from: tess))
    }
    
    @Test("A day without a row goes, and so does the line for new messages with nothing after it")
    func emptyDays() {
        #expect(ids(after: [day("1"), day("2"), row("a"), day("3")]) == ["2", "a"])
        #expect(ids(after: [day("1"), row("a"), marker, day("2")]) == ["1", "a"])
        #expect(ids(after: [day("1"), marker, day("2"), row("a")]) == ["new", "2", "a"])
        #expect(ids(after: [day("1"), row("a"), marker, row("b"), day("2"), row("c")]) == ["1", "a", "new", "b", "2", "c"])
        #expect(ids(after: [day("1")]).isEmpty)
        #expect(ids(after: []).isEmpty)
    }
    
    @Test("The closest event with a row, at or before one that may be hidden",
          arguments: [("$name", "$left"), ("$left", "$left"), ("$created", nil), ("$older", "$older")] as [(String, String?)])
    func closestShownEvent(eventID: String, shownEventID: String?) {
        let newName = TimelineItemContent.profileChange(displayName: "T", prevDisplayName: "Tess", avatarUrl: nil, prevAvatarUrl: nil)
        let itemProxies = [event("$created", .state(stateKey: "", content: .roomCreate(federate: true))),
                           event("$left", membership(.left, of: tess)),
                           .virtual(.dateDivider(ts: 0), uniqueID: .init("day")),
                           event("$name", newName),
                           event("$last", membership(.left, of: jonah))]
        #expect(rules.shownEventID(at: eventID, in: itemProxies, isDM: false) == shownEventID)
        #expect(rules.shownEventID(at: "$last", in: itemProxies, isDM: false, alsoHidden: ["$last"]) == "$left")
    }
    
    // MARK: - Helpers
    
    private func event(_ id: String, _ content: TimelineItemContent, from sender: String? = nil, at seconds: TimeInterval = 0,
                       marks: String = #""displayname":"Somebody","fi.mau.will_auto_accept":true"#) -> TimelineItemProxy {
        .event(EventTimelineItemProxy(item: .init(configuration: .init(eventID: id, sender: sender ?? tess, latestJSON: #"{"content":{"membership":"x",\#(marks)}}"#, timestamp: .mock.addingTimeInterval(seconds),
                                                                       content: content)), uniqueID: .init(id)))
    }
    
    private var created: TimelineItemProxy {
        event("$created", .state(stateKey: "", content: .roomCreate(federate: true)), from: bot)
    }
    
    private var message: TimelineItemProxy {
        event("$message", hello)
    }
    
    private var hello: TimelineItemContent {
        .msgLike(content: .init(kind: .message(content: .init(msgType: .text(content: .init(body: "Hi", formatted: nil)), body: "Hi", isEdited: false, mentions: nil)),
                                inReplyTo: nil, threadRoot: nil, threadSummary: nil))
    }
    
    private var marker: RoomTimelineItemProtocol {
        ReadMarkerRoomTimelineItem(id: .virtual(uniqueID: .init("new")))
    }
    
    private func membership(_ change: MembershipChange, of userID: String) -> TimelineItemContent {
        .roomMembership(userId: userID, userDisplayName: nil, change: change, reason: nil)
    }
    
    private func ids(after items: [RoomTimelineItemProtocol]) -> [String] {
        WitlyTimelineRules.withoutEmptyDays(items).map(\.id.uniqueID.value)
    }
    
    private func day(_ id: String) -> RoomTimelineItemProtocol {
        SeparatorRoomTimelineItem(id: .virtual(uniqueID: .init(id)), timestamp: .mock)
    }
    
    private func row(_ id: String) -> RoomTimelineItemProtocol {
        StateRoomTimelineItem(id: .event(uniqueID: .init(id), eventOrTransactionID: .eventID("$\(id)")), body: "Tess left the room", timestamp: .mock,
                              isOutgoing: false, isEditable: false, canBeRepliedTo: false, sender: .init(id: tess))
    }
}

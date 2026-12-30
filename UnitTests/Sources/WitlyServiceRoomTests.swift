//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import MatrixRustSDKMocks
import Testing

struct WitlyServiceRoomTests {
    private let server = "hs.witly.test"
    private let own = "@user:hs.witly.test"
    
    // MARK: - Customer conversations (portals) stay visible, per platform and bot shape
    
    @Test(arguments: [
        ("whatsappbot", "@whatsapp_447911123456:hs.witly.test"),
        ("whatsappbot-1a2b3c4d", "@whatsapp_447911123456:hs.witly.test"),
        ("instagrambot", "@instagram_1784140000:hs.witly.test"),
        ("instagrambot-0f9e8d7c", "@instagram_1784140000:hs.witly.test"),
        ("slackbot", "@slack_t0atvm1mz-uslackbot:hs.witly.test"),
        ("slackbot-1a2b3c4d", "@slack_t0atvm1mz-u05byl81l77:hs.witly.test")
    ])
    func portalRoomsAreCustomerConversations(bot: String, ghost: String) {
        let botID = "@\(bot):\(server)"
        #expect(classify(creators: [botID], serviceMembers: [botID], members: [ghost]) == nil)
        // Incomplete metadata never hides a conversation: the functional-member marker alone keeps it visible.
        #expect(classify(creators: [], serviceMembers: [botID], members: [ghost]) == nil)
        // And so does a ghost among the members when the marker is missing entirely.
        #expect(classify(creators: [botID], serviceMembers: [], members: [ghost]) == nil)
    }
    
    // MARK: - Bridge management rooms
    
    @Test(arguments: ["whatsappbot", "whatsappbot-1a2b3c4d", "instagrambot", "instagrambot-0f9e8d7c", "slackbot", "slackbot-1a2b3c4d"])
    func managementRoomsAreServiceRooms(bot: String) {
        let botID = "@\(bot):\(server)"
        // Bot-created, user invited, no functional-member marker; the bot is the only other member (or not yet listed).
        #expect(classify(creators: [botID], serviceMembers: [], members: [botID]) == .bridgeManagement)
        #expect(classify(creators: [botID], serviceMembers: [], members: []) == .bridgeManagement)
    }
    
    @Test
    func aBotCreatedRoomWithAnyoneElseInItIsNotAManagementRoom() {
        let bot = "@slackbot-1a2b3c4d:\(server)"
        #expect(classify(creators: [bot], serviceMembers: [], members: [bot, "@colleague:\(server)"]) == nil)
        #expect(classify(creators: [bot], serviceMembers: [], members: ["@slack_t0atvm1mz-u1:\(server)"]) == nil)
    }
    
    // MARK: - Conversations with bridge bots
    
    @Test(arguments: ["whatsappbot", "instagrambot-0f9e8d7c", "slackbot", "slackbot-1a2b3c4d"])
    func aChatWithABridgeBotIsAServiceRoom(bot: String) {
        // e.g. the backend's delete-all-portals chat: created by the user, bot invited, no marker.
        #expect(classify(creators: [own], serviceMembers: [], members: ["@\(bot):\(server)"]) == .bridgeBotConversation)
        #expect(classify(creators: [], serviceMembers: [], members: ["@\(bot):\(server)"]) == .bridgeBotConversation)
    }
    
    @Test
    func aChatWithABotAndAPersonIsACustomerConversation() {
        #expect(classify(creators: [own], serviceMembers: [], members: ["@slackbot:\(server)", "@friend:\(server)"]) == nil)
    }
    
    // MARK: - Homeserver administration
    
    @Test
    func theHomeserverAdminRoomIsAServiceRoom() {
        #expect(classify(creators: ["@conduit:\(server)"], serviceMembers: [], members: [own]) == .homeserverAdmin)
        #expect(classify(creators: [], serviceMembers: [], members: [], alias: "#admins:\(server)") == .homeserverAdmin)
        // A renamed server user is still caught by the reserved alias.
        #expect(classify(creators: ["@_server:\(server)"], serviceMembers: [], members: [], alias: "#admins:\(server)") == .homeserverAdmin)
    }
    
    @Test
    func lookAlikeServerIdentitiesAreNotServiceRooms() {
        #expect(classify(creators: ["@conduit:evil.test"], serviceMembers: [], members: []) == nil)
        #expect(classify(creators: [], serviceMembers: [], members: [], alias: "#admins:evil.test") == nil)
        #expect(classify(creators: [], serviceMembers: [], members: [], alias: "#admins-club:\(server)") == nil)
    }
    
    // MARK: - Fail open
    
    @Test
    func missingMetadataIsACustomerConversation() {
        #expect(classify(creators: [], serviceMembers: [], members: []) == nil)
        #expect(classify(creators: [own], serviceMembers: [], members: []) == nil)
        #expect(WitlyServiceRoom.classify(creators: ["@slackbot:\(server)"], serviceMembers: [], memberIDs: [], canonicalAlias: nil,
                                          isSpace: false, ownUserID: "me") == nil)
    }
    
    @Test
    func ordinaryMatrixRoomsAndDirectChatsStayVisible() {
        #expect(classify(creators: [own], serviceMembers: [], members: ["@friend:\(server)"]) == nil)
        #expect(classify(creators: ["@friend:\(server)"], serviceMembers: [], members: ["@friend:\(server)", "@other:\(server)"]) == nil)
    }
    
    @Test
    func botLookAlikesAndForeignBotsAreNotServiceIdentities() {
        for lookalike in ["@slackbot2:\(server)", "@slackbot-1A2B3C4D:\(server)", "@slackbot-1a2b3c:\(server)", "@slackbot:evil.test", "@slack_bot:\(server)"] {
            #expect(classify(creators: [lookalike], serviceMembers: [], members: [lookalike]) == nil, "\(lookalike)")
            #expect(classify(creators: [own], serviceMembers: [], members: [lookalike]) == nil, "\(lookalike)")
        }
    }
    
    @Test
    func spacesAreNeverServiceRooms() {
        let bot = "@slackbot:\(server)"
        #expect(WitlyServiceRoom.classify(creators: [bot], serviceMembers: [], memberIDs: [bot], canonicalAlias: nil,
                                          isSpace: true, ownUserID: own) == nil)
    }
    
    // MARK: - Summaries
    
    @Test
    func customerListsDropServiceRoomsAndKeepEverythingElse() {
        var management = RoomSummary.mock(id: "!management", name: "Slack")
        management.serviceRoom = .bridgeManagement
        var admin = RoomSummary.mock(id: "!admin", name: "hs.witly.test Admin Room")
        admin.serviceRoom = .homeserverAdmin
        var portal = RoomSummary.mock(id: "!portal", name: "#general")
        portal.platform = .slack
        let native = RoomSummary.mock(id: "!native", name: "Family")
        
        #expect([management, portal, admin, native].witlyCustomerRooms.map(\.id) == ["!portal", "!native"])
        #expect(!management.isWitlyCustomerVisible && portal.isWitlyCustomerVisible)
    }
    
    // MARK: - Helpers
    
    private func classify(creators: [String], serviceMembers: [String], members: [String], alias: String? = nil) -> WitlyServiceRoomKind? {
        WitlyServiceRoom.classify(creators: creators,
                                  serviceMembers: serviceMembers,
                                  memberIDs: members,
                                  canonicalAlias: alias,
                                  isSpace: false,
                                  ownUserID: own)
    }
}

@MainActor
struct WitlyServiceRoomQuieterTests {
    private final class Calls {
        var muted: [String] = []
        var read: [String] = []
        var muteSucceeds = true
    }
    
    private func makeQuieter(_ calls: Calls) -> WitlyServiceRoomQuieter {
        WitlyServiceRoomQuieter(setMuted: { calls.muted.append($0); return calls.muteSucceeds },
                                markRead: { calls.read.append($0.id) })
    }
    
    private func serviceRoom(_ id: String, mode: RoomNotificationModeProxy = .allMessages, unread: Bool = false) -> RoomSummary {
        var summary = RoomSummary(room: RoomSDKMock(), id: id, settingsMode: mode,
                                  hasUnreadMessages: unread, hasUnreadMentions: false, hasUnreadNotifications: unread)
        summary.serviceRoom = .bridgeManagement
        return summary
    }
    
    private func settle() async {
        for _ in 0..<3 {
            await Task.yield()
        }
    }
    
    @Test
    func mutesEachServiceRoomOnceAndClearsItsUnreadCount() async {
        let calls = Calls()
        let quieter = makeQuieter(calls)
        let rooms = [serviceRoom("!a", unread: true), serviceRoom("!b")]
        
        quieter.quiet(rooms)
        await settle()
        quieter.quiet(rooms)
        await settle()
        
        #expect(calls.muted.sorted() == ["!a", "!b"])
        #expect(Set(calls.read) == ["!a"])
    }
    
    @Test
    func leavesMutedRoomsAndRoomsWithoutUnreadAlone() async {
        let calls = Calls()
        makeQuieter(calls).quiet([serviceRoom("!muted", mode: .mute)])
        await settle()
        
        #expect(calls.muted.isEmpty)
        #expect(calls.read.isEmpty)
    }
    
    @Test
    func neverTouchesPendingInvites() async {
        let calls = Calls()
        let invite = RoomSummary(room: RoomSDKMock(), id: "!invite", joinRequestType: .invite(inviter: nil), isJoined: false, name: "Slack",
                                 isDirect: true, isSpace: false, avatarURL: nil, heroes: [], activeMembersCount: 0,
                                 lastMessage: nil, lastMessageDate: nil, lastMessageState: nil,
                                 unreadMessagesCount: 1, unreadMentionsCount: 0, unreadNotificationsCount: 1,
                                 notificationMode: .allMessages, canonicalAlias: nil, alternativeAliases: [],
                                 hasOngoingCall: false, activeCallIntent: nil, isMarkedUnread: false,
                                 isFavourite: false, isTombstoned: false, serviceRoom: .bridgeManagement)
        
        makeQuieter(calls).quiet([invite])
        await settle()
        
        #expect(calls.muted.isEmpty)
        #expect(calls.read.isEmpty)
    }
    
    @Test
    func aFailedMuteIsRetriedOnTheNextUpdate() async {
        let calls = Calls()
        calls.muteSucceeds = false
        let quieter = makeQuieter(calls)
        let rooms = [serviceRoom("!a")]
        
        quieter.quiet(rooms)
        await settle()
        quieter.quiet(rooms)
        await settle()
        
        #expect(calls.muted == ["!a", "!a"])
    }
    
    @Test
    func readReceiptsAreBoundedWhenTheyDoNotTakeEffect() async {
        let calls = Calls()
        let quieter = makeQuieter(calls)
        let stuck = [serviceRoom("!stuck", mode: .mute, unread: true)]
        
        for _ in 0..<(WitlyServiceRoomQuieter.maxReadAttempts + 4) {
            quieter.quiet(stuck)
            await settle()
        }
        
        #expect(calls.read.count == WitlyServiceRoomQuieter.maxReadAttempts)
    }
}

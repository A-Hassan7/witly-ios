//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// Who is suggested and found where somebody is invited or a chat is started. Every person is invented.
struct WitlySuggestedPeopleTests {
    /// Also that of the Witly AI, which is a device of the user's own account.
    private static let ownUserID = "@user:one.example.com"
    /// Of each app, as older and as newer bridges call it.
    private static let bots: [String] = WitlyPlatformIdentity.selectable.flatMap { ["@\($0.rawValue)bot:one.example.com", "@\($0.rawValue)bot-1a2b3c4d:one.example.com"] }
    /// People whose IDs look like that of a bot.
    private static let similar = ["@whatsappbots:one.example.com", "@whatsappbot:elsewhere.example.com"]
    
    // MARK: Suggested
    
    @Test("No bot is suggested or takes the place of somebody, and neither is the user's own account")
    func suggested() async throws {
        let people = ["@whatsapp_447700900001:one.example.com", "@instagram_1001:one.example.com", "@slack_t01-u1234:one.example.com"]
        // Each app's chat has both of its bots in front of the person, as the list ends after five.
        var chats = [[String]]()
        for (index, person) in people.enumerated() {
            chats.append([Self.ownUserID, Self.bots[index * 2], Self.bots[index * 2 + 1], person])
        }
        chats.append([Self.ownUserID] + Self.similar)
        
        let suggested = try await makeClientProxy(chats: chats).recentConversationCounterparts()
        #expect(suggested.map(\.id) == people + Self.similar)
    }
    
    // MARK: Found
    
    @Test("The search finds no bot and not the user's own account, but everybody else")
    func found() async throws {
        let people = ["@whatsapp_447700900001:one.example.com", "@sam:one.example.com"] + Self.similar
        let users = try await search("example", results: Self.bots + [Self.ownUserID] + people)
        #expect(users.map(\.id) == people)
    }
    
    @Test("Somebody who types the whole ID of a bot still finds it, once", arguments: [
        "@whatsappbot:one.example.com", "@instagrambot-1a2b3c4d:one.example.com", "@slackbot-1a2b3c4d:one.example.com"
    ])
    func typed(bot: String) async throws {
        let users = try await search(bot, results: [bot])
        #expect(users.map(\.id) == [bot])
    }
    
    // MARK: - Private
    
    private func search(_ query: String, results: [String]) async throws -> [ElementX.UserProfile] {
        let clientProxy = ClientProxyMock(.init(userID: Self.ownUserID))
        clientProxy.searchUsersSearchTermLimitReturnValue = .success(.init(results: results.map { .init(userID: $0, displayName: "Somebody") }, limited: false))
        clientProxy.profileForReturnValue = .success(.init(userID: query, displayName: "Somebody"))
        return try await UserDiscoveryService(clientProxy: clientProxy).searchProfiles(with: query).get()
    }
    
    /// - Parameter chats: the IDs of the people in each private chat, the latest chat first.
    private func makeClientProxy(chats: [[String]]) async throws -> ClientProxy {
        let client = ClientSDKMock(.init(userID: Self.ownUserID))
        var roomIDs = [String]()
        var rooms = [String: RoomSDKMock]()
        for (index, userIDs) in chats.enumerated() {
            let id = "!\(index):one.example.com"
            roomIDs.append(id)
            rooms[id] = makeRoom(id: id, userIDs: userIDs)
        }
        client.getRecentlyVisitedRoomsReturnValue = roomIDs
        client.getRoomRoomIdClosure = { [rooms] in rooms[$0] }
        return try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                     userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
    }
    
    private func makeRoom(id: String, userIDs: [String]) -> RoomSDKMock {
        let members = RoomMembersIteratorSDKMock()
        members.lenReturnValue = UInt32(userIDs.count)
        members.nextChunkChunkSizeReturnValue = userIDs.map {
            RoomMember(userId: $0, displayName: "Somebody", avatarUrl: nil, status: nil, call: nil, membership: .join, isNameAmbiguous: false,
                       powerLevel: .value(value: 0), isIgnored: false, suggestedRoleForPowerLevel: .user, membershipChangeReason: nil, isServiceMember: false)
        }
        
        let room = RoomSDKMock(.init(membership: .joined))
        room.idReturnValue = id
        room.ownUserIdReturnValue = Self.ownUserID
        room.roomInfoReturnValue = .mock(id: id, isDirect: true)
        room.timelineWithConfigurationConfigurationReturnValue = TimelineSDKMock()
        room.membersNoSyncReturnValue = members
        room.membersFetchingGlobalProfilesReturnValue = members
        room.encryptionStateReturnValue = .notEncrypted
        return room
    }
}

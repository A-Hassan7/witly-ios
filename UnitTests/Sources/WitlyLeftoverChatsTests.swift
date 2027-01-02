//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// The homeserver is a stand-in, and every chat, name and token is invented.
final class WitlyLeftoverChatsTests {
    private nonisolated static let userID = "@user:one.example.com"
    /// Of `GET /bridges`. Nil if it fails.
    nonisolated static let unsureRows: [[String]?] = [[row("whatsapp")], [row("whatsapp", deploy: "DELETING")], [row("whatsapp", deploy: "PROVISIONING")], [row("whatsapp", deploy: "ERROR")],
                                                      [row("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT")], [row("whatsapp", deploy: "SOMETHING_NEW")],
                                                      [row("instagram", deploy: "DELETING")], [row("instagram", deploy: "PROVISIONING")], [row("instagram", deploy: "SOMETHING_NEW")],
                                                      [#"{"bridge_id":"b"}"#], nil]
    private static let whatsappBot = "@whatsappbot-1a2b3c4d:one.example.com"
    private static let instagramBot = "@instagrambot-1a2b3c4d:one.example.com"
    
    private let suite = "WitlyLeftoverChatsTests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let notificationCenter = NotificationCenter()
    private let syncs = PassthroughSubject<Void, Never>()
    private let homeserver = Homeserver()
    private let client = ClientSDKMock(.init(userID: WitlyLeftoverChatsTests.userID,
                                             session: .init(accessToken: "invented-token", refreshToken: nil, userId: WitlyLeftoverChatsTests.userID,
                                                            deviceId: "FIRST", homeserverUrl: "https://one.example.com",
                                                            oauthData: nil, slidingSyncVersion: .unstable)))
    private var rooms = [String: RoomSDKMock]()
    private let clock = TestClock()
    private var leftovers: WitlyLeftoverChats?
    /// Our server's answers. Nil if it fails.
    private var account: ProvisionStatusResponse? = WitlyLeftoverChatsTests.account()
    private var appRows: [String]?
    private var serverCalls = 0
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
    }
    
    isolated deinit {
        defaults.removePersistentDomain(forName: suite)
    }
    
    // MARK: - What goes
    
    @Test("A chat that the homeserver deleted goes, and the others stay")
    func deletedChat() async {
        setupLeftovers(chats: ["!gone", "!a", "!b"], joined: ["!a", "!b"])
        #expect(left.isEmpty)
        await sync()
        #expect(left == ["!gone"])
        #expect(homeserver.paths == ["/_matrix/client/v3/joined_rooms", "/_matrix/client/v3/rooms/!gone/state/m.room.member/\(Self.userID)"])
        #expect(homeserver.requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer invented-token" })
    }
    
    @Test("A chat that was left on another device goes too")
    func chatLeftElsewhere() async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        homeserver.answers["!gone"] = (200, #"{"membership":"leave"}"#)
        await sync()
        #expect(left == ["!gone"])
    }
    
    // MARK: - When it looks
    
    @Test("It waits for the first sync of a start, and later ones change nothing")
    func laterSyncs() async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        #expect(leftovers?.task == nil)
        #expect(homeserver.paths.isEmpty)
        homeserver.answers["!gone"] = (500, "")
        await sync()
        #expect(homeserver.paths.count == 2)
        await sync()
        #expect(homeserver.paths.count == 2)
    }
    
    @Test("It looks again when a chat app was removed, also during the first look")
    func removalDuringALook() async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        homeserver.answers["!gone"] = (500, "")
        client.roomsClosure = { [client, notificationCenter] in
            if client.roomsCallsCount == 1 {
                notificationCenter.post(name: .witlyChatAppRemoved, object: nil)
            }
            return client.roomsReturnValue
        }
        await sync()
        #expect(homeserver.paths.count { $0.hasSuffix("joined_rooms") } == 2)
        await removeApp()
        #expect(homeserver.paths.count { $0.hasSuffix("joined_rooms") } == 3)
    }
    
    @Test("A leave that fails isn't tried again before the next start, and the other chats still go")
    func failedLeave() async {
        setupLeftovers(chats: ["!first", "!second", "!a", "!b"], joined: ["!a", "!b"])
        rooms["!first"]?.leaveThrowableError = URLError(.timedOut)
        var attempts = 0
        rooms["!first"]?.membershipClosure = {
            attempts += 1
            return .joined
        }
        await sync()
        await sync()
        #expect(left == ["!second"])
        // Once for the list, and once right before the only try.
        #expect(attempts == 2)
        
        rooms["!first"]?.leaveThrowableError = nil
        startAgain()
        await sync()
        #expect(left.contains("!first"))
    }
    
    // MARK: - The homeserver's list
    
    @Test("Without the whole list nothing goes, also after a removal",
          arguments: [(500, #"{"joined_rooms":["!a"]}"#), (401, #"{"errcode":"M_UNKNOWN_TOKEN"}"#), (302, ""), (200, ""), (200, "{}"),
                      (200, #"{"joined_rooms":["!a""#), (200, #"{"joined_rooms":["!a",7]}"#)])
    func incompleteList(status: Int, body: String) async {
        setupLeftovers(chats: ["!gone", "!a"], joined: [])
        homeserver.list = (status, body)
        await sync()
        await removeApp()
        #expect(homeserver.paths.count == 2)
        #expect(left.isEmpty)
    }
    
    @Test("Without a connection nothing goes")
    func noConnection() async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        homeserver.list = nil
        await sync()
        #expect(left.isEmpty)
    }
    
    @Test("Up to half of the chats may be missing, and never all", arguments: [(["!a", "!b"], true), (["!a"], false), ([], false)])
    func manyMissing(joined: [String], isBelieved: Bool) async {
        setupLeftovers(chats: ["!one", "!two"] + joined, joined: joined)
        await sync()
        #expect(left == (isBelieved ? ["!one", "!two"] : []))
    }
    
    @Test("After a removal all may be missing, also at the next start, but not a day later or for another account")
    func manyMissingAfterARemoval() async {
        setupLeftovers(chats: ["!one", "!two"], joined: [])
        homeserver.answers = ["!one": (500, ""), "!two": (500, "")]
        await removeApp()
        #expect(homeserver.paths.count == 3)
        homeserver.answers = [:]
        
        clock.now += WitlyLeftoverChats.removalCounts + 1
        startAgain()
        await sync()
        #expect(left.isEmpty)
        
        clock.now -= 60
        startAgain(userID: "@other:one.example.com")
        await sync()
        #expect(left.isEmpty)
        
        startAgain()
        await sync()
        #expect(left == ["!one", "!two"])
    }
    
    // MARK: - An app that was removed elsewhere
    
    @Test("If our server says that an app isn't connected, its chats go although most are missing, and only those")
    func appRemovedElsewhere() async {
        setupLeftovers(chats: ["!whatsapp", "!asked", "!instagram", "!native", "!space", "!mixed", "!unread"], joined: [])
        makeChat("!whatsapp", from: [Self.whatsappBot])
        makeChat("!asked", from: [Self.whatsappBot])
        makeChat("!instagram", from: [Self.instagramBot])
        makeChat("!space", from: [Self.whatsappBot], isSpace: true)
        makeChat("!mixed", from: [Self.whatsappBot, Self.instagramBot])
        rooms["!unread"]?.roomInfoThrowableError = URLError(.unknown)
        homeserver.answers["!asked"] = (200, #"{"membership":"join"}"#)
        appRows = [Self.row("instagram")]
        await sync()
        #expect(left == ["!whatsapp"])
        // The list, and the two chats of the app.
        #expect(homeserver.paths.count == 3)
    }
    
    @Test("Nothing goes while the app is connected, or unless our server's answer is certain",
          arguments: WitlyLeftoverChatsTests.unsureRows)
    func appNotSurelyGone(rows: [String]?) async {
        setupLeftovers(chats: ["!one", "!two", "!a"], joined: ["!a"])
        makeChat("!one", from: [Self.whatsappBot])
        makeChat("!two", from: [Self.whatsappBot])
        appRows = rows
        await sync()
        #expect(homeserver.paths.count == 1)
        #expect(left.isEmpty)
        
        // With a clear answer they would go.
        appRows = []
        startAgain()
        await sync()
        #expect(left == ["!one", "!two"])
    }
    
    @Test("An empty list counts only for this account and while its homeserver is ready",
          arguments: [(ProvisionStatus.ready, "@other:one.example.com"), (.ready, nil), (.provisioning, "@user:one.example.com"), (.error, "@user:one.example.com"), (nil, nil)] as [(ProvisionStatus?, String?)])
    func otherAccount(status: ProvisionStatus?, matrixID: String?) async {
        setupLeftovers(chats: ["!one"], joined: [])
        makeChat("!one", from: [Self.whatsappBot])
        appRows = []
        account = status.map { Self.account(status: $0, matrixID: matrixID) }
        await sync()
        #expect(left.isEmpty)
    }
    
    @Test("Our server isn't asked if at most half of the chats are missing")
    func fewMissing() async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        appRows = [Self.row("whatsapp")]
        makeChat("!gone", from: [Self.whatsappBot])
        await sync()
        #expect(left == ["!gone"])
        #expect(serverCalls == 0)
    }
    
    // MARK: - New chats
    
    @Test("A chat that is new, or of which the phone doesn't know when the user came, stays, also after a removal",
          arguments: [([601, 601], true), ([601, nil], true), ([599, 9999], false), ([9999, 599], false), ([-60, 9999], false), ([nil, 9999], false)] as [([Int?], Bool)])
    func newChat(joinedAndMadeAgo: [Int?], goes: Bool) async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        rooms["!gone"]?.stateEventsEventTypeClosure = Self.state(joinedAgo: joinedAndMadeAgo[0], madeAgo: joinedAndMadeAgo[1])
        await sync()
        await removeApp()
        #expect(left.contains("!gone") == goes)
    }
    
    @Test("The age is that of the user's own coming, not of somebody else's")
    func somebodyElseCame() async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        rooms["!gone"]?.stateEventsEventTypeClosure = { type in
            type == .roomMember ? [Self.event(type, key: "@friend:one.example.com", ago: 9999), Self.event(type, key: Self.userID, ago: 5)] : []
        }
        await sync()
        #expect(left.isEmpty)
    }
    
    @Test("A chat that is joined while the homeserver answers isn't looked at")
    func joinedMeanwhile() async {
        setupLeftovers(chats: ["!a"], joined: ["!a"])
        let new = makeRoom("!new")
        homeserver.onList = { [client] in client.roomsReturnValue = [new] }
        await sync()
        #expect(homeserver.paths.count == 1)
        #expect(new.leaveCallsCount == 0)
    }
    
    @Test("Invitations and chats that are over are left alone", arguments: [Membership.invited, .knocked, .left, .banned])
    func notJoined(membership: Membership) async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        rooms["!gone"]?.membershipReturnValue = membership
        await sync()
        #expect(homeserver.paths.count == 1)
        #expect(left.isEmpty)
    }
    
    // MARK: - Right before a leave
    
    @Test("Unless the homeserver clearly says that the user isn't in it, a chat stays, also after a removal",
          arguments: [(200, #"{"membership":"join"}"#), (200, #"{"membership":"invite"}"#), (200, #"{"membership":"ban"}"#), (200, "{}"), (200, ""),
                      (404, ""), (404, #"{"errcode":"M_UNRECOGNIZED"}"#), (403, #"{"errcode":"M_FORBIDDEN"}"#), (403, #"{"errcode":"M_NOT_FOUND"}"#),
                      (401, #"{"errcode":"M_UNKNOWN_TOKEN"}"#), (429, #"{"errcode":"M_LIMIT_EXCEEDED"}"#), (500, ""), (302, "")])
    func unclearAnswer(status: Int, body: String) async {
        setupLeftovers(chats: ["!unclear", "!gone", "!a", "!b"], joined: ["!a", "!b"])
        homeserver.answers["!unclear"] = (status, body)
        await sync()
        await removeApp()
        #expect(rooms["!unclear"]?.leaveCallsCount == 0)
        // Which doesn't stop the others.
        #expect(left.contains("!gone"))
    }
    
    @Test("Each chat is asked about right before it is left, and a lost connection ends the look")
    func lostConnection() async {
        setupLeftovers(chats: ["!first", "!second", "!third", "!a", "!b", "!c"], joined: ["!a", "!b", "!c"])
        var asked = 0
        rooms["!first"]?.leaveClosure = { [homeserver] in asked = homeserver.paths.count }
        homeserver.silent = ["!second"]
        await sync()
        #expect(left == ["!first"])
        #expect(asked == 2)
        #expect(homeserver.paths.count == 3)
    }
    
    @Test("A chat that the user leaves meanwhile isn't left again")
    func leftMeanwhile() async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        var isAsked = false
        rooms["!gone"]?.membershipClosure = { isAsked ? .left : .joined }
        homeserver.onList = { isAsked = true }
        await sync()
        #expect(homeserver.paths.count == 2)
        #expect(left.isEmpty)
    }
    
    /// The SDK leaves them along with it.
    @Test("A chat stays while the user is in one that it replaced",
          arguments: [(Membership.joined, false), (.invited, false), (.left, true), (.banned, true)])
    func replacedChat(membership: Membership, goes: Bool) async {
        setupLeftovers(chats: ["!gone", "!a"], joined: ["!a"])
        let oldest = makeRoom("!oldest", membership: membership)
        let older = makeRoom("!older", membership: .left)
        older.predecessorRoomReturnValue = .init(roomId: "!oldest")
        rooms["!gone"]?.predecessorRoomReturnValue = .init(roomId: "!older")
        client.getRoomRoomIdClosure = { ["!older": older, "!oldest": oldest][$0] }
        await sync()
        #expect(left == (goes ? ["!gone"] : []))
    }
    
    // MARK: - In the app
    
    @Test("The client looks after its first sync")
    func clientProxy() async throws {
        setupLeftovers(chats: ["!a"], joined: ["!a"])
        let roomListService = RoomListServiceSDKMock(.init())
        client.ignoredUsersReturnValue = []
        client.syncServiceReturnValue = SyncServiceBuilderSDKMock(.init(syncService: SyncServiceSDKMock(.init(roomListService: roomListService))))
        client.roomsReturnValue = []
        let clientProxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                                userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        let listener = try #require(roomListService.stateListenerReceivedListener)
        
        let looks = PassthroughSubject<Bool, Never>()
        client.roomsClosure = {
            looks.send(true)
            return []
        }
        #expect(client.roomsCallsCount == 0)
        
        let look = deferFulfillment(looks) { $0 }
        listener.onUpdate(state: .running)
        try await look.fulfill()
        #expect(clientProxy.witlyHasSynced)
    }
    
    // MARK: - Helpers
    
    private var left: Set<String> {
        Set(rooms.filter { $0.value.leaveCallsCount > 0 && $0.value.leaveThrowableError == nil }.keys)
    }
    
    private func setupLeftovers(chats: [String], joined: [String]) {
        rooms = Dictionary(uniqueKeysWithValues: chats.map { ($0, makeRoom($0)) })
        client.roomsReturnValue = chats.compactMap { rooms[$0] }
        let ids = joined.map { #""\#($0)""# }.joined(separator: ",")
        homeserver.list = (200, #"{"joined_rooms":[\#(ids)]}"#)
        startAgain()
    }
    
    private func startAgain(userID: String = WitlyLeftoverChatsTests.userID) {
        let missingApps = WitlyMissingApps { [weak self] in
            guard let self else { throw CancellationError() }
            return try await askAccount()
        } apps: { [weak self] in
            guard let self else { throw CancellationError() }
            return try await askApps()
        }
        leftovers = WitlyLeftoverChats(actions: .init(client: client, server: .init { [homeserver] in try await homeserver.answer(to: $0) },
                                                      missingApps: missingApps),
                                       userID: userID, syncs: syncs.eraseToAnyPublisher(), notificationCenter: notificationCenter,
                                       defaults: defaults) { [clock] in clock.now }
    }
    
    private func askAccount() throws -> ProvisionStatusResponse {
        serverCalls += 1
        guard let account else { throw URLError(.timedOut) }
        return account
    }
    
    private func askApps() throws -> WitlyBridgeList {
        serverCalls += 1
        guard let appRows else { throw URLError(.timedOut) }
        return try JSONDecoder().decode(WitlyBridgeList.self, from: Data("[\(appRows.joined(separator: ","))]".utf8))
    }
    
    private func makeChat(_ id: String, from bots: [String], isSpace: Bool = false) {
        var info = RoomInfo.mock(id: id)
        info.creators = bots
        info.serviceMembers = bots
        info.isSpace = isSpace
        rooms[id]?.roomInfoReturnValue = info
    }
    
    private func sync() async {
        syncs.send()
        await leftovers?.task?.value
    }
    
    private func removeApp() async {
        notificationCenter.post(name: .witlyChatAppRemoved, object: nil)
        await leftovers?.task?.value
    }
    
    private func makeRoom(_ id: String, membership: Membership = .joined) -> RoomSDKMock {
        let room = RoomSDKMock(.init(membership: membership))
        room.idReturnValue = id
        room.stateEventsEventTypeClosure = Self.state(joinedAgo: 9999, madeAgo: 9999)
        room.roomInfoReturnValue = .mock(id: id)
        return room
    }
    
    private nonisolated static func account(status: ProvisionStatus = .ready, matrixID: String? = userID) -> ProvisionStatusResponse {
        .init(homeserverId: "invented", status: status, doublepuppetRegistered: true, serverName: nil, homeserverUrl: nil, matrixUserId: matrixID)
    }
    
    private nonisolated static func row(_ service: String, deploy: String = "READY", login: String = "CONNECTED", remote: String = "CONNECTED") -> String {
        #"{"service":"\#(service)","deploy_status":"\#(deploy)","registration_status":"REGISTERED","login_status":"\#(login)","#
            + #""remote_state":"\#(remote)","status_stale":false}"#
    }
    
    private nonisolated static func state(joinedAgo: Int?, madeAgo: Int?) -> @Sendable (StateEventType) async throws -> [RoomStateEvent] {
        { type in
            switch type {
            case .roomMember: [event(type, key: "@user:one.example.com", ago: joinedAgo)]
            case .roomCreate: [event(type, key: "", ago: madeAgo)]
            default: []
            }
        }
    }
    
    private nonisolated static func event(_ type: StateEventType, key: String, ago: Int?) -> RoomStateEvent {
        .init(eventType: type, stateKey: key, sender: "@user:one.example.com", contentJson: "{}", eventId: nil,
              timestamp: ago.map { UInt64((1_800_000_000 - $0) * 1000) })
    }
}

private final class TestClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
}

/// Says that a chat was deleted, unless told otherwise.
private final class Homeserver {
    /// Nil without a connection.
    var list: (Int, String)?
    /// About the user in a chat, by its ID.
    var answers = [String: (Int, String)]()
    /// The chats that it never answers about.
    var silent = Set<String>()
    var onList = { }
    private(set) var requests = [URLRequest]()
    
    var paths: [String] {
        requests.compactMap { $0.url?.path(percentEncoded: false) }
    }
    
    func answer(to request: URLRequest) throws -> (Data, URLResponse) {
        requests.append(request)
        guard let url = request.url else { throw URLError(.badURL) }
        let path = url.path(percentEncoded: false)
        let answer: (Int, String)
        if path.hasSuffix("/joined_rooms") {
            onList()
            guard let list else { throw URLError(.notConnectedToInternet) }
            answer = list
        } else {
            let chat = String(path.split(separator: "/")[4])
            guard !silent.contains(chat) else { throw URLError(.timedOut) }
            answer = answers[chat] ?? (404, #"{"errcode":"M_NOT_FOUND"}"#)
        }
        guard let response = HTTPURLResponse(url: url, statusCode: answer.0, httpVersion: nil, headerFields: nil) else { throw URLError(.badServerResponse) }
        return (Data(answer.1.utf8), response)
    }
}

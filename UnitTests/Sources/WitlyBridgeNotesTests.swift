//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import Synchronization
import Testing

/// The homeserver is a stand-in, and every name, note and token is invented.
nonisolated struct WitlyBridgeNotesTests {
    private static var session: Session {
        Session(accessToken: "invented-token", refreshToken: nil, userId: "@user:one.example.com", deviceId: "FIRST",
                homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .unstable)
    }
    
    // MARK: - What a note says
    
    @Test(arguments: [(#"{"com.beeper.message_request":true}"#, WitlyBridgeNote(isRequest: true)),
                      (#"{"com.beeper.user_blocked":true}"#, WitlyBridgeNote(isBlocked: true)),
                      (#"{"com.beeper.message_request":true,"com.beeper.user_blocked":true}"#, WitlyBridgeNote(isRequest: true, isBlocked: true)),
                      // The bridge leaves out what isn't so.
                      (#"{"id":"1"}"#, WitlyBridgeNote()),
                      (#"{"com.beeper.message_request":false}"#, WitlyBridgeNote()),
                      (#"{"com.beeper.message_request":"yes"}"#, WitlyBridgeNote())])
    func theMarksOfTheBridgeAreRead(channel: String, note: WitlyBridgeNote) async {
        let answer = Self.answer(["!a:example.com": [Self.event(channel: channel)]])
        #expect(await Self.notes(["!a:example.com"], answer: answer) == ["!a:example.com": note])
    }
    
    @Test
    func aChatWithoutANoteHasAnEmptyOne() async {
        let bot = #""sender":"\#(Self.bot)""#
        let rooms = #"{"pos":"1","rooms":{"!none:example.com":{},"!empty:example.com":{"required_state":[]},"#
            + #""!gone:example.com":{"required_state":[\#(Self.creation()),{"type":"m.bridge",\#(bot),"content":{}}]},"#
            + #""!other:example.com":{"required_state":[\#(Self.creation()),{"type":"m.room.name",\#(bot),"#
            + #""content":{"channel":{"com.beeper.message_request":true}}}]}}}"#
        let ids = ["!none:example.com", "!empty:example.com", "!gone:example.com", "!other:example.com"]
        #expect(await Self.notes(ids, answer: rooms) == Dictionary(uniqueKeysWithValues: ids.map { ($0, WitlyBridgeNote()) }))
    }
    
    /// As after a bridge was set up again.
    @Test
    func theNewestOfSeveralNotesCounts() async {
        let old = Self.event(channel: #"{"com.beeper.message_request":true}"#, time: 1)
        let new = Self.event(channel: "{}", time: 2)
        for events in [[old, new], [new, old]] {
            #expect(await Self.notes(["!a:example.com"], answer: Self.answer(["!a:example.com": events])) == ["!a:example.com": .init()])
        }
    }
    
    // MARK: - Who wrote a note
    
    @Test(arguments: ["@user:one.example.com", "@other:one.example.com", "@instagram_12:one.example.com", "@instagrambot-1a2b3c4d:one.example.com",
                      "@instagrambot:two.example.com"])
    func aForgedNoteDoesntCountAlsoIfItIsNewer(sender: String) async {
        let id = "!a:example.com"
        let request = Self.event(channel: #"{"com.beeper.message_request":true}"#, time: 1)
        let forged = Self.event(channel: #"{"com.beeper.user_blocked":true}"#, time: 2, sender: sender)
        #expect(await Self.notes([id], answer: Self.answer([id: [request, forged]])) == [id: .init(isRequest: true)])
        #expect(await Self.notes([id], answer: Self.answer([id: [forged]])) == [id: .init()])
    }
    
    /// Somebody else can name the bot as another creator, but not make the chat as the bot.
    @Test(arguments: ["@other:one.example.com", "@instagrambot:two.example.com", nil])
    func inAChatTheBotDidntMakeNoNoteCounts(creator: String?) async {
        let id = "!a:example.com"
        let marks = #"{"com.beeper.message_request":true,"com.beeper.user_blocked":true}"#
        for sender in [Self.bot, creator ?? Self.bot] {
            let answer = Self.answer([id: [Self.event(channel: marks, sender: sender)]], creator: creator)
            #expect(await Self.notes([id], answer: answer) == [id: .init()])
        }
    }
    
    @Test(arguments: ["@instagrambot-1a2b3c4d:one.example.com", "@whatsappbot-1a2b3c4d:one.example.com"])
    func theBotOfEachBridgeCounts(bot: String) async {
        let answer = Self.answer(["!a:example.com": [Self.event(channel: #"{"com.beeper.user_blocked":true}"#, sender: bot)]], creator: bot)
        #expect(await Self.notes(["!a:example.com"], answer: answer) == ["!a:example.com": .init(isBlocked: true)])
    }
    
    // MARK: - Without an answer
    
    @Test
    func aChatTheHomeserverSaysNothingAboutIsLeftOut() async {
        let answer = Self.answer(["!a:example.com": [Self.event(channel: "{}")], "!not_asked:example.com": []])
        #expect(await Self.notes(["!a:example.com", "!b:example.com"], answer: answer) == ["!a:example.com": .init()])
        #expect(await Self.notes(["!a:example.com"], answer: #"{"pos":"1"}"#).isEmpty)
    }
    
    @Test(arguments: [(500, #"{"rooms":{"!a:example.com":{}}}"#), (401, #"{"errcode":"M_UNKNOWN_TOKEN"}"#), (302, ""), (200, "not json"), (200, "")])
    func aFailureIsNoAnswer(status: Int, body: String) async {
        #expect(await Self.notes(["!a:example.com"], answer: body, status: status).isEmpty)
    }
    
    @Test
    func aBrokenConnectionIsNoAnswerAndIsNotTriedAgain() async {
        let count = Mutex(0)
        let notes = WitlyBridgeNotes { _ in
            count.withLock { $0 += 1 }
            throw URLError(.timedOut)
        }
        #expect(await notes.notes(of: (0..<250).map { "!\($0):example.com" }, session: Self.session).isEmpty)
        #expect(count.withLock { $0 } == 1)
    }
    
    @Test
    func aServerThatNeverFinishesIsNoAnswer() async {
        let notes = WitlyBridgeNotes(timeLimit: 0.05) { request in
            try await Task.sleep(for: .seconds(60))
            return try Self.response(to: request, #"{"rooms":{"!a:example.com":{}}}"#)
        }
        let start = ContinuousClock.now
        #expect(await notes.notes(of: ["!a:example.com"], session: Self.session).isEmpty)
        #expect(ContinuousClock.now - start < .seconds(30))
    }
    
    // MARK: - What is sent
    
    @Test
    func itAsksForTheNoteAloneOnAConnectionOfItsOwn() async throws {
        let request = try #require(await Self.requests(for: ["!a:example.com"]).first)
        #expect(request.httpMethod == "POST")
        #expect(request.timeoutInterval == 10)
        // The chat isn't in the address, which servers write down.
        #expect(request.url?.absoluteString == "https://one.example.com/_matrix/client/unstable/org.matrix.simplified_msc3575/sync?timeout=0")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer invented-token")
        
        let data = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? NSDictionary)
        #expect(body == ["conn_id": "witly-notes",
                         "room_subscriptions": ["!a:example.com": ["required_state": [["m.bridge", "*"], ["m.room.create", ""]], "timeline_limit": 0]]] as NSDictionary)
    }
    
    @Test
    func manyChatsAreAskedAboutInParts() async throws {
        let ids = (0..<250).map { "!\($0):example.com" }
        let requests = await Self.requests(for: ids)
        let parts = try requests.map { request in
            let body = try JSONSerialization.jsonObject(with: #require(request.httpBody)) as? [String: Any]
            return try #require(body?["room_subscriptions"] as? [String: Any]).keys
        }
        #expect(parts.map(\.count) == [100, 100, 50])
        #expect(Set(parts.joined()) == Set(ids))
    }
    
    @Test
    func theTokenOnlyGoesToTheHomeserverOverHTTPS() async {
        var insecure = Self.session
        insecure.homeserverUrl = "http://one.example.com"
        #expect(await Self.requests(for: ["!a:example.com"], session: insecure).isEmpty)
        #expect(await Self.requests(for: []).isEmpty)
    }
    
    // MARK: - Since when somebody is blocked
    
    /// The newest first, as the homeserver sends them.
    @Test
    func theDateIsThatOfTheChangeAndNotOfALaterNote() async {
        let blocked = #"{"com.beeper.user_blocked":true}"#
        let events = [Self.event(channel: blocked, time: 9000), Self.event(channel: blocked, time: 5000),
                      Self.event(channel: "{}", time: 2000), Self.event(channel: blocked, time: 1000)]
        #expect(await Self.blockedSince(events) == Date(timeIntervalSince1970: 5))
    }
    
    /// Nor is there a date if they aren't blocked, or if the change isn't among the newest notes.
    @Test
    func withoutTheChangeThereIsNoDate() async {
        let blocked = #"{"com.beeper.user_blocked":true}"#
        #expect(await Self.blockedSince([Self.event(channel: blocked, time: 9000)]) == nil)
        #expect(await Self.blockedSince([Self.event(channel: "{}", time: 9000), Self.event(channel: blocked, time: 5000)]) == nil)
        #expect(await Self.blockedSince([]) == nil)
        #expect(await Self.blockedSince([Self.event(channel: blocked), Self.event(channel: "{}")], status: 500) == nil)
    }
    
    @Test(arguments: ["@user:one.example.com", "@instagram_12:one.example.com", "@instagrambot:two.example.com"])
    func aForgedNoteGivesNoDate(sender: String) async {
        let blocked = #"{"com.beeper.user_blocked":true}"#
        let events = [Self.event(channel: blocked, time: 9000), Self.event(channel: "{}", time: 8000, sender: sender),
                      Self.event(channel: blocked, time: 5000), Self.event(channel: "{}", time: 2000)]
        #expect(await Self.blockedSince(events) == Date(timeIntervalSince1970: 5))
    }
    
    @Test
    func theDateIsAskedForWithTheNotesAlone() async throws {
        let requests = Mutex([URLRequest]())
        _ = await WitlyBridgeNotes { request in
            requests.withLock { $0.append(request) }
            return try Self.response(to: request, #"{"chunk":[]}"#)
        }.blockedSince(in: "!a:example.com", session: Self.session)
        
        #expect(requests.withLock { $0.count } == 1)
        let request = try #require(requests.withLock { $0.first })
        #expect(request.httpMethod == "GET")
        #expect(request.httpBody == nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer invented-token")
        let components = try #require(request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) })
        #expect(components.host == "one.example.com")
        #expect(components.path == "/_matrix/client/v3/rooms/!a:example.com/messages")
        #expect(components.queryItems == [.init(name: "dir", value: "b"), .init(name: "limit", value: "100"), .init(name: "filter", value: #"{"types":["m.bridge"]}"#)])
    }
    
    // MARK: - Private
    
    private static func blockedSince(_ events: [String], status: Int = 200) async -> Date? {
        let answer = #"{"chunk":[\#(events.joined(separator: ","))]}"#
        return await WitlyBridgeNotes { try response(to: $0, answer, status: status) }.blockedSince(in: "!a:example.com", session: session)
    }
    
    private static let bot = "@instagrambot:one.example.com"
    
    private static func event(channel: String, time: Int = 1, sender: String = bot) -> String {
        #"{"type":"m.bridge","state_key":"one.example.com/instagram","sender":"\#(sender)","origin_server_ts":\#(time),"#
            + #""content":{"bridgebot":"@instagrambot:one.example.com","channel":\#(channel)}}"#
    }
    
    private static func creation(by creator: String = bot) -> String {
        #"{"type":"m.room.create","state_key":"","sender":"\#(creator)","origin_server_ts":0,"#
            + #""content":{"room_version":"12","additional_creators":["\#(bot)"]}}"#
    }
    
    private static func answer(_ rooms: [String: [String]], creator: String? = bot) -> String {
        let rooms = rooms.map { id, events in
            #""\#(id)":{"initial":true,"required_state":[\#((events + [creator].compactMap(\.self).map(creation)).joined(separator: ","))]}"#
        }
        return #"{"pos":"1","rooms":{\#(rooms.joined(separator: ","))}}"#
    }
    
    private static func notes(_ ids: [String], answer: String, status: Int = 200) async -> [String: WitlyBridgeNote] {
        await WitlyBridgeNotes { try response(to: $0, answer, status: status) }.notes(of: ids, session: session)
    }
    
    private static func requests(for ids: [String], session: Session = Self.session) async -> [URLRequest] {
        let requests = Mutex([URLRequest]())
        _ = await WitlyBridgeNotes { request in
            requests.withLock { $0.append(request) }
            return try response(to: request, #"{"rooms":{}}"#)
        }.notes(of: ids, session: session)
        return requests.withLock { $0 }
    }
    
    private static func response(to request: URLRequest, _ body: String, status: Int = 200) throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        return try (Data(body.utf8), #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
    }
}

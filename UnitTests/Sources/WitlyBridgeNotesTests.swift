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
                homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .native)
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
        let rooms = #"{"pos":"1","rooms":{"!none:example.com":{},"!empty:example.com":{"required_state":[]},"#
            + #""!gone:example.com":{"required_state":[{"type":"m.bridge","content":{}}]},"#
            + #""!other:example.com":{"required_state":[{"type":"m.room.name","content":{"channel":{"com.beeper.message_request":true}}}]}}}"#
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
    
    // MARK: - What is sent
    
    @Test
    func itAsksForTheNoteAloneOnAConnectionOfItsOwn() async throws {
        let request = try #require(await Self.requests(for: ["!a:example.com"]).first)
        #expect(request.httpMethod == "POST")
        #expect(request.timeoutInterval == 10)
        // The chat isn't in the address, which servers write down.
        #expect(request.url?.absoluteString == "https://one.example.com/_matrix/client/unstable/org.matrix.simplified_msc3575/sync?timeout=0")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer invented-token")
        
        let body = try #require(JSONSerialization.jsonObject(with: #require(request.httpBody)) as? NSDictionary)
        #expect(body == ["conn_id": "witly-notes",
                         "room_subscriptions": ["!a:example.com": ["required_state": [["m.bridge", "*"]], "timeline_limit": 0]]] as NSDictionary)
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
    
    // MARK: - Private
    
    private static func event(channel: String, time: Int = 1) -> String {
        #"{"type":"m.bridge","state_key":"one.example.com/instagram","sender":"@instagrambot:one.example.com","origin_server_ts":\#(time),"#
            + #""content":{"bridgebot":"@instagrambot:one.example.com","channel":\#(channel)}}"#
    }
    
    private static func answer(_ rooms: [String: [String]]) -> String {
        let rooms = rooms.map { #""\#($0)":{"initial":true,"required_state":[\#($1.joined(separator: ","))]}"# }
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

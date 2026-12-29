//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing

/// The cards of `GET /ai/stream/{key}`, from today's server, an older one and a newer one. Everything here is invented.
@MainActor
struct WitlyTypedRepliesTests {
    private let end = Date(timeIntervalSince1970: 1_798_632_000) // 2026-12-30T12:00:00Z
    
    // MARK: - Reading the stream
    
    @Test
    func aCardHasItsOwnIDAndEnd() async throws {
        let cards = try await read([Self.card(0, "First", tone: "dry"), Self.card(1, "Second")])
        #expect(cards == [.init(id: "r1:0", text: "First", tone: "dry", expiresAt: end),
                          .init(id: "r1:1", text: "Second", tone: nil, expiresAt: end)])
    }
    
    @Test
    func anOlderServerSendsNoneOfTheNewFields() async throws {
        let cards = try await read([#"{"index":0,"text":"First","tone":"dry"}"#, #"{"index":1,"text":"Second"}"#])
        #expect(cards == [.init(id: "0", text: "First", tone: "dry"), .init(id: "1", text: "Second", tone: nil)])
    }
    
    @Test
    func unknownFormatsAreSkippedWithOrWithoutText() async throws {
        let cards = try await read([#"{"index":0,"id":"r1:0","format":"meme","text":"Idea"}"#,
                                    #"{"id":"r1:1","format":"video","scene":{"length":5}}"#,
                                    Self.card(2, "Third")])
        #expect(cards.map(\.id) == ["r1:2"])
    }
    
    @Test
    func aCardWithAnEndThatCannotBeReadStillShows() async throws {
        let cards = try await read([#"{"index":0,"text":"First","id":"r1:0","format":"text","expires_at":"soon"}"#,
                                    #"{"index":1,"text":"Second","id":null,"format":null,"expires_at":null}"#])
        #expect(cards == [.init(id: "r1:0", text: "First", tone: nil), .init(id: "1", text: "Second", tone: nil)])
    }
    
    // MARK: - Showing the cards
    
    @Test
    func cardsKeepTheirPlaceWhenMoreArrive() {
        var state = WitlyRoomSuggestionsState(phase: .generating)
        state.add(.init(id: "r1:1", text: "Second", tone: nil))
        state.add(.init(id: "r1:0", text: "First", tone: nil))
        #expect(state.phase == .streaming)
        #expect(state.suggestions.map(\.id) == ["r1:1", "r1:0"])
        
        // The stream can be read again from its start.
        state.add(.init(id: "r1:1", text: "Second", tone: nil))
        state.add(.init(id: "r1:2", text: "Third", tone: nil))
        #expect(state.suggestions.map(\.id) == ["r1:1", "r1:0", "r1:2"])
    }
    
    @Test
    func aRoundShowsOnlyTheCardsItKnows() async throws {
        let state = try await generate([Self.card(0, "First"), #"{"index":1,"id":"r1:1","format":"meme"}"#, Self.card(2, "Third")])
        #expect(state.phase == .ready)
        #expect(state.suggestions.map(\.text) == ["First", "Third"])
    }
    
    @Test
    func aRoundFromAnOlderServerShowsAsBefore() async throws {
        let state = try await generate([#"{"index":0,"text":"First"}"#, #"{"index":1,"text":"Second"}"#])
        #expect(state.phase == .ready)
        #expect(state.suggestions.map(\.text) == ["First", "Second"])
    }
    
    @Test
    func aRoundWithOnlyUnknownCardsIsNotAFailure() async throws {
        #expect(try await generate([#"{"index":0,"id":"r1:0","format":"meme"}"#]) == .idle)
    }
    
    @Test
    func aRoundWithoutCardsStillFails() async throws {
        #expect(try await generate([]).phase == .failed)
    }
    
    // MARK: - Helpers
    
    private static func card(_ index: Int, _ text: String, tone: String? = nil) -> String {
        let tone = tone.map { #","tone":"\#($0)""# } ?? ""
        return #"{"index":\#(index),"text":"\#(text)"\#(tone),"id":"r1:\#(index)","format":"text","expires_at":"2026-12-30T12:00:00Z"}"#
    }
    
    private func read(_ cards: [String]) async throws -> [WitlySuggestion] {
        var suggestions: [WitlySuggestion] = []
        for try await event in WitlyAIStreamClient(urlSession: makeSession(cards)).stream(streamKey: "key") {
            if case .suggestion(let suggestion) = event {
                suggestions.append(suggestion)
            }
        }
        return suggestions
    }
    
    /// What the bar shows once the round is over.
    private func generate(_ cards: [String]) async throws -> WitlyRoomSuggestionsState {
        let urlSession = makeSession(cards)
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                      timelineController: TimelineControllerMock(.init()),
                                                      apiClient: AGChatAPIClient(session: session, urlSession: urlSession),
                                                      streamClient: .init(urlSession: urlSession),
                                                      styleControlsStore: WitlyStyleControlsStore(clientProxy: ClientProxyMock(.init())))
        viewModel.generate()
        let start = ContinuousClock.now
        while [.generating, .streaming].contains(viewModel.state.phase), start.duration(to: .now) < .seconds(10) {
            try await Task.sleep(for: .milliseconds(5))
        }
        return viewModel.state
    }
    
    private func makeSession(_ cards: [String]) -> URLSession {
        let events = cards.map { "event: suggestion\ndata: \($0)\n\n" }.joined()
        RepliesURLProtocol.stream = events + "event: done\ndata: {\"total\":\(cards.count),\"tokens_used\":1,\"request_id\":\"r1\"}\n\n"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RepliesURLProtocol.self]
        return URLSession(configuration: configuration)
    }
}

/// Accepts every request for suggestions, and answers with `stream` when its stream is opened.
private final nonisolated class RepliesURLProtocol: URLProtocol {
    private static let state = OSAllocatedUnfairLock(initialState: "")
    
    static var stream: String {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        let isStream = url.path().contains("/ai/stream/")
        guard let response = HTTPURLResponse(url: url, statusCode: isStream ? 200 : 202, httpVersion: nil, headerFields: nil) else { return }
        let body = isStream ? Self.stream : #"{"task_id":"t1","stream_key":"key","request_id":"r1"}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

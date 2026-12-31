//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing
import UIKit

/// The cards of `GET /ai/stream/{key}`, from today's server, an older one and a newer one. Everything here is invented.
@MainActor @Suite(.serialized)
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
    
    // MARK: - After their end
    
    @Test
    func cardsShowUntilTheyEnd() async throws {
        let clock = Clock(now: end.addingTimeInterval(-0.05))
        let viewModel = try await finishedRound([Self.card(0, "First"), Self.card(1, "Second")], clock: clock)
        try await Task.sleep(for: .milliseconds(200))
        #expect(viewModel.state.suggestions.count == 2)
        
        // The chat stays open. Nothing is asked for again.
        clock.now = end
        try await waitUntil { viewModel.state == .idle }
        #expect(RepliesURLProtocol.requestCount == 2)
    }
    
    @Test
    func onlyTheCardsThatEndedGo() async throws {
        let clock = Clock(now: end.addingTimeInterval(-60))
        let later = Self.card(1, "Second").replacingOccurrences(of: "12:00:00Z", with: "13:00:00Z")
        let viewModel = try await finishedRound([Self.card(0, "First"), later, #"{"index":2,"text":"No end"}"#], clock: clock)
        
        clock.now = end
        returnFromBackground()
        #expect(viewModel.state.phase == .ready)
        #expect(viewModel.state.suggestions.map(\.text) == ["Second", "No end"])
    }
    
    @Test
    func endedCardsAreGoneWhenTheAppReturns() async throws {
        let clock = Clock(now: end.addingTimeInterval(-24 * 60 * 60))
        let viewModel = try await finishedRound([Self.card(0, "First")], clock: clock)
        
        clock.now = end.addingTimeInterval(-60)
        returnFromBackground()
        #expect(viewModel.state.suggestions.count == 1)
        
        clock.now = end.addingTimeInterval(24 * 60 * 60)
        returnFromBackground()
        #expect(viewModel.state == .idle)
        #expect(RepliesURLProtocol.requestCount == 2)
    }
    
    @Test
    func cardsWithoutAnEndStay() async throws {
        let clock = Clock(now: end)
        let viewModel = try await finishedRound([#"{"index":0,"text":"First"}"#], clock: clock)
        
        clock.now = end.addingTimeInterval(7 * 24 * 60 * 60)
        returnFromBackground()
        #expect(viewModel.state.phase == .ready)
        #expect(viewModel.state.suggestions.count == 1)
    }
    
    // MARK: - The idea card
    
    @Test("The first card of a round shows above the field, until it ends")
    func ideaCardUntilItEnds() async throws {
        let clock = Clock(now: end.addingTimeInterval(-60))
        let composer = ComposerToolbarViewModel.mock()
        let viewModel = try await finishedRound([Self.card(0, "First"), Self.card(1, "Second")], clock: clock, composer: composer)
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.idea?.text == "First")
        #expect(viewModel.fieldMascot == .idea)
        
        viewModel.fieldMascotTapped()
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascot == .rest)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        
        clock.now = end
        returnFromBackground()
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascot == .rest)
    }
    
    @Test("When the idea on the card ends, the card goes, and the next one waits for a tap")
    func nextIdeaDoesNotTakeThePlace() async throws {
        let clock = Clock(now: end.addingTimeInterval(-60))
        let viewModel = try await finishedRound([Self.card(0, "First"), #"{"index":1,"text":"Second"}"#], clock: clock, composer: .mock())
        #expect(viewModel.isIdeaShowing)
        
        clock.now = end
        returnFromBackground()
        #expect(!viewModel.isIdeaShowing)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.idea?.text == "Second")
    }
    
    @Test("After an idea was used and sent, the mascot offers none, and a tap opens its menu to get a new one")
    func ideaCardAfterSending() async throws {
        let viewModel = try await finishedRound([Self.card(0, "First"), Self.card(1, "Second")], clock: .init(now: end.addingTimeInterval(-60)), composer: .mock())
        try viewModel.insertSuggestion(#require(viewModel.idea))
        viewModel.ideaCard?.userAnswered()
        #expect(viewModel.idea == nil)
        #expect(viewModel.fieldMascot == .rest)
        
        viewModel.fieldMascotTapped()
        #expect(viewModel.isMascotMenuPresented)
        #expect(viewModel.mascotMenuIdea == nil, "the menu says \"Get an idea\"")
        #expect(!viewModel.isPanelPresented)
    }
    
    @Test("A round that starts by itself without a message since the opening leaves its idea waiting")
    func ideaCardAfterOpening() async throws {
        let viewModel = try await finishedRound([#"{"index":0,"text":"First"}"#], clock: .init(now: .distantFuture), composer: .mock(), isAutomatic: true)
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.hasWaitingIdea)
        #expect(viewModel.fieldMascot == .idea)
        
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        viewModel.fieldMascotTapped()
        #expect(viewModel.fieldMascot == .rest)
    }
    
    @Test("Asking for ideas shows the one that is there, and asks for no other")
    func askForAnIdeaThatIsThere() async throws {
        let viewModel = try await finishedRound([#"{"index":0,"text":"First"}"#], clock: .init(now: end), composer: .mock(), isAutomatic: true)
        #expect(!viewModel.isIdeaShowing)
        
        viewModel.showIdeas()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.phase == .ready)
        #expect(RepliesURLProtocol.requestCount == 2)
    }
    
    @Test("Asking for ideas after one was used and sent makes new ones")
    func askAfterSendingAnIdea() async throws {
        let viewModel = try await finishedRound([#"{"index":0,"text":"First"}"#], clock: .init(now: end), composer: .mock())
        try viewModel.insertSuggestion(#require(viewModel.idea))
        viewModel.ideaCard?.userAnswered()
        #expect(viewModel.idea == nil)
        
        viewModel.showIdeas()
        #expect(viewModel.state.phase == .generating)
        try await waitUntil { viewModel.isIdeaShowing }
    }
    
    @Test("Only a message that comes in before the user's eyes brings the card up", arguments: [(1, false), (60, true)] as [(TimeInterval, Bool)])
    func messageAfterOpening(secondsAfterOpening: TimeInterval, isShowing: Bool) async throws {
        let clock = Clock(now: end)
        let timelineController = TimelineControllerMock(.init())
        let viewModel = makeViewModel([#"{"index":0,"text":"First"}"#], clock: clock, composer: .mock(), timelineController: timelineController)
        
        clock.now = end.addingTimeInterval(secondsAfterOpening)
        // Its own time is from another clock, and doesn't count.
        receive(at: .distantFuture, in: timelineController)
        viewModel.generate(isAutomatic: true)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing == isShowing)
        #expect(viewModel.hasWaitingIdea == !isShowing)
        viewModel.stop()
    }
    
    @Test("An idea about the chat waits while the user replies to a message of their own, unless they asked for it then")
    func replyToOwnMessage() async throws {
        let clock = Clock(now: end)
        let timelineController = TimelineControllerMock(.init())
        let viewModel = makeViewModel([#"{"index":0,"text":"First"}"#], clock: clock, composer: .mock(), timelineController: timelineController)
        clock.now = end.addingTimeInterval(60)
        receive(at: .distantFuture, in: timelineController)
        viewModel.generate(isAutomatic: true)
        // Like one of their own, it has no reply target.
        viewModel.composerReplyChanged(eventID: "$own")
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.hasWaitingIdea)
        
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        viewModel.composerReplyChanged(eventID: nil)
        #expect(!viewModel.isIdeaShowing)
        viewModel.stop()
    }
    
    @Test("Coming back to the app counts as opening the chat")
    func messageAfterReturning() async throws {
        let clock = Clock(now: end)
        let timelineController = TimelineControllerMock(.init())
        let viewModel = makeViewModel([#"{"index":0,"text":"First"}"#], clock: clock, composer: .mock(), timelineController: timelineController)
        
        clock.now = end.addingTimeInterval(60)
        receive(at: .distantFuture, in: timelineController)
        clock.now = end.addingTimeInterval(600)
        returnFromBackground()
        viewModel.generate(isAutomatic: true)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.hasWaitingIdea)
        viewModel.stop()
    }
    
    @Test("A round without any card is no failure for the idea card")
    func ideaCardWithoutCards() async throws {
        let viewModel = try await finishedRound([], clock: .init(now: end), composer: .mock())
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.ideaCard?.note == .nothing)
    }
    
    // MARK: - Helpers
    
    private final class Clock {
        var now: Date
        
        init(now: Date) {
            self.now = now
        }
    }
    
    private func returnFromBackground() {
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
    }
    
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
        try await finishedRound(cards, clock: .init(now: end.addingTimeInterval(-60))).state
    }
    
    private func finishedRound(_ cards: [String], clock: Clock,
                               composer: ComposerToolbarViewModel? = nil, isAutomatic: Bool = false) async throws -> WitlyRoomSuggestionsViewModel {
        let viewModel = makeViewModel(cards, clock: clock, composer: composer)
        viewModel.generate(isAutomatic: isAutomatic)
        try await waitUntil { ![.generating, .streaming].contains(viewModel.state.phase) }
        return viewModel
    }
    
    /// Somebody writes to the chat.
    private func receive(at date: Date, in timelineController: TimelineControllerMock) {
        let item = TextRoomTimelineItem(id: .event(uniqueID: .init("$1"), eventOrTransactionID: .eventID("$1")), timestamp: date,
                                        isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: "@sam:b"),
                                        content: .init(body: "Keys?"))
        timelineController.callbacks.send(.updatedTimelineItems(timelineItems: [item], isSwitchingTimelines: false))
    }
    
    private func makeViewModel(_ cards: [String], clock: Clock, composer: ComposerToolbarViewModel?,
                               timelineController: TimelineControllerMock = .init(.init())) -> WitlyRoomSuggestionsViewModel {
        let urlSession = makeSession(cards)
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                      timelineController: timelineController,
                                                      apiClient: AGChatAPIClient(session: session, urlSession: urlSession),
                                                      streamClient: .init(urlSession: urlSession),
                                                      styleControlsStore: WitlyStyleControlsStore(),
                                                      now: { clock.now })
        viewModel.ideaCard = composer.map { WitlyIdeaCard(composer: $0.context) }
        return viewModel
    }
    
    private func makeSession(_ cards: [String]) -> URLSession {
        let events = cards.map { "event: suggestion\ndata: \($0)\n\n" }.joined()
        RepliesURLProtocol.requestCount = 0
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
    
    private static let requests = OSAllocatedUnfairLock(initialState: 0)
    
    /// Since the round was set up. One round takes two: asking, and reading the stream.
    static var requestCount: Int {
        get { requests.withLock { $0 } }
        set { requests.withLock { $0 = newValue } }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        // Ideas are asked for beside every round, and have tests of their own.
        guard !url.path().hasSuffix("/ideas") else {
            client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
            return
        }
        Self.requests.withLock { $0 += 1 }
        let isStream = url.path().contains("/ai/stream/")
        guard let response = HTTPURLResponse(url: url, statusCode: isStream ? 200 : 202, httpVersion: nil, headerFields: nil) else { return }
        let body = isStream ? Self.stream : #"{"task_id":"t1","stream_key":"key","request_id":"r1"}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

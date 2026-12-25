//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

@MainActor
struct WitlyAskTests {
    // MARK: - Decoding
    
    @Test
    func answerDecodes() throws {
        let event = try WitlyAskEvent(raw("answer", #"{"text":"On Friday [1].","sources":[{"number":1,"room_id":"!a:b","event_id":"$1","timestamp":5}],"found":true,"create":null}"#))
        
        #expect(event == .answer(.init(text: "On Friday [1].", sources: [.init(number: 1, roomID: "!a:b", eventID: "$1")])))
    }
    
    @Test
    func answerWithARequestToCreateDecodes() throws {
        let event = try WitlyAskEvent(raw("answer", #"{"text":"Add a photo.","sources":[],"found":true,"create":{"kind":"video","prompt":"They wave","aspect_ratio":null,"seconds":8,"from_last":true}}"#))
        
        guard case let .answer(answer) = event else { throw TestError.unexpected }
        #expect(answer.create == .init(kind: .video, prompt: "They wave", seconds: 8, fromLast: true))
    }
    
    @Test
    func anUnknownKindToCreateLeavesTheText() throws {
        let event = try WitlyAskEvent(raw("answer", #"{"text":"Add a photo.","create":{"kind":"song","prompt":"La"}}"#))
        
        #expect(event == .answer(.init(text: "Add a photo.")))
    }
    
    @Test
    func unknownEventsAreIgnoredAndErrorsThrow() throws {
        #expect(try WitlyAskEvent(raw("step", #"{"kind":"dancing"}"#)) == nil)
        #expect(try WitlyAskEvent(raw("usage", "{}")) == nil)
        #expect(throws: WitlyAskError.failed) { try WitlyAskEvent(raw("error", #"{"code":"x"}"#)) }
    }
    
    // MARK: - Text
    
    @Test
    func sourceNumbersBecomeLinksAndAreLeftOutOfCopies() throws {
        let answer = WitlyAskAnswer(text: "Friday [1], not Saturday [7].", sources: [.init(number: 1, roomID: "!a:b", eventID: "$1")])
        let text = WitlyAskAnswerView.attributedText(for: answer)
        
        // A number without a source points nowhere.
        #expect(String(text.characters) == "Friday ①, not Saturday .")
        let link = try #require(text.runs.compactMap(\.link).first)
        #expect(WitlyAskAnswerView.source(for: link, in: answer)?.eventID == "$1")
        #expect(answer.textWithoutNumbers == "Friday, not Saturday.")
    }
    
    @Test
    func linksFromMessagesStayText() throws {
        let text = WitlyAskAnswerView.attributedText(for: .init(text: "See [this](https://example.com) and https://example.com"))
        
        #expect(text.runs.allSatisfy { $0.link == nil })
        #expect(try WitlyAskAnswerView.source(for: #require(URL(string: "https://example.com")), in: .init(text: "")) == nil)
    }
    
    // MARK: - Conversation
    
    @Test
    func askingShowsTheAnswer() async throws {
        let conversation = makeConversation(.init(events: [.step(.searching), .step(.searching), .answer(.preview)]))
        conversation.text = "  When does Sam land?  "
        conversation.send()
        
        #expect(conversation.isAnswering)
        #expect(conversation.text.isEmpty)
        try await waitUntil { !conversation.isAnswering }
        
        #expect(conversation.entries.count == 2)
        guard case .question("When does Sam land?", _) = conversation.entries[0].content,
              case .answer(.preview) = conversation.entries[1].content else { throw TestError.unexpected }
    }
    
    @Test
    func tryingAgainAsksTheSameQuestion() async throws {
        let service = RecordingAskService(error: .busy)
        let conversation = makeConversation(service)
        conversation.ask("When does Sam land?")
        try await waitUntil { !conversation.isAnswering }
        
        guard case .problem(.busy) = conversation.entries[1].content else { throw TestError.unexpected }
        conversation.tryAgain(conversation.entries[1].id)
        try await waitUntil { !conversation.isAnswering }
        
        #expect(conversation.entries.count == 2)
        #expect(service.questions.map(\.text) == ["When does Sam land?", "When does Sam land?"])
        #expect(service.questions.map(\.history.isEmpty) == [true, true])
    }
    
    @Test
    func startingOverForgetsEverything() async throws {
        let service = RecordingAskService(events: [.answer(.preview)])
        let conversation = makeConversation(service)
        conversation.ask("First")
        try await waitUntil { !conversation.isAnswering }
        conversation.startOver()
        #expect(conversation.isEmpty)
        
        conversation.ask("Second")
        try await waitUntil { !conversation.isAnswering }
        #expect(service.questions.last?.history.isEmpty == true)
    }
    
    @Test
    func outOfCreditsIsShared() async throws {
        let credits = WitlyCredits { throw CancellationError() }
        let conversation = makeConversation(.init(error: .outOfCredits), credits: credits)
        conversation.ask("When does Sam land?")
        
        try await waitUntil { credits.isUsedUp }
    }
    
    @Test
    func aRequestToCreateOpensTheTool() async throws {
        let answer = WitlyAskAnswer(text: "Add a photo.", create: .init(kind: .video, prompt: "They wave", seconds: 8))
        let conversation = makeConversation(.init(events: [.answer(answer)]))
        conversation.ask("Make a video of us waving")
        try await waitUntil { !conversation.isAnswering }
        
        guard case let .tool(draft) = conversation.entries.last?.content else { throw TestError.unexpected }
        #expect(draft.kind == .video)
        #expect(draft.prompt == "They wave")
        #expect(draft.seconds == 8)
        #expect(!draft.canMake)
    }
    
    @Test
    func aPhotoOpensTheToolWithoutAsking() {
        let service = RecordingAskService()
        let conversation = makeConversation(service)
        conversation.photo = .preview(.systemTeal)
        conversation.text = "On the moon"
        conversation.send()
        
        #expect(service.questions.isEmpty)
        #expect(conversation.photo == nil)
        guard case let .tool(draft) = conversation.entries.last?.content else {
            Issue.record("The tool isn't open")
            return
        }
        #expect(draft.canMake)
    }
    
    // MARK: - History
    
    @Test
    func historyMergesTheToolIntoTheAnswerAndLeavesOutFailures() {
        let draft = WitlyCreationDraft(scope: .inbox, prompt: "The moon")
        let entries: [WitlyAskConversation.Entry] = [
            .init(content: .question("Lost", photo: nil)),
            .init(content: .problem(.failed)),
            .init(content: .question("The moon, please", photo: nil)),
            .init(content: .answer(.init(text: "Add a photo."))),
            .init(content: .tool(draft)),
            .init(content: .question("On Mars", photo: nil)),
            .init(content: .creation(id: "1", kind: .image, prompt: "Mars"))
        ]
        let history = WitlyAskConversation.history(from: entries)
        
        #expect(history.count == 4)
        #expect(history[0] == .init(role: .user, text: "The moon, please"))
        #expect(history[1] == .init(role: .witly, text: "Add a photo.", creation: .init(kind: .image, prompt: "The moon", made: false)))
        #expect(history[2] == .init(role: .user, text: "On Mars"))
        #expect(history[3].creation == .init(kind: .image, prompt: "Mars", made: true))
        // The backend wants text in every turn.
        #expect(history.allSatisfy { $0.text?.isEmpty == false })
    }
    
    @Test
    func historyIsLimited() {
        let entries = (0..<30).flatMap { index -> [WitlyAskConversation.Entry] in
            [.init(content: .question("\(index)", photo: nil)), .init(content: .answer(.init(text: "\(index)")))]
        }
        
        #expect(WitlyAskConversation.history(from: entries).count == WitlyAskConversation.maxTurns)
    }
    
    // MARK: - The way back
    
    @Test
    func theWayBackBelongsToOneChat() {
        let assistant = WitlyAssistant.inert()
        assistant.open(.init(number: 1, roomID: "!a:b", eventID: "$1"), from: .inbox)
        
        assistant.forgetOpenedSource(in: "!other:b")
        #expect(assistant.openedSource == .init(scope: .inbox, roomID: "!a:b"))
        assistant.forgetOpenedSource(in: "!a:b")
        #expect(assistant.openedSource == nil)
    }
    
    // MARK: - References
    
    @Test
    func aNumberShowsOnlyItsReferenceAndHidesItAgain() {
        var references = WitlyAskReferences.hidden
        #expect(!references.shows(1))
        
        references.toggle(1)
        #expect(references.shows(1))
        #expect(!references.shows(2))
        
        references.toggle(2)
        #expect(references == .one(2))
        
        references.toggle(2)
        #expect(references == .hidden)
        #expect(WitlyAskReferences.all.shows(2))
    }
    
    // MARK: - Credits
    
    @Test(arguments: ["2026-12-01T00:00:00", "2026-12-01T00:00:00.000000", "2026-12-01T00:00:00+00:00", "2026-12-01T00:00:00.000000+00:00"])
    func creditsDecodeWithAndWithoutATimeZone(lastReset: String) throws {
        let json = """
        {"tokens_allocated": 100, "tokens_used": 40, "tokens_remaining": 60, "reset_period": "month", "last_reset_at": "\(lastReset)"}
        """
        let response = try AGChatAPIClient.jsonDecoder.decode(WitlyCreditsResponse.self, from: Data(json.utf8))
        #expect(response.tokensRemaining == 60)
        #expect(response.lastResetAt == Date(timeIntervalSince1970: 1_796_083_200))
    }
    
    @Test
    func creditsAreRefilledAMonthAfterTheLastTime() throws {
        let date = try Date("2026-12-01T00:00:00Z", strategy: .iso8601)
        
        #expect(try WitlyCredits.nextReset(after: date, period: "month") == Date("2027-01-01T00:00:00Z", strategy: .iso8601))
        #expect(try WitlyCredits.nextReset(after: date, period: "day") == Date("2026-12-02T00:00:00Z", strategy: .iso8601))
    }
    
    // MARK: - Helpers
    
    private func raw(_ name: String, _ json: String) -> WitlyAIRawStreamEvent {
        .init(name: name, data: Data(json.utf8))
    }
    
    private func makeConversation(_ service: RecordingAskService,
                                  credits: WitlyCredits = .init { throw CancellationError() }) -> WitlyAskConversation {
        .init(scope: .inbox, service: service, credits: credits, creations: .init(service: WitlyPreviewCreationService()))
    }
}

/// Answers with what it was given, and keeps what it was asked.
@MainActor
private final class RecordingAskService: WitlyAskServiceProtocol {
    private(set) var questions: [(text: String, history: [WitlyAskTurn])] = []
    private let events: [WitlyAskEvent]
    private let error: WitlyAskError?
    
    init(events: [WitlyAskEvent] = [], error: WitlyAskError? = nil) {
        self.events = events
        self.error = error
    }
    
    nonisolated func ask(_ question: String, roomID: String?, history: [WitlyAskTurn]) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                questions.append((question, history))
                events.forEach { continuation.yield($0) }
                continuation.finish(throwing: error)
            }
        }
    }
}

private enum TestError: Error {
    case unexpected
}

/// Polls, as the conversation and the store are observed by views only.
@MainActor
func waitUntil(_ condition: () -> Bool) async throws {
    for _ in 0..<500 where !condition() {
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(condition())
}

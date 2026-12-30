//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
import Testing

/// Ask Witly as a chat.
@MainActor
@Suite(.serialized)
struct WitlyAskPageTests {
    private let question = "When does Sam land?"
    
    // MARK: - Offline
    
    @Test
    func aQuestionThatNeverLeftThePhoneIsOffline() async {
        await #expect(throws: WitlyAskError.offline) { try await ask(takesQuestion: false) }
    }
    
    /// Asking again costs credits again, so it may not look like the case above.
    @Test
    func losingTheConnectionAfterTheQuestionWasTakenIsAFailure() async {
        await #expect(throws: WitlyAskError.failed) { try await ask(takesQuestion: true) }
    }
    
    @Test
    func anUnsentQuestionGoesBackIntoTheFieldAndCanBeSentAsItWas() async throws {
        let service = SwitchableAskService(error: .offline)
        let conversation = makeAssistant(service).conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        
        conversation.takeBackUnsentQuestion()
        #expect(conversation.text == question)
        #expect(conversation.isEmpty)
        #expect(conversation.isOffline)
        
        service.error = nil
        conversation.send()
        #expect(!conversation.isOffline)
        try await waitUntil { !conversation.isAnswering }
        #expect(service.questions == [question, question])
        #expect(conversation.text.isEmpty)
        #expect(conversation.entries.count == 2)
    }
    
    @Test
    func whatWasTypedMeanwhileIsNotReplaced() async throws {
        let conversation = makeAssistant(SwitchableAskService(error: .offline)).conversation(for: .inbox)
        conversation.ask(question)
        conversation.text = "And Priya?"
        try await waitUntil { !conversation.isAnswering }
        
        conversation.takeBackUnsentQuestion()
        #expect(conversation.text == "And Priya?")
        #expect(conversation.entries.count == 2)
        #expect(!conversation.isOffline)
    }
    
    @Test
    func aQuestionThatWasSentStaysInTheConversation() async throws {
        let conversation = makeAssistant(SwitchableAskService(error: .failed)).conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        
        conversation.takeBackUnsentQuestion()
        #expect(conversation.text.isEmpty)
        #expect(conversation.entries.count == 2)
    }
    
    // MARK: - Make
    
    @Test
    func theMakeSheetBelongsToTheAnswerAboveIt() async throws {
        let answer = WitlyAskAnswer(text: "Have a look.", create: .init(kind: .image, prompt: "A boat"))
        let conversation = makeAssistant(SwitchableAskService(answer: answer)).conversation(for: .inbox)
        conversation.ask("Make a picture of a boat")
        try await waitUntil { !conversation.isAnswering }
        
        let tool = try #require(conversation.latestTool)
        #expect(tool.draft.prompt == "A boat")
        #expect(conversation.tool(after: conversation.entries[1].id)?.id == tool.id)
        #expect(conversation.tool(after: conversation.entries[0].id) == nil)
        #expect(!conversation.isToolOnItsOwn(tool.id))
        
        // Once something was made, there is nothing left to edit.
        conversation.toolMade(.init(id: "1", kind: .image, status: .queued, prompt: "A boat", createdAt: .now), in: tool.id)
        #expect(conversation.latestTool == nil)
        #expect(conversation.tool(after: conversation.entries[1].id) == nil)
    }
    
    @Test
    func aToolWithoutAnAnswerShowsOnItsOwn() throws {
        let conversation = makeAssistant(SwitchableAskService()).conversation(for: .inbox)
        conversation.photo = .preview(.systemTeal)
        conversation.send()
        
        let tool = try #require(conversation.latestTool)
        #expect(conversation.isToolOnItsOwn(tool.id))
    }
    
    // MARK: - Questions to start with
    
    @Test
    func theQuestionsToStartWithGoOnceSomethingWasAsked() async throws {
        let assistant = makeAssistant(SwitchableAskService())
        let conversation = assistant.conversation(for: .inbox)
        #expect(page(assistant).chips.count == 3)
        
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        #expect(page(assistant).chips.isEmpty)
    }
    
    @Test
    func aGroupIsNotAskedAboutLikeAPerson() {
        let assistant = makeAssistant(SwitchableAskService())
        let person = page(assistant, room: .init(id: "!a:b", name: "Priya", isDirect: true)).chips
        let group = page(assistant, room: .init(id: "!a:b", name: "Flat 4", isDirect: false)).chips
        #expect(person.last?.contains("Priya") == true)
        #expect(group.last?.contains("Flat 4") == false)
        #expect(person.dropLast() == group.dropLast())
    }
    
    @Test
    func withoutCreditsTheFieldStaysOpenAndTheQuestionsGo() async {
        let assistant = makeAssistant(SwitchableAskService(), credits: 0)
        await assistant.credits.refresh()
        #expect(page(assistant).chips.isEmpty)
        #expect(page(assistant).fieldDisabledReason == nil)
    }
    
    // MARK: - Sources
    
    @Test
    func aSourceOpensItsOwnMessage() throws {
        let assistant = makeAssistant(SwitchableAskService())
        var opened: [String] = []
        let subscription = assistant.actions.sink { action in
            if case let .openMessage(roomID, eventID) = action {
                opened.append("\(roomID) \(eventID)")
            }
        }
        defer { subscription.cancel() }
        
        let source = try #require(WitlyAskAnswer.preview.sources.last)
        assistant.open(source, from: .inbox)
        #expect(opened == ["!trip:example.com $2"])
        #expect(assistant.openedSource == .init(scope: .inbox, roomID: "!trip:example.com"))
    }
    
    #if DEBUG
    @Test
    func everyMadeUpSourceIsAMessageOfAMadeUpChat() async {
        let assistant = WitlyMadeUp.askAssistant()
        for source in WitlyMadeUp.answer.sources + WitlyMadeUp.mixedAnswer.sources {
            #expect(await assistant.sources.preview(for: source) != nil)
        }
    }
    #endif
    
    // MARK: - Past questions
    
    @Test
    func aPastQuestionHasADayWithoutATime() throws {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: .now)
        // Never today or yesterday, whenever the test runs.
        let month = calendar.component(.month, from: .now) == 6 ? 9 : 6
        let thisYear = try #require(calendar.date(from: .init(year: year, month: month, day: 15, hour: 18, minute: 42)))
        let lastYear = try #require(calendar.date(from: .init(year: year - 1, month: 6, day: 15, hour: 18, minute: 42)))
        
        #expect(WitlyAskDate.day(of: thisYear) == thisYear.formatted(.dateTime.day().month(.abbreviated)))
        #expect(!WitlyAskDate.day(of: thisYear).contains(String(year)))
        #expect(WitlyAskDate.day(of: lastYear).contains(String(year - 1)))
        #expect(!WitlyAskDate.day(of: .now).contains(where: \.isNumber))
        for date in [Date.now, thisYear, lastYear] {
            #expect(!WitlyAskDate.day(of: date).contains(":"))
        }
    }
    
    // MARK: - Helpers
    
    private func page(_ assistant: WitlyAssistant, room: WitlyAskRoom? = nil) -> WitlyAskPage {
        WitlyAskPage(conversation: assistant.conversation(for: room.map { .room(id: $0.id) } ?? .inbox), assistant: assistant, room: room, mediaProvider: nil)
    }
    
    private func makeAssistant(_ service: SwitchableAskService, credits: Int = 1_000_000) -> WitlyAssistant {
        WitlyAssistant(askService: service, creationService: WitlyPreviewCreationService(), historyService: WitlyPreviewAskHistoryService(),
                       loadCredits: { .init(tokensRemaining: credits, tokensAllocated: 2_000_000) }, sources: WitlyPreviewSourceLoader())
    }
    
    /// Asks over a connection that is lost, before or after the question was taken.
    private func ask(takesQuestion: Bool) async throws {
        OfflineURLProtocol.takesQuestion.withLock { $0 = takesQuestion }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OfflineURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        let service = WitlyAskService(apiClient: AGChatAPIClient(session: session, urlSession: urlSession),
                                      streamClient: .init(urlSession: urlSession), reconnectDelay: .zero)
        for try await _ in service.ask(question, roomID: nil, history: [], area: nil) { }
    }
}

/// Fails with `error` while there is one, and answers otherwise.
@MainActor
private final class SwitchableAskService: WitlyAskServiceProtocol {
    var error: WitlyAskError?
    private(set) var questions: [String] = []
    private let answer: WitlyAskAnswer
    
    init(answer: WitlyAskAnswer = .preview, error: WitlyAskError? = nil) {
        self.answer = answer
        self.error = error
    }
    
    nonisolated func ask(_ question: String, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                questions.append(question)
                if error == nil {
                    continuation.yield(.answer(answer))
                }
                continuation.finish(throwing: error)
            }
        }
    }
}

private final nonisolated class OfflineURLProtocol: URLProtocol {
    static let takesQuestion = OSAllocatedUnfairLock(initialState: false)
    
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard Self.takesQuestion.withLock({ $0 }), let url = request.url, url.path() == "/ask",
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"stream_key": "key"}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import os
import Testing

/// A conversation that used a chat where Witly was switched off later takes no more questions.
@MainActor
@Suite(.serialized)
struct WitlyAskEndedTests {
    private let question = "When does Sam land?"
    private let service = AnsweringService()
    private let history = WitlyPreviewAskHistoryService(saved: .samples)
    
    // MARK: - On the page
    
    @Test("It doesn't say that the conversation used the chat, as the server can't always know")
    func theLineInPlaceOfTheField() {
        #expect(UntranslatedL10n.screenWitlyAskEnded == "This conversation ends here, because you turned Witly off in a chat.")
    }
    
    @Test
    func aPastConversationThatHasEndedCanOnlyBeRead() async throws {
        history.endedIDs = ["1", "2"]
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        try await assistant.open(#require(history.saved.first?.conversation), in: conversation)
        #expect(conversation.isEnded)
        #expect(conversation.entries.count == 2)
        
        conversation.ask("And Priya?")
        #expect(conversation.entries.count == 2)
        #expect(!conversation.isAnswering)
        
        // Its question has no answer, and asking it again would be refused.
        try await assistant.open(#require(history.saved.last?.conversation), in: conversation)
        #expect(conversation.isEnded)
        #expect(conversation.entries.count == 1)
        guard case .question = conversation.entries.first?.content else { throw TestError.unexpected }
    }
    
    @Test
    func aConversationWithNothingLeftOffersNoQuestions() {
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        let page = WitlyAskPage(conversation: conversation, assistant: assistant)
        #expect(!page.chips.isEmpty)
        conversation.open(id: "3", roomID: nil, saved: .init(entries: [], isEnded: true))
        #expect(page.chips.isEmpty)
    }
    
    /// It is still open here, and the chat was switched off on another device.
    @Test
    func savingTellsThatItHasEnded() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        history.endedIDs = [conversation.id]
        conversation.ask(question)
        try await waitUntil { conversation.isEnded && !conversation.isAnswering }
        // An answer that was on its way still comes.
        #expect(conversation.entries.count == 2)
        guard case .answer = conversation.entries.last?.content else { throw TestError.unexpected }
    }
    
    @Test
    func aRefusedQuestionWaitsInTheFieldOfANewConversation() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        let id = conversation.id
        service.error = .ended
        conversation.ask(question)
        conversation.text = "And Priya?"
        try await waitUntil { !conversation.isAnswering }
        #expect(conversation.isEnded)
        // It stays to be read, without "Try again".
        #expect(conversation.entries.count == 1)
        
        service.error = nil
        conversation.newQuestion()
        #expect(conversation.id != id)
        #expect(!conversation.isEnded)
        #expect(conversation.isEmpty)
        #expect(conversation.text == "\(question)\nAnd Priya?")
        try await Task.sleep(for: .milliseconds(50))
        #expect(service.asked == 1, "Nothing is sent by itself")
        
        conversation.send()
        try await waitUntil { !conversation.isAnswering }
        #expect(service.asked == 2)
        #expect(service.lastHistory.isEmpty)
    }
    
    @Test("Back in the tab leads to the start page, where the words wait as after \"New question\"")
    func backFromAnEndedConversationTakesTheWordsAlong() async throws {
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        let page = WitlyAskPage(conversation: conversation, assistant: assistant)
        service.error = .ended
        conversation.ask(question)
        conversation.text = "And Priya?"
        try await waitUntil { !conversation.isAnswering }
        #expect(page.showsBack)
        
        page.goBack()
        #expect(!conversation.isEnded)
        #expect(conversation.isEmpty)
        #expect(!page.showsBack)
        #expect(conversation.text == "\(question)\nAnd Priya?")
    }
    
    @Test
    func aNewQuestionTakesNothingAlongFromAConversationThatGoesOn() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        conversation.text = "And Priya?"
        conversation.newQuestion()
        #expect(conversation.text.isEmpty)
        #expect(conversation.isEmpty)
    }
    
    @Test
    func anotherConversationThatIsOpenedGoesOn() async throws {
        history.endedIDs = ["1"]
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        try await assistant.open(#require(history.saved.first?.conversation), in: conversation)
        #expect(conversation.isEnded)
        try await assistant.open(#require(history.saved.last?.conversation), in: conversation)
        #expect(!conversation.isEnded)
    }
    
    // MARK: - What the server says
    
    /// Any number means that it has ended, also 0. An older server doesn't send the field, and answers a save with nothing.
    @Test(arguments: [(#", "cut_after": 1"#, true), (#", "cut_after": 0"#, true), (#", "cut_after": null"#, false), ("", false)])
    func loadingSaysWhetherItHasEnded(field: String, isEnded: Bool) async throws {
        EndedURLProtocol.answer.withLock { $0 = (200, #"{"entries": [{"type": "question", "text": "Who is in?"}]\#(field)}"#) }
        let saved = try await makeHistoryService().conversation(id: "1")
        #expect(saved == .init(entries: [.init(type: "question", text: "Who is in?")], isEnded: isEnded))
    }
    
    @Test(arguments: [(#"{"cut_after": 0}"#, true), (#"{"cut_after": null}"#, false), ("", false)])
    func savingSaysWhetherItHasEnded(body: String, isEnded: Bool) async throws {
        EndedURLProtocol.answer.withLock { $0 = (200, body) }
        #expect(try await makeHistoryService().save(id: "1", roomID: nil, entries: []) == isEnded)
    }
    
    @Test
    func aConversationWithNothingLeftHasEnded() async throws {
        EndedURLProtocol.answer.withLock { $0 = (410, #"{"detail": {"code": "conversation_ended", "message": "It has ended."}}"#) }
        #expect(try await makeHistoryService().conversation(id: "1") == .init(entries: [], isEnded: true))
        #expect(try await makeHistoryService().save(id: "1", roomID: nil, entries: []))
    }
    
    /// The same status without the code.
    @Test
    func aDeletedConversationHasNotEnded() async {
        EndedURLProtocol.answer.withLock { $0 = (410, #"{"detail": "The conversation was deleted"}"#) }
        await #expect(throws: AGChatAPIError.self) { try await makeHistoryService().conversation(id: "1") }
        await #expect(throws: AGChatAPIError.self) { try await makeHistoryService().save(id: "1", roomID: nil, entries: []) }
        #expect(await WitlyAskHistory(service: makeHistoryService()).save(id: "1", roomID: nil, entries: [.init(type: "question", text: "Hi")])?.value == .deleted)
    }
    
    @Test
    func aRefusalOfAQuestionSaysThatItHasEnded() async {
        EndedURLProtocol.answer.withLock { $0 = (409, #"{"detail": {"code": "conversation_ended", "message": "It has ended."}}"#) }
        await #expect(throws: WitlyAskError.ended) {
            for try await _ in WitlyAskService(apiClient: makeAPIClient()).ask(question, ids: .init(conversationID: "c"), roomID: nil, history: [], area: nil) { }
        }
        // It ended while the question was waiting.
        #expect(throws: WitlyAskError.ended) {
            try WitlyAskEvent(.init(name: "error", data: Data(#"{"code": "conversation_ended", "message": "It has ended."}"#.utf8)))
        }
    }
    
    // MARK: - Helpers
    
    private func makeAssistant() -> WitlyAssistant {
        WitlyAssistant(askService: service, creationService: WitlyPreviewCreationService(), historyService: history,
                       loadCredits: { throw CancellationError() }, sources: WitlyPreviewSourceLoader())
    }
    
    private func makeHistoryService() -> WitlyAskHistoryService {
        .init(apiClient: makeAPIClient())
    }
    
    private func makeAPIClient() -> AGChatAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [EndedURLProtocol.self]
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        return .init(session: session, urlSession: URLSession(configuration: configuration))
    }
    
    private enum TestError: Error {
        case unexpected
    }
}

/// Answers every question at once, or fails with `error`.
@MainActor
private final class AnsweringService: WitlyAskServiceProtocol {
    var error: WitlyAskError?
    private(set) var asked = 0
    private(set) var lastHistory: [WitlyAskTurn] = []
    
    nonisolated func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                asked += 1
                lastHistory = history
                if error == nil {
                    continuation.yield(.answer(.preview))
                }
                continuation.finish(throwing: error)
            }
        }
    }
}

private final nonisolated class EndedURLProtocol: URLProtocol {
    static let answer = OSAllocatedUnfairLock(initialState: (status: 200, body: ""))
    
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        let answer = Self.answer.withLock { $0 }
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

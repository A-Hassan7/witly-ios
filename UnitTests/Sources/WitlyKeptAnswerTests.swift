//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
@preconcurrency import KeychainAccess
import os
import Testing
import UIKit

/// An answer of Ask Witly is charged once it is made, so losing the connection or closing the app must not lose it.
@MainActor
struct WitlyKeptAnswerTests {
    private let question = "When does Sam land?"
    private let service = WaitingAskService()
    private let history = WitlyPreviewAskHistoryService()
    private let kept = WitlyKeptQuestions()
    /// Reads only for as long as it is there.
    private let app = App()
    
    private final class App {
        var assistant: WitlyAssistant?
    }
    
    // MARK: - In the app
    
    @Test
    func aQuestionIsKeptUntilItsAnswerIsSaved() async throws {
        let conversation = makeAssistant().conversation(for: .room(id: "!sam:example.com"))
        conversation.ask(question)
        try await waitUntil { kept.questions.count == 1 }
        #expect(kept.questions.first?.question == question)
        #expect(kept.questions.first?.conversationID == conversation.id)
        #expect(kept.questions.first?.roomID == "!sam:example.com")
        #expect(kept.questions.first?.request.streamKey == "key-1")
        
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(history.saved.first?.entries.map(\.type) == ["question", "answer"])
    }
    
    @Test
    func anAnswerThatCouldNotBeSavedIsKept() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { kept.questions.count == 1 }
        history.isBroken = true
        service.answer(with: .preview)
        try await waitUntil { !conversation.isAnswering }
        try await Task.sleep(for: .milliseconds(50))
        
        #expect(kept.questions.count == 1)
    }
    
    @Test
    func aQuestionWithoutAnAnswerIsNotKept() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { kept.questions.count == 1 }
        service.fail(with: .failed)
        try await waitUntil { !conversation.isAnswering }
        
        #expect(kept.questions.isEmpty)
        guard case .problem(.failed) = conversation.entries.last?.content else { throw TestError.unexpected }
    }
    
    /// "New question" while the first one is still being answered.
    @Test
    func anAnswerThatTheUserDidNotWaitForIsSaved() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { kept.questions.count == 1 }
        conversation.startOver()
        
        try await waitUntil { service.readKeys == ["key-1"] }
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(history.saved.first?.entries.map(\.type) == ["question", "answer"])
        #expect(conversation.isEmpty)
        #expect(service.asked == 1)
    }
    
    /// The same before the server has taken the question. It can be charged by then.
    @Test
    func aQuestionThatWasLeftBeforeTheServerTookItGetsItsAnswer() async throws {
        service.holdsReplies = true
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { service.asked == 1 }
        conversation.startOver()
        #expect(!conversation.isAnswering)
        #expect(kept.questions.isEmpty)
        
        service.takeQuestions()
        try await waitUntil { service.readKeys == ["key-1"] }
        #expect(kept.questions.first?.question == question)
        #expect(conversation.isEmpty)
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(history.saved.first?.entries.map(\.type) == ["question", "answer"])
        #expect(service.asked == 1)
    }
    
    @Test
    func aRefusalOfAQuestionThatWasLeftChangesNothing() async throws {
        service.holdsReplies = true
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { service.asked == 1 }
        conversation.startOver()
        conversation.ask("And Priya?")
        try await waitUntil { service.asked == 2 }
        service.refuseFirst(with: .busy)
        try await Task.sleep(for: .milliseconds(50))
        
        #expect(conversation.isAnswering)
        #expect(conversation.entries.count == 2)
    }
    
    /// It is opened again before the server has taken it.
    @Test
    func aQuestionThatWasLeftCanBeOpenedAtOnce() async throws {
        service.holdsReplies = true
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { service.asked == 1 && history.saved.count == 1 }
        conversation.startOver()
        let past = try #require(history.saved.first?.conversation)
        let opening = Task { try await assistant.open(past, in: conversation) }
        try await Task.sleep(for: .milliseconds(20))
        service.takeQuestions()
        try await opening.value
        
        #expect(conversation.isAnswering)
        try await waitUntil { service.readKeys.isEmpty == false }
        try await Task.sleep(for: .milliseconds(20))
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        guard case .answer(.preview) = conversation.entries.last?.content else { throw TestError.unexpected }
    }
    
    // MARK: - After the app was closed
    
    @Test
    func theAnswerIsReadWhenTheAppOpensAgain() async throws {
        try await saveQuestion()
        kept.keep(keptQuestion())
        makeAssistant()
        try await waitUntil { service.readKeys == ["key-1"] }
        service.answer(with: .init(text: "Here it is.", create: .init(kind: .image, prompt: "A plane")))
        try await waitUntil { kept.questions.isEmpty }
        
        #expect(history.saved.first?.entries.map(\.type) == ["question", "answer", "creation"])
        #expect(service.asked == 0, "Only a question is charged")
    }
    
    @Test
    func theAnswerIsAddedOnceTheConversationsCanBeReached() async throws {
        try await saveQuestion()
        kept.keep(keptQuestion())
        makeAssistant()
        history.isBroken = true
        try await waitUntil { service.readKeys == ["key-1"] }
        service.answer(with: .preview)
        try await Task.sleep(for: .milliseconds(50))
        #expect(kept.questions.count == 1)
        
        history.isBroken = false
        try await waitUntil { kept.questions.isEmpty }
        #expect(history.saved.first?.entries.map(\.type) == ["question", "answer"])
    }
    
    @Test
    func aPastQuestionWaitsForItsAnswer() async throws {
        try await saveQuestion()
        kept.keep(keptQuestion())
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        try await waitUntil { service.readKeys.count == 1 }
        
        try await assistant.open(#require(history.saved.first?.conversation), in: conversation)
        #expect(conversation.isAnswering)
        guard case .progress = conversation.entries.last?.content else { throw TestError.unexpected }
        
        try await waitUntil { service.readKeys == ["key-1", "key-1"] }
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        guard case .answer(.preview) = conversation.entries.last?.content else { throw TestError.unexpected }
        #expect(conversation.entries.count == 2)
        #expect(history.saved.first?.entries.map(\.type) == ["question", "answer"])
        #expect(service.asked == 0)
    }
    
    @Test
    func aPastQuestionFailsOnceThereIsNoAnswer() async throws {
        try await saveQuestion()
        kept.keep(keptQuestion())
        let assistant = makeAssistant()
        try await waitUntil { service.readKeys.count == 1 }
        service.fail(with: .failed)
        try await waitUntil { kept.questions.isEmpty }
        
        let conversation = assistant.conversation(for: .inbox)
        try await assistant.open(#require(history.saved.first?.conversation), in: conversation)
        #expect(!conversation.isAnswering)
        guard case .problem(.failed) = conversation.entries.last?.content else { throw TestError.unexpected }
    }
    
    @Test
    func aPastQuestionThatCouldNotBeOpenedStillGetsItsAnswer() async throws {
        try await saveQuestion()
        kept.keep(keptQuestion())
        let assistant = makeAssistant()
        try await waitUntil { service.readKeys.count == 1 }
        let past = try #require(history.saved.first?.conversation)
        history.isBroken = true
        await #expect(throws: (any Error).self) { try await assistant.open(past, in: assistant.conversation(for: .inbox)) }
        history.isBroken = false
        
        try await waitUntil { service.readKeys.count == 2 }
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(history.saved.first?.entries.count == 2)
    }
    
    /// Two pages, of which one waits. Opening the question in the other fails.
    @Test
    func onlyThePageReadsWhileItWaits() async throws {
        let assistant = makeAssistant()
        assistant.conversation(for: .inbox).ask(question)
        try await waitUntil { kept.questions.count == 1 && history.saved.count == 1 }
        let past = try #require(history.saved.first?.conversation)
        history.isBroken = true
        await #expect(throws: (any Error).self) {
            try await assistant.open(past, in: assistant.conversation(for: .room(id: "!sam:example.com")))
        }
        try await Task.sleep(for: .milliseconds(50))
        
        #expect(service.readKeys.isEmpty)
        #expect(assistant.conversation(for: .inbox).isAnswering)
    }
    
    @Test
    func aConversationThatWasDeletedElsewhereIsNotTriedAgain() async throws {
        kept.keep(keptQuestion())
        let gone = GoneHistoryService()
        makeAssistant(history: gone)
        try await waitUntil { service.readKeys.count == 1 }
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(gone.loads == 1)
        #expect(gone.saves == 0)
    }
    
    /// Such as at a sign-out, between loading the conversation and saving it.
    @Test
    func anAnswerThatIsNotKeptAnyMoreIsNotSaved() async throws {
        kept.keep(keptQuestion())
        let gone = GoneHistoryService(status: 404)
        gone.whileLoading = { [kept] in kept.remove { _ in true } }
        makeAssistant(history: gone)
        try await waitUntil { service.readKeys.count == 1 }
        service.answer(with: .preview)
        try await waitUntil { gone.loads == 1 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(gone.saves == 0)
    }
    
    // MARK: - Nothing comes back
    
    @Test(arguments: Ending.allCases)
    func theKeyGoesWithTheQuestion(ending: Ending) async throws {
        try await saveQuestion()
        kept.keep(keptQuestion(roomID: "!sam:example.com"))
        let assistant = makeAssistant()
        try await waitUntil { service.readKeys.count == 1 }
        
        try await end(ending, in: assistant)
        #expect(kept.questions.isEmpty)
        service.answer(with: .preview)
        try await Task.sleep(for: .milliseconds(50))
        #expect(history.saved.allSatisfy { $0.entries.map(\.type) == ["question"] })
    }
    
    /// Also for a chat that was switched off on another device: a late answer to any question could say something from it.
    @Test(arguments: Ending.allCases)
    func theKeyGoesWithTheQuestionOnThePage(ending: Ending) async throws {
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { kept.questions.count == 1 && history.saved.count == 1 }
        
        try await end(ending, in: assistant)
        #expect(kept.questions.isEmpty)
        #expect(conversation.isEmpty)
        #expect(service.readKeys.isEmpty, "Nothing goes on reading it")
        
        service.answer(with: .preview)
        try await Task.sleep(for: .milliseconds(50))
        #expect(conversation.isEmpty)
        #expect(history.saved.allSatisfy { $0.entries.map(\.type) == ["question"] })
    }
    
    /// The page of the chat itself, and one that only has words in its field.
    @Test
    func aChatThatIsSwitchedOffElsewhereClosesItsPage() async throws {
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .room(id: "!sam:example.com"))
        let draft = assistant.conversation(for: .inbox)
        draft.text = "Who is in?"
        conversation.ask(question)
        try await waitUntil { kept.questions.count == 1 }
        
        assistant.knows.loader.chatsOff.changed("!sam:example.com", isOff: true)
        service.answer(with: .preview)
        try await Task.sleep(for: .milliseconds(50))
        #expect(conversation.isEmpty)
        #expect(kept.questions.isEmpty)
        #expect(draft.text == "Who is in?")
        #expect(history.saved.allSatisfy { $0.entries.map(\.type) == ["question"] })
    }
    
    @Test
    func aChatThatWasOffBeforeOrIsOnAgainEndsNothing() async throws {
        let assistant = makeAssistant()
        let chatsOff = assistant.knows.loader.chatsOff
        chatsOff.changed("!sam:example.com", isOff: true)
        assistant.conversation(for: .inbox).ask(question)
        try await waitUntil { kept.questions.count == 1 }
        
        chatsOff.changed("!sam:example.com", isOff: true)
        chatsOff.changed("!sam:example.com", isOff: false)
        #expect(kept.questions.count == 1)
        #expect(assistant.conversation(for: .inbox).isAnswering)
    }
    
    /// The app was closed while a chat was switched off on another device.
    @Test
    func theListOfChatsOffIsLoadedBeforeAnAnswerIsRead() async throws {
        kept.keep(keptQuestion())
        let context = ForgetService()
        context.off = ["!sam:example.com"]
        makeAssistant(knows: WitlyKnows(lock: WitlyKnows.inert().lock,
                                        loader: WitlyKnowsLoader(service: context, directory: WitlyPreviewKnowsDirectory())))
        try await waitUntil { kept.questions.isEmpty }
        try await Task.sleep(for: .milliseconds(50))
        #expect(service.readKeys.isEmpty)
    }
    
    /// Before the server has taken the question.
    @Test(arguments: Ending.allCases)
    func aQuestionThatIsOnItsWayGoesToo(ending: Ending) async throws {
        service.holdsReplies = true
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { service.asked == 1 && history.saved.count == 1 }
        conversation.startOver()
        
        try await end(ending, in: assistant)
        service.takeQuestions()
        try await Task.sleep(for: .milliseconds(50))
        #expect(kept.questions.isEmpty)
        #expect(service.readKeys.isEmpty)
    }
    
    @Test
    func aSignOutEndsTheReading() async throws {
        let keychain = Keychain(service: "tests.\(UUID().uuidString)")
        let userID = "@\(UUID().uuidString):example.com"
        let stored = WitlyKeptQuestions(userID: userID, keychain: keychain)
        stored.keep(keptQuestion())
        try await saveQuestion()
        let assistant = makeAssistant(kept: stored)
        try await waitUntil { service.readKeys.count == 1 }
        assistant.conversation(for: .inbox).ask("And Priya?")
        try await waitUntil { stored.questions.count == 2 }
        
        WitlyKeptQuestions.remove(userID: userID, from: keychain)
        service.answer(with: .preview)
        try await Task.sleep(for: .milliseconds(50))
        #expect(assistant.conversation(for: .inbox).isEmpty)
        #expect(history.saved.allSatisfy { $0.entries.map(\.type) == ["question"] })
    }
    
    enum Ending: CaseIterable {
        case deleted, allDeleted, forgotten, chatOffElsewhere
    }
    
    private func end(_ ending: Ending, in assistant: WitlyAssistant) async throws {
        switch ending {
        case .deleted: try await assistant.deleteConversation(id: #require(history.saved.first?.conversation.id))
        case .allDeleted: try await assistant.deleteAllConversations()
        // Also what switching a chat off on this iPhone ends with.
        case .forgotten: await assistant.knows.loader.forgot(roomID: "!sam:example.com")
        case .chatOffElsewhere: assistant.knows.loader.chatsOff.changed("!sam:example.com", isOff: true)
        }
    }
    
    // MARK: - Where it is kept
    
    @Test
    func aKeptQuestionSurvivesTheAppAndGoesAtASignOut() throws {
        let keychain = Keychain(service: "tests.\(UUID().uuidString)")
        defer { try? keychain.removeAll() }
        let first = WitlyKeptQuestions(userID: "@me:example.com", keychain: keychain)
        first.keep(keptQuestion())
        
        let second = WitlyKeptQuestions(userID: "@me:example.com", keychain: keychain)
        let found = try #require(second.questions.first)
        #expect(found.request.streamKey == "key-1")
        #expect(found.question == question)
        #expect(abs(found.request.askedAt.timeIntervalSinceNow) < 60)
        #expect(WitlyKeptQuestions(userID: "@other:example.com", keychain: keychain).questions.isEmpty)
        
        WitlyKeptQuestions.remove(userID: "@me:example.com", from: keychain)
        #expect(second.questions.isEmpty)
        // An answer that is on its way can't bring it back.
        second.keep(keptQuestion())
        #expect(WitlyKeptQuestions(userID: "@me:example.com", keychain: keychain).questions.isEmpty)
    }
    
    @Test
    func neitherTheKeyNorTheQuestionShowsInALog() {
        let text = "\(keptQuestion()) \(keptQuestion().request) \(WitlyAskEvent.taken(keptQuestion().request))"
        #expect(!text.contains("key-1"))
        #expect(!text.contains("Sam"))
    }
    
    // MARK: - Below its question
    
    @Test
    func anAnswerGoesBelowItsOwnQuestion() {
        let other = WitlyAskSavedEntry(type: "question", text: "Who is in?")
        let asked = WitlyAskSavedEntry(type: "question", text: question)
        let answer = WitlyAskSavedEntry(type: "answer", text: "Friday")
        func types(_ saved: [WitlyAskSavedEntry]) -> [String?]? {
            WitlyAskConversation.savedEntries(saved, adding: .init(text: "At six."), to: keptQuestion())?.map(\.text)
        }
        
        #expect(types([asked]) == [question, "At six."])
        #expect(types([asked, other, answer]) == [question, "At six.", "Who is in?", "Friday"])
        // Asked twice, and answered once.
        #expect(types([asked, answer, asked]) == [question, "Friday", question, "At six."])
        // The connection was gone before the question was saved.
        #expect(types([other, answer]) == ["Who is in?", "Friday", question, "At six."])
        #expect(types([]) == [question, "At six."])
        // Saved already.
        #expect(types([asked, answer]) == nil)
    }
    
    // MARK: - Helpers
    
    @discardableResult
    private func makeAssistant(history: WitlyAskHistoryServiceProtocol? = nil, knows: WitlyKnows = .inert(),
                               kept: WitlyKeptQuestions? = nil) -> WitlyAssistant {
        let assistant = WitlyAssistant(askService: service, creationService: WitlyPreviewCreationService(), historyService: history ?? self.history,
                                       loadCredits: { throw CancellationError() }, sources: WitlyPreviewSourceLoader(), knows: knows,
                                       keptQuestions: kept ?? self.kept,
                                       askPatience: .init(firstDelay: .milliseconds(5)))
        app.assistant = assistant
        return assistant
    }
    
    private func keptQuestion(roomID: String? = nil) -> WitlyKeptQuestion {
        .init(request: .init(streamKey: "key-1"), question: question, conversationID: "past", roomID: roomID)
    }
    
    /// What the server has when the app was closed right after asking.
    private func saveQuestion() async throws {
        try await history.save(id: "past", roomID: nil, entries: [.init(type: "question", text: question)])
    }
}

/// How the answer is read again, against a server that keeps it for five minutes.
@MainActor
@Suite(.serialized)
struct WitlyAskReconnectingTests {
    private let clock = Clock()
    
    init() {
        StreamURLProtocol.state.withLock { $0 = .init() }
    }
    
    @Test
    func anAnswerSurvivesALostConnection() async throws {
        StreamURLProtocol.state.withLock { $0.replies = Array(repeating: .offline, count: 6) + [.answer] }
        
        #expect(try await ask() == ["At six."])
        let requests = StreamURLProtocol.state.withLock { $0.requests }
        #expect(requests.count { $0 == "POST /ask" } == 1, "It is asked once, so it is charged once")
        #expect(requests.count { $0 == "GET /ai/stream/key-1" } == 7)
        #expect(clock.waits == [1, 2, 4, 8, 15, 15].map { .seconds($0) })
    }
    
    @Test
    func theConnectionComingBackStartsTheWaitsAgain() async throws {
        StreamURLProtocol.state.withLock { $0.replies = Array(repeating: .offline, count: 5) + [.answer] }
        clock.earlyWaits = [2]
        
        #expect(try await ask() == ["At six."])
        #expect(clock.waits == [1, 2, 4, 1, 2].map { .seconds($0) })
    }
    
    @Test
    func aConnectionThatStaysAwayIsAFailureOnceTheAnswerIsGone() async {
        StreamURLProtocol.state.withLock { $0.last = .offline }
        
        await #expect(throws: WitlyAskError.failed) { try await ask() }
        #expect(clock.waited > 5 * 60)
        #expect(clock.waited < 10 * 60)
    }
    
    @Test
    func anAnswerThatIsGoneIsAFailureAtOnce() async {
        StreamURLProtocol.state.withLock { $0.last = .silence }
        
        await #expect(throws: WitlyAskError.failed) { try await read(askedSecondsAgo: 6 * 60) }
        #expect(StreamURLProtocol.state.withLock { $0.requests }.count == 1)
    }
    
    @Test
    func silenceWhileWitlyMayStillBeLookingIsNoFailure() async throws {
        StreamURLProtocol.state.withLock { $0.replies = [.silence, .closed, .status(502), .answer] }
        #expect(try await read(askedSecondsAgo: 30) == ["At six."])
    }
    
    @Test
    func aQuestionThatTheServerDoesNotKnowIsAFailureAtOnce() async {
        StreamURLProtocol.state.withLock { $0.last = .status(404) }
        
        await #expect(throws: WitlyAskError.failed) { try await read(askedSecondsAgo: 0) }
        #expect(StreamURLProtocol.state.withLock { $0.requests }.count == 1)
    }
    
    @Test
    func aFailureOfWitlyIsShownAtOnce() async {
        StreamURLProtocol.state.withLock { $0.replies = [.offline, .noCredits] }
        await #expect(throws: WitlyAskError.outOfCredits) { try await ask() }
    }
    
    @Test
    func aStreamStaysOpenUntilAnAnswerIsDue() {
        let patience = WitlyAskPatience()
        #expect(patience.silence(for: .init(streamKey: "")) == 170)
        #expect(patience.silence(for: .init(streamKey: "", askedAt: .now.addingTimeInterval(-6 * 60))) == 10)
        #expect(patience.isOver(.init(streamKey: "", askedAt: .now.addingTimeInterval(-10 * 60))))
        #expect(!patience.isOver(.init(streamKey: "", askedAt: .now.addingTimeInterval(5))))
        #expect(patience.isOver(.init(streamKey: "", askedAt: .now.addingTimeInterval(60 * 60))))
    }
    
    @Test
    func openingTheAppEndsTheWait() async throws {
        let wait = Task { try await WitlyAskPatience.waitForNextChance(atMost: .seconds(30)) }
        let opening = Task {
            while !Task.isCancelled {
                NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
        #expect(try await wait.value)
        opening.cancel()
        
        #expect(try await !WitlyAskPatience.waitForNextChance(atMost: .milliseconds(10)))
        let cancelled = Task { try await WitlyAskPatience.waitForNextChance(atMost: .seconds(30)) }
        cancelled.cancel()
        await #expect(throws: CancellationError.self) { try await cancelled.value }
    }
    
    // MARK: - Helpers
    
    private func ask() async throws -> [String] {
        try await texts(of: makeService().ask("When does Sam land?", roomID: nil, history: [], area: nil))
    }
    
    private func read(askedSecondsAgo seconds: TimeInterval) async throws -> [String] {
        try await texts(of: makeService().answer(to: .init(streamKey: "key-1", askedAt: .now.addingTimeInterval(-seconds))))
    }
    
    private func texts(of events: AsyncThrowingStream<WitlyAskEvent, Error>) async throws -> [String] {
        var texts: [String] = []
        for try await case .answer(let answer) in events {
            texts.append(answer.text)
        }
        return texts
    }
    
    private func makeService() -> WitlyAskService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StreamURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        return WitlyAskService(apiClient: AGChatAPIClient(session: session, urlSession: urlSession), streamClient: .init(urlSession: urlSession),
                               patience: .init(now: { [clock] in clock.now }, wait: { [clock] in clock.wait($0) }))
    }
    
    /// Goes on by what is waited for, without waiting.
    private final nonisolated class Clock: Sendable {
        private let state = OSAllocatedUnfairLock<(waits: [Duration], early: Set<Int>)>(initialState: ([], []))
        
        var waits: [Duration] {
            state.withLock { $0.waits }
        }
        
        /// The waits that end early, by their place.
        var earlyWaits: Set<Int> {
            get { state.withLock { $0.early } }
            set { state.withLock { $0.early = newValue } }
        }
        
        var waited: TimeInterval {
            TimeInterval(waits.reduce(.zero, +).components.seconds)
        }
        
        var now: Date {
            .now.addingTimeInterval(waited)
        }
        
        func wait(_ duration: Duration) -> Bool {
            state.withLock { state in
                state.waits.append(duration)
                return state.early.contains(state.waits.count - 1)
            }
        }
    }
}

/// Takes every question, and answers when a test says so.
@MainActor
private final class WaitingAskService: WitlyAskServiceProtocol {
    private(set) var asked = 0
    private(set) var readKeys: [String] = []
    /// Questions wait for `takeQuestions()`.
    var holdsReplies = false
    private var held: [(key: String, continuation: AsyncThrowingStream<WitlyAskEvent, Error>.Continuation)] = []
    private var waiting: [AsyncThrowingStream<WitlyAskEvent, Error>.Continuation] = []
    
    nonisolated func ask(_ question: String, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                asked += 1
                guard !holdsReplies else {
                    held.append(("key-\(asked)", continuation))
                    return
                }
                continuation.yield(.taken(.init(streamKey: "key-\(asked)")))
                waiting.append(continuation)
            }
        }
    }
    
    nonisolated func answer(to request: WitlyAskRequest) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                readKeys.append(request.streamKey)
                waiting.append(continuation)
            }
        }
    }
    
    func takeQuestions() {
        for (key, continuation) in held {
            continuation.yield(.taken(.init(streamKey: key)))
            waiting.append(continuation)
        }
        held = []
    }
    
    func refuseFirst(with error: WitlyAskError) {
        held.removeFirst().continuation.finish(throwing: error)
    }
    
    func answer(with answer: WitlyAskAnswer) {
        for continuation in waiting {
            continuation.yield(.answer(answer))
            continuation.finish()
        }
        waiting = []
    }
    
    func fail(with error: WitlyAskError) {
        waiting.forEach { $0.finish(throwing: error) }
        waiting = []
    }
}

/// Has no conversation, and says so with a status.
@MainActor
private final class GoneHistoryService {
    private(set) var loads = 0
    private(set) var saves = 0
    var whileLoading: () -> Void = { }
    private let status: Int
    
    init(status: Int = 410) {
        self.status = status
    }
    
    func conversations(roomID: String?, before: String?) async throws -> WitlyAskHistoryPage {
        .init(conversations: [])
    }
    
    func conversation(id: String) async throws -> WitlyAskSavedConversation {
        loads += 1
        whileLoading()
        throw AGChatAPIError(status: status, detail: "")
    }
    
    func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) async throws -> Bool {
        saves += 1
        return false
    }
    
    func delete(id: String) async throws { }
    func deleteAll() async throws { }
}

/// Apart from the class, which would leave the main actor otherwise.
extension GoneHistoryService: WitlyAskHistoryServiceProtocol { }

private enum TestError: Error {
    case unexpected
}

private final nonisolated class StreamURLProtocol: URLProtocol {
    enum Reply {
        case offline, answer, noCredits, closed
        /// The stream is open, and nothing comes until it times out.
        case silence
        case status(Int)
    }
    
    struct State {
        /// What the stream gives, one after the other, and then `last`.
        var replies: [Reply] = []
        var last = Reply.answer
        var requests: [String] = []
    }
    
    static let state = OSAllocatedUnfairLock(initialState: State())
    
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        let isQuestion = url.path() == "/ask"
        let name = "\(request.httpMethod ?? "GET") \(url.path())"
        let reply = Self.state.withLock { state -> Reply in
            state.requests.append(name)
            return isQuestion || state.replies.isEmpty ? state.last : state.replies.removeFirst()
        }
        if isQuestion {
            respond(at: url, #"{"stream_key": "key-1", "request_id": "r1"}"#)
            return
        }
        switch reply {
        case .offline: client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        case .answer: respond(at: url, "event: answer\ndata: {\"text\": \"At six.\"}\n\nevent: done\ndata: {}\n\n")
        case .noCredits: respond(at: url, "event: error\ndata: {\"code\": \"credit_exceeded\"}\n\n")
        case .closed: respond(at: url, "")
        case .status(let status): respond(at: url, "", status: status)
        case .silence: respond(at: url, nil)
        }
    }
    
    override func stopLoading() { }
    
    @objc private func timeOut() {
        client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
    }
    
    private func respond(at url: URL, _ body: String?, status: Int = 200) {
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "text/event-stream"]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        guard let body else {
            perform(#selector(timeOut), with: nil, afterDelay: 0.3)
            return
        }
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

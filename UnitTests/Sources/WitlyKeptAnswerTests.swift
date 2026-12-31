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
    private let drafts = WitlyAskDrafts()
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
        try await waitUntil { isTaken }
        #expect(kept.questions.first?.question == question)
        #expect(kept.questions.first?.conversationID == conversation.id)
        #expect(kept.questions.first?.roomID == "!sam:example.com")
        #expect(kept.questions.first?.request?.streamKey == "key-1")
        
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(history.saved.first?.entries.map(\.type) == ["question", "answer"])
    }
    
    @Test
    func anAnswerThatCouldNotBeSavedIsKept() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { isTaken }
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
        try await waitUntil { isTaken }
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
        try await waitUntil { isTaken }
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
        #expect(kept.questions.map(\.request) == [nil])
        #expect(service.readKeys.isEmpty)
        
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
        #expect(kept.questions.map(\.question) == ["And Priya?"], "The refused one is gone")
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
    
    // MARK: - A question that the server knows by its ID
    
    @Test
    func aQuestionIsKeptBeforeTheServerHasTakenIt() async throws {
        service.holdsReplies = true
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { service.asked == 1 }
        let asked = try #require(kept.questions.first)
        #expect(asked.request == nil)
        #expect(service.ids == [.init(conversationID: conversation.id, questionID: asked.questionID ?? "")])
        #expect(UUID(uuidString: asked.questionID ?? "") != nil)
        #expect(UUID(uuidString: asked.conversationID) != nil)
        
        service.takeQuestions()
        try await waitUntil { isTaken }
        #expect(kept.questions.map(\.questionID) == [asked.questionID])
    }
    
    @Test
    func aQuestionThatIsAskedAgainIsANewOne() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { isTaken }
        service.fail(with: .failed)
        try await waitUntil { !conversation.isAnswering }
        try conversation.tryAgain(#require(conversation.entries.last?.id))
        try await waitUntil { isTaken }
        
        #expect(service.ids.count == 2)
        #expect(Set(service.ids.map(\.questionID)).count == 2)
        #expect(Set(service.ids.map(\.conversationID)) == [conversation.id])
    }
    
    /// Nobody knows whether it was charged, so it can't be a new question.
    @Test
    func anUndecidedQuestionStaysTheSameOne() async throws {
        service.holdsReplies = true
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { service.asked == 1 }
        service.refuseFirst(with: .undecided)
        try await waitUntil { !conversation.isAnswering }
        #expect(kept.questions.count == 1)
        guard case .problem(.undecided) = conversation.entries.last?.content else { throw TestError.unexpected }
        
        try conversation.tryAgain(#require(conversation.entries.last?.id))
        try await waitUntil { service.readKeys == ["none"] }
        #expect(service.readHistories == [[]])
        #expect(conversation.isAnswering)
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(service.asked == 1, "Asked once, so charged once")
        #expect(conversation.entries.count == 2)
    }
    
    /// The stream is gone, and the server has put the answer into the conversation.
    @Test
    func aSavedAnswerIsShownBelowItsQuestion() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { isTaken && history.saved.count == 1 }
        try await history.save(id: conversation.id, roomID: nil, entries: [.init(type: "question", text: question),
                                                                           .init(type: "answer", text: "Here it is.", found: true),
                                                                           .init(type: "creation", kind: "image", prompt: "A plane")])
        service.finishSaved(orElse: .failed)
        try await waitUntil { !conversation.isAnswering }
        
        guard conversation.entries.count == 3, case .answer(let answer) = conversation.entries[1].content,
              case .tool(let draft) = conversation.entries[2].content else { throw TestError.unexpected }
        #expect(answer.text == "Here it is.")
        #expect(draft.prompt == "A plane")
        try await waitUntil { kept.questions.isEmpty }
    }
    
    /// The user has deleted or forgotten it, or it failed.
    @Test(arguments: [WitlyAskError.failed, .outOfCredits])
    func aSavedAnswerThatIsNotThereIsAProblem(problem: WitlyAskError) async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { isTaken && history.saved.count == 1 }
        service.finishSaved(orElse: problem)
        try await waitUntil { !conversation.isAnswering }
        guard case .problem(problem) = conversation.entries.last?.content else { throw TestError.unexpected }
        #expect(kept.questions.isEmpty)
    }
    
    @Test
    func aConversationThatCannotBeLoadedLeavesItUndecided() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { isTaken && history.saved.count == 1 }
        history.isBroken = true
        service.finishSaved(orElse: .failed)
        try await waitUntil { !conversation.isAnswering }
        guard case .problem(.undecided) = conversation.entries.last?.content else { throw TestError.unexpected }
        #expect(kept.questions.count == 1)
    }
    
    /// The server does. If the answer isn't there, it was left out on purpose.
    @Test
    func theAppDoesNotAddAnAnswerThatTheServerSaves() async throws {
        try await saveQuestion()
        kept.keep(.init(request: .init(streamKey: "key-1", requestID: "Q1"), question: question, conversationID: "past", roomID: nil,
                        questionID: "q1", sentAt: .now))
        makeAssistant()
        try await waitUntil { service.readKeys == ["key-1"] }
        #expect(service.readHistories == [nil], "Nobody is there to see it, so it isn't sent again")
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(history.saved.first?.entries.map(\.type) == ["question"])
    }
    
    @Test
    func aQuestionThatIsStillUndecidedIsKeptForTheNextStart() async throws {
        try await saveQuestion()
        kept.keep(.init(question: question, conversationID: "past", roomID: nil, questionID: "q1", sentAt: .now))
        let assistant = makeAssistant()
        try await waitUntil { service.readKeys == ["none"] }
        service.fail(with: .undecided)
        try await Task.sleep(for: .milliseconds(50))
        #expect(kept.questions.count == 1)
        
        // Or for when it is opened.
        let conversation = assistant.conversation(for: .inbox)
        try await assistant.open(#require(history.saved.first?.conversation), in: conversation)
        #expect(conversation.isAnswering)
        try await waitUntil { service.readKeys == ["none", "none"] }
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(service.asked == 0)
    }
    
    @Test
    func onlyTheLastTimeAQuestionWasAskedCounts() {
        let asked = WitlyAskSavedEntry(type: "question", text: question)
        let other = WitlyAskSavedEntry(type: "question", text: "Who is in?")
        let answer = WitlyAskSavedEntry(type: "answer", text: "At six.")
        func count(_ saved: [WitlyAskSavedEntry]) -> Int {
            WitlyAskConversation.answer(to: question, in: saved, scope: .inbox).count
        }
        #expect(count([asked, answer]) == 1)
        #expect(count([asked, answer, other]) == 1)
        #expect(count([asked, answer, asked]) == 0)
        #expect(count([asked, other, answer]) == 0)
        #expect(count([]) == 0)
    }
    
    /// From the version of the app that didn't send the ID.
    @Test
    func anOlderKeptQuestionCanStillBeRead() throws {
        let json = #"{"request": {"stream_key": "key-1", "asked_at": 0}, "question": "Hi", "conversationID": "past"}"#
        let old = try JSONDecoder().decode(WitlyKeptQuestion.self, from: Data(json.utf8))
        #expect(old.request?.streamKey == "key-1")
        #expect(old.askedAt == Date(timeIntervalSinceReferenceDate: 0))
        #expect(!old.isSavedByServer)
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
        try await waitUntil { isTaken && history.saved.count == 1 }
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
    
    // MARK: - A question that never got to the server
    
    @Test
    func aQuestionWithoutAConnectionIsBackInTheFieldAfterTheAppWasClosed() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        try await failOffline(in: conversation)
        #expect(kept.questions.map(\.isUnsent) == [true])
        
        let next = makeAssistant().conversation(for: .inbox)
        #expect(next.text == question)
        #expect(next.isEmpty)
        #expect(!next.isOffline, "Nobody knows yet whether there is a connection")
        try await Task.sleep(for: .milliseconds(50))
        #expect(service.asked == 1, "Only the user sends it again")
        #expect(service.readKeys.isEmpty)
    }
    
    /// "No signal", with the text in the field. Two places keeping it would bring it back once more after it was sent.
    @Test
    func aQuestionThatWasSentAfterNoSignalDoesNotComeBack() async throws {
        let conversation = makeAssistant().conversation(for: .inbox)
        try await failOffline(in: conversation)
        conversation.takeBackUnsentQuestion()
        #expect(conversation.isOffline)
        #expect(kept.questions.isEmpty, "The field has it")
        
        service.holdsReplies = false
        let next = makeAssistant().conversation(for: .inbox)
        #expect(next.text == question)
        next.send()
        try await waitUntil { isTaken }
        service.answer(with: .preview)
        try await waitUntil { kept.questions.isEmpty }
        #expect(service.asked == 2)
        #expect(makeAssistant().conversation(for: .inbox).text.isEmpty)
    }
    
    /// The app was closed after the text was put into the field, and before it left the kept questions.
    @Test
    func aQuestionThatIsInTheFieldAlreadyIsNotKeptTwice() {
        drafts.keep(question, for: .inbox)
        kept.keep(unsentQuestion())
        #expect(makeAssistant().conversation(for: .inbox).text == question)
        #expect(kept.questions.isEmpty)
    }
    
    /// The server may have taken it after all, and then knows it by its ID.
    @Test(arguments: [true, false])
    func anUnchangedQuestionIsSentAsTheSameOne(isChanged: Bool) async throws {
        kept.keep(unsentQuestion())
        let conversation = makeAssistant().conversation(for: .inbox)
        if isChanged {
            conversation.text += " And Priya?"
        }
        conversation.send()
        try await waitUntil { service.ids.count == 1 }
        #expect((service.ids.first?.questionID == "q1") == !isChanged)
        #expect(service.ids.first?.conversationID == conversation.id, "The past one may have more in it, which saving would replace")
        
        // "Try again" is a new one.
        try await waitUntil { isTaken }
        service.fail(with: .failed)
        try await waitUntil { !conversation.isAnswering }
        try conversation.tryAgain(#require(conversation.entries.last?.id))
        try await waitUntil { service.ids.count == 2 }
        #expect(service.ids.last?.questionID != service.ids.first?.questionID)
    }
    
    @Test
    func theLastTimeAQuestionWasSentIsKept() async throws {
        service.holdsReplies = true
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { service.asked == 1 }
        let date = Date(timeIntervalSinceNow: 60)
        service.sendFirstAgain(at: date)
        try await waitUntil { kept.questions.first?.lastSentAt == date }
        #expect(kept.questions.count == 1)
        #expect(kept.questions.first?.isUnsent == nil)
    }
    
    @Test
    func deletingItsConversationLeavesWhatWasTypedSince() async throws {
        try await saveQuestion()
        kept.keep(unsentQuestion())
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        conversation.text = "Who is in?"
        try await end(.deleted, in: assistant)
        #expect(conversation.text == "Who is in?")
    }
    
    /// The app was closed before it knew that there is no connection.
    @Test(arguments: [true, false])
    func aQuestionThatTheServerDoesNotKnowComesBack(isConversationSaved: Bool) async throws {
        if isConversationSaved {
            try await saveQuestion()
        }
        kept.keep(.init(question: question, conversationID: "past", roomID: "!sam:example.com", questionID: "q1", sentAt: .now))
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .room(id: "!sam:example.com"))
        try await waitUntil { service.readKeys == ["none"] }
        #expect(conversation.text.isEmpty, "It may have been taken")
        
        service.finishUnknown()
        try await waitUntil { conversation.text == question }
        #expect(assistant.conversation(for: .inbox).text.isEmpty)
        #expect(kept.questions.isEmpty, "The field has it")
        #expect(service.readHistories == [nil])
        #expect(service.asked == 0)
    }
    
    /// The server took it, and only its conversation is left by now.
    @Test(arguments: [true, false])
    func aQuestionThatWasTakenDoesNotComeBack(hasKey: Bool) async throws {
        let answer = hasKey ? [] : [WitlyAskSavedEntry(type: "answer", text: "At six.", found: true)]
        try await history.save(id: "past", roomID: nil, entries: [.init(type: "question", text: question)] + answer)
        kept.keep(.init(request: hasKey ? .init(streamKey: "key-1", requestID: "q1") : nil, question: question, conversationID: "past",
                        roomID: nil, questionID: "q1", sentAt: .now))
        let assistant = makeAssistant()
        try await waitUntil { service.readKeys.count == 1 }
        service.finishUnknown()
        try await waitUntil { kept.questions.isEmpty }
        #expect(assistant.conversation(for: .inbox).text.isEmpty)
    }
    
    /// Deleted, or a chat it used was switched off.
    @Test
    func aQuestionWhoseConversationIsGoneDoesNotComeBack() async throws {
        kept.keep(.init(question: question, conversationID: "past", roomID: nil, questionID: "q1", sentAt: .now))
        let assistant = makeAssistant(history: GoneHistoryService())
        try await waitUntil { service.readKeys.count == 1 }
        service.finishUnknown()
        try await waitUntil { kept.questions.isEmpty }
        #expect(assistant.conversation(for: .inbox).text.isEmpty)
    }
    
    @Test
    func sendingOrEmptyingTheFieldEndsIt() async throws {
        kept.keep(unsentQuestion())
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.text = question + " And Priya?"
        #expect(makeAssistant().conversation(for: .inbox).text == question + " And Priya?", "Also what was changed")
        conversation.send()
        try await waitUntil { isTaken }
        #expect(kept.questions.map(\.question) == [question + " And Priya?"])
        #expect(kept.questions.map(\.isUnsent) == [nil])
        service.fail(with: .failed)
        try await waitUntil { kept.questions.isEmpty }
        
        kept.keep(unsentQuestion())
        let next = makeAssistant().conversation(for: .inbox)
        #expect(next.text == question)
        next.text = ""
        #expect(makeAssistant().conversation(for: .inbox).text.isEmpty)
    }
    
    /// The server got it and said no, so it stays on the page and in the past questions only.
    @Test(arguments: [WitlyAskError.outOfCredits, .helpLimit(.init(questions: 30, resetsAt: .distantFuture))])
    func aRefusedQuestionDoesNotComeBack(refusal: WitlyAskError) async throws {
        service.holdsReplies = true
        kept.keep(unsentQuestion())
        let conversation = makeAssistant().conversation(for: .inbox)
        #expect(conversation.text == question)
        conversation.send()
        try await waitUntil { service.asked == 1 }
        service.refuseFirst(with: refusal)
        try await waitUntil { !conversation.isAnswering }
        conversation.takeBackUnsentQuestion()
        
        #expect(conversation.text.isEmpty)
        #expect(conversation.entries.count == 2)
        #expect(kept.questions.isEmpty)
        #expect(makeAssistant().conversation(for: .inbox).text.isEmpty)
    }
    
    /// The user pressed "New question" before the refusal was there.
    @Test(arguments: [WitlyAskError.outOfCredits, .helpLimit(.init(questions: 30, resetsAt: .distantFuture))])
    func aRefusedQuestionThatWasLeftDoesNotComeBack(refusal: WitlyAskError) async throws {
        service.holdsReplies = true
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { service.asked == 1 }
        conversation.startOver()
        service.refuseFirst(with: refusal)
        try await waitUntil { kept.questions.isEmpty }
        #expect(makeAssistant().conversation(for: .inbox).text.isEmpty)
    }
    
    /// What is typed stays then, and so does this.
    @Test
    func openingAPastConversationKeepsItAndSendsNothing() async throws {
        try await saveQuestion()
        kept.keep(unsentQuestion())
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .inbox)
        try await assistant.open(#require(history.saved.first?.conversation), in: conversation)
        try await Task.sleep(for: .milliseconds(50))
        
        #expect(!conversation.isAnswering)
        #expect(conversation.text == question)
        #expect(service.asked == 0)
        #expect(service.readKeys.isEmpty)
        conversation.startOver()
        #expect(makeAssistant().conversation(for: .inbox).text.isEmpty)
    }
    
    @Test
    func itNeverTakesThePlaceOfWhatIsTyped() async throws {
        try await saveQuestion()
        kept.keep(.init(question: question, conversationID: "past", roomID: nil, questionID: "q1", sentAt: .now))
        let conversation = makeAssistant().conversation(for: .inbox)
        try await waitUntil { service.readKeys.count == 1 }
        conversation.text = "Who is in?"
        service.finishUnknown()
        try await waitUntil { kept.questions.first?.isUnsent == true }
        try await Task.sleep(for: .milliseconds(50))
        #expect(conversation.text == "Who is in?")
        conversation.text = ""
        #expect(kept.questions.count == 1, "It waits for the next start")
        #expect(makeAssistant().conversation(for: .inbox).text == question)
    }
    
    /// The user pressed "New question" before the app knew that there is no connection.
    @Test
    func aQuestionThatWasLeftWithoutAConnectionIsKept() async throws {
        service.holdsReplies = true
        let conversation = makeAssistant().conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { service.asked == 1 }
        conversation.startOver()
        service.refuseFirst(with: .offline)
        try await waitUntil { kept.questions.first?.isUnsent == true }
        #expect(makeAssistant().conversation(for: .inbox).text == question)
    }
    
    @Test(arguments: Ending.allCases)
    func anUnsentQuestionGoesFromTheFieldToo(ending: Ending) async throws {
        try await saveQuestion()
        kept.keep(unsentQuestion(roomID: "!sam:example.com"))
        let assistant = makeAssistant()
        let conversation = assistant.conversation(for: .room(id: "!sam:example.com"))
        #expect(conversation.text == question)
        
        try await end(ending, in: assistant)
        #expect(kept.questions.isEmpty)
        #expect(conversation.text.isEmpty)
    }
    
    @Test
    func anUnsentQuestionOfAChatThatIsOffDoesNotComeBack() {
        let knows = WitlyKnows.inert()
        knows.loader.chatsOff.changed("!sam:example.com", isOff: true)
        kept.keep(unsentQuestion(roomID: "!sam:example.com"))
        let assistant = makeAssistant(knows: knows)
        #expect(kept.questions.isEmpty)
        #expect(assistant.conversation(for: .room(id: "!sam:example.com")).text.isEmpty)
    }
    
    @Test
    func anUnsentQuestionSurvivesTheAppAndGoesAtASignOut() {
        let keychain = Keychain(service: "tests.\(UUID().uuidString)")
        defer { try? keychain.removeAll() }
        let userID = "@\(UUID().uuidString):example.com"
        WitlyKeptQuestions(userID: userID, keychain: keychain).keep(unsentQuestion())
        
        let conversation = makeAssistant(kept: WitlyKeptQuestions(userID: userID, keychain: keychain)).conversation(for: .inbox)
        #expect(conversation.text == question)
        WitlyKeptQuestions.remove(userID: userID, from: keychain)
        #expect(conversation.text.isEmpty)
        #expect(WitlyKeptQuestions(userID: userID, keychain: keychain).questions.isEmpty)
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
        try await waitUntil { isTaken && history.saved.count == 1 }
        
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
        try await waitUntil { isTaken }
        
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
        try await waitUntil { isTaken }
        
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
        try await waitUntil { stored.questions.count == 2 && stored.questions.allSatisfy { $0.request != nil } }
        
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
        #expect(found.request?.streamKey == "key-1")
        #expect(found.question == question)
        #expect(abs(found.askedAt.timeIntervalSinceNow) < 60)
        #expect(WitlyKeptQuestions(userID: "@other:example.com", keychain: keychain).questions.isEmpty)
        
        WitlyKeptQuestions.remove(userID: "@me:example.com", from: keychain)
        #expect(second.questions.isEmpty)
        // An answer that is on its way can't bring it back.
        second.keep(keptQuestion())
        #expect(WitlyKeptQuestions(userID: "@me:example.com", keychain: keychain).questions.isEmpty)
    }
    
    @Test
    func neitherTheKeyNorTheQuestionShowsInALog() {
        let text = "\(keptQuestion()) \(keptQuestion().request ?? .init(streamKey: "key-1")) \(WitlyAskEvent.taken(.init(streamKey: "key-1")))"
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
    
    private var isTaken: Bool {
        kept.questions.first?.request != nil
    }
    
    @discardableResult
    private func makeAssistant(history: WitlyAskHistoryServiceProtocol? = nil, knows: WitlyKnows = .inert(),
                               kept: WitlyKeptQuestions? = nil) -> WitlyAssistant {
        let assistant = WitlyAssistant(askService: service, creationService: WitlyPreviewCreationService(), historyService: history ?? self.history,
                                       loadCredits: { throw CancellationError() }, sources: WitlyPreviewSourceLoader(), knows: knows,
                                       keptQuestions: kept ?? self.kept,
                                       askDrafts: drafts,
                                       askPatience: .init(firstDelay: .milliseconds(5)))
        app.assistant = assistant
        return assistant
    }
    
    private func keptQuestion(roomID: String? = nil) -> WitlyKeptQuestion {
        .init(request: .init(streamKey: "key-1"), question: question, conversationID: "past", roomID: roomID)
    }
    
    private func unsentQuestion(roomID: String? = nil) -> WitlyKeptQuestion {
        .init(question: question, conversationID: "past", roomID: roomID, questionID: "q1", sentAt: .now, isUnsent: true)
    }
    
    /// The phone has no connection when the question is sent.
    private func failOffline(in conversation: WitlyAskConversation) async throws {
        service.holdsReplies = true
        conversation.ask(question)
        try await waitUntil { service.asked == 1 }
        service.refuseFirst(with: .offline)
        try await waitUntil { !conversation.isAnswering }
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
    func aStreamThatStaysAwayIsGivenUpOnceTheAnswerIsGone() async throws {
        StreamURLProtocol.state.withLock { $0.last = .offline }
        
        #expect(try await ask().isEmpty)
        #expect(clock.waited > 5 * 60)
        #expect(clock.waited < 10 * 60)
        #expect(StreamURLProtocol.state.withLock { $0.requests.last } == "GET /ask/questions/q1", "Then only the server can say what became of it")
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
    
    @Test("The same refusal, with and without the end of today's free questions")
    func aRefusalSaysWhetherTheFreeQuestionsAreUsedUp() async {
        let refusal = #"{"detail": {"code": "credit_exceeded", "message": "", "balance": {"tokens_remaining": 0}"#
        let limit = WitlyHelpLimit(questions: 30, resetsAt: Date(timeIntervalSince1970: 1_798_761_600))
        StreamURLProtocol.state.withLock {
            $0.questionReplies = [.refused(refusal + #", "daily_limit": {"questions": 30, "resets_at": "2027-01-01T00:00:00+00:00"}}}"#), .refused(refusal + "}}")]
        }
        await #expect(throws: WitlyAskError.helpLimit(limit)) { try await ask() }
        await #expect(throws: WitlyAskError.outOfCredits) { try await ask() }
    }
    
    @Test
    func aStreamStaysOpenUntilAnAnswerIsDue() {
        let patience = WitlyAskPatience()
        #expect(patience.silence(for: .init(streamKey: "")) == 170)
        #expect(patience.silence(for: .init(streamKey: "", askedAt: .now.addingTimeInterval(-6 * 60))) == 10)
        #expect(patience.isOver(askedAt: .now.addingTimeInterval(-10 * 60)))
        #expect(!patience.isOver(askedAt: .now.addingTimeInterval(5)))
        #expect(patience.isOver(askedAt: .now.addingTimeInterval(60 * 60)))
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
    
    // MARK: - Without a reply to the question itself
    
    /// The first one may have been taken, so all of them are the same question.
    @Test
    func aQuestionWithoutAReplyIsSentAgainAsTheSameOne() async throws {
        StreamURLProtocol.state.withLock { $0.questionReplies = [.lost, .status(502), .status(429), .taken] }
        #expect(try await ask() == ["At six."])
        let sent = StreamURLProtocol.state.withLock { $0.questionIDs }
        #expect(sent == Array(repeating: "c/q1", count: 4))
    }
    
    @Test
    func aQuestionThatNeverLeftThePhoneIsNotSentAgain() async {
        StreamURLProtocol.state.withLock { $0.questionReplies = [.offline] }
        await #expect(throws: WitlyAskError.offline) { try await ask() }
        #expect(StreamURLProtocol.state.withLock { $0.questionIDs }.count == 1)
    }
    
    /// Without a connection later on it may still have been taken before.
    @Test
    func aConnectionThatStaysAwayLeavesTheQuestionUndecided() async {
        StreamURLProtocol.state.withLock { $0.questionReplies = [.lost] + Array(repeating: .offline, count: 100) }
        await #expect(throws: WitlyAskError.undecided) { try await ask() }
        #expect(clock.waited >= WitlyAskPatience.lifetime)
    }
    
    @Test
    func aRefusalIsShownAtOnce() async {
        StreamURLProtocol.state.withLock { $0.questionReplies = [.status(429)] }
        await #expect(throws: WitlyAskError.busy) { try await ask() }
        #expect(clock.waits.isEmpty)
    }
    
    @Test
    func aRefusalAfterALostReplyIsShownOnceTheFirstOneWouldBeTaken() async {
        StreamURLProtocol.state.withLock { $0.questionReplies = [.lost] + Array(repeating: .status(429), count: 100) }
        await #expect(throws: WitlyAskError.busy) { try await ask() }
        #expect((20...60).contains(clock.waited))
    }
    
    // MARK: - What became of a question
    
    @Test
    func aFinishedQuestionIsInItsConversation() async throws {
        StreamURLProtocol.state.withLock { $0.last = .silence; $0.statusReplies = [.offline, .finished("answered", code: nil)] }
        #expect(try await find(askedSecondsAgo: 6 * 60, key: "key-1") == [.saved(orElse: .failed)])
        // Hours later nothing is expected of the stream any more.
        StreamURLProtocol.state.withLock { $0 = .init(statusReplies: [.finished("failed", code: "credit_exceeded")]) }
        #expect(try await find(askedSecondsAgo: 5 * 60 * 60, key: "key-1") == [.saved(orElse: .outOfCredits)])
        #expect(StreamURLProtocol.state.withLock { $0.requests } == ["GET /ask/questions/q1"])
    }
    
    @Test
    func theKeyOfAQuestionIsFoundByItsID() async throws {
        StreamURLProtocol.state.withLock { $0.statusReplies = [.finished("answering", code: nil)] }
        let events = try await find(askedSecondsAgo: 60, key: nil)
        #expect(events.count == 2)
        guard case .taken(let request) = events.first, case .answer = events.last else {
            Issue.record("No answer")
            return
        }
        #expect(request.streamKey == "key-1")
        #expect(request.isQuestion("q1"))
    }
    
    @Test
    func aQuestionThatNeverArrivedIsNotSentWhileNobodyIsThere() async throws {
        StreamURLProtocol.state.withLock { $0.statusReplies = Array(repeating: .status(404), count: 100) }
        #expect(try await find(askedSecondsAgo: 0, key: nil) == [.unknown])
        #expect((20...60).contains(clock.waited), "Until then it may still arrive")
        #expect(StreamURLProtocol.state.withLock { $0.questionIDs }.isEmpty)
    }
    
    /// Asked a minute ago and sent again just now, so the server can still be taking it.
    @Test
    func aQuestionThatWasSentAgainCanStillArrive() async throws {
        StreamURLProtocol.state.withLock { $0.statusReplies = [.status(404), .finished("answering", code: nil)] }
        let events = try await find(askedSecondsAgo: 60, sentAgainSecondsAgo: 0, key: nil)
        #expect(!events.contains(.unknown))
        guard case .answer = events.last else {
            Issue.record("No answer")
            return
        }
        #expect(StreamURLProtocol.state.withLock { $0.questionIDs }.isEmpty)
    }
    
    @Test
    func aQuestionThatNeverArrivedIsSentWhileTheUserWaits() async throws {
        StreamURLProtocol.state.withLock { $0.statusReplies = [.status(404)] }
        let events = try await find(askedSecondsAgo: 60, key: nil, history: [])
        #expect(events.count == 3)
        guard case .sentAgain = events.first else {
            Issue.record("Nobody knows that it was sent again")
            return
        }
        #expect(StreamURLProtocol.state.withLock { $0.questionIDs } == ["c/q1"])
        #expect(clock.waits.isEmpty)
    }
    
    /// Nobody expects that one to cost credits any more.
    @Test
    func aQuestionFromLongAgoIsNotSent() async throws {
        StreamURLProtocol.state.withLock { $0.statusReplies = [.status(404)] }
        #expect(try await find(askedSecondsAgo: 60 * 60, key: nil, history: []) == [.unknown])
        #expect(StreamURLProtocol.state.withLock { $0.questionIDs }.isEmpty)
    }
    
    @Test
    func aServerThatCannotBeAskedLeavesItUndecided() async {
        StreamURLProtocol.state.withLock { $0.statusReplies = Array(repeating: .offline, count: 100) }
        await #expect(throws: WitlyAskError.undecided) { try await find(askedSecondsAgo: 60 * 60, key: nil) }
    }
    
    /// It doesn't know the ID, so there is only the stream.
    @Test
    func anOlderServerIsNotAskedForTheQuestion() async {
        StreamURLProtocol.state.withLock { $0.last = .status(404); $0.requestID = "r1" }
        await #expect(throws: WitlyAskError.failed) { try await ask() }
        #expect(StreamURLProtocol.state.withLock { $0.requests } == ["POST /ask", "GET /ai/stream/key-1"])
    }
    
    // MARK: - Helpers
    
    private func find(askedSecondsAgo seconds: TimeInterval, sentAgainSecondsAgo: TimeInterval? = nil, key: String?,
                      history: [WitlyAskTurn]? = nil) async throws -> [WitlyAskEvent] {
        let askedAt = Date.now.addingTimeInterval(-seconds)
        let question = WitlyKeptQuestion(request: key.map { .init(streamKey: $0, requestID: "q1", askedAt: askedAt) }, question: "When does Sam land?",
                                         conversationID: "c", roomID: nil, questionID: "q1", sentAt: askedAt,
                                         lastSentAt: sentAgainSecondsAgo.map { Date.now.addingTimeInterval(-$0) })
        var events: [WitlyAskEvent] = []
        for try await event in makeService().answer(to: question, history: history) {
            events.append(event)
        }
        return events
    }
    
    private func ask() async throws -> [String] {
        try await texts(of: makeService().ask("When does Sam land?", ids: .init(conversationID: "c", questionID: "q1"), roomID: nil, history: [], area: nil))
    }
    
    private func read(askedSecondsAgo seconds: TimeInterval) async throws -> [String] {
        try await texts(of: makeService().answer(to: .init(request: .init(streamKey: "key-1", askedAt: .now.addingTimeInterval(-seconds)),
                                                           question: "When does Sam land?", conversationID: "c", roomID: nil), history: nil))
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
    private(set) var ids: [WitlyAskIDs] = []
    /// "none" for a question without a key.
    private(set) var readKeys: [String] = []
    private(set) var readHistories: [[WitlyAskTurn]?] = []
    /// Questions wait for `takeQuestions()`.
    var holdsReplies = false
    private var held: [(key: String, continuation: AsyncThrowingStream<WitlyAskEvent, Error>.Continuation)] = []
    private var waiting: [AsyncThrowingStream<WitlyAskEvent, Error>.Continuation] = []
    
    nonisolated func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                asked += 1
                self.ids.append(ids)
                guard !holdsReplies else {
                    held.append(("key-\(asked)", continuation))
                    return
                }
                continuation.yield(.taken(.init(streamKey: "key-\(asked)")))
                waiting.append(continuation)
            }
        }
    }
    
    nonisolated func answer(to question: WitlyKeptQuestion, history: [WitlyAskTurn]?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                readKeys.append(question.request?.streamKey ?? "none")
                readHistories.append(history)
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
    
    func sendFirstAgain(at date: Date) {
        held.first?.continuation.yield(.sentAgain(at: date))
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
    
    func finishSaved(orElse error: WitlyAskError) {
        for continuation in waiting {
            continuation.yield(.saved(orElse: error))
            continuation.finish()
        }
        waiting = []
    }
    
    func finishUnknown() {
        for continuation in waiting {
            continuation.yield(.unknown)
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
    
    enum QuestionReply {
        case taken, offline
        /// The connection breaks before a reply is there.
        case lost
        case status(Int)
        /// For lack of credits.
        case refused(String)
    }
    
    enum StatusReply {
        case finished(String, code: String?)
        case offline
        case status(Int)
    }
    
    struct State {
        /// What the stream gives, one after the other, and then `last`.
        var replies: [Reply] = []
        var last = Reply.answer
        var requests: [String] = []
        /// To the question itself, and then `.taken`.
        var questionReplies: [QuestionReply] = []
        /// To what became of it.
        var statusReplies: [StatusReply] = []
        var requestID = "q1"
        /// What was sent, as conversation/question.
        var questionIDs: [String] = []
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
        let name = "\(request.httpMethod ?? "GET") \(url.path())"
        Self.state.withLock { $0.requests.append(name) }
        if url.path() == "/ask" {
            replyToQuestion(at: url)
            return
        }
        if url.path().hasPrefix("/ask/questions/") {
            replyToStatus(at: url)
            return
        }
        let reply = Self.state.withLock { $0.replies.isEmpty ? $0.last : $0.replies.removeFirst() }
        switch reply {
        case .offline: client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        case .answer: respond(at: url, "event: answer\ndata: {\"text\": \"At six.\"}\n\nevent: done\ndata: {}\n\n")
        case .noCredits: respond(at: url, "event: error\ndata: {\"code\": \"credit_exceeded\"}\n\n")
        case .closed: respond(at: url, "")
        case .status(let status): respond(at: url, "", status: status)
        case .silence: respond(at: url, nil)
        }
    }
    
    private func replyToQuestion(at url: URL) {
        let ids = Self.ids(in: request)
        let (reply, requestID) = Self.state.withLock { state in
            state.questionIDs.append(ids)
            return (state.questionReplies.isEmpty ? .taken : state.questionReplies.removeFirst(), state.requestID)
        }
        switch reply {
        case .taken: respond(at: url, #"{"stream_key": "key-1", "request_id": "\#(requestID)"}"#)
        case .offline: client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        case .lost: client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
        case .status(let status): respond(at: url, "{}", status: status)
        case .refused(let json): respond(at: url, json, status: 402)
        }
    }
    
    private func replyToStatus(at url: URL) {
        switch Self.state.withLock({ $0.statusReplies.isEmpty ? .status(404) : $0.statusReplies.removeFirst() }) {
        case .finished(let state, let code):
            let error = code.map { #"{"code": "\#($0)", "message": ""}"# } ?? "null"
            respond(at: url, #"{"stream_key": "key-1", "request_id": "q1", "status": "\#(state)", "error": \#(error)}"#)
        case .offline: client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
        case .status(let status): respond(at: url, "{}", status: status)
        }
    }
    
    /// A body arrives here as a stream.
    private static func ids(in request: URLRequest) -> String {
        guard let stream = request.httpBodyStream else { return "" }
        stream.open()
        defer { stream.close() }
        let body = (try? JSONSerialization.jsonObject(with: stream)) as? [String: Any]
        return "\(body?["conversation_id"] ?? "")/\(body?["question_id"] ?? "")"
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

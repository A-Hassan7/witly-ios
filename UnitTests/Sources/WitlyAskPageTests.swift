//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
import SwiftUI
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
    
    /// Asking again costs credits again, so it may not look like the case above. `WitlyAskReconnectingTests` has what comes first.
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
    
    // MARK: - Words from a search
    
    @Test
    func aReplacedDraftCanBeBroughtBack() {
        let conversation = makeAssistant(SwitchableAskService(error: nil)).conversation(for: .inbox)
        conversation.replaceText(with: "karoke")
        // The field was empty, so nothing was lost.
        #expect(conversation.replacedDraft == nil)
        
        conversation.text = "What did Jonah"
        conversation.replaceText(with: "karoke")
        #expect(conversation.text == "karoke")
        #expect(conversation.replacedDraft == "What did Jonah")
        // Other words right after it: the draft is still the user's own.
        conversation.replaceText(with: "kofi")
        #expect(conversation.replacedDraft == "What did Jonah")
        
        conversation.bringBackDraft()
        #expect(conversation.text == "What did Jonah")
        #expect(conversation.replacedDraft == nil)
        
        conversation.replaceText(with: "What did Jonah")
        #expect(conversation.replacedDraft == nil)
    }
    
    @Test
    func typingOrSendingEndsTheWayBackToTheDraft() {
        let conversation = makeAssistant(SwitchableAskService(error: nil)).conversation(for: .inbox)
        conversation.text = "What did Jonah"
        conversation.replaceText(with: "karoke")
        // The field sets the same text again when it is tapped.
        conversation.text = "karoke"
        #expect(conversation.replacedDraft != nil)
        conversation.text = "karoke?"
        #expect(conversation.replacedDraft == nil)
        
        conversation.replaceText(with: "kofi")
        conversation.send()
        #expect(conversation.replacedDraft == nil)
        #expect(conversation.text.isEmpty)
    }
    
    @Test
    func theWayBackToTheDraftEndsAfterAWhile() async {
        let conversation = makeAssistant(SwitchableAskService(error: nil)).conversation(for: .inbox)
        conversation.text = "What did Jonah"
        conversation.replaceText(with: "karoke")
        await conversation.forgetReplacedDraft(after: .milliseconds(10))
        #expect(conversation.replacedDraft == nil)
        #expect(conversation.text == "karoke")
    }
    
    /// Closing Ask Witly cancels the wait. The conversation stays, and would show the notice again.
    @Test(.timeLimit(.minutes(1)))
    func closingAskWitlyEndsTheWayBackToTheDraft() async {
        let conversation = makeAssistant(SwitchableAskService(error: nil)).conversation(for: .inbox)
        conversation.text = "What did Jonah"
        conversation.replaceText(with: "karoke")
        let wait = Task { await conversation.forgetReplacedDraft(after: .seconds(600)) }
        await Task.yield()
        wait.cancel()
        await wait.value
        #expect(conversation.replacedDraft == nil)
    }
    
    /// Other words from a search end the wait for the first ones too, and have a notice of their own.
    @Test(.timeLimit(.minutes(1)))
    func newWordsKeepTheirNotice() async {
        let conversation = makeAssistant(SwitchableAskService(error: nil)).conversation(for: .inbox)
        conversation.text = "What did Jonah"
        conversation.replaceText(with: "karoke")
        let wait = Task { await conversation.forgetReplacedDraft(after: .seconds(600)) }
        // It has to know the first words.
        await Task.yield()
        conversation.replaceText(with: "kofi")
        wait.cancel()
        await wait.value
        #expect(conversation.replacedDraft == "What did Jonah")
    }
    
    // MARK: - Offline, with something typed meanwhile
    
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
    
    @Test
    func anEmptyFieldHasNothingToTryAgain() async throws {
        let assistant = makeAssistant(SwitchableAskService(error: .offline))
        let conversation = assistant.conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        conversation.takeBackUnsentQuestion()
        #expect(page(assistant).chips.isEmpty)
        
        conversation.text = "When does Sam"
        #expect(conversation.isOffline)
        conversation.text = " "
        #expect(!conversation.isOffline)
        #expect(!page(assistant).chips.isEmpty)
        
        // Typing something else doesn't bring it back.
        conversation.text = "And Priya?"
        #expect(!conversation.isOffline)
    }
    
    @Test("Spaces and line breaks alone are nothing typed", arguments: [("", true), (" ", true), (" \n\n ", true), (" a", false)])
    func examplesOnlyShowOverAnEmptyField(text: String, areShown: Bool) {
        let assistant = makeAssistant(SwitchableAskService())
        let conversation = assistant.conversation(for: .inbox)
        conversation.text = text
        #expect(conversation.hasText != areShown)
        #expect(page(assistant).chips.isEmpty != areShown)
    }
    
    @Test
    func onlyOneMascotMoves() async throws {
        let service = SwitchableAskService(error: .failed)
        let assistant = makeAssistant(service)
        let conversation = assistant.conversation(for: .inbox)
        #expect(page(assistant).isNoticeAnimated)
        
        conversation.ask(question)
        #expect(!page(assistant).isNoticeAnimated)
        try await waitUntil { !conversation.isAnswering }
        #expect(!page(assistant).isNoticeAnimated)
        
        // It shows only as the notice itself.
        service.error = .outOfCredits
        conversation.tryAgain(conversation.entries[1].id)
        try await waitUntil { !conversation.isAnswering }
        #expect(page(assistant).isNoticeAnimated)
    }
    
    // MARK: - The field
    
    @Test("When the text gets smaller again, the field is as high as if it had always been so", arguments: ["", "Who else is coming on Friday?"])
    func theFieldFollowsTheTextSize(text: String) async throws {
        let usual = try await fieldHeights([.large], text: text)
        let changed = try await fieldHeights([.large, .accessibilityExtraExtraExtraLarge, .large], text: text)
        #expect(abs(changed[0] - usual[0]) < 1)
        #expect(changed[1] > usual[0] * 1.5)
        #expect(abs(changed[2] - usual[0]) < 1)
    }
    
    @Test("The keyboard stays when the text size changes", arguments: ["", "Who else is coming on Friday?"])
    func theFieldKeepsTheKeyboard(text: String) async throws {
        let window = try openPage(text: text)
        let keyWindow = window.windowScene?.keyWindow
        window.makeKeyAndVisible()
        defer {
            window.endEditing(true)
            window.isHidden = true
            keyWindow?.makeKey()
        }
        try await change(window, to: .large)
        let field = try #require(textView(in: window))
        try #require(field.becomeFirstResponder())
        try await Task.sleep(for: .milliseconds(500))
        
        for size in [UIContentSizeCategory.accessibilityExtraExtraExtraLarge, .large, .extraLarge] {
            try await change(window, to: size)
            let current = try #require(textView(in: window))
            #expect(current.isFirstResponder, "at \(size.rawValue)")
            #expect(current.text == text)
            if !text.isEmpty {
                #expect(current === field, "A new field breaks off a word that is still being composed")
            }
        }
    }
    
    /// How high the field of an open page is at one text size after the other.
    private func fieldHeights(_ sizes: [UIContentSizeCategory], text: String) async throws -> [CGFloat] {
        let window = try openPage(text: text)
        window.isHidden = false
        defer { window.isHidden = true }
        
        var heights = [CGFloat]()
        for size in sizes {
            try await change(window, to: size)
            try heights.append(#require(textView(in: window)).bounds.height)
        }
        return heights
    }
    
    private func openPage(text: String) throws -> UIWindow {
        let assistant = makeAssistant(SwitchableAskService())
        assistant.conversation(for: .inbox).text = text
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = UIHostingController(rootView: NavigationStack { page(assistant) })
        return window
    }
    
    private func change(_ window: UIWindow, to size: UIContentSizeCategory) async throws {
        window.traitOverrides.preferredContentSizeCategory = size
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))
    }
    
    /// SwiftUI's field is one of these when it can have more than one line.
    private func textView(in view: UIView) -> UITextView? {
        view as? UITextView ?? view.subviews.lazy.compactMap { textView(in: $0) }.first
    }
    
    // MARK: - Make
    
    @Test
    func theMakeSheetBelongsToTheAnswerAboveIt() async throws {
        let answer = WitlyAskAnswer(text: "Have a look.", create: .init(kind: .image, prompt: "A boat"))
        let conversation = makeAssistant(SwitchableAskService(answer: answer)).conversation(for: .inbox)
        conversation.ask("Make a picture of a boat")
        try await waitUntil { !conversation.isAnswering }
        
        let tool = try #require(conversation.tool(after: conversation.entries[1].id))
        #expect(tool.draft.prompt == "A boat")
        #expect(conversation.entries.last?.id == tool.id)
        #expect(conversation.tool(after: conversation.entries[0].id) == nil)
        #expect(!conversation.isToolOnItsOwn(tool.id))
        
        // Once something was made, there is nothing left to edit.
        conversation.toolMade(.init(id: "1", kind: .image, status: .queued, prompt: "A boat", createdAt: .now), in: tool.id)
        #expect(conversation.tool(after: conversation.entries[1].id) == nil)
    }
    
    @Test("When the last creation is gone, \"change it\" and \"a video of it\" open the Make sheet with the sentence about its photo",
          arguments: [.image, .video] as [WitlyCreationKind])
    func somethingElseOfWhatIsGone(kind: WitlyCreationKind) async throws {
        let answer = WitlyAskAnswer(text: "Have a look.", create: .init(kind: kind, prompt: "At night", fromLast: true))
        let last = WitlyCreation(id: "gone", kind: .image, status: .done, prompt: "A boat", photoIDs: ["photo"], createdAt: .now)
        let assistant = makeAssistant(SwitchableAskService(answer: answer), creations: [last])
        let conversation = assistant.conversation(for: .inbox)
        await assistant.creations.refresh()
        conversation.add(last)
        // The server doesn't have it any more.
        await assistant.creations.forget(id: last.id)
        conversation.ask("The same at night")
        try await waitUntil { !conversation.isAnswering }
        
        let tool = try #require(conversation.latestTool)
        #expect(tool.draft.photos.isEmpty)
        #expect(tool.draft.prompt == "At night")
        #expect(tool.draft.missingPhotos == .one)
    }
    
    @Test("A meme made from a photo alone has no words, so without its photo there is no bubble for it")
    func noEmptyBubble() {
        let conversation = makeAssistant(SwitchableAskService(answer: .init(text: "Yes"))).conversation(for: .inbox)
        conversation.add(.init(id: "1", kind: .meme, status: .done, prompt: "", photoIDs: ["photo"], createdAt: .now))
        #expect(conversation.entries.count == 2)
        #expect(conversation.shownEntries.map(\.creationID) == ["1"])
        
        conversation.add(.init(id: "2", kind: .meme, status: .done, prompt: "A boat", createdAt: .now))
        #expect(conversation.shownEntries.map(\.creationID) == ["1", nil, "2"])
    }
    
    @Test("One from words alone had no photo, so nothing is said about one", arguments: [.image, .video] as [WitlyCreationKind])
    func somethingElseOfWhatIsGoneAndHadNoPhoto(kind: WitlyCreationKind) async throws {
        let answer = WitlyAskAnswer(text: "Have a look.", create: .init(kind: .video, prompt: "At night", fromLast: true))
        let conversation = makeAssistant(SwitchableAskService(answer: answer)).conversation(for: .inbox)
        conversation.add(.init(id: "gone", kind: kind, status: .done, prompt: "A boat", createdAt: .now))
        conversation.ask("The same at night")
        try await waitUntil { !conversation.isAnswering }
        let tool = try #require(conversation.latestTool)
        #expect(tool.draft.missingPhotos == nil)
    }
    
    @Test
    func theMakeSheetOpensByItselfButNotWhileTyping() async throws {
        let answer = WitlyAskAnswer(text: "Have a look.", create: .init(kind: .image, prompt: "A boat"))
        let assistant = makeAssistant(SwitchableAskService(answer: answer))
        let conversation = assistant.conversation(for: .inbox)
        assistant.shownScopes.insert(.inbox)
        conversation.ask("Make a picture of a boat")
        try await waitUntil { !conversation.isAnswering }
        
        #expect(page(assistant).toolToOpen(isTyping: false)?.draft.prompt == "A boat")
        #expect(page(assistant).toolToOpen(isTyping: true) == nil)
        // With the keyboard put away in the middle of the next question.
        conversation.text = "Who else"
        #expect(page(assistant).toolToOpen(isTyping: false) == nil)
        #expect(conversation.text == "Who else")
        // Spaces and line breaks alone are nothing typed.
        conversation.text = " \n"
        #expect(page(assistant).toolToOpen(isTyping: false) != nil)
        // "Edit idea" is there in each case.
        #expect(conversation.tool(after: conversation.entries[1].id) != nil)
        
        // Nor over another page.
        conversation.text = ""
        #expect(page(assistant).toolToOpen(isTyping: false) != nil)
        assistant.shownScopes.remove(.inbox)
        #expect(page(assistant).toolToOpen(isTyping: false) == nil)
    }
    
    @Test
    func anAnswerWithoutAnIdeaOpensNothing() async throws {
        let assistant = makeAssistant(SwitchableAskService())
        let conversation = assistant.conversation(for: .inbox)
        assistant.shownScopes.insert(.inbox)
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        #expect(page(assistant).toolToOpen(isTyping: false) == nil)
    }
    
    @Test
    func aToolWithoutAnAnswerShowsOnItsOwn() throws {
        let conversation = makeAssistant(SwitchableAskService()).conversation(for: .inbox)
        conversation.photo = .preview(.systemTeal)
        conversation.send()
        
        let tool = try #require(conversation.entries.last)
        guard case .tool = tool.content else {
            Issue.record("The last entry isn't a tool")
            return
        }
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
    
    /// A tap on one takes the place of what is in the field, without a way back.
    @Test
    func theQuestionsToStartWithAreNotShownOverTypedWords() {
        let assistant = makeAssistant(SwitchableAskService())
        let conversation = assistant.conversation(for: .inbox)
        conversation.text = "Who else"
        #expect(page(assistant).chips.isEmpty)
        conversation.text = ""
        #expect(page(assistant).chips.count == 3)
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
    
    // MARK: - The menu of the +
    
    @Test
    func theMenuStartsWithMakingSomething() {
        #expect(WitlyAskAddItem.items(canMake: true, hasCreations: true) == [.make, .photo, .creations])
        #expect(WitlyAskAddItem.items(canMake: true, hasCreations: false) == [.make, .photo, .creations])
        // What was made before can still be looked at, and without that there is no +.
        #expect(WitlyAskAddItem.items(canMake: false, hasCreations: true) == [.creations])
        #expect(WitlyAskAddItem.items(canMake: false, hasCreations: false).isEmpty)
    }
    
    @Test
    func whatThePlusMakesStartsWithoutTheTypedQuestion() {
        let assistant = makeAssistant(SwitchableAskService())
        assistant.conversation(for: .inbox).text = "Who else"
        let page = page(assistant)
        
        #expect(page.draft(hasMemes: true).kind == .meme)
        #expect(page.draft(hasMemes: false).kind == .image)
        #expect(page.draft(hasMemes: true).prompt.isEmpty)
        #expect(page.draft(hasMemes: true).photos.isEmpty)
        
        // A photo is for a picture.
        let withPhoto = page.draft(with: .preview(.systemTeal), hasMemes: true)
        #expect(withPhoto.kind == .image)
        #expect(withPhoto.photos.count == 1)
        #expect(assistant.conversation(for: .inbox).text == "Who else")
    }
    
    // MARK: - The start page
    
    @Test
    func leavingAConversationKeepsWhatIsTyped() async throws {
        let conversation = makeAssistant(SwitchableAskService()).conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        conversation.text = "Who else"
        
        conversation.leave()
        #expect(conversation.isEmpty)
        #expect(conversation.text == "Who else")
    }
    
    @Test
    func inTheTabBackLeadsFromAConversationToTheStart() async throws {
        let assistant = makeAssistant(SwitchableAskService())
        let conversation = assistant.conversation(for: .inbox)
        #expect(!page(assistant).showsBack)
        
        conversation.ask(question)
        #expect(page(assistant).showsBack)
        try await waitUntil { !conversation.isAnswering }
        page(assistant).goBack()
        #expect(conversation.isEmpty)
        #expect(!page(assistant).showsBack)
    }
    
    /// Also without the name of the chat.
    @Test
    func fromAChatBackAlwaysLeadsToTheChat() async throws {
        let assistant = makeAssistant(SwitchableAskService())
        let conversation = assistant.conversation(for: .room(id: "!a:b"))
        var closed = 0
        let page = WitlyAskPage(conversation: conversation, assistant: assistant, onBack: { closed += 1 })
        #expect(page.showsBack)
        page.goBack()
        #expect(closed == 1)
        
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        page.goBack()
        #expect(closed == 2)
        #expect(!conversation.isEmpty)
    }
    
    @Test
    func fromASearchBackAlwaysLeadsToTheSearch() async throws {
        let assistant = makeAssistant(SwitchableAskService())
        let conversation = assistant.conversation(for: .inbox)
        var closed = 0
        let page = WitlyAskPage(conversation: conversation, assistant: assistant, onBackToSearch: { closed += 1 })
        #expect(page.showsBack)
        page.goBack()
        #expect(closed == 1)
        
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        page.goBack()
        #expect(closed == 2)
        #expect(!conversation.isEmpty)
    }
    
    @Test
    func theQuestionThatWasJustLeftIsAmongTheRecentOnes() async throws {
        let assistant = makeAssistant(SwitchableAskService())
        let conversation = assistant.conversation(for: .inbox)
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        conversation.leave()
        
        let list = WitlyAskHistoryList(conversation: conversation, assistant: assistant)
        await list.loadLatest()
        #expect(list.conversations.first?.title == question)
        
        let past = try #require(list.conversations.first)
        #expect(await list.open(past))
        #expect(conversation.entries.count == 2)
    }
    
    /// Also a question that never left the phone, which is back in the field.
    @Test
    func openingARecentQuestionKeepsWhatIsTyped() async throws {
        let assistant = makeAssistant(SwitchableAskService(), history: WitlyPreviewAskHistoryService(saved: .samples))
        let conversation = assistant.conversation(for: .inbox)
        let list = WitlyAskHistoryList(conversation: conversation, assistant: assistant)
        await list.load()
        conversation.text = "Who else"
        
        let past = try #require(list.conversations.first)
        #expect(await list.open(past))
        #expect(conversation.id == "1")
        #expect(!conversation.isEmpty)
        #expect(conversation.text == "Who else")
    }
    
    @Test
    func aQuestionThatWasAskedMeanwhileStaysOnThePage() async throws {
        let history = HeldHistoryService()
        let assistant = makeAssistant(SwitchableAskService(), history: history)
        let conversation = assistant.conversation(for: .inbox)
        let list = WitlyAskHistoryList(conversation: conversation, assistant: assistant)
        await list.load()
        let past = try #require(list.conversations.first)
        let id = conversation.id
        
        let opening = Task { await list.open(past) }
        try await waitUntil { history.isAsked }
        conversation.ask(question)
        history.isHeld = false
        
        let isOpen = await opening.value
        #expect(!isOpen)
        #expect(!list.hasFailed)
        #expect(conversation.id == id)
        try await waitUntil { !conversation.isAnswering }
        #expect(conversation.entries.count == 2)
        // Nothing was asked since, so now it opens.
        #expect(await list.open(past))
        #expect(conversation.id == past.id)
    }
    
    /// What is only typed meanwhile doesn't stop it.
    @Test
    func aRecentQuestionOpensWhileTheUserTypes() async throws {
        let history = HeldHistoryService()
        let assistant = makeAssistant(SwitchableAskService(), history: history)
        let conversation = assistant.conversation(for: .inbox)
        let list = WitlyAskHistoryList(conversation: conversation, assistant: assistant)
        await list.load()
        let past = try #require(list.conversations.first)
        
        let opening = Task { await list.open(past) }
        try await waitUntil { history.isAsked }
        conversation.text = "Who else"
        history.isHeld = false
        
        #expect(await opening.value)
        #expect(conversation.id == past.id)
        #expect(conversation.text == "Who else")
    }
    
    /// The start page and the past questions each have a list.
    @Test
    func aDeletedQuestionGoesFromTheStartPageAtOnce() async throws {
        let history = WitlyPreviewAskHistoryService(saved: .samples)
        let assistant = makeAssistant(SwitchableAskService(), history: history)
        let conversation = assistant.conversation(for: .inbox)
        let start = WitlyAskHistoryList(conversation: conversation, assistant: assistant)
        let past = WitlyAskHistoryList(conversation: conversation, assistant: assistant)
        await start.load()
        await past.load()
        #expect(start.conversations.map(\.id) == ["1", "2"])
        
        try await past.delete(#require(past.conversations.first))
        #expect(past.conversations.map(\.id) == ["2"])
        #expect(start.conversations.map(\.id) == ["2"])
        // Loading again fails.
        history.isBroken = true
        await start.loadLatest()
        #expect(start.conversations.map(\.id) == ["2"])
        
        history.isBroken = false
        await past.deleteAll()
        #expect(start.conversations.isEmpty)
        history.isBroken = true
        await start.loadLatest()
        #expect(start.conversations.isEmpty)
        
        // What is asked after that shows again.
        history.isBroken = false
        conversation.ask(question)
        try await waitUntil { !conversation.isAnswering }
        await start.loadLatest()
        #expect(start.conversations.map(\.title) == [question])
    }
    
    // MARK: - The parts of an answer
    
    @Test
    func anAnswerOfOneSentenceHasNoLead() {
        #expect(WitlyAskProse("Karaoke is on Friday [1].").blocks == [.paragraph(lead: "", rest: "Karaoke is on Friday [1].")])
        #expect(WitlyAskProse("").blocks.isEmpty)
    }
    
    @Test
    func theFirstSentenceLeadsWithItsNumber() {
        #expect(WitlyAskProse("Karaoke is on Friday. [1] Priya is in.").blocks == [.paragraph(lead: "Karaoke is on Friday. [1] ", rest: "Priya is in.")])
        #expect(WitlyAskProse("Karaoke is on Friday.\n\nPriya is in.").blocks
            == [.paragraph(lead: "Karaoke is on Friday.", rest: ""), .paragraph(lead: "", rest: "Priya is in.")])
    }
    
    @Test
    func underATitleNothingLeads() {
        #expect(WitlyAskProse("Not all of it. Most is.", hasLead: false).blocks == [.paragraph(lead: "", rest: "Not all of it. Most is.")])
    }
    
    @Test
    func linesWithADotOrANumberAreAList() {
        #expect(WitlyAskProse("Two things:\n- A room\n• A time\n\n1. Priya\n2) Jonah\nThat’s it.").blocks == [
            .paragraph(lead: "Two things:", rest: ""),
            .list([.init(number: nil, text: "A room"), .init(number: nil, text: "A time"),
                   .init(number: "1.", text: "Priya"), .init(number: "2)", text: "Jonah")]),
            .paragraph(lead: "", rest: "That’s it.")
        ])
    }
    
    /// Answers aren't Markdown, and nothing of them may go.
    @Test(arguments: ["**Friday** at *eight*", "-5 degrees", "2026 was fun", "# Friday", "[Priya](https://example.com)", "3.5 km"])
    func anythingElseStaysAsItIs(text: String) {
        #expect(WitlyAskProse(text).blocks == [.paragraph(lead: "", rest: text)])
    }
    
    @Test
    func anAnswerFromTheWebSaysToCheckIt() {
        let website = WitlyAskWebSource(number: 1, title: "A page", url: "https://example.com", site: "example.com")
        let source = WitlyAskSource(number: 1, roomID: "!a:b", eventID: "$1")
        let onlyOutside = "Not from your chats. Check anything important."
        #expect(WitlyAskAnswer(text: "Yes.", webSources: [website]).outsideNote == onlyOutside)
        #expect(WitlyAskAnswer(text: "Yes.", sources: [source], webSources: [website]).outsideNote == "Not all of this is from your chats. Check anything important.")
        #expect(WitlyAskAnswer(text: "Yes.").outsideNote == onlyOutside)
        #expect(WitlyAskAnswer(text: "Yes.", sources: [source]).outsideNote == nil)
        #expect(WitlyAskAnswer(text: "It isn’t in your chats.", found: false).outsideNote == nil)
        #expect(WitlyAskAnswer(text: "Hi!", hasNothingToCheck: true).outsideNote == nil)
        #expect(WitlyAskAnswer(text: "In Witly, open Settings.", isFromHelp: true).outsideNote == "From Witly’s help")
    }
    
    // MARK: - Scrolling to "No signal"
    
    @Test
    func scrollsUntilTheNoticeIsInView() {
        var scroll = WitlyAskNoticeScroll()
        scroll.start()
        // Without its height the end only seems to be in view, and a scroll that is still going on isn't disturbed.
        let withoutHeight = scroll.shouldScroll(hasNoticeHeight: false, isEndHidden: false, isIdle: true)
        #expect(!withoutHeight)
        let whileScrolling = scroll.shouldScroll(hasNoticeHeight: true, isEndHidden: true, isIdle: false)
        #expect(!whileScrolling)
        // It stopped too early.
        let stoppedEarly = scroll.shouldScroll(hasNoticeHeight: true, isEndHidden: true, isIdle: true)
        #expect(stoppedEarly)
        let stoppedEarlyAgain = scroll.shouldScroll(hasNoticeHeight: true, isEndHidden: true, isIdle: true)
        #expect(stoppedEarlyAgain)
    }
    
    @Test
    func onceTheNoticeWasInViewTheUserScrolls() {
        var scroll = WitlyAskNoticeScroll()
        scroll.start()
        let whenInView = scroll.shouldScroll(hasNoticeHeight: true, isEndHidden: false, isIdle: true)
        #expect(!whenInView)
        // VoiceOver, or a tap on the top of the screen, moved away from it.
        let afterMovingAway = scroll.shouldScroll(hasNoticeHeight: true, isEndHidden: true, isIdle: true)
        #expect(!afterMovingAway)
        
        // The next time it comes the page scrolls again.
        scroll.start()
        let theNextTime = scroll.shouldScroll(hasNoticeHeight: true, isEndHidden: true, isIdle: true)
        #expect(theNextTime)
    }
    
    @Test
    func aTouchEndsTheScrolling() {
        var scroll = WitlyAskNoticeScroll()
        scroll.start()
        scroll.stop()
        let afterTouch = scroll.shouldScroll(hasNoticeHeight: true, isEndHidden: true, isIdle: true)
        #expect(!afterTouch)
    }
    
    @Test
    func scrollingToTheNoticeHasALimit() {
        var scroll = WitlyAskNoticeScroll()
        scroll.start()
        var tries = 0
        for _ in 0..<20 where scroll.shouldScroll(hasNoticeHeight: true, isEndHidden: true, isIdle: true) {
            tries += 1
        }
        #expect(tries == WitlyAskNoticeScroll.maxTries)
    }
    
    // MARK: - Sources
    
    @Test
    func sourcesAreNumberedOnlyWhenTheTextHasTheirNumbers() {
        let source = WitlyAskSource(number: 1, roomID: "!priya:example.com", eventID: "$1")
        #expect(WitlyAskAnswer(text: "Karaoke on Friday [1].", sources: [source]).hasSourceNumbers)
        #expect(!WitlyAskAnswer(text: "Karaoke on Friday.", sources: [source]).hasSourceNumbers)
        // It isn't shown as a number in the text either.
        #expect(!WitlyAskAnswer(text: "Karaoke on Friday [2].", sources: [source]).hasSourceNumbers)
    }
    
    /// Beside the number the largest words broke. These are as high as they are wide, so the height of the row says how wide they are.
    @Test(arguments: [DynamicTypeSize.accessibility1, .accessibility5])
    func withTheLargestTextAMessageHasTheWholeWidth(textSize: DynamicTypeSize) {
        func height(at size: DynamicTypeSize, number: CGFloat = 60) -> CGFloat {
            let row = WitlyAskSourceLayout {
                Color.clear.frame(width: number, height: number)
            } words: {
                Color.clear.aspectRatio(1, contentMode: .fit)
            }
            let host = UIHostingController(rootView: row.environment(\.dynamicTypeSize, size))
            host.safeAreaRegions = []
            return host.sizeThatFits(in: .init(width: 300, height: 2000)).height
        }
        #expect(abs(height(at: textSize) - (60 + 4 + 300)) < 1)
        // At the normal sizes it stands beside the number, which takes its width.
        #expect(height(at: .xxxLarge) < 300 - 60)
    }
    
    @Test("The arrow of a website goes above the words only with an accessibility text size, and only where they don't fit beside it",
          arguments: [DynamicTypeSize.accessibility1, .accessibility5])
    func theArrowOfAWebsiteMakesRoom(textSize: DynamicTypeSize) {
        func height(at size: DynamicTypeSize, width: CGFloat) -> CGFloat {
            let row = WitlyAskWebsiteLayout { Color.clear.frame(width: 200, height: 100) }
            return self.height(of: row, at: size, width: width)
        }
        #expect(abs(height(at: textSize, width: 300) - 100) < 1, "Beside them")
        #expect(height(at: textSize, width: 205) > 104, "Above them")
        #expect(abs(height(at: .xxxLarge, width: 205) - 100) < 1, "As before at the usual sizes")
    }
    
    @Test("A long address doesn't move the arrow of a website, but a word of its title that only fits without the arrow does")
    func onlyAWordOfTheTitleMovesTheArrow() {
        let size = DynamicTypeSize.accessibility5
        func height(title: String, site: String = "a.example", width: CGFloat) -> CGFloat {
            self.height(of: WitlyAskWebsiteRow(website: .init(number: 1, title: title, url: "https://example.com", site: site)), at: size, width: width)
        }
        let usual = height(title: "Hi", width: 400)
        #expect(abs(height(title: "Hi", site: "a-very-long-address-of-a-place.example.com", width: 400) - usual) < 1)
        
        let word = WitlyWidestWord(text: "Neighbourhood").font(WitlyTokens.Fonts.body.weight(.medium)).environment(\.dynamicTypeSize, size)
        let width = UIHostingController(rootView: word).sizeThatFits(in: .init(width: 2000, height: 2000)).width + 2
        func block(width: CGFloat) -> CGFloat {
            self.height(of: WitlyAskWebsiteLayout { Color.clear.frame(width: 200, height: 100) }, at: size, width: width)
        }
        let arrow = block(width: 205) - block(width: 400)
        // Broken beside the arrow it would be a line of the title higher, which is more than the arrow.
        #expect(abs(height(title: "Neighbourhood", width: width) - usual - arrow) < 2)
        #expect(abs(height(title: "Neighbourhood", width: width + 200) - usual) < 1)
    }
    
    private func height(of row: some View, at size: DynamicTypeSize, width: CGFloat) -> CGFloat {
        let host = UIHostingController(rootView: row.environment(\.dynamicTypeSize, size))
        host.safeAreaRegions = []
        return host.sizeThatFits(in: .init(width: width, height: 2000)).height
    }
    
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
    
    @Test
    func aNumberInTheTextListsOnlyItsOwnMessage() {
        let website = WitlyAskWebSource(number: 1, title: "A page", url: "https://example.com", site: "example.com")
        let answer = WitlyAskAnswer(text: "Yes [1], and no [2].", sources: [.init(number: 1, roomID: "!a:b", eventID: "$1"), .init(number: 2, roomID: "!a:b", eventID: "$2")],
                                    webSources: [website])
        func sheet(_ references: WitlyAskReferences) -> WitlyAskSourcesSheet {
            WitlyAskSourcesSheet(answer: answer, references: references, loader: WitlyPreviewSourceLoader()) { _ in }
        }
        
        #expect(sheet(.all).messages.map(\.eventID) == ["$1", "$2"])
        #expect(sheet(.all).websites.map(\.site) == ["example.com"])
        #expect(sheet(.one(2)).messages.map(\.eventID) == ["$2"])
        #expect(sheet(.one(2)).websites.isEmpty)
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
        let hasNumber = WitlyAskDate.day(of: .now).contains { $0.isNumber }
        #expect(!hasNumber)
        for date in [Date.now, thisYear, lastYear] {
            #expect(!WitlyAskDate.day(of: date).contains(":"))
        }
    }
    
    // MARK: - Helpers
    
    private func page(_ assistant: WitlyAssistant, room: WitlyAskRoom? = nil) -> WitlyAskPage {
        WitlyAskPage(conversation: assistant.conversation(for: room.map { .room(id: $0.id) } ?? .inbox), assistant: assistant, room: room)
    }
    
    private func makeAssistant(_ service: SwitchableAskService, creations: [WitlyCreation] = WitlyPreviewCreationService.samples, credits: Int = 1_000_000,
                               history: WitlyAskHistoryServiceProtocol = WitlyPreviewAskHistoryService()) -> WitlyAssistant {
        WitlyAssistant(askService: service, creationService: WitlyPreviewCreationService(creations: creations), historyService: history,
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
                                      streamClient: .init(urlSession: urlSession),
                                      // An hour later.
                                      patience: .init(now: { .now.addingTimeInterval(60 * 60) }))
        for try await _ in service.ask(question, ids: .init(conversationID: "c"), roomID: nil, history: [], area: nil) { }
    }
}

/// Takes its time with what was said in a past conversation, until `isHeld` is off.
private final class HeldHistoryService {
    var isHeld = true
    private(set) var isAsked = false
    private let kept = WitlyPreviewAskHistoryService(saved: .samples)
    
    func conversations(roomID: String?, before: String?) async throws -> WitlyAskHistoryPage {
        try await kept.conversations(roomID: roomID, before: before)
    }
    
    func conversation(id: String) async throws -> WitlyAskSavedConversation {
        isAsked = true
        while isHeld {
            try await Task.sleep(for: .milliseconds(5))
        }
        return try await kept.conversation(id: id)
    }
    
    func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) async throws -> Bool {
        try await kept.save(id: id, roomID: roomID, entries: entries)
    }
    
    func delete(id: String) async throws {
        try await kept.delete(id: id)
    }
    
    func deleteAll() async throws {
        try await kept.deleteAll()
    }
}

/// Apart from the class, which would leave the main actor otherwise.
extension HeldHistoryService: WitlyAskHistoryServiceProtocol { }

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
    
    nonisolated func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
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

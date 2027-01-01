//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

@MainActor
struct WitlyAskTests {
    // MARK: - Not from your chats
    
    @Test
    func aGeneralAnswerSaysItIsNotFromTheChats() {
        #expect(WitlyAskAnswer(text: "17 times 3 is 51.").note == .notFromChats)
    }
    
    @Test
    func anAnswerWithSourcesHasNoNote() {
        let answer = WitlyAskAnswer(text: "On Friday [1].", sources: [.init(number: 1, roomID: "!a:b", eventID: "$1")])
        #expect(answer.note == nil)
    }
    
    @Test
    func somethingNotFoundInTheChatsHasNoNote() {
        #expect(WitlyAskAnswer(text: "I couldn't find that in your chats.", found: false).note == nil)
    }
    
    @Test
    func aRequestToCreateHasNoNote() {
        let answer = WitlyAskAnswer(text: "Add a photo.", create: .init(kind: .image, prompt: "A boat"))
        #expect(answer.note == nil)
    }
    
    @Test
    func onlyTheServersMarkTakesTheLineAway() throws {
        #expect(try answer(#"{"text":"Hi!","sources":[],"found":true,"nothing_to_check":true}"#).note == nil)
        // From an older server, and whatever isn't the mark. The text alone changes nothing.
        for rest in ["", #","nothing_to_check":false"#, #","nothing_to_check":null"#, #","nothing_to_check":"yes""#, #","nothing_to_check":{}"#] {
            #expect(try answer(#"{"text":"Hi!","sources":[],"found":true\#(rest)}"#).note == .notFromChats)
        }
    }
    
    @Test
    func anAnswerFromTheHelpSaysSo() throws {
        #expect(try answer(#"{"text":"In Witly, open Settings.","help":{"sections":["whatsapp.connect"],"contact":null}}"#).note == .fromHelp)
        // From an older server, without the mark.
        #expect(try answer(#"{"text":"I don't have an answer to that about Witly.","help":{"sections":[],"contact":null}}"#).note == .fromHelp)
        #expect(try answer(#"{"text":"In Witly, open Settings.","help":null}"#).note == .notFromChats)
        #expect(WitlyAskOrigin.fromHelp.text == "From Witly’s help")
    }
    
    @Test
    func thatTheHelpHasNoAnswerHasNoLine() throws {
        let none = try answer(#"{"text":"I don't have an answer to that about Witly.","help":{"sections":[],"contact":null},"nothing_to_check":true}"#)
        #expect(none.note == nil)
        #expect(none.outsideNote == nil)
        
        // Also when the conversation is opened again.
        let data = try JSONEncoder().encode(WitlyAskConversation.savedEntries(from: [.init(content: .answer(none))]))
        let saved = try JSONDecoder().decode([WitlyAskSavedEntry].self, from: data)
        #expect(saved.map(\.help) == [true])
        #expect(saved.map(\.nothingToCheck) == [true])
        #expect(notes(in: WitlyAskConversation.entries(from: saved, scope: .inbox)) == [nil])
    }
    
    // MARK: - The titles of the help
    
    @Test
    func aTextFromTheHelpHasItsTitle() throws {
        let one = try answer(#"{"text":"Not all of it.\n\nMost is.","help":{"sections":["a.b"],"titles":["Is it encrypted?"],"contact":null}}"#)
        #expect(one.helpSections == [.init(title: "Is it encrypted?", text: "Not all of it.\n\nMost is.")])
        #expect(one.text == "Not all of it.\n\nMost is.", "What is sent along with the next question stays the same")
        #expect(one.textWithoutNumbers == "Is it encrypted?\n\nNot all of it.\n\nMost is.", "Copied with its title")
        #expect(one.note == .fromHelp)
    }
    
    /// The server sends the titles of several in the text too. The second one is also in the first text, but not as its title.
    @Test
    func eachOfSeveralTextsHasItsTitle() throws {
        let text = #"How?\n\nOpen Settings. Why?\n\nSee below.\n\nWhy?\n\nIt's safe.\n\nWhen?\n\nNow."#
        let all = try answer(#"{"text":"\#(text)","help":{"sections":["a.a","a.b","a.c"],"titles":["How?","Why?","When?"]}}"#)
        #expect(all.helpSections == [.init(title: "How?", text: "Open Settings. Why?\n\nSee below."),
                                     .init(title: "Why?", text: "It's safe."),
                                     .init(title: "When?", text: "Now.")])
        #expect(all.textWithoutNumbers == all.text, "Each title once")
    }
    
    /// From an older server, or not as expected: the answer looks as it did.
    @Test(arguments: [#"{}"#, #"{"titles":[]}"#, #"{"titles":null}"#, #"{"titles":"Why?"}"#, #"{"titles":[1]}"#, #"{"titles":[""]}"#,
                      #"{"titles":["How?","When?"]}"#, #"{"titles":["Why?","How?"]}"#])
    func withoutTitlesThatFitTheTextStaysAsItIs(help: String) throws {
        let text = "How?\n\nOpen Settings.\n\nWhy?\n\nIt's safe."
        let older = try answer(#"{"text":"How?\n\nOpen Settings.\n\nWhy?\n\nIt's safe.","help":\#(help)}"#)
        #expect(older.helpSections.isEmpty)
        #expect(older.textWithoutNumbers == text)
        #expect(older.note == .fromHelp)
    }
    
    @Test
    func theTitlesAreSavedWithTheConversation() throws {
        let titled = WitlyAskAnswer(text: "Open Settings.", isFromHelp: true, helpTitles: ["How?"])
        let entries: [WitlyAskConversation.Entry] = [.init(content: .answer(titled)), .init(content: .answer(.init(text: "Open Settings.", isFromHelp: true)))]
        let data = try JSONEncoder().encode(WitlyAskConversation.savedEntries(from: entries))
        let json = try #require(String(bytes: data, encoding: .utf8))
        #expect(json.components(separatedBy: "\"help_titles\":[\"How?\"]").count == 2, "Left out of the one without")
        
        let saved = try JSONDecoder().decode([WitlyAskSavedEntry].self, from: data)
        #expect(saved.map(\.helpTitles) == [["How?"], nil])
        let sections = WitlyAskConversation.entries(from: saved, scope: .inbox).map { entry in
            guard case .answer(let answer) = entry.content else { return [WitlyAskHelpSection]() }
            return answer.helpSections
        }
        #expect(sections == [[.init(title: "How?", text: "Open Settings.")], []])
    }
    
    @Test
    func theLineIsTheSameInASavedConversation() throws {
        let entries: [WitlyAskConversation.Entry] = [.init(content: .question("Hi", photo: nil)),
                                                     .init(content: .answer(.init(text: "Hi!", hasNothingToCheck: true))),
                                                     .init(content: .answer(.init(text: "Open Settings.", isFromHelp: true))),
                                                     .init(content: .answer(.init(text: "17 times 3 is 51.")))]
        let data = try JSONEncoder().encode(WitlyAskConversation.savedEntries(from: entries))
        let saved = try JSONDecoder().decode([WitlyAskSavedEntry].self, from: data)
        
        #expect(saved.map(\.nothingToCheck) == [nil, true, nil, nil])
        #expect(saved.map(\.help) == [nil, nil, true, nil])
        #expect(notes(in: WitlyAskConversation.entries(from: saved, scope: .inbox)) == [nil, .fromHelp, .notFromChats])
        
        // Saved by an app that didn't know the marks.
        let old = try JSONDecoder().decode([WitlyAskSavedEntry].self, from: Data(#"[{"type":"answer","text":"Hi!","sources":[],"found":true}]"#.utf8))
        #expect(notes(in: WitlyAskConversation.entries(from: old, scope: .inbox)) == [.notFromChats])
    }
    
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
    
    @Test(arguments: ["song", "meme"])
    func aKindTheToolCanNotMakeLeavesTheText(kind: String) throws {
        let event = try WitlyAskEvent(raw("answer", #"{"text":"Add a photo.","create":{"kind":"\#(kind)","prompt":"La"}}"#))
        
        #expect(event == .answer(.init(text: "Add a photo.")))
    }
    
    @Test
    func unknownEventsAreIgnoredAndErrorsThrow() throws {
        #expect(try WitlyAskEvent(raw("step", #"{"kind":"dancing"}"#)) == nil)
        #expect(try WitlyAskEvent(raw("usage", "{}")) == nil)
        for data in [#"{"code":"x","message":"No."}"#, "{}", "no JSON"] {
            #expect(throws: WitlyAskError.failed) { try WitlyAskEvent(raw("error", data)) }
        }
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
    func aRefusalIsNotKeptAfterStartingOver() async throws {
        let service = RecordingAskService(events: [.answer(.preview)], refusesFirst: true)
        let conversation = makeConversation(service)
        conversation.ask("When does Sam land?")
        try await waitUntil { !conversation.isAnswering }
        #expect(conversation.isUnavailable)
        
        conversation.startOver()
        #expect(!conversation.isUnavailable)
        conversation.ask("When does Sam land?")
        try await waitUntil { !conversation.isAnswering }
        
        #expect(!conversation.isUnavailable)
        guard case .answer(.preview) = conversation.entries.last?.content else { throw TestError.unexpected }
    }
    
    @Test
    func tryingAgainAfterARefusalShowsTheAnswer() async throws {
        let service = RecordingAskService(events: [.answer(.preview)], refusesFirst: true)
        let conversation = makeConversation(service)
        conversation.ask("When does Sam land?")
        try await waitUntil { !conversation.isAnswering }
        
        guard case .problem(.unavailable) = conversation.entries[1].content else { throw TestError.unexpected }
        conversation.tryAgain(conversation.entries[1].id)
        #expect(!conversation.isUnavailable)
        try await waitUntil { !conversation.isAnswering }
        
        #expect(!conversation.isUnavailable)
        #expect(conversation.entries.count == 2)
        guard case .answer(.preview) = conversation.entries[1].content else { throw TestError.unexpected }
    }
    
    @Test
    func openingTheScreenAgainClearsARefusalWithoutAsking() async throws {
        let service = RecordingAskService(refusesFirst: true)
        let conversation = makeConversation(service)
        conversation.ask("When does Sam land?")
        try await waitUntil { !conversation.isAnswering }
        conversation.screenOpened()
        
        #expect(!conversation.isUnavailable)
        #expect(service.questions.count == 1)
        // The question keeps its card, and with it the way to try again.
        guard case .problem(.unavailable) = conversation.entries.last?.content else { throw TestError.unexpected }
    }
    
    @Test
    func creditsThatRunOutInTheStreamAreShownLikeA402() async throws {
        let error = #expect(throws: WitlyAskError.self) {
            try WitlyAskEvent(raw("error", #"{"code":"credit_exceeded","message":"You've used up your AI credits."}"#))
        }
        var loads = 0
        let credits = WitlyCredits {
            loads += 1
            throw CancellationError()
        }
        let conversation = makeConversation(.init(events: [.step(.searching)], error: error), credits: credits)
        conversation.ask("When does Sam land?")
        try await waitUntil { loads > 0 }
        
        guard case .problem(.outOfCredits) = conversation.entries.last?.content else { throw TestError.unexpected }
        #expect(credits.isUsedUp)
        #expect(!conversation.isUnavailable)
    }
    
    @Test
    func notReadyInTheStreamIsShownLikeA503() async throws {
        let error = #expect(throws: WitlyAskError.self) {
            try WitlyAskEvent(raw("error", #"{"code":"not_ready","message":"Ask Witly isn't available yet."}"#))
        }
        let credits = WitlyCredits { throw CancellationError() }
        let conversation = makeConversation(.init(events: [.step(.searching)], error: error), credits: credits)
        conversation.ask("When does Sam land?")
        try await waitUntil { !conversation.isAnswering }
        
        guard case .problem(.unavailable) = conversation.entries.last?.content else { throw TestError.unexpected }
        #expect(conversation.isUnavailable)
        #expect(!credits.isUsedUp)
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
        #expect(draft.canMake)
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
        
        let tool = conversation.entries[1].id
        conversation.closeTool(conversation.entries[0].id)
        #expect(conversation.entries.count == 2)
        conversation.closeTool(tool)
        #expect(conversation.entries.count == 1)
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
    
    // MARK: - Past conversations
    
    @Test
    func aConversationIsSavedAndOpensAgain() async throws {
        let service = WitlyPreviewAskHistoryService()
        let assistant = WitlyAssistant.preview(events: [.answer(.preview)], history: service)
        let conversation = assistant.conversation(for: .inbox)
        conversation.ask("When does Sam land?")
        try await waitUntil { service.saved.first?.entries.count == 2 }
        let past = try #require(service.saved.first?.conversation)
        #expect(past.title == "When does Sam land?")
        
        conversation.startOver()
        #expect(conversation.id != past.id)
        try await assistant.open(past, in: conversation)
        
        #expect(conversation.id == past.id)
        guard case .question("When does Sam land?", _) = conversation.entries.first?.content,
              case .answer(.preview) = conversation.entries.last?.content else { throw TestError.unexpected }
        // Going on with it doesn't make another one.
        conversation.ask("And Priya?")
        try await waitUntil { service.saved.first?.entries.count == 4 }
        #expect(service.saved.count == 1)
    }
    
    @Test
    func aConversationIsOpenInOnePlaceOnly() async throws {
        let assistant = WitlyAssistant.preview(history: .init(saved: .samples))
        let past = try #require([WitlyPreviewAskHistoryService.Saved].samples.last?.conversation)
        let inChat = assistant.conversation(for: .room(id: "!sam:example.com"))
        let overInbox = assistant.conversation(for: .inbox)
        
        try await assistant.open(past, in: inChat)
        try await assistant.open(past, in: overInbox)
        
        #expect(inChat.isEmpty)
        #expect(overInbox.id == past.id)
        #expect(overInbox.roomID == "!sam:example.com")
        overInbox.startOver()
        #expect(overInbox.roomID == nil)
    }
    
    @Test
    func aDeletedConversationIsNotSavedAgain() async throws {
        let service = WitlyPreviewAskHistoryService()
        let conversation = makeConversation(.init(events: [.answer(.preview)]), history: service)
        conversation.ask("When does Sam land?")
        try await waitUntil { service.saved.first?.entries.count == 2 }
        
        try await service.delete(id: conversation.id)
        conversation.ask("And Priya?")
        try await waitUntil { !conversation.isAnswering }
        try await Task.sleep(for: .milliseconds(50))
        #expect(service.saved.isEmpty)
        #expect(conversation.entries.count == 4)
    }
    
    @Test
    func deletingAllEmptiesTheScreenToo() async throws {
        let service = WitlyPreviewAskHistoryService(saved: .samples)
        let assistant = WitlyAssistant.preview(events: [.answer(.preview)], history: service)
        let conversation = assistant.conversation(for: .inbox)
        conversation.ask("When does Sam land?")
        try await waitUntil { !conversation.isAnswering }
        let list = WitlyAskHistoryList(conversation: conversation, assistant: assistant)
        await list.load()
        
        await list.deleteAll()
        
        #expect(service.saved.isEmpty)
        #expect(list.conversations.isEmpty)
        #expect(conversation.isEmpty)
    }
    
    @Test
    func aFailedDeletionKeepsTheConversation() async {
        let service = WitlyPreviewAskHistoryService(saved: .samples)
        let assistant = WitlyAssistant.preview(history: service)
        let list = WitlyAskHistoryList(conversation: assistant.conversation(for: .inbox), assistant: assistant)
        await list.load()
        service.isBroken = true
        
        await list.delete(list.conversations[0])
        
        #expect(list.hasFailed)
        #expect(list.conversations.count == 2)
    }
    
    @Test
    func entriesSurviveBeingSaved() throws {
        let entries: [WitlyAskConversation.Entry] = [
            .init(content: .question("The moon", photo: nil)),
            .init(content: .answer(.init(text: "Add a photo."))),
            .init(content: .tool(.init(scope: .inbox, kind: .video, prompt: "They wave"))),
            .init(content: .creation(id: "1", kind: .image, prompt: "Mars")),
            .init(content: .question("Lost", photo: nil)),
            .init(content: .problem(.busy))
        ]
        let data = try JSONEncoder().encode(WitlyAskConversation.savedEntries(from: entries))
        let saved = try JSONDecoder().decode([WitlyAskSavedEntry].self, from: data)
        let opened = WitlyAskConversation.entries(from: saved + [.init(type: "song")], scope: .inbox)
        
        #expect(opened.count == 6)
        guard case let .answer(answer) = opened[1].content, case let .tool(draft) = opened[2].content,
              case .creation("1", .image, "Mars") = opened[3].content,
              case .problem(.failed) = opened[5].content else { throw TestError.unexpected }
        // It has no sources because it is about the tool.
        #expect(answer.create != nil)
        #expect(draft.kind == .video)
        #expect(draft.prompt == "They wave")
    }
    
    @Test
    func aSavedMemeOpensWithoutTheTool() {
        let saved: [WitlyAskSavedEntry] = [.init(type: "creation", kind: "meme", prompt: "A gym bag"),
                                           .init(type: "creation", creationID: "1", kind: "meme", prompt: "A gym bag")]
        let opened = WitlyAskConversation.entries(from: saved, scope: .inbox)
        
        #expect(opened.count == 1)
        #expect(opened.first?.creationID == "1")
    }
    
    @Test
    func pastConversationsDecode() throws {
        let json = #"{"conversations":[{"id":"1","title":"Hi","room_id":null,"created_at":"2026-12-25T23:00:00.123456","updated_at":"2026-12-25T23:00:00"}],"next":"2026-12-25T23:00:00.123456"}"#
        let page = try AGChatAPIClient.jsonDecoder.decode(WitlyAskHistoryPage.self, from: Data(json.utf8))
        
        #expect(page.conversations.first?.title == "Hi")
        #expect(page.next == "2026-12-25T23:00:00.123456")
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
    func referencesAreNamedByHowManyMessagesThereAre() {
        let source = WitlyAskSource(number: 1, roomID: "!sam:example.com", eventID: "$1")
        #expect(WitlyAskAnswerView.referencesTitle(for: .init(text: "Friday [1]", sources: [source])) == "1 message")
        #expect(WitlyAskAnswerView.referencesTitle(for: .preview) == "2 messages")
    }
    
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
    
    private func answer(_ json: String) throws -> WitlyAskAnswer {
        try JSONDecoder().decode(WitlyAskAnswer.self, from: Data(json.utf8))
    }
    
    /// Of the answers only.
    private func notes(in entries: [WitlyAskConversation.Entry]) -> [WitlyAskOrigin?] {
        entries.compactMap { entry in
            guard case let .answer(answer) = entry.content else { return nil }
            return .some(answer.note)
        }
    }
    
    private func makeConversation(_ service: RecordingAskService,
                                  credits: WitlyCredits = .init { throw CancellationError() },
                                  history: WitlyPreviewAskHistoryService = .init()) -> WitlyAskConversation {
        .init(scope: .inbox, service: service, credits: credits, creations: .init(service: WitlyPreviewCreationService()),
              history: .init(service: history), area: .inert())
    }
}

/// Answers with what it was given, and keeps what it was asked.
@MainActor
private final class RecordingAskService: WitlyAskServiceProtocol {
    private(set) var questions: [(text: String, history: [WitlyAskTurn])] = []
    private let events: [WitlyAskEvent]
    private let error: WitlyAskError?
    /// The first question is answered with a 503, the ones after it as above.
    private let refusesFirst: Bool
    
    init(events: [WitlyAskEvent] = [], error: WitlyAskError? = nil, refusesFirst: Bool = false) {
        self.events = events
        self.error = error
        self.refusesFirst = refusesFirst
    }
    
    nonisolated func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
        AsyncThrowingStream { continuation in
            Task { @MainActor in
                questions.append((question, history))
                if refusesFirst, questions.count == 1 {
                    continuation.finish(throwing: WitlyAskError.unavailable)
                    return
                }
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

@MainActor
struct WitlyKnowsTraceTests {
    private let sam = "!sam:example.com"
    private let priya = "!priya:example.com"
    
    /// Everything the backend can have on a chat and the user.
    private var everything: WitlyPreviewContextService {
        .init(notes: [.init(kind: .aboutMe, text: "Nurse"), .init(kind: .instructions, text: "Keep it short\nNo emoji"),
                      .init(kind: .chat, roomID: sam, text: "Oldest friend"), .init(kind: .chat, roomID: priya, text: "Colleague")],
              briefs: [sam: brief(["relationship": 5, "tone": 4, "me": 3, "history": 2, "open": 1]), priya: brief(["history": 9])],
              summary: brief(["about": 2, "open": 1]))
    }
    
    // MARK: - What was used
    
    @Test
    func repliesUseTheChatsNoteAndBriefAndTheUsersInstructions() async throws {
        let trace = try await makeLoader(everything).trace(of: .replies(roomID: sam))
        
        #expect(trace.words == "Oldest friend")
        #expect(trace.topics.flatMap(\.lines).map(\.text) == ["relationship", "tone", "history", "open", "me"])
        #expect(trace.rules == "Keep it short\nNo emoji")
        // Not what the user wrote about themselves, nor their summary.
        #expect(trace.yourWords.isEmpty)
        #expect(trace.yourTopics.isEmpty)
        #expect(sentence(trace) == "Witly used this chat, your words, your rules and 5 things it knows about Sam.")
    }
    
    @Test
    func repliesInAGroupUseOnlyTheGroupsOwnPage() async throws {
        // Sam and Priya are in it, but their own chats stay out.
        let trace = try await makeLoader().trace(of: .replies(roomID: "!football:example.com"))
        
        #expect(trace.topics.flatMap(\.lines).map(\.title) == ["Five-a-side", "Marcus", "Won for once"])
        #expect(sentence(trace) == "Witly used this chat, your words, your rules and 3 things it knows about this group.")
        #expect(trace.openPageTitle == "Open on the group’s page")
    }
    
    @Test
    func answersUseTheUsersPageAndTheChatsOfTheirReferences() async throws {
        let trace = try await makeLoader(everything).trace(of: .answer(roomID: sam, otherRoomIDs: [priya]))
        
        #expect(trace.topics.flatMap(\.lines).map(\.text) == ["relationship", "history", "open"])
        #expect(trace.yourWords == "Nurse")
        #expect(trace.yourTopics.flatMap(\.lines).map(\.text) == ["about", "open"])
        // Messages from there were used. Whether its lines were isn't known.
        #expect(trace.otherChats.map(\.name) == ["Priya"])
        #expect(sentence(trace) == "Witly used this chat, your words, your rules, 3 things it knows about Sam, 2 things it knows about you and your chat with Priya.")
    }
    
    @Test
    func theSentenceIsTrueWithoutSomeParts() async throws {
        func used(_ service: WitlyPreviewContextService, _ subject: WitlyKnowsTraceSubject) async throws -> String {
            try await sentence(makeLoader(service).trace(of: subject))
        }
        let replies = WitlyKnowsTraceSubject.replies(roomID: sam)
        let words = WitlyContextNote(kind: .chat, roomID: sam, text: "Oldest friend")
        
        #expect(try await used(.init(), replies) == "Witly only used this chat.")
        #expect(try await used(.init(notes: [words]), replies) == "Witly used this chat and your words.")
        #expect(try await used(.init(notes: [.init(kind: .instructions, text: "Keep it short")]), replies) == "Witly used this chat and your rules.")
        #expect(try await used(.init(briefs: [sam: brief(["open": 1])]), replies) == "Witly used this chat and 1 thing it knows about Sam.")
        // Known, but not given to replies.
        #expect(try await used(.init(notes: [.init(kind: .aboutMe, text: "Nurse")], summary: brief(["about": 1])), replies) == "Witly only used this chat.")
        #expect(try await used(.init(briefs: [sam: brief(["tone": 1])]), .answer(roomID: sam, otherRoomIDs: [])) == "Witly only used this chat.")
        // Chats this device doesn't have, and more than one.
        #expect(try await used(.init(briefs: ["!gone:example.com": brief(["tone": 1])]), .replies(roomID: "!gone:example.com"))
            == "Witly used this chat and 1 thing it knows about this chat.")
        #expect(try await used(.init(), .answer(roomID: sam, otherRoomIDs: [priya, "!jo:example.com"])) == "Witly used this chat and 2 other chats.")
        #expect(try await used(.init(), .answer(roomID: sam, otherRoomIDs: ["!gone:example.com"])) == "Witly used this chat and another chat.")
    }
    
    @Test
    func theSentenceMarksItsParts() async throws {
        let sentence = try await makeLoader(everything).trace(of: .replies(roomID: sam)).sentence
        let marked = sentence.runs.filter { $0.backgroundColor != nil }.map { String(sentence[$0.range].characters) }
        #expect(marked == ["this chat", "your words", "your rules", "5 things"])
    }
    
    @Test
    func anAnswerIsExplainedOnlyInItsChatAndWithReferences() {
        let source = { (number: Int, roomID: String) in WitlyAskSource(number: number, roomID: roomID, eventID: "$\(number)") }
        let answer = WitlyAskAnswer(text: "Friday", sources: [source(1, sam), source(2, priya), source(3, priya)])
        let conversation = WitlyAssistant.inert().conversation(for: .room(id: sam))
        
        #expect(conversation.traceSubject(of: answer, in: UUID()) == .answer(roomID: sam, otherRoomIDs: [priya]))
        #expect(conversation.traceSubject(of: .init(text: "Not found", found: false), in: UUID()) == nil)
        #expect(WitlyAssistant.inert().conversation(for: .inbox).traceSubject(of: answer, in: UUID()) == nil)
        
        // Witly may know more now than when it gave a past answer.
        conversation.open(id: "past", roomID: sam, saved: .init(entries: [.init(type: "answer", text: "Friday", sources: answer.sources)]))
        #expect(conversation.entries.allSatisfy { conversation.traceSubject(of: answer, in: $0.id) == nil })
        #expect(conversation.traceSubject(of: answer, in: UUID()) != nil)
        // One about all chats.
        conversation.open(id: "past", roomID: nil, saved: .init(entries: []))
        #expect(conversation.traceSubject(of: answer, in: UUID()) == nil)
    }
    
    // MARK: - Its screen
    
    @Test
    func aTopicOpensInPlace() async {
        let model = WitlyKnowsTraceModel(subject: .answer(roomID: sam, otherRoomIDs: []), loader: makeLoader())
        guard case .loading = model.state else { Issue.record("Not loading"); return }
        await model.load()
        
        let row = WitlyKnowsTraceModel.RowID(page: .chat(roomID: sam), kind: .happened)
        #expect(!model.isOpen(row))
        model.toggle(row)
        #expect(model.isOpen(row))
        // Not the one with the same name about the user.
        #expect(!model.isOpen(.init(page: .you, kind: .happened)))
        model.toggle(row)
        #expect(!model.isOpen(row))
    }
    
    @Test
    func offlineAndFailedClaimNothing() async {
        let offline = WitlyKnowsTraceModel(subject: .replies(roomID: sam), loader: makeLoader(WitlyPreviewContextService(error: URLError(.notConnectedToInternet))))
        await offline.load()
        guard case .offline = offline.state else { Issue.record("Not offline"); return }
        
        let failed = WitlyKnowsTraceModel(subject: .replies(roomID: sam), loader: makeLoader(WitlyPreviewContextService(error: AGChatAPIError(status: 500, detail: ""))))
        await failed.load()
        guard case .failed = failed.state else { Issue.record("Not failed"); return }
        await failed.retry()
        guard case .failed = failed.state else { Issue.record("Not failed again"); return }
    }
    
    // MARK: - With the pages
    
    @Test
    func aTextChangedOnAPageIsInTheTrace() async {
        let loader = makeLoader(WitlyKnowsNotesService([.init(kind: .chat, roomID: priya, text: "Colleague")]))
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: priya), loader: loader)
        await model.load()
        #expect(model.state.value?.words == "Colleague")
        let card = WitlyKnowsCardModel(subject: .chat(roomID: priya), loader: loader)
        await card.load()
        
        card.edit(.words(about: card.subject))
        card.editor?.text = "Colleague, on the same ward"
        #expect(model.changeCount == 0)
        await card.save()
        // Makes the screen load again.
        #expect(model.changeCount == 1)
        await model.load()
        #expect(model.state.value?.words == "Colleague, on the same ward")
    }
    
    @Test
    func theChatCanBeDescribedWhenOnlyItsMessagesWereUsed() async {
        let alex = "!new:example.com"
        let loader = makeLoader(WitlyKnowsNotesService([]))
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: alex), loader: loader)
        await model.load()
        #expect(model.state.value?.isOnlyChat == true)
        #expect(model.describeTitle == "Describe Alex")
        #expect(WitlyKnowsTraceModel(subject: .replies(roomID: "!football:example.com"), loader: loader).describeTitle == "Describe this group")
        #expect(WitlyKnowsTraceModel(subject: .replies(roomID: "!gone:example.com"), loader: loader).describeTitle == nil)
        
        // The box opens once what was saved is known.
        let card = WitlyKnowsCardModel(subject: .chat(roomID: alex), loader: loader, isDescribing: true)
        #expect(card.editor == nil)
        await card.load()
        card.editor?.text = "Has a dog"
        await card.save()
        await model.load()
        #expect(model.state.value?.words == "Has a dog")
        await card.load()
        #expect(card.editor == nil)
    }
    
    // MARK: - Lock
    
    @Test
    func theTraceOpensOnlyBehindTheLock() async throws {
        for result in [AppLockDeviceOwnerResult.cancelled, .verified] {
            let service = makeAppLock(result)
            let knows = makeKnows(service)
            let stack = NavigationStackCoordinator()
            stack.setRootCoordinator(BlankCoordinator())
            let flow = WitlyKnowsFlowCoordinator(navigationStackCoordinator: stack, knows: knows, mediaProvider: nil)
            flow.open(.trace(.replies(roomID: sam)))
            // Shown, but covered, until the check is done.
            #expect(stack.stackCoordinators.count == 1)
            try await waitUntil { service.verifyDeviceOwnerReasonCallsCount == 1 }
            try await Task.sleep(for: .milliseconds(50))
            // Without passing it stays covered, with "Unlock".
            #expect(stack.stackCoordinators.count == 1)
            #expect(knows.lock.isCovered == (result == .cancelled))
        }
    }
    
    @Test
    func thePanelShowsTheTraceOnlyWhenTheCheckIsNotRefused() async throws {
        var shown = [WitlyKnowsDestination]()
        for result in [AppLockDeviceOwnerResult.cancelled, .verified] {
            let assistant = WitlyAssistant.inert(knows: makeKnows(makeAppLock(result)))
            let cancellable = assistant.actions.sink { action in
                if case .showKnows(let destination) = action {
                    shown.append(destination)
                }
            }
            assistant.openKnows(.trace(.replies(roomID: result == .verified ? "verified" : "cancelled")))
            try await Task.sleep(for: .milliseconds(100))
            cancellable.cancel()
        }
        #expect(shown == [.trace(.replies(roomID: "verified"))])
    }
    
    // MARK: - New
    
    @Test
    func theDotGoesOnceTheUserHasLooked() async throws {
        let knows = makeKnows(makeAppLock(.verified), .init(briefs: [sam: brief(["history": 5])]))
        #expect(await knows.hasNews(in: sam))
        
        await WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: knows.loader, seen: knows.seen).load()
        try await waitUntil { await !knows.hasNews(in: sam) }
    }
    
    @Test
    func thereIsNoDotWithoutSomethingToShow() async {
        #expect(await !makeKnows(makeAppLock(.verified), .init()).hasNews(in: sam))
        #expect(await !makeKnows(makeAppLock(.verified), .init(error: URLError(.notConnectedToInternet))).hasNews(in: sam))
        // What the user wrote isn't new to them.
        let own = WitlyPreviewContextService(notes: [.init(kind: .chat, roomID: sam, text: "Oldest friend")])
        #expect(await !makeKnows(makeAppLock(.verified), own).hasNews(in: sam))
        // Loose ends are on the page, so they count.
        #expect(await makeKnows(makeAppLock(.verified), .init(briefs: [sam: brief(["open": 5])])).hasNews(in: sam))
    }
    
    @Test
    func onlyLinesNewerThanTheNewestSeenAreMarked() async throws {
        let seen = WitlyKnowsSeen(dates: [.chat(roomID: sam): Date(timeIntervalSince1970: 4)])
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: makeLoader(everything), seen: seen)
        await model.load()
        
        #expect(model.card.lines.filter(model.isNew).map(\.text) == ["relationship"])
        // They stay marked while the card is open, and are gone the next time.
        try await waitUntil { await seen.date(for: .chat(roomID: sam)) == Date(timeIntervalSince1970: 5) }
        await model.load()
        #expect(model.card.lines.filter(model.isNew).count == 1)
        let next = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: makeLoader(everything), seen: seen)
        await next.load()
        #expect(next.card.lines.filter(next.isNew).isEmpty)
    }
    
    @Test
    func aLineFromAMessageOlderThanTheLastVisitIsStillNew() async {
        // The card was open just now, but its newest line was from long before.
        let seen = WitlyKnowsSeen()
        await seen.save(Date(timeIntervalSince1970: 1), for: .chat(roomID: sam))
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: makeLoader(WitlyPreviewContextService(briefs: [sam: brief(["history": 2])])), seen: seen)
        await model.load()
        
        #expect(model.card.lines.filter(model.isNew).count == 1)
    }
    
    @Test
    func aCardThatWasEmptyMarksItsFirstLines() async {
        let seen = WitlyKnowsSeen()
        await seen.save(nil, for: .you)
        #expect(await seen.date(for: .you) == Date(timeIntervalSince1970: 0))
        #expect(await seen.date(for: .chat(roomID: sam)) == nil)
    }
    
    @Test
    func seenIsKeptInAccountDataWithDatesOnly() async throws {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.witlyAccountDataEventEventTypeReturnValue = .success(#"{"seen":{"!sam:example.com":9000,"you":1000}}"#)
        clientProxy.setWitlyAccountDataEventEventTypeContentReturnValue = .success(())
        let seen = WitlyKnowsSeen(clientProxy: clientProxy)
        
        #expect(await seen.date(for: .chat(roomID: sam)) == Date(timeIntervalSince1970: 9))
        // Another device saw something newer.
        await seen.save(Date(timeIntervalSince1970: 5), for: .chat(roomID: sam))
        #expect(!clientProxy.setWitlyAccountDataEventEventTypeContentCalled)
        
        await seen.save(Date(timeIntervalSince1970: 2), for: .you)
        let saved = try #require(clientProxy.setWitlyAccountDataEventEventTypeContentReceivedArguments)
        #expect(saved.eventType == "witly.knows_seen")
        #expect(try JSONDecoder().decode([String: [String: Int]].self, from: Data(saved.content.utf8)) == ["seen": [sam: 9000, "you": 2000]])
        // Account data only has it after the next sync.
        #expect(await seen.date(for: .you) == Date(timeIntervalSince1970: 2))
    }
    
    @Test
    func whatCannotBeReadIsNotReplaced() async {
        let clientProxy = ClientProxyMock(.init())
        clientProxy.witlyAccountDataEventEventTypeReturnValue = .failure(.sdkError(URLError(.timedOut)))
        let seen = WitlyKnowsSeen(clientProxy: clientProxy)
        
        await seen.save(Date(timeIntervalSince1970: 2), for: .you)
        #expect(!clientProxy.setWitlyAccountDataEventEventTypeContentCalled)
        #expect(await seen.date(for: .you) == Date(timeIntervalSince1970: 2))
    }
    
    // MARK: - Helpers
    
    private func waitUntil(_ condition: () async -> Bool) async throws {
        for _ in 0..<500 {
            if await condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out waiting")
    }
    
    private func sentence(_ trace: WitlyKnowsTrace) -> String {
        String(trace.sentence.characters)
    }
    
    /// One line per section, with the section as its text and the second it was last seen.
    private func brief(_ sections: [String: Double]) -> WitlyContextSections {
        .init(sections: .init(uniqueKeysWithValues: sections.map { ($0, [WitlyContextLine(text: $0, lastSeen: Date(timeIntervalSince1970: $1))]) }))
    }
    
    private func makeAppLock(_ result: AppLockDeviceOwnerResult) -> AppLockServiceMock {
        let service = AppLockServiceMock.mock(pinCode: nil)
        service.verifyDeviceOwnerReasonReturnValue = result
        return service
    }
    
    private func makeKnows(_ service: AppLockServiceMock, _ context: WitlyPreviewContextService = .samples) -> WitlyKnows {
        .init(lock: WitlyKnowsLock(appLockService: service, notificationCenter: NotificationCenter()), loader: makeLoader(context))
    }
    
    private func makeLoader(_ service: WitlyContextServiceProtocol = WitlyPreviewContextService.samples) -> WitlyKnowsLoader {
        WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
    }
}

private final class BlankCoordinator: CoordinatorProtocol { }

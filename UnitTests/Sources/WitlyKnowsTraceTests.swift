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
        
        #expect(trace.cards.map(\.id) == [.chat(roomID: sam), .you])
        // With the loose ends, which the card itself doesn't show.
        #expect(trace.cards.first?.lines.map(\.text) == ["Oldest friend", "relationship", "tone", "me", "history", "open"])
        // Not what the user wrote about themselves, nor their summary.
        #expect(trace.cards.last?.lines.map(\.text) == ["Keep it short", "No emoji"])
    }
    
    @Test
    func repliesInAGroupUseOnlyTheGroupsOwnCard() async throws {
        // Sam and Priya are in it, but their own chats stay out.
        let trace = try await makeLoader().trace(of: .replies(roomID: "!football:example.com"))
        
        #expect(trace.cards.map(\.id) == [.chat(roomID: "!football:example.com"), .you])
        #expect(trace.cards.first?.lines.map(\.text) == ["Plays five-a-side on Fridays at 7", "Marcus books the pitch"])
    }
    
    @Test
    func answersUseTheUsersCardAndTheChatsOfTheirReferences() async throws {
        let trace = try await makeLoader(everything).trace(of: .answer(roomID: sam, otherRoomIDs: [priya]))
        
        #expect(trace.cards.map(\.id) == [.chat(roomID: sam), .you, .chat(roomID: priya)])
        #expect(trace.cards.first?.lines.map(\.text) == ["Oldest friend", "relationship", "history", "open"])
        #expect(trace.cards[1].lines.map(\.text) == ["Nurse", "about", "open", "Keep it short", "No emoji"])
        // Messages from there were used. Whether its lines were isn't known.
        #expect(trace.cards.last?.lines.isEmpty == true)
    }
    
    @Test
    func onlyTheMessagesWereUsedWhenThereIsNothingElse() async throws {
        #expect(try await makeLoader(WitlyPreviewContextService()).trace(of: .replies(roomID: sam)).cards.isEmpty)
        // Known, but not given to replies.
        let aboutMe = WitlyPreviewContextService(notes: [.init(kind: .aboutMe, text: "Nurse")], summary: brief(["about": 1]))
        #expect(try await makeLoader(aboutMe).trace(of: .replies(roomID: sam)).cards.isEmpty)
        // Its card is empty, but this was used.
        let looseEnds = WitlyPreviewContextService(briefs: [sam: brief(["open": 1])])
        #expect(try await makeLoader(looseEnds).trace(of: .replies(roomID: sam)).cards.count == 1)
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
        conversation.open(id: "past", roomID: sam, entries: [.init(type: "answer", text: "Friday", sources: answer.sources)])
        #expect(conversation.entries.allSatisfy { conversation.traceSubject(of: answer, in: $0.id) == nil })
        #expect(conversation.traceSubject(of: answer, in: UUID()) != nil)
        // One about all chats.
        conversation.open(id: "past", roomID: nil, entries: [])
        #expect(conversation.traceSubject(of: answer, in: UUID()) == nil)
    }
    
    // MARK: - Its screen
    
    @Test
    func aCardShowsAFewLinesAndThenAll() async throws {
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: sam), loader: makeLoader())
        guard case .loading = model.state else { Issue.record("Not loading"); return }
        await model.load()
        
        let card = try #require(model.state.value?.cards.first)
        #expect(model.title(of: card) == "Sam")
        #expect(model.summary(of: card).hasPrefix("My oldest friend, we met at school · Plans the Lisbon trip with you · Jokes a lot, rarely serious over text (guess) · "))
        #expect(!model.summary(of: card).contains("the big one"))
        #expect(model.moreTitle(for: card) == "Show all 7")
        model.toggle(card)
        #expect(model.summary(of: card).contains("the big one"))
        #expect(model.moreTitle(for: card) == "Show fewer")
        
        let you = try #require(model.state.value?.cards.last)
        #expect(model.title(of: you) == "You")
        #expect(model.moreTitle(for: you) == nil)
    }
    
    @Test
    func anotherChatSaysWhereTheMessagesAreFrom() async throws {
        let model = WitlyKnowsTraceModel(subject: .answer(roomID: sam, otherRoomIDs: [priya]), loader: makeLoader())
        await model.load()
        
        let card = try #require(model.state.value?.cards.last)
        #expect(model.summary(of: card) == "From your chat with Priya")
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
    
    // MARK: - With the cards
    
    @Test
    func aLineChangedOnACardIsInTheTrace() async throws {
        let loader = makeLoader(WitlyKnowsNotesService([.init(kind: .chat, roomID: priya, text: "Colleague")]))
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: priya), loader: loader)
        await model.load()
        let card = WitlyKnowsCardModel(subject: .chat(roomID: priya), loader: loader)
        await card.load()
        
        let line = try #require(card.lines(in: .about).first)
        await card.editor.change(line, in: .about)
        card.editor.setText("Colleague, on the same ward")
        #expect(model.changeCount == 0)
        await card.editor.finish()
        // Makes the screen load again.
        #expect(model.changeCount == 1)
        await model.load()
        #expect(model.state.value?.cards.first?.lines.map(\.text) == ["Colleague, on the same ward"])
    }
    
    @Test
    func theChatCanBeDescribedWhenOnlyItsMessagesWereUsed() async {
        let alex = "!new:example.com"
        let loader = makeLoader(WitlyKnowsNotesService([]))
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: alex), loader: loader)
        await model.load()
        #expect(model.state.value?.cards.isEmpty == true)
        #expect(model.describeTitle == "Describe Alex")
        #expect(WitlyKnowsTraceModel(subject: .replies(roomID: "!football:example.com"), loader: loader).describeTitle == "Describe this group")
        #expect(WitlyKnowsTraceModel(subject: .replies(roomID: "!gone:example.com"), loader: loader).describeTitle == nil)
        
        let card = WitlyKnowsCardModel(subject: .chat(roomID: alex), loader: loader, isDescribing: true)
        #expect(await card.editor.describe("Has a dog."))
        await model.load()
        #expect(model.state.value?.cards.first?.lines.map(\.text) == ["Has a dog"])
    }
    
    @Test
    func newLinesAreInSightBelowManyOfTheUsersOwn() async {
        let own = WitlyContextNote(kind: .chat, roomID: sam, text: "a\nb\nc\nd\ne")
        let loader = makeLoader(WitlyPreviewContextService(notes: [own], briefs: [sam: brief(["history": 5])]))
        let card = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: loader, seen: WitlyKnowsSeen())
        await card.load()
        #expect(card.lines(in: .about).contains(where: card.isNew))
        
        let seen = WitlyKnowsSeen(dates: [.chat(roomID: sam): Date(timeIntervalSince1970: 5)])
        let next = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: loader, seen: seen)
        await next.load()
        #expect(next.lines(in: .about).count == 5)
    }
    
    // MARK: - Lock
    
    @Test
    func theTraceOpensOnlyBehindTheLock() async throws {
        for (result, count) in [(AppLockDeviceOwnerResult.cancelled, 0), (.verified, 1)] {
            let service = makeAppLock(result)
            let stack = NavigationStackCoordinator()
            stack.setRootCoordinator(BlankCoordinator())
            let flow = WitlyKnowsFlowCoordinator(navigationStackCoordinator: stack, knows: makeKnows(service), mediaProvider: nil)
            flow.open(.trace(.replies(roomID: sam)))
            try await waitUntil { service.verifyDeviceOwnerReasonCallsCount == 1 }
            try await Task.sleep(for: .milliseconds(50))
            #expect(stack.stackCoordinators.count == count)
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
        // The card doesn't show loose ends, and what the user wrote isn't new to them.
        let hidden = WitlyPreviewContextService(notes: [.init(kind: .chat, roomID: sam, text: "Oldest friend")], briefs: [sam: brief(["open": 5])])
        #expect(await !makeKnows(makeAppLock(.verified), hidden).hasNews(in: sam))
    }
    
    @Test
    func onlyLinesNewerThanTheNewestSeenAreMarked() async throws {
        let seen = WitlyKnowsSeen(dates: [.chat(roomID: sam): Date(timeIntervalSince1970: 4)])
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: makeLoader(everything), seen: seen)
        await model.load()
        
        #expect(model.allLines(in: .about).filter(model.isNew).map(\.text) == ["relationship"])
        // They stay marked while the card is open, and are gone the next time.
        try await waitUntil { await seen.date(for: .chat(roomID: sam)) == Date(timeIntervalSince1970: 5) }
        await model.load()
        #expect(model.allLines(in: .about).filter(model.isNew).count == 1)
        let next = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: makeLoader(everything), seen: seen)
        await next.load()
        #expect(next.allLines(in: .about).filter(next.isNew).isEmpty)
    }
    
    @Test
    func aLineFromAMessageOlderThanTheLastVisitIsStillNew() async {
        // The card was open just now, but its newest line was from long before.
        let seen = WitlyKnowsSeen()
        await seen.save(Date(timeIntervalSince1970: 1), for: .chat(roomID: sam))
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: makeLoader(WitlyPreviewContextService(briefs: [sam: brief(["history": 2])])), seen: seen)
        await model.load()
        
        #expect(model.allLines(in: .about).filter(model.isNew).count == 1)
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
    
    /// One line per section, with the section as its text and the second it was last seen.
    private func brief(_ sections: [String: Double]) -> WitlyContextSections {
        .init(sections: .init(uniqueKeysWithValues: sections.map { ($0, [.init(text: $0, lastSeen: Date(timeIntervalSince1970: $1))]) }))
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

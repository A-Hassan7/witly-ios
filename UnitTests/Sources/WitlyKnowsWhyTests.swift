//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// "Why these replies?" in the new look: which notes it has, where each comes from, and the way to a message and back.
@MainActor
struct WitlyKnowsWhyTests {
    private let sam = "!sam:example.com"
    private let football = "!football:example.com"
    
    // MARK: - Notes
    
    @Test
    func eachNoteStandsUnderItsHeading() async throws {
        let trace = try await makeLoader(service(["relationship", "tone", "in_jokes", "history", "me", "something_new"], rules: "Keep it short\n\nNo emoji",
                                                 words: "Oldest friend\nHates calls")).trace(of: .replies(roomID: sam))
        
        #expect(trace.whyGroups.map(\.kind) == [.chat, .rules, .about, .you])
        // What happened first. A section this version doesn't know still shows.
        #expect(titles(trace, .chat) == ["history", "tone", "in_jokes", "something_new"])
        #expect(titles(trace, .rules) == ["Keep it short", "No emoji"])
        #expect(titles(trace, .about) == ["relationship", "Oldest friend\nHates calls"])
        #expect(titles(trace, .you) == ["me"])
        #expect(trace.usesInstructions)
    }
    
    @Test
    func aHeadingWithoutNotesDoesNotShow() async throws {
        let empty = try await makeLoader(.init()).trace(of: .replies(roomID: sam))
        #expect(empty.whyGroups.isEmpty)
        #expect(!empty.usesInstructions)
        
        let onlyKnown = try await makeLoader(service(["me"])).trace(of: .replies(roomID: sam))
        #expect(onlyKnown.whyGroups.map(\.kind) == [.you])
        #expect(!onlyKnown.usesInstructions, "What Witly worked out is no instruction")
        
        #expect(try await makeLoader(service([], words: "Oldest friend")).trace(of: .replies(roomID: sam)).usesInstructions)
        #expect(try await makeLoader(service([], rules: "Keep it short")).trace(of: .replies(roomID: sam)).usesInstructions)
    }
    
    @Test
    func theGroupAndItsPeopleShareAHeading() async throws {
        let service = WitlyPreviewContextService(briefs: [football: .init(sections: ["group": [.init(text: "group")], "members": [.init(text: "members")]])])
        let trace = try await makeLoader(service).trace(of: .replies(roomID: football))
        #expect(titles(trace, .about) == ["group", "members"])
        #expect(trace.chat.nameInSentence == "this group")
    }
    
    @Test
    func eachNoteHasItsOwnSource() async throws {
        let sources = ["$new", "$old"].map { WitlyContextSource(roomID: sam, eventID: $0) }
        let service = WitlyPreviewContextService(notes: [.init(kind: .instructions, text: "Keep it short"), .init(kind: .chat, roomID: sam, text: "Oldest friend")],
                                                 briefs: [sam: .init(sections: ["history": [.init(title: "Karaoke", text: "On Friday", sources: sources)],
                                                                                "relationship": [.init(text: "Friends", isGuess: true)]])])
        let notes = try await makeLoader(service).trace(of: .replies(roomID: sam)).whyGroups.flatMap(\.notes)
        
        // The newest message first, as the backend lists them.
        #expect(notes.map(\.source) == [.messages(sources), .rules, .unknown, .words])
        #expect(notes.map(\.title) == ["Karaoke", "Keep it short", "Friends", "Oldest friend"])
        #expect(notes.map(\.text) == ["On Friday", nil, nil, nil])
        #expect(notes.map(\.isGuess) == [false, false, true, false])
    }
    
    @Test
    func theSecondTextNeverRepeatsTheNote() {
        func added(_ text: String, to title: String) -> String? {
            WitlyKnowsTrace.added(by: text, to: title)
        }
        #expect(added("Seven people are coming.", to: "Friday is karaoke night.") == "Seven people are coming.")
        #expect(added("Friday is karaoke night", to: "Friday is karaoke night.") == nil)
        #expect(added("On Friday it's KARAOKE night.", to: "Friday is karaoke night.") == nil)
        #expect(added("Friday is karaoke night. Seven people are coming.", to: "Friday is karaoke night.") == "Seven people are coming.")
        // The name alone is no repetition.
        #expect(added("Marcus books the pitch", to: "Marcus") == "Marcus books the pitch")
        #expect(added("Café am Markt", to: "Cafe am Markt") == nil)
        #expect(added("", to: "Karaoke") == nil)
    }
    
    // MARK: - The page
    
    @Test
    func olderMessagesShowOnlyWhenAskedForAndOnlyForThatNote() async throws {
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: sam), loader: makeLoader(service(["history", "tone"])))
        await model.load()
        let notes = try #require(model.shownTrace).whyGroups.flatMap(\.notes)
        
        model.toggleNote(notes[0].id)
        #expect(!model.showsAllMessages)
        model.showAllMessages()
        // As when coming back from a message.
        await model.load()
        #expect(model.showsAllMessages)
        
        model.toggleNote(notes[1].id)
        #expect(!model.showsAllMessages)
    }
    
    @Test
    func oneNoteIsOpenAtATimeAndStaysOpenAfterLoadingAgain() async throws {
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: sam), loader: makeLoader(service(["history", "tone"])))
        await model.load()
        let notes = try #require(model.shownTrace).whyGroups.flatMap(\.notes)
        #expect(model.openNoteID == nil)
        
        model.toggleNote(notes[0].id)
        model.toggleNote(notes[1].id)
        #expect(model.openNoteID == notes[1].id)
        await model.load()
        #expect(try #require(model.shownTrace).whyGroups.flatMap(\.notes).contains { $0.id == model.openNoteID })
        
        model.toggleNote(notes[1].id)
        #expect(model.openNoteID == nil)
    }
    
    @Test
    func nothingLearnedShowsOnceWitlyIsOffInTheChat() async throws {
        let loader = makeLoader(service(["history", "relationship"], rules: "Keep it short", words: "Oldest friend"))
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: sam), loader: loader)
        await model.load()
        #expect(model.shownTrace?.topics.isEmpty == false)
        
        // Before anything has loaded again.
        loader.chatsOff.changed(sam, isOff: true)
        #expect(model.shownTrace?.topics.isEmpty == true)
        #expect(try #require(model.shownTrace).whyGroups.map(\.kind) == [.rules, .about])
    }
    
    @Test
    func whatWasForgottenIsGoneBeforeTheRestHasLoadedAgain() async {
        let loader = makeLoader(service(["history"]))
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: sam), loader: loader)
        await model.load()
        
        await loader.forgot(roomID: football)
        #expect(model.shownTrace != nil, "Another chat")
        await loader.forgot(roomID: sam)
        #expect(model.shownTrace == nil)
        guard case .loading = model.state else { Issue.record("Not loading"); return }
        await model.load()
        #expect(model.shownTrace != nil)
    }
    
    // MARK: - A message on top of the page
    
    @Test
    func backFromAMessageIsTheSamePage() async {
        let shown = makeShown(.verified)
        shown.leaveForMessage()
        #expect(shown.stack.stackCoordinators.count == 2)
        #expect(shown.opened == [shown.source])
        
        shown.stack.pop(animated: false)
        await shown.pageAppears()
        #expect(shown.stack.stackCoordinators.last === shown.page)
        // The lock was open all the time.
        #expect(shown.lock.verifyDeviceOwnerReasonCallsCount == 0)
    }
    
    @Test
    func theMessageStaysWhenTheLockClosesAndThePageAsksOnTheWayBack() async throws {
        for (result, stays) in [(AppLockDeviceOwnerResult.verified, true), (.cancelled, false)] {
            let shown = makeShown(result)
            shown.leaveForMessage()
            shown.knows.lock.windowEnteredBackground()
            #expect(!shown.knows.lock.isOpen)
            #expect(shown.stack.stackCoordinators.count == 2, "The message is not behind the lock")
            
            shown.stack.pop(animated: false)
            await shown.pageAppears()
            try await waitUntil { shown.lock.verifyDeviceOwnerReasonCallsCount == 1 }
            try await waitUntil { shown.stack.stackCoordinators.count == (stays ? 1 : 0) }
            #expect(shown.knows.lock.isOpen == stays)
        }
    }
    
    @Test
    func thePageGoesWithTheLockWhileItIsOnTop() {
        let shown = makeShown(.verified)
        shown.knows.lock.windowEnteredBackground()
        #expect(shown.stack.stackCoordinators.isEmpty)
    }
    
    @Test
    func thePageGoesWhenWitlyWasSwitchedOffMeanwhile() async {
        let shown = makeShown(.verified)
        shown.leaveForMessage()
        shown.knows.loader.chatsOff.changed(sam, isOff: true)
        shown.stack.pop(animated: false)
        await shown.pageAppears()
        #expect(shown.stack.stackCoordinators.isEmpty)
    }
    
    // MARK: - Helpers
    
    private func titles(_ trace: WitlyKnowsTrace, _ kind: WitlyKnowsWhyGroup.Kind) -> [String] {
        trace.whyGroups.first { $0.kind == kind }?.notes.map(\.title) ?? []
    }
    
    /// Sam, with one line per section that has the section as its text.
    private func service(_ sections: [String], rules: String? = nil, words: String? = nil) -> WitlyPreviewContextService {
        var notes = [WitlyContextNote]()
        if let rules {
            notes.append(.init(kind: .instructions, text: rules))
        }
        if let words {
            notes.append(.init(kind: .chat, roomID: sam, text: words))
        }
        let lines = Dictionary(uniqueKeysWithValues: sections.map { ($0, [WitlyContextLine(text: $0)]) })
        return .init(notes: notes, briefs: [sam: .init(sections: lines)])
    }
    
    private func makeLoader(_ service: WitlyPreviewContextService) -> WitlyKnowsLoader {
        WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
    }
    
    private func makeShown(_ result: AppLockDeviceOwnerResult) -> ShownPage {
        ShownPage(roomID: sam, result: result, loader: makeLoader(service(["history"])))
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 {
            if condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out waiting")
    }
}

/// The page on a navigation stack, behind a lock that is open.
@MainActor
private final class ShownPage {
    let stack = NavigationStackCoordinator()
    let lock = AppLockServiceMock.mock(pinCode: nil)
    let knows: WitlyKnows
    let source: WitlyContextSource
    private(set) var opened: [WitlyContextSource] = []
    private(set) var page: CoordinatorProtocol?
    private var flow: WitlyKnowsFlowCoordinator?
    private let roomID: String
    
    init(roomID: String, result: AppLockDeviceOwnerResult, loader: WitlyKnowsLoader) {
        self.roomID = roomID
        source = .init(roomID: roomID, eventID: "$1")
        lock.verifyDeviceOwnerReasonReturnValue = result
        knows = WitlyKnows(lock: WitlyKnowsLock(appLockService: lock, notificationCenter: NotificationCenter()), loader: loader)
        knows.lock.open()
        stack.setRootCoordinator(EmptyPage())
        flow = WitlyKnowsFlowCoordinator(navigationStackCoordinator: stack, knows: knows, mediaProvider: nil) { [weak self] source in
            self?.opened.append(source)
            self?.stack.push(EmptyPage(), animated: false)
        }
        flow?.open(.trace(.replies(roomID: roomID)))
        page = stack.stackCoordinators.last
    }
    
    /// As a tap on the source does.
    func leaveForMessage() {
        flow?.openMessage(source)
    }
    
    /// As SwiftUI tells the page.
    func pageAppears() async {
        await flow?.returnedFromMessage(roomID: roomID)
    }
}

private final class EmptyPage: CoordinatorProtocol { }

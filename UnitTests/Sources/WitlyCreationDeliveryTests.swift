//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import os
import SwiftUI
import Testing

/// A creation in its chat, "Your creations", and what is counted.
@MainActor
struct WitlyCreationDeliveryTests {
    private final class Counted {
        var events: [String] = []
    }
    
    private struct MediaSender: MediaSenderProtocol {
        let send: @MainActor () -> Result<Int, TimelineProxyError>
        
        func sendMedia(_ mediaInfos: [MediaInfo], caption: String?, galleryEnabled: Bool) async -> Result<Int, TimelineProxyError> {
            send()
        }
    }
    
    private let sam = "!sam:example.com"
    private let gym = "!gym:example.com"
    private let counted = Counted()
    private let defaults: UserDefaults
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: "WitlyCreationDeliveryTests.\(UUID().uuidString)"))
    }
    
    // MARK: - In its chat
    
    @Test
    func itIsShownInTheChatItWasMadeForUntilItIsPutAway() async throws {
        let server = MakingServer()
        let store = makeStore(server)
        let creation = try await make(in: store, for: sam)
        #expect(store.delivery(in: sam)?.isInProgress == true)
        
        await server.finish()
        try await waitUntil { store.delivery(in: sam)?.status == .done }
        #expect(store.delivery(in: gym) == nil)
        
        store.memory.putAway(creation.id)
        #expect(store.delivery(in: sam) == nil)
        #expect(store.creations.map(\.id) == [creation.id])
    }
    
    @Test
    func readyIsThereAfterTheAppWasClosedWhileItWasMade() async throws {
        let server = MakingServer()
        let creation = try await make(in: makeStore(server), for: sam)
        await server.finish()
        
        // Without what only the first start knew: the chat is the server's `room_id`.
        let store = makeStore(server)
        #expect(store.origin(of: creation.id) == nil)
        await store.refresh()
        #expect(store.delivery(in: sam)?.id == creation.id)
        #expect(store.delivery(in: sam)?.status == .done)
        
        // And what was put away stays away.
        store.memory.putAway(creation.id)
        let next = makeStore(server)
        await next.refresh()
        #expect(next.delivery(in: sam) == nil)
    }
    
    @Test
    func theOneBeforeShowsOnceTheNewestIsPutAway() async throws {
        let store = makeStore(MakingServer())
        let first = try await make(in: store, for: sam)
        let second = try await make(in: store, for: sam)
        #expect(store.delivery(in: sam)?.id == second.id)
        store.memory.putAway(second.id)
        #expect(store.delivery(in: sam)?.id == first.id)
    }
    
    @Test
    func readyIsNotHiddenByOneThatIsStillBeingMade() async throws {
        let server = MakingServer()
        let store = makeStore(server)
        let meme = try await make(in: store, for: sam)
        let video = try await make(in: store, for: sam)
        #expect(store.delivery(in: sam)?.id == video.id)
        await server.finish(meme.id)
        try await waitUntil { store.delivery(in: sam)?.id == meme.id }
        
        // Until the user asks for another one.
        let next = try await make(in: store, for: sam)
        #expect(store.delivery(in: sam)?.id == next.id)
        await server.finish(video.id)
        try await waitUntil { store.delivery(in: sam)?.id == video.id }
        store.memory.putAway(video.id)
        #expect(store.delivery(in: sam)?.id == next.id)
    }
    
    @Test
    func readyIsNotHiddenByOneThatFailedMeanwhile() async {
        let failed = WitlyCreation(id: "failed", kind: .video, status: .failed, reason: "timeout", roomID: sam, createdAt: .now.addingTimeInterval(-90))
        let store = makeStore(MakingServer([failed, creation("ready", finishedAt: .now.addingTimeInterval(-60))]))
        ["failed", "ready"].forEach { store.memory.asked(for: $0) }
        await store.refresh()
        #expect(store.delivery(in: sam)?.id == "ready")
        store.memory.putAway("ready")
        #expect(store.delivery(in: sam)?.id == "failed")
    }
    
    /// Otherwise the old one would look like the new one.
    @Test
    func aChangeThatFailsShowsInPlaceOfTheOldOne() async throws {
        let server = MakingServer()
        let store = makeStore(server)
        let old = try await make(in: store, for: sam)
        await server.finish()
        try await waitUntil { store.delivery(in: sam)?.status == .done }
        
        let new = try await make(in: store, for: sam)
        #expect(store.delivery(in: sam)?.id == new.id)
        await server.fail(new.id)
        try await waitUntil { store.creation(id: new.id)?.status == .failed }
        #expect(store.delivery(in: sam)?.id == new.id)
        
        // The cross brings the old one back.
        store.memory.putAway(new.id)
        #expect(store.delivery(in: sam)?.id == old.id)
    }
    
    /// A list from before an order can arrive after it.
    @Test
    func aSlowListDoesNotDropWhatWasOrderedMeanwhile() async throws {
        let server = MakingServer([creation("1")])
        let store = makeStore(server)
        await server.holdLists(true)
        let refresh = Task { await store.refresh() }
        while await !server.isAskedForList {
            try await Task.sleep(for: .milliseconds(5))
        }
        let ordered = try await make(in: store, for: sam)
        await server.holdLists(false)
        await refresh.value
        #expect(store.creations.map(\.id) == [ordered.id, "1"])
        #expect(store.delivery(in: sam)?.id == ordered.id)
    }
    
    @Test
    func anotherAccountAndAnotherPhoneShowNothing() async throws {
        let server = MakingServer()
        try await make(in: makeStore(server), for: sam)
        let store = makeStore(server, userID: "@other:example.com")
        await store.refresh()
        #expect(store.creations.count == 1)
        #expect(store.delivery(in: sam) == nil)
    }
    
    @Test
    func oneThatIsGoneOrWasCancelledIsNotShown() async {
        let gone = creation("gone", expiresAt: .now.addingTimeInterval(-60))
        let cancelled = WitlyCreation(id: "cancelled", kind: .image, status: .failed, reason: "cancelled", roomID: sam, createdAt: .now)
        let failed = WitlyCreation(id: "failed", kind: .image, status: .failed, reason: "timeout", roomID: sam, createdAt: .now)
        let store = makeStore(MakingServer([gone, cancelled]))
        [gone, cancelled, failed].forEach { store.memory.asked(for: $0.id) }
        await store.refresh()
        #expect(store.delivery(in: sam) == nil)
        
        let next = makeStore(MakingServer([gone, cancelled, failed]))
        await next.refresh()
        #expect(next.delivery(in: sam)?.id == "failed")
        // VoiceOver only says that something wasn't made when it went wrong.
        #expect(next.problemToSay(about: "failed") != nil)
        #expect(next.problemToSay(about: "cancelled") == nil)
        #expect(next.creation(id: "cancelled")?.problem != nil)
    }
    
    @Test
    func cancellingLeavesNothingBehind() async throws {
        let store = makeStore(MakingServer())
        let creation = try await make(in: store, for: sam)
        #expect(try await store.stop(creation) == nil)
        #expect(store.delivery(in: sam) == nil)
        #expect(!store.memory.isAwaited(creation.id))
        #expect(defaults.data(forKey: "witly.creations.@me:example.com") == nil)
    }
    
    /// It has been paid for by then.
    @Test
    func cancellingTooLateKeepsItAsReady() async throws {
        let server = MakingServer()
        let store = makeStore(server)
        let creation = try await make(in: store, for: sam)
        await server.finish()
        #expect(try await store.stop(creation)?.status == .done)
        await store.refresh()
        #expect(store.delivery(in: sam)?.status == .done)
        try await expectCounted(["meme made"])
    }
    
    @Test
    func whatThePhoneRemembersGoesAfterTheCreationDid() {
        let memory = WitlyCreationMemory(userID: "@me:example.com", defaults: defaults)
        memory.asked(for: "1")
        #expect(WitlyCreationMemory(userID: "@me:example.com", defaults: defaults).isAwaited("1"))
        #expect(!WitlyCreationMemory(userID: "@me:example.com", defaults: defaults, now: .now.addingTimeInterval(9 * 86400)).isAwaited("1"))
        #expect(!WitlyCreationMemory(userID: "@me:example.com", defaults: defaults).isAwaited("1"))
    }
    
    @Test
    func whatThePhoneRemembersGoesAtASignOut() {
        WitlyCreationMemory(userID: "@me:example.com", defaults: defaults).asked(for: "1")
        // Not at that of another account.
        WitlyCreationMemory.remove(userID: "@other:example.com", from: defaults)
        #expect(WitlyCreationMemory(userID: "@me:example.com", defaults: defaults).isAwaited("1"))
        WitlyCreationMemory.remove(userID: "@me:example.com", from: defaults)
        #expect(!WitlyCreationMemory(userID: "@me:example.com", defaults: defaults).isAwaited("1"))
    }
    
    @Test
    func aChatThatIsStillOpenAfterASignOutBringsNothingBack() {
        let memory = WitlyCreationMemory(userID: "@me:example.com", defaults: defaults)
        memory.asked(for: "1")
        WitlyCreationMemory.remove(userID: "@me:example.com", from: defaults)
        memory.rate(.good, "1")
        #expect(defaults.data(forKey: "witly.creations.@me:example.com") == nil)
        
        // The next sign-in remembers again.
        WitlyCreationMemory(userID: "@me:example.com", defaults: defaults).asked(for: "2")
        #expect(WitlyCreationMemory(userID: "@me:example.com", defaults: defaults).isAwaited("2"))
    }
    
    @Test
    func whatIsTooOldIsRemovedFromThePhoneToo() {
        WitlyCreationMemory(userID: "@me:example.com", defaults: defaults).asked(for: "1")
        _ = WitlyCreationMemory(userID: "@me:example.com", defaults: defaults, now: .now.addingTimeInterval(9 * 86400))
        #expect(defaults.data(forKey: "witly.creations.@me:example.com") == nil)
    }
    
    // MARK: - Several in one chat, and putting them away
    
    @Test
    func theCrossStopsAndDeletesNothing() async throws {
        let server = MakingServer()
        let store = makeStore(server)
        let creation = try await make(in: store, for: sam)
        store.putAway(store.deliveries(in: sam))
        #expect(store.deliveries(in: sam).isEmpty)
        #expect(store.creation(id: creation.id)?.isInProgress == true)
        
        // It goes on, is in "Your creations", and counts as made.
        await server.finish()
        try await waitUntil { store.creation(id: creation.id)?.status == .done }
        #expect(await server.stopCount == 0)
        #expect(store.creations(madeFor: sam).map(\.id) == [creation.id])
        #expect(WitlyCreationShelf.shelves(of: store.creations).map(\.id) == [.justMade])
        #expect(store.deliveries(in: sam).isEmpty)
        try await expectCounted(["meme made"])
    }
    
    @Test
    func whatThePhoneRememberedBeforeCanStillBeRead() {
        let old = #"{"1": {"date": \#(Date.now.timeIntervalSinceReferenceDate), "isAwaited": true, "counted": []}}"#
        defaults.set(Data(old.utf8), forKey: "witly.creations.@me:example.com")
        let memory = WitlyCreationMemory(userID: "@me:example.com", defaults: defaults)
        #expect(memory.isAwaited("1"))
        #expect(memory.isOwn("1"))
    }
    
    @Test
    func anOpinionDoesNotMakeItOneOfThisPhone() {
        let memory = WitlyCreationMemory(userID: "@me:example.com", defaults: defaults)
        memory.rate(.good, "1")
        #expect(!memory.isOwn("1"))
    }
    
    @Test
    func severalShareOneLine() async throws {
        let server = MakingServer()
        let store = makeStore(server)
        let first = try await make(in: store, for: sam)
        #expect(store.deliveries(in: sam).map(\.id) == [first.id])
        try await make(in: store, for: gym)
        let second = try await make(in: store, for: sam)
        #expect(store.deliveries(in: sam).map(\.id) == [second.id, first.id])
        #expect(WitlySeveralCreationsCard.title(of: store.deliveries(in: sam)) == "Making 2")
        
        await server.finish(first.id)
        try await waitUntil { store.creation(id: first.id)?.status == .done }
        #expect(WitlySeveralCreationsCard.title(of: store.deliveries(in: sam)) == "1 ready · 1 making")
        await server.finish(second.id)
        try await waitUntil { store.creation(id: second.id)?.status == .done }
        #expect(WitlySeveralCreationsCard.title(of: store.deliveries(in: sam)) == "2 ready")
        
        // One that is sent leaves the other on a line of its own.
        try store.sent(#require(store.creation(id: second.id)))
        #expect(store.deliveries(in: sam).map(\.id) == [first.id])
    }
    
    @Test
    func theCrossOfSeveralPutsAwayOnlyThoseItShows() async throws {
        let store = makeStore(MakingServer())
        try await make(in: store, for: sam)
        try await make(in: store, for: sam)
        let elsewhere = try await make(in: store, for: gym)
        store.putAway(store.deliveries(in: sam))
        #expect(store.deliveries(in: sam).isEmpty)
        #expect(store.deliveries(in: gym).map(\.id) == [elsewhere.id])
        #expect(store.creations.count == 3)
        
        let next = try await make(in: store, for: sam)
        #expect(store.deliveries(in: sam).map(\.id) == [next.id])
    }
    
    /// Its reason has to be read, so it is never only a number.
    @Test
    func oneOfSeveralThatFailedShowsByItself() async throws {
        let server = MakingServer()
        let store = makeStore(server)
        let first = try await make(in: store, for: sam)
        let second = try await make(in: store, for: sam)
        await server.fail(second.id)
        try await waitUntil { store.creation(id: second.id)?.status == .failed }
        #expect(store.deliveries(in: sam).map(\.id) == [second.id])
        store.putAway(store.deliveries(in: sam))
        #expect(store.deliveries(in: sam).map(\.id) == [first.id])
    }
    
    // MARK: - Counting
    
    @Test
    func madeIsCountedOnce() async throws {
        let server = MakingServer()
        let store = makeStore(server)
        try await make(in: store, for: sam)
        await store.refresh()
        try await expectCounted([])
        
        await server.finish()
        try await waitUntil { store.delivery(in: sam)?.status == .done }
        await store.refresh()
        let next = makeStore(server)
        await next.refresh()
        try await expectCounted(["meme made"])
    }
    
    @Test
    func madeIsCountedWhenTheAppWasClosedMeanwhile() async throws {
        let server = MakingServer()
        try await make(in: makeStore(server), for: sam)
        await server.finish()
        for _ in 0..<2 {
            await makeStore(server).refresh()
        }
        try await expectCounted(["meme made"])
    }
    
    @Test
    func madeIsNotCountedForWhatAnotherPhoneAskedForOrWhatFailed() async throws {
        let failed = WitlyCreation(id: "failed", kind: .meme, status: .failed, reason: "timeout", roomID: sam, createdAt: .now)
        let store = makeStore(MakingServer([creation("elsewhere"), failed]))
        store.memory.asked(for: failed.id)
        await store.refresh()
        try await expectCounted([])
    }
    
    @Test
    func sentIsCountedOnceAndPutsItAway() async throws {
        let store = makeStore(MakingServer([creation("1")]))
        store.memory.asked(for: "1")
        await store.refresh()
        let creation = try #require(store.delivery(in: sam))
        store.sent(creation)
        #expect(store.delivery(in: sam) == nil)
        store.sent(creation)
        try await expectCounted(["meme made", "meme sent"])
    }
    
    @Test
    func openingTheMediaPreviewIsNotSending() {
        let file = URL.temporaryDirectory.appending(component: UUID().uuidString)
        let other = URL.temporaryDirectory.appending(component: UUID().uuidString)
        var count = 0
        WitlySentFiles.whenInItsChat(file) { count += 1 }
        WitlySentFiles.inItsChat([other])
        #expect(count == 0)
        WitlySentFiles.inItsChat([file])
        WitlySentFiles.inItsChat([file])
        #expect(count == 1)
    }
    
    /// The line of #81 in Element's preview. Without it everything builds, but nothing ever counts as sent.
    @Test(arguments: [1, 0, nil])
    func theMediaPreviewTellsOnlyWhenEveryFileWasSent(sentCount: Int?) async throws {
        let file = URL.temporaryDirectory.appending(component: "\(UUID().uuidString).pdf")
        try FileManager.default.copyItem(at: #require(Bundle(for: Counted.self).url(forResource: "test_pdf.pdf", withExtension: nil)), to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        var count = 0
        let sender = MediaSender {
            WitlySentFiles.whenInItsChat(file) { count += 1 }
            return sentCount.map { .success($0) } ?? .failure(.sdkError(CancellationError()))
        }
        let preview = MediaUploadPreviewScreenViewModel(mediaURLs: [file],
                                                        caption: nil,
                                                        title: nil,
                                                        shouldShowCaptionWarning: false,
                                                        galleryEnabled: true,
                                                        mediaUploadingPreprocessor: MediaUploadingPreprocessor(userSettings: .mock()),
                                                        mediaSenders: [sender],
                                                        clientProxy: ClientProxyMock(.init()),
                                                        userIndicatorController: UserIndicatorControllerMock())
        
        let closed = deferFulfillment(preview.actions) { _ in true }
        preview.context.send(viewAction: .send)
        try await closed.fulfill()
        #expect(count == (sentCount == 1 ? 1 : 0))
    }
    
    @Test
    func onlyTheFirstOpinionIsCounted() async throws {
        let server = MakingServer([creation("1")])
        let store = makeStore(server)
        await store.refresh()
        let creation = try #require(store.creations.first)
        
        store.rate(.good, creation)
        #expect(store.memory.rating(of: "1") == .good)
        store.rate(.good, creation)
        #expect(store.memory.rating(of: "1") == nil)
        store.rate(.notFunny, creation)
        #expect(makeStore(server).memory.rating(of: "1") == .notFunny)
        makeStore(server).rate(.good, creation)
        try await expectCounted(["meme good"])
    }
    
    @Test
    func anIdeaIsShownAndTappedOnce() async throws {
        let meme = WitlyIdea(id: "1", format: .meme, words: "One")
        let video = WitlyIdea(id: "2", format: .video, words: "Two")
        let counts = makeCounts()
        counts.shown([meme])
        counts.shown([meme, video])
        counts.tapped(video)
        counts.tapped(video)
        try await expectCounted(["meme shown", "video shown", "video tapped"])
    }
    
    @Test("A popular one has a kind of its own, and counts as sent once")
    func popularIdeaIsCounted() async throws {
        let idea = WitlyIdea(id: "1", format: .popularGIF, words: "One")
        let counts = makeCounts()
        counts.shown([idea])
        counts.tapped(idea)
        counts.sent(idea)
        counts.sent(idea)
        try await expectCounted(["popular_gif shown", "popular_gif tapped", "popular_gif sent"])
    }
    
    @Test
    func aCountIsAKindAndAnEventAndNothingElse() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CountURLProtocol.self]
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        let counts = WitlyIdeaCounts(apiClient: AGChatAPIClient(session: session, urlSession: URLSession(configuration: configuration)))
        await counts.count(.notFunny, of: .meme).value
        
        let request = try #require(CountURLProtocol.requests.first)
        #expect(CountURLProtocol.requests.count == 1)
        #expect(request.path.hasSuffix("/idea-counts"))
        let body = try #require(try JSONSerialization.jsonObject(with: request.body) as? [String: String])
        #expect(body == ["kind": "meme", "event": "not_funny"])
    }
    
    @Test
    func theSwitchIsOff() {
        #expect(!WitlyRedesign.showsCreations)
    }
    
    // MARK: - Your creations
    
    @Test
    func aChatOnlyHasWhatWasMadeForIt() async {
        let store = makeStore(MakingServer([creation("1"), creation("2", roomID: gym), creation("3", roomID: nil)]))
        await store.refresh()
        #expect(store.creations(madeFor: sam).map(\.id) == ["1"])
        #expect(store.creations(madeFor: nil).map(\.id) == ["1", "2", "3"])
    }
    
    @Test
    func theyAreSortedByWhenTheyGo() throws {
        let calendar = utc
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 12)))
        func made(_ id: String, hoursAgo: Double, goesInHours: Double) -> WitlyCreation {
            creation(id, finishedAt: now.addingTimeInterval(-hoursAgo * 3600), expiresAt: now.addingTimeInterval(goesInHours * 3600))
        }
        let shelves = WitlyCreationShelf.shelves(of: [made("new", hoursAgo: 23, goesInHours: 145), made("older", hoursAgo: 25, goesInHours: 143),
                                                      made("tomorrow", hoursAgo: 140, goesInHours: 13), made("today", hoursAgo: 160, goesInHours: 11),
                                                      made("gone", hoursAgo: 170, goesInHours: -1),
                                                      WitlyCreation(id: "making", kind: .image, status: .running, createdAt: now),
                                                      WitlyCreation(id: "failed", kind: .image, status: .failed, createdAt: now)],
                                                 at: now, calendar: calendar)
        #expect(shelves.map(\.id) == [.justMade, .goesToday, .goesTomorrow, .thisWeek])
        #expect(shelves.map { $0.creations.map(\.id) } == [["new"], ["today"], ["tomorrow"], ["older"]])
        #expect(WitlyCreationShelf.shelves(of: [], at: now, calendar: calendar).isEmpty)
    }
    
    @Test(arguments: [(11.0, "Gone today"), (13, "Gone tomorrow"), (35, "Gone tomorrow"), (37, "Gone in 2 days"), (168, "Gone in 7 days"), (-1, "Gone today")] as [(Double, String)])
    func theDaysAreCountedDown(hours: Double, text: String) throws {
        let now = try #require(utc.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 12)))
        #expect(WitlyCreationFoot.gone(now.addingTimeInterval(hours * 3600), now: now, calendar: utc) == text)
    }
    
    // MARK: - Helpers
    
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }
    
    private func makeCounts() -> WitlyIdeaCounts {
        .init { [counted] kind, event in counted.events.append("\(kind.rawValue) \(event.rawValue)") }
    }
    
    /// One start of the app.
    private func makeStore(_ server: MakingServer, userID: String = "@me:example.com") -> WitlyCreationStore {
        .init(service: server, memory: .init(userID: userID, defaults: defaults), counts: makeCounts(), pollingInterval: { _ in .milliseconds(5) })
    }
    
    @discardableResult
    private func make(in store: WitlyCreationStore, for roomID: String) async throws -> WitlyCreation {
        try await store.make(kind: .meme, prompt: "Moon", lettering: "MOON", origin: .init(photos: [], scope: .room(id: roomID)))
    }
    
    private func creation(_ id: String, roomID: String? = "!sam:example.com", finishedAt: Date = .now,
                          expiresAt: Date = .now.addingTimeInterval(6 * 86400)) -> WitlyCreation {
        .init(id: id, kind: .meme, status: .done, roomID: roomID, createdAt: finishedAt, finishedAt: finishedAt,
              result: .init(fileID: id, mediaType: "image/jpeg", expiresAt: expiresAt))
    }
    
    /// Also waits a little, for one too many.
    private func expectCounted(_ events: [String], sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await Task.sleep(for: .milliseconds(50))
        #expect(counted.events.sorted() == events.sorted(), sourceLocation: sourceLocation)
    }
}

/// The backend of one account, which outlives a restart of the app.
actor MakingServer: WitlyCreationServiceProtocol {
    private var made: [WitlyCreation]
    private var holdsLists = false
    private var isOffline = false
    private let picture: Data
    private(set) var isAskedForList = false
    /// How often something was to be cancelled or deleted.
    private(set) var stopCount = 0
    
    init(_ made: [WitlyCreation] = [], picture: Data = Data()) {
        self.made = made
        self.picture = picture
    }
    
    /// A list is the one from when it was asked for, and arrives only after this.
    func holdLists(_ holds: Bool) {
        holdsLists = holds
    }
    
    func goOffline() {
        isOffline = true
    }
    
    func fail(_ id: WitlyCreation.ID) {
        for index in made.indices where made[index].id == id {
            made[index].status = .failed
            made[index].reason = "model_error"
        }
    }
    
    /// All that are being made, or one of them.
    func finish(_ id: WitlyCreation.ID? = nil) {
        for index in made.indices where made[index].isInProgress && (id == nil || made[index].id == id) {
            made[index].status = .done
            made[index].credits = 1000
            made[index].finishedAt = .now
            made[index].result = .init(fileID: "file", mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(7 * 86400))
        }
    }
    
    func creations() async throws -> WitlyCreationList {
        isAskedForList = true
        let list = WitlyCreationList(creations: made)
        while holdsLists {
            try await Task.sleep(for: .milliseconds(5))
        }
        return list
    }
    
    func creation(id: String) async throws -> WitlyCreation {
        guard let creation = made.first(where: { $0.id == id }) else { throw AGChatAPIError(status: 404, detail: "") }
        return creation
    }
    
    func upload(_ photo: Data) async throws -> WitlyCreationUpload {
        .init(photoID: "photo", expiresAt: .now.addingTimeInterval(3600))
    }
    
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
        let creation = WitlyCreation(id: UUID().uuidString, kind: order.kind, status: .queued, prompt: order.prompt, roomID: order.roomID, createdAt: .now)
        made.insert(creation, at: 0)
        return creation
    }
    
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
        throw AGChatAPIError(status: 404, detail: "", code: "idea_gone")
    }
    
    func cancel(id: String) async throws -> WitlyCreation {
        stopCount += 1
        guard !isOffline else { throw URLError(.notConnectedToInternet) }
        guard let index = made.firstIndex(where: { $0.id == id }) else { throw AGChatAPIError(status: 404, detail: "") }
        if made[index].isInProgress {
            made[index].status = .failed
            made[index].reason = "cancelled"
        }
        return made[index]
    }
    
    func delete(id: String) async throws {
        stopCount += 1
        made.removeAll { $0.id == id }
    }
    
    func file(id: String) async throws -> Data {
        picture
    }
}

/// Keeps what was sent.
private final nonisolated class CountURLProtocol: URLProtocol {
    private static let state = OSAllocatedUnfairLock<[(path: String, body: Data)]>(initialState: [])
    
    static var requests: [(path: String, body: Data)] {
        state.withLock { $0 }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else { return }
        let sent = (path: url.path(), body: request.httpBody ?? Self.read(request.httpBodyStream))
        Self.state.withLock { $0.append(sent) }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"counted": true}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
    
    private static func read(_ stream: InputStream?) -> Data {
        guard let stream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        var count = stream.read(&buffer, maxLength: buffer.count)
        while count > 0 {
            data.append(contentsOf: buffer.prefix(count))
            count = stream.read(&buffer, maxLength: buffer.count)
        }
        return data
    }
}

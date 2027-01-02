//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// What the pill under the title says, and when.
@MainActor
struct WitlyMakingStatusTests {
    private final class Said {
        var texts: [String] = []
    }
    
    private let sam = "!sam:example.com"
    private let gym = "!gym:example.com"
    private let said = Said()
    
    @Test
    func itSaysNothingWhileNothingIsMade() async {
        let store = makeStore(PricedServer([creation("elsewhere")]))
        await store.refresh()
        // One that another phone asked for isn't told here.
        #expect(makeStatus(store).content == nil)
    }
    
    @Test
    func withoutTheSwitchItSaysNothing() async throws {
        let store = makeStore(PricedServer())
        let status = makeStatus(store, isOn: false)
        try await make(in: store)
        #expect(status.content == nil)
        #expect(!status.isMaking)
    }
    
    @Test("It says so in words for a moment, then its picture stays until it is opened")
    func oneFromStartToEnd() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let id = try await make(in: store).id
        #expect(words(status) == "Making your picture")
        #expect(status.isMaking)
        #expect(status.inProgress.count == 1, "the mascot has a movement for each")
        
        await server.finish(id)
        try await waitUntil { words(status) == "Picture ready" }
        #expect(!status.isMaking)
        try await waitUntil { pictures(status) == [id] }
        #expect(said.texts == ["Picture ready"])
        
        status.pageOpened(id)
        #expect(status.content == nil)
        #expect(store.creations.map(\.id) == [id])
    }
    
    @Test("What it says without a new one that is still on its way to it")
    func besidesANewOne() async throws {
        let store = makeStore(PricedServer())
        let status = makeStatus(store)
        let first = try await make(in: store)
        #expect(status.pill(besides: first.id) == nil)
        let alone = status.content
        let second = try await make(in: store)
        #expect(words(status) == "Making 2")
        #expect(status.pill(besides: second.id) == alone)
    }
    
    /// The page Make closes when the store doesn't have its creation any more, so this is also what keeps the page open.
    @Test("Only the server's 404 takes away what is being made, never a lost connection or an error", arguments: [nil, -1, 401, 429, 500, 502, 503, 504])
    func onlyA404TakesItAway(status: Int?) async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let making = makeStatus(store)
        let id = try await make(in: store).id
        
        await server.failLooking(with: status.map { AGChatAPIError(status: $0, detail: "") } ?? URLError(.networkConnectionLost))
        for _ in 0..<500 where await server.failedLooks < 3 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await server.failedLooks >= 3)
        await store.refresh()
        #expect(store.loadState == .failed)
        #expect(store.creation(id: id)?.isInProgress == true)
        #expect(making.isMaking)
        
        // It is still looked after once the server answers again.
        await server.failLooking(with: nil)
        try await server.delete(id: id)
        try await waitUntil { store.creation(id: id) == nil }
        #expect(!making.isMaking)
    }
    
    @Test
    func afterARestartOnlyThePictureShows() async {
        let store = makeStore(PricedServer([creation("1")]))
        store.memory.asked(for: "1")
        let status = makeStatus(store)
        await store.refresh()
        #expect(pictures(status) == ["1"])
        #expect(said.texts.isEmpty)
    }
    
    @Test("Two, whatever chats they are for. Their order doesn't change when one is ready")
    func two() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let first = try await make(in: store, for: sam).id
        let second = try await make(in: store, for: gym).id
        #expect(words(status) == "Making 2")
        #expect(status.content?.creations.map(\.id) == [first, second])
        
        await server.finish(second)
        try await waitUntil { words(status) == "1 ready · 1 making" }
        #expect(status.content?.creations.map(\.id) == [first, second])
        guard case .words(_, _, let opened) = status.content else {
            Issue.record("No words")
            return
        }
        #expect(opened?.id == first, "The words open the one that is still being made.")
        
        // It says so for as long as the other one is being made.
        await server.finish(first)
        try await waitUntil { words(status) == "2 ready" }
        try await waitUntil { pictures(status) == [first, second] }
        
        // Opening one leaves the other.
        status.pageOpened(first)
        #expect(pictures(status) == [second])
    }
    
    // MARK: - Three or more
    
    @Test("The two that were finished last show, and the words say how many wait, for as long as they do")
    func threeReady() async throws {
        // The first one that was asked for took the longest.
        let store = makeStore(PricedServer([creation("3", age: 20), creation("2", age: 30), creation("1", age: 10)]))
        ["1", "2", "3"].forEach { store.memory.asked(for: $0) }
        let status = makeStatus(store)
        await store.refresh()
        #expect(words(status) == "3 ready")
        #expect(status.content?.creations.map(\.id) == ["1", "3"])
        #expect(opened(by: status) == nil, "They open Your creations.")
        // Longer than words stay otherwise.
        try await Task.sleep(for: .milliseconds(300))
        #expect(words(status) == "3 ready")
        
        // All of them get small together.
        status.putAway()
        #expect(status.pill == nil)
        let small = try #require(status.small)
        #expect(small.readyCount == 3)
        #expect(small.title == "3 ready")
        #expect(small.opens == nil, "It opens Your creations.")
        guard case .ready(let shown) = small.sign else {
            Issue.record("It shows no picture")
            return
        }
        #expect(shown.id == "1", "The one that was finished last.")
        #expect(store.creations.count == 3, "They stay in Your creations.")
    }
    
    @Test("What is being made comes first, whenever it was asked for")
    func twoReadyAndOneBeingMade() async throws {
        let server = PricedServer([creation("2", age: 10), creation("1", age: 20)])
        let store = makeStore(server)
        ["1", "2"].forEach { store.memory.asked(for: $0) }
        let status = makeStatus(store)
        await store.refresh()
        let making = try await make(in: store).id
        #expect(words(status) == "2 ready · 1 making")
        #expect(status.content?.creations.map(\.id) == [making, "2"])
        #expect(opened(by: status) == nil)
        
        await server.finish(making)
        try await waitUntil { words(status) == "3 ready" }
        #expect(status.content?.creations.map(\.id) == [making, "2"])
    }
    
    @Test("Opening one takes only that one away, and closing it opens nothing")
    func openingOneOfFour() async {
        let store = makeStore(PricedServer((1...4).reversed().map { creation("\($0)", age: Double(100 - $0)) }))
        (1...4).forEach { store.memory.asked(for: "\($0)") }
        let status = makeStatus(store)
        await store.refresh()
        #expect(words(status) == "4 ready")
        #expect(status.content?.creations.map(\.id) == ["4", "3"])
        
        status.pageOpened("4")
        #expect(words(status) == "3 ready")
        #expect(status.content?.creations.map(\.id) == ["3", "2"])
        status.pageClosed("4")
        #expect(words(status) == "3 ready")
        #expect(["1", "2", "3"].allSatisfy(store.memory.isAwaited), "None of the others counts as opened.")
        
        // Two are as they always were.
        status.pageOpened("2")
        status.pageClosed("2")
        #expect(pictures(status) == ["1", "3"])
    }
    
    @Test
    func oneThatWasNotMadeGoesBeforeThree() async {
        let failed = WitlyCreation(id: "failed", kind: .image, status: .failed, reason: "model_error", roomID: sam, createdAt: .now)
        let store = makeStore(PricedServer([creation("3"), creation("2"), creation("1"), failed]))
        ["1", "2", "3", "failed"].forEach { store.memory.asked(for: $0) }
        let status = makeStatus(store)
        await store.refresh()
        #expect(status.content == .failed(failed))
        status.putAway()
        #expect(status.small?.sign == .failed(failed), "In the title line too.")
        #expect(status.pill == nil)
        status.pageOpened("failed")
        #expect(status.small?.title == "3 ready", "The others stay small.")
    }
    
    @Test("Swiped away it goes on being made, says in the title line that it is ready, and stays small until it is opened")
    func puttingItAwayStopsNothingAndItStaysAway() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let id = try await make(in: store).id
        status.putAway()
        #expect(status.pill == nil)
        #expect(status.small == .init(sign: .making, readyCount: 0, title: "Making your picture", opens: store.creation(id: id)))
        #expect(status.isMaking, "The mascot still thinks.")
        #expect(await server.orders.count == 1)
        
        await server.finish(id)
        try await waitUntil { store.creation(id: id)?.status == .done }
        let ready = try #require(store.creation(id: id))
        #expect(status.pill == nil)
        #expect(status.small == .init(sign: .ready(ready), readyCount: 1, title: "Picture ready", opens: ready))
        #expect(said.texts == ["Picture ready"])
        #expect(!status.isMaking)
        
        status.pageOpened(id)
        #expect(status.small == nil)
        #expect(status.content == nil)
    }
    
    @Test("One that fails while it is small says so there")
    func failedWhileSmall() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let id = try await make(in: store).id
        status.putAway()
        await server.fail(id)
        try await waitUntil { store.creation(id: id)?.status == .failed }
        let failed = try #require(store.creation(id: id))
        #expect(status.small?.sign == .failed(failed))
        #expect(said.texts == ["Nothing was made, try again in Make"])
    }
    
    @Test("A new one brings the pill back with all that waits, and so does Show in full")
    func aNewOneAfterASwipe() async throws {
        let store = makeStore(PricedServer())
        let status = makeStatus(store)
        try await make(in: store)
        status.putAway()
        #expect(status.isSmall)
        let second = try await make(in: store)
        #expect(!status.isSmall && status.small == nil)
        #expect(words(status) == "Making 2")
        #expect(status.pill(besides: second.id) == nil, "Until the new one has come the other one doesn't show as a pill.")
        
        status.putAway()
        #expect(status.small?.sign == .making, "One sign for both.")
        #expect(status.small?.opens == nil)
        status.showInFull()
        #expect(status.small == nil)
        #expect(words(status) == "Making 2")
    }
    
    @Test("You has the small sign also before a swipe, and the other pages only after it")
    func theSignOfYou() async throws {
        let store = makeStore(PricedServer())
        let status = makeStatus(store)
        #expect(status.sign == nil)
        let id = try await make(in: store).id
        #expect(status.small == nil && status.pill != nil)
        #expect(status.sign?.sign == .making)
        #expect(status.sign?.opens?.id == id)
        status.putAway()
        #expect(status.small != nil && status.small == status.sign)
    }
    
    @Test("After a restart it is still small")
    func smallAfterARestart() throws {
        let name = "WitlyMakingStatusTests.small"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let memory = WitlyCreationMemory(userID: "@me:example.com", defaults: defaults)
        memory.asked(for: "1")
        memory.setSmall(true, "1")
        let next = WitlyCreationMemory(userID: "@me:example.com", defaults: defaults)
        #expect(next.isSmall("1") && next.isAwaited("1"))
        next.putAway("1")
        #expect(!WitlyCreationMemory(userID: "@me:example.com", defaults: defaults).isAwaited("1"), "It was opened, and doesn't come back.")
    }
    
    @Test("Its page tells it, so the pill doesn't")
    func readyWhileItsPageIsOpen() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let id = try await make(in: store).id
        status.pageOpened(id)
        #expect(words(status) == "Making your picture")
        await server.finish(id)
        try await waitUntil { store.creation(id: id)?.status == .done }
        #expect(status.content == nil)
        #expect(said.texts == ["Picture ready"])
    }
    
    @Test
    func aPageThatWasClosedIsForgotten() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let id = try await make(in: store).id
        status.pageOpened(id)
        status.pageClosed(id)
        await server.finish(id)
        try await waitUntil { pictures(status) == [id] }
    }
    
    // MARK: - The page Make
    
    @Test("A tab for each, in the order in which they were asked for, also for what was asked for elsewhere")
    func tabs() async throws {
        let running = WitlyCreation(id: "elsewhere", kind: .image, status: .running, prompt: "Sun", createdAt: .now.addingTimeInterval(-60))
        let server = PricedServer([running, creation("old")])
        let store = makeStore(server)
        let status = makeStatus(store)
        await store.refresh()
        let id = try await make(in: store).id
        #expect(status.tabs(openedAt: id) == ["elsewhere", id])
        #expect(store.isBusy, "Then there can't be another one.")
        // Only the one it was opened at is there without being told by the pill or being made.
        #expect(status.tabs(openedAt: "old") == ["old", "elsewhere", id])
        #expect(status.tabs(openedAt: "unknown") == ["elsewhere", id, "unknown"])
        
        await server.finish(id)
        try await waitUntil { store.creation(id: id)?.status == .done }
        #expect(!store.isBusy)
        #expect(status.tabs(openedAt: "elsewhere") == ["elsewhere", id])
        // Its tab was opened, so the next page has none for it.
        status.pageOpened(id)
        #expect(status.tabs(openedAt: "elsewhere") == ["elsewhere"])
    }
    
    @Test("With three or more waiting it has what the pill shows, and none of them counts as opened but the one it opens at")
    func tabsOfThree() async {
        let failed = WitlyCreation(id: "failed", kind: .image, status: .failed, reason: "model_error", roomID: sam, createdAt: .now)
        let server = PricedServer([creation("3", age: 20), creation("2", age: 30), creation("1", age: 10)])
        let store = makeStore(server)
        ["1", "2", "3", "failed"].forEach { store.memory.asked(for: $0) }
        let status = makeStatus(store)
        await store.refresh()
        #expect(status.content?.creations.map(\.id) == ["1", "3"])
        #expect(status.tabs(openedAt: "1") == ["1", "3"])
        // From "Your creations".
        #expect(status.tabs(openedAt: "2") == ["1", "2", "3"])
        
        status.pageOpened("1")
        status.pageClosed("1")
        #expect(["2", "3"].allSatisfy(store.memory.isAwaited))
        
        let other = makeStore(PricedServer([creation("2"), failed, creation("1")]))
        ["1", "2", "failed"].forEach { other.memory.asked(for: $0) }
        let behind = makeStatus(other)
        await other.refresh()
        #expect(behind.content == .failed(failed))
        #expect(behind.tabs(openedAt: "failed") == ["1", "failed", "2"], "What waits behind it is there too.")
    }
    
    // MARK: - Not made
    
    @Test("It goes before the others and stays, and gets small with them")
    func oneThatWasNotMade() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let failed = try await make(in: store).id
        try await make(in: store)
        await server.fail(failed)
        try await waitUntil { store.creation(id: failed)?.status == .failed }
        guard case .failed(let shown) = status.content else {
            Issue.record("It doesn't say that it failed")
            return
        }
        #expect(shown.id == failed)
        #expect(said.texts == ["Nothing was made, try again in Make"])
        #expect(status.isMaking, "The mascot thinks about the other one.")
        
        status.putAway()
        #expect(status.small?.sign == .failed(shown))
        status.pageOpened(failed)
        #expect(status.small?.sign == .making)
    }
    
    @Test("With nothing else being made the mascot rests again")
    func theMascotRestsOnceItWasNotMade() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let failed = try await failed(in: store, on: server)
        #expect(status.content == .failed(failed))
        #expect(!status.isMaking)
    }
    
    // MARK: - The question
    
    private let page = CGSize(width: 393, height: 700)
    private let card = CGSize(width: 288, height: 130)
    
    @Test("The card stands 6 below the button, or 6 above it where there is no room")
    func whereTheQuestionStands() {
        let high = CGRect(x: 16, y: 300, width: 361, height: 44)
        let below = WitlyStopQuestionLayout.origin(of: card, beside: high, on: page)
        #expect(below == .init(x: 52.5, y: 350))
        
        let low = CGRect(x: 16, y: 560, width: 361, height: 44)
        let above = WitlyStopQuestionLayout.origin(of: card, beside: low, on: page)
        #expect(above.y + card.height == low.minY - 6)
        
        // The last place with room below.
        let last = CGRect(x: 16, y: 700 - 12 - 130 - 6 - 44, width: 361, height: 44)
        #expect(WitlyStopQuestionLayout.origin(of: card, beside: last, on: page).y == last.maxY + 6)
    }
    
    @Test("Without room on either side it stays on the page")
    func theQuestionWithTheLargestText() {
        let small = CGSize(width: 320, height: 400)
        let button = CGRect(x: 16, y: 180, width: 288, height: 60)
        #expect(WitlyStopQuestionLayout.origin(of: .init(width: 288, height: 300), beside: button, on: small).y == 88)
        #expect(WitlyStopQuestionLayout.origin(of: .init(width: 288, height: 380), beside: button, on: small).y == 8)
        #expect(WitlyQuestionCard.width(on: small) == 288)
        #expect(WitlyQuestionCard.width(on: .init(width: 300, height: 400)) == 282)
    }
    
    @Test("One that was stopped on another device is no failure")
    func oneThatWasStoppedElsewhere() async {
        let store = makeStore(PricedServer([WitlyCreation(id: "stopped", kind: .image, status: .failed, reason: "cancelled", prompt: "Moon", roomID: sam, createdAt: .now)]))
        store.memory.asked(for: "stopped")
        let status = makeStatus(store)
        await store.refresh()
        #expect(store.creations.count == 1)
        #expect(status.content == nil)
    }
    
    @Test("The Make sheet opens filled in, and nothing is ordered before the user taps Make there")
    func tryAgain() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        await store.refresh()
        let failed = try await failed(in: store, on: server)
        let form = try #require(await status.formToTryAgain(failed, credits: credits))
        #expect(form.content.prompt == "Moon")
        #expect(form.kind?.id == .image)
        #expect(form.scope == .room(id: sam))
        #expect(form.price?.credits == 1000)
        #expect(await server.orders.count == 1)
        #expect(status.content == .failed(failed), "It still says so.")
        
        let again = try #require(await form.make())
        store.memory.putAway(failed.id)
        #expect(await server.orders.map(\.prompt) == ["Moon", "Moon"])
        #expect(status.content?.creations.map(\.id) == [again.id], "The new one takes its place.")
    }
    
    /// The app was started again, so only the server knows what was asked for.
    @Test
    func tryAgainAfterARestart() async throws {
        let failed = WitlyCreation(id: "failed", kind: .image, status: .failed, reason: "timeout", prompt: "Moon", roomID: sam, createdAt: .now)
        let server = PricedServer([failed])
        let store = makeStore(server)
        store.memory.asked(for: failed.id)
        let status = makeStatus(store)
        await store.refresh()
        let form = try #require(await status.formToTryAgain(failed, credits: credits))
        #expect(form.content.prompt == "Moon")
        #expect(form.scope == .room(id: sam))
        #expect(await server.orders.isEmpty)
    }
    
    @Test("Without its photo it would cost credits for another picture, so the sheet says so and waits for Make")
    func tryAgainWithoutItsPhoto() async throws {
        // The made-up server's photo can't be read.
        let failed = WitlyCreation(id: "failed", kind: .image, status: .failed, reason: "timeout", prompt: "Moon", photoIDs: ["photo"], roomID: sam,
                                   createdAt: .now)
        let server = PricedServer([failed])
        let store = makeStore(server)
        store.memory.asked(for: failed.id)
        let status = makeStatus(store)
        await store.refresh()
        let form = try #require(await status.formToTryAgain(failed, credits: credits))
        form.sheetCameUp()
        try await Task.sleep(for: .milliseconds(100))
        #expect(form.missingPhotosLine == "Your photo didn’t load. Add it again to use it.")
        #expect(form.content.prompt == "Moon")
        #expect(form.usedPhotos.isEmpty)
        #expect(form.canMake)
        #expect(await server.orders.isEmpty, "Only Make orders.")
        
        #expect(await form.make() != nil)
        #expect(await server.orders.count == 1)
    }
    
    @Test("One that was turned down would be turned down again, so its page says why")
    func tryAgainOfARefusedOneOpensItsPage() async {
        let refused = WitlyCreation(id: "refused", kind: .image, status: .refused, prompt: "Moon", roomID: sam, createdAt: .now)
        let server = PricedServer([refused])
        let store = makeStore(server)
        store.memory.asked(for: refused.id)
        let status = makeStatus(store)
        await store.refresh()
        #expect(status.content == .failed(refused))
        #expect(await status.formToTryAgain(refused, credits: credits) == nil)
        #expect(await server.orders.isEmpty)
        status.pageOpened(refused.id)
        #expect(status.content == nil)
    }
    
    // MARK: - Helpers
    
    private let credits = WitlyCredits { .init(tokensRemaining: 1_000_000, tokensAllocated: 2_000_000) }
    
    private func makeStore(_ server: PricedServer) -> WitlyCreationStore {
        .init(service: server, pollingInterval: { _ in .milliseconds(5) })
    }
    
    private func makeStatus(_ store: WitlyCreationStore, isOn: Bool = true) -> WitlyMakingStatus {
        .init(store: store, isOn: isOn, canStartNew: true, wordsStay: .milliseconds(150)) { [said] in said.texts.append($0) }
    }
    
    @discardableResult
    private func make(in store: WitlyCreationStore, for roomID: String? = nil) async throws -> WitlyCreation {
        try await store.make(kind: .image, prompt: "Moon", agreedCredits: 1000, origin: .init(photos: [], scope: .room(id: roomID ?? sam)))
    }
    
    private func failed(in store: WitlyCreationStore, on server: PricedServer) async throws -> WitlyCreation {
        let id = try await make(in: store).id
        await server.fail(id)
        try await waitUntil { store.creation(id: id)?.status == .failed }
        return try #require(store.creation(id: id))
    }
    
    private func words(_ status: WitlyMakingStatus) -> String? {
        guard case .words(_, let title, _) = status.content else { return nil }
        return title
    }
    
    /// Nil if the words open "Your creations", or there are none.
    private func opened(by status: WitlyMakingStatus) -> WitlyCreation.ID? {
        guard case .words(_, _, let creation) = status.content else { return nil }
        return creation?.id
    }
    
    private func pictures(_ status: WitlyMakingStatus) -> [WitlyCreation.ID]? {
        guard case .pictures(let creations) = status.content else { return nil }
        return creations.map(\.id)
    }
    
    /// - Parameter age: so many seconds ago it was finished.
    private func creation(_ id: String, age: Double = 0) -> WitlyCreation {
        .init(id: id, kind: .image, status: .done, roomID: sam, createdAt: .now, finishedAt: .now.addingTimeInterval(-age),
              result: .init(fileID: id, mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(6 * 86400)))
    }
}

/// What "Try again" on the page Make waits for before its sheet comes up.
@MainActor
struct WitlyMakePreparingTests {
    /// Grey and the press that still fades made a colour of their own.
    @Test("The button doesn't look busy when the sheet is there soon")
    func soon() async throws {
        let preparing = WitlyMakePreparing(patience: .milliseconds(200))
        var wasBusy = false
        let form = await preparing.run(for: "1") {
            wasBusy = preparing.takesLong(for: "1")
            await Task.yield()
            wasBusy = wasBusy || preparing.takesLong(for: "1")
            return "form"
        }
        #expect(form == "form")
        #expect(!wasBusy)
        // Nor afterwards, or it would stay grey.
        try await Task.sleep(for: .milliseconds(400))
        #expect(!preparing.takesLong(for: "1"))
    }
    
    @Test("It looks busy once the photos take long, until they are there")
    func late() async {
        let preparing = WitlyMakePreparing(patience: .milliseconds(20))
        var wasBusy = false
        let form = await preparing.run(for: "1") {
            for _ in 0..<500 where !preparing.takesLong(for: "1") {
                try? await Task.sleep(for: .milliseconds(10))
            }
            wasBusy = preparing.takesLong(for: "1")
            return "form"
        }
        #expect(form == "form")
        #expect(wasBusy)
        #expect(!preparing.takesLong(for: "1"))
    }
    
    @Test("A second tap meanwhile loads nothing")
    func twice() async {
        let preparing = WitlyMakePreparing()
        var second: String?
        let first = await preparing.run(for: "1") {
            second = await preparing.run(for: "1") { "second" }
            return "first"
        }
        #expect(first == "first")
        #expect(second == nil)
        let third = await preparing.run(for: "1") { "third" }
        #expect(third == "third")
    }
    
    @Test("Another tab isn't busy meanwhile and can load its own, and the first is busy until its photos are there")
    func anotherTab() async {
        let preparing = WitlyMakePreparing(patience: .milliseconds(20))
        var busy: [Bool] = []
        var again: String?
        var other: String?
        let first = await preparing.run(for: "1") {
            for _ in 0..<500 where !preparing.takesLong(for: "1") {
                try? await Task.sleep(for: .milliseconds(10))
            }
            busy = [preparing.takesLong(for: "1"), preparing.takesLong(for: "2")]
            other = await preparing.run(for: "2") { "other" }
            // Back on the first tab.
            again = await preparing.run(for: "1") { "again" }
            busy.append(preparing.takesLong(for: "1"))
            return "first"
        }
        #expect(busy == [true, false, true])
        #expect(other == "other")
        #expect(again == nil)
        #expect(first == "first")
        #expect(!preparing.takesLong(for: "1"))
    }
}

/// A backend that also says what the Make sheet needs, and keeps the orders.
private actor PricedServer: WitlyCreationServiceProtocol {
    private var made: [WitlyCreation]
    private(set) var orders: [WitlyCreationOrder] = []
    /// How often a look at one creation has failed with `lookError`.
    private(set) var failedLooks = 0
    private var lookError: (any Error)?
    
    init(_ made: [WitlyCreation] = []) {
        self.made = made
    }
    
    /// Neither the list nor a single one can be loaded.
    func failLooking(with error: (any Error)?) {
        lookError = error
    }
    
    func finish(_ id: WitlyCreation.ID) {
        for index in made.indices where made[index].id == id {
            made[index].status = .done
            made[index].finishedAt = .now
            made[index].result = .init(fileID: "file", mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(7 * 86400))
        }
    }
    
    func fail(_ id: WitlyCreation.ID) {
        for index in made.indices where made[index].id == id {
            made[index].status = .failed
            made[index].reason = "model_error"
        }
    }
    
    func creations() async throws -> WitlyCreationList {
        if let lookError {
            throw lookError
        }
        let list = #"""
        {"creations": [], "kinds": ["image"], "kind_details": [
          {"kind": "image", "name": "Picture", "icon": "photo", "credits": 1000, "credits_per_second": null,
           "boxes": [{"field": "prompt", "max_chars": 2000}], "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "1:1",
           "max_photos": 4, "shape_from_photo": false, "seconds": null}]}
        """#
        let kinds = try JSONDecoder().decode(WitlyCreationList.self, from: Data(list.utf8))
        return .init(creations: made, kinds: kinds.kinds, makeKinds: kinds.makeKinds)
    }
    
    func creation(id: String) async throws -> WitlyCreation {
        if let lookError {
            failedLooks += 1
            throw lookError
        }
        guard let creation = made.first(where: { $0.id == id }) else { throw AGChatAPIError(status: 404, detail: "") }
        return creation
    }
    
    func upload(_ photo: Data) async throws -> WitlyCreationUpload {
        .init(photoID: "photo", expiresAt: .now.addingTimeInterval(3600))
    }
    
    func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
        orders.append(order)
        let creation = WitlyCreation(id: UUID().uuidString, kind: order.kind, status: .queued, prompt: order.prompt, roomID: order.roomID, createdAt: .now)
        made.insert(creation, at: 0)
        return creation
    }
    
    func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
        throw AGChatAPIError(status: 404, detail: "", code: "idea_gone")
    }
    
    func cancel(id: String) async throws -> WitlyCreation {
        try await creation(id: id)
    }
    
    func delete(id: String) async throws {
        made.removeAll { $0.id == id }
    }
    
    func file(id: String) async throws -> Data {
        Data()
    }
}

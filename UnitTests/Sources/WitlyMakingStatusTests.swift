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
        
        await server.finish(id)
        try await waitUntil { words(status) == "Picture ready" }
        #expect(!status.isMaking)
        try await waitUntil { pictures(status) == [id] }
        #expect(said.texts == ["Picture ready"])
        
        status.pageOpened(id)
        #expect(status.content == nil)
        #expect(store.creations.map(\.id) == [id])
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
        
        // All of them go, as another one would look as if it hadn't worked.
        status.putAway()
        #expect(status.content == nil)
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
        #expect(words(status) == "3 ready")
    }
    
    @Test
    func puttingItAwayStopsNothingAndItStaysAway() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let id = try await make(in: store).id
        status.putAway()
        #expect(status.content == nil)
        #expect(status.isMaking, "The mascot still thinks.")
        
        await server.finish(id)
        try await waitUntil { store.creation(id: id)?.status == .done }
        #expect(status.content == nil)
        #expect(said.texts.isEmpty)
        #expect(!status.isMaking)
        
        // The next one shows again.
        try await make(in: store)
        #expect(words(status) == "Making your picture")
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
    
    // MARK: - Not made
    
    @Test("It goes before the others, stays, and is put away by itself")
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
        #expect(words(status) == "Making your picture")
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
    
    // MARK: - Not stopped
    
    @Test("Its page closes, the pill says that it is ready, and why it wasn't stopped stands below")
    func stoppedTooLate() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let creation = try await make(in: store)
        status.pageOpened(creation.id)
        #expect(status.couldNotStop(.alreadyMade(isCharged: true), creation))
        await server.finish(creation.id)
        try await waitUntil { words(status) == "Picture ready" }
        // The page is only gone now.
        status.pageClosed(creation.id)
        #expect(status.notStopped?.notice == .alreadyMade(isCharged: true))
        #expect(status.notStopped?.creation.id == creation.id)
        #expect(said.texts == ["Already made. It finished before you could stop it, and it used AI credits. It’s in Your creations."], "Once is enough.")
        
        // It stays as long as the pill, and goes with it.
        try await waitUntil { pictures(status) == [creation.id] }
        #expect(status.notStopped != nil)
        status.putAway()
        #expect(status.content == nil)
        #expect(status.notStopped == nil)
    }
    
    @Test("That it couldn't be stopped is only true until it is ready")
    func notStoppedUntilItIsReady() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let creation = try await make(in: store)
        status.pageOpened(creation.id)
        #expect(status.couldNotStop(.notCancelled, creation))
        status.pageClosed(creation.id)
        #expect(words(status) == "Making your picture")
        #expect(status.notStopped?.notice == .notCancelled)
        #expect(status.isMaking)
        
        await server.finish(creation.id)
        try await waitUntil { words(status) == "Picture ready" }
        #expect(status.notStopped == nil)
        #expect(said.texts.last == "Picture ready")
    }
    
    @Test
    func openingItAgainOrGoingToYourCreationsTakesTheNoticeAway() async throws {
        let store = makeStore(PricedServer())
        let status = makeStatus(store)
        let creation = try await make(in: store)
        #expect(status.couldNotStop(.notCancelled, creation))
        status.pageOpened(creation.id)
        #expect(status.notStopped == nil)
        #expect(status.couldNotStop(.notCancelled, creation))
        status.forgetNotStopped()
        #expect(status.notStopped == nil)
        #expect(words(status) == "Making your picture")
    }
    
    @Test("Without a pill the page has to say it")
    func notStoppedWithoutAPill() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        let creation = try await make(in: store)
        // It got ready on its page before "Stop" had its answer.
        status.pageOpened(creation.id)
        await server.finish(creation.id)
        try await waitUntil { store.creation(id: creation.id)?.status == .done }
        #expect(!status.couldNotStop(.alreadyMade(isCharged: true), creation))
        
        let other = try await make(in: store)
        status.putAway()
        #expect(!status.couldNotStop(.notCancelled, other))
        #expect(status.notStopped == nil)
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
        #expect(WitlyStopQuestionLayout.width(on: small) == 288)
        #expect(WitlyStopQuestionLayout.width(on: .init(width: 300, height: 400)) == 282)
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

/// A backend that also says what the Make sheet needs, and keeps the orders.
private actor PricedServer: WitlyCreationServiceProtocol {
    private var made: [WitlyCreation]
    private(set) var orders: [WitlyCreationOrder] = []
    
    init(_ made: [WitlyCreation] = []) {
        self.made = made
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

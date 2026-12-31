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
        #expect(opened.id == first, "The words open the one that is still being made.")
        
        // It says so for as long as the other one is being made.
        await server.finish(first)
        try await waitUntil { words(status) == "Picture ready" }
        try await waitUntil { pictures(status) == [first, second] }
        
        // Opening one leaves the other.
        status.pageOpened(first)
        #expect(pictures(status) == [second])
    }
    
    @Test
    func onlyTheLastTwoShow() async {
        let store = makeStore(PricedServer([creation("3"), creation("2"), creation("1")]))
        ["1", "2", "3"].forEach { store.memory.asked(for: $0) }
        let status = makeStatus(store)
        await store.refresh()
        #expect(pictures(status) == ["2", "3"])
        // But all of them go, as another one would look as if it hadn't worked.
        status.putAway()
        #expect(status.content == nil)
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
        #expect(said.texts == ["Nothing was made, try again"])
        
        status.putAway()
        #expect(words(status) == "Making your picture")
    }
    
    @Test("The same is ordered once more, for the price that was agreed to")
    func tryAgain() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        await store.refresh()
        let failed = try await failed(in: store, on: server)
        guard case .made = await status.tryAgain(failed, credits: credits) else {
            Issue.record("It asked first")
            return
        }
        let orders = await server.orders
        #expect(orders.count == 2)
        #expect(orders.map(\.prompt) == ["Moon", "Moon"])
        #expect(orders.map(\.roomID) == [sam, sam])
        #expect(orders.map(\.agreedCredits) == [1000, 1000])
        #expect(words(status) == "Making your picture")
        #expect(status.content?.creations.count == 1, "The old one is gone.")
        #expect(status.retriedID == nil)
    }
    
    @Test("Nothing is ordered for a price that the user hasn't seen", arguments: [900, nil])
    func tryAgainWithAnotherPriceAsksFirst(agreed: Int?) async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        await store.refresh()
        let failed = try await failed(in: store, on: server, agreedCredits: agreed)
        guard case .needsSheet(let form) = await status.tryAgain(failed, credits: credits) else {
            Issue.record("It didn't ask")
            return
        }
        #expect(form.content.prompt == "Moon")
        #expect(form.scope == .room(id: sam))
        #expect(await server.orders.count == 1)
        #expect(status.content == .failed(failed), "It still says so.")
    }
    
    /// The app was started again, so it doesn't know the price any more.
    @Test
    func tryAgainAfterARestartAsksFirst() async {
        let failed = WitlyCreation(id: "failed", kind: .image, status: .failed, reason: "timeout", prompt: "Moon", roomID: sam, createdAt: .now)
        let server = PricedServer([failed])
        let store = makeStore(server)
        store.memory.asked(for: failed.id)
        let status = makeStatus(store)
        await store.refresh()
        guard case .needsSheet = await status.tryAgain(failed, credits: credits) else {
            Issue.record("It didn't ask")
            return
        }
        #expect(await server.orders.isEmpty)
    }
    
    @Test
    func tryAgainThatFailsAtOnceOpensTheSheet() async throws {
        let server = PricedServer()
        let store = makeStore(server)
        let status = makeStatus(store)
        await store.refresh()
        let failed = try await failed(in: store, on: server)
        await server.refuse()
        guard case .needsSheet(let form) = await status.tryAgain(failed, credits: credits) else {
            Issue.record("Nothing told why")
            return
        }
        #expect(form.notice == .problem(.busy))
        #expect(status.retriedID == nil)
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
        guard case .needsPage = await status.tryAgain(refused, credits: credits) else {
            Issue.record("It was ordered again")
            return
        }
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
    private func make(in store: WitlyCreationStore, for roomID: String? = nil, agreedCredits: Int? = 1000) async throws -> WitlyCreation {
        try await store.make(kind: .image, prompt: "Moon", agreedCredits: agreedCredits, origin: .init(photos: [], scope: .room(id: roomID ?? sam)))
    }
    
    private func failed(in store: WitlyCreationStore, on server: PricedServer, agreedCredits: Int? = 1000) async throws -> WitlyCreation {
        let id = try await make(in: store, agreedCredits: agreedCredits).id
        await server.fail(id)
        try await waitUntil { store.creation(id: id)?.status == .failed }
        return try #require(store.creation(id: id))
    }
    
    private func words(_ status: WitlyMakingStatus) -> String? {
        guard case .words(_, let title, _) = status.content else { return nil }
        return title
    }
    
    private func pictures(_ status: WitlyMakingStatus) -> [WitlyCreation.ID]? {
        guard case .pictures(let creations) = status.content else { return nil }
        return creations.map(\.id)
    }
    
    private func creation(_ id: String) -> WitlyCreation {
        .init(id: id, kind: .image, status: .done, roomID: sam, createdAt: .now, finishedAt: .now,
              result: .init(fileID: id, mediaType: "image/jpeg", expiresAt: .now.addingTimeInterval(6 * 86400)))
    }
}

/// A backend that also says what the Make sheet needs, and keeps the orders.
private actor PricedServer: WitlyCreationServiceProtocol {
    private var made: [WitlyCreation]
    private var refuses = false
    private(set) var orders: [WitlyCreationOrder] = []
    
    init(_ made: [WitlyCreation] = []) {
        self.made = made
    }
    
    func refuse() {
        refuses = true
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
        guard !refuses else { throw AGChatAPIError(status: 409, detail: "", code: "still_busy") }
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

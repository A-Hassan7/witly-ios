//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

struct WitlyPlatformIndexTests {
    private let own = "@me:witly.test"
    private let whatsappBot = "@whatsappbot:witly.test"
    private let instagramBot = "@instagrambot:witly.test"
    
    @Test
    func scanIndexesEveryRoomNotJustVisiblePages() async {
        // 250 rooms: well past the 100-row page size, with matches only among the oldest.
        var sources = (0..<250).map { source("!native\($0)", creators: ["@alice:witly.test"], serviceMembers: []) }
        sources.append(source("!oldWhatsApp", creators: [whatsappBot], serviceMembers: [whatsappBot]))
        sources.append(source("!oldInstagram", creators: [instagramBot], serviceMembers: [instagramBot]))
        
        let snapshot = await WitlyPlatformIndex.scan(sources, ownUserID: own)
        
        #expect(snapshot?.status == .ready)
        #expect(snapshot?.roomIDs[.whatsapp] == ["!oldWhatsApp"])
        #expect(snapshot?.roomIDs[.instagram] == ["!oldInstagram"])
    }
    
    @Test
    func slackRoomsAreIndexedSeparatelyAndMixedBotRoomsStayUnknown() async {
        let slackBot = "@slackbot:witly.test"
        let sources = [source("!slack", creators: [slackBot], serviceMembers: [slackBot]),
                       source("!whatsapp", creators: [whatsappBot], serviceMembers: [whatsappBot]),
                       source("!instagram", creators: [instagramBot], serviceMembers: [instagramBot]),
                       source("!mixed", creators: [slackBot, whatsappBot], serviceMembers: [slackBot, whatsappBot]),
                       source("!managementRoom", creators: [slackBot], serviceMembers: [])]
        
        let snapshot = await WitlyPlatformIndex.scan(sources, ownUserID: own)
        
        #expect(snapshot?.status == .ready)
        #expect(snapshot?.roomIDs[.slack] == ["!slack"])
        #expect(snapshot?.roomIDs[.whatsapp] == ["!whatsapp"])
        #expect(snapshot?.roomIDs[.instagram] == ["!instagram"])
        #expect(snapshot?.roomIDs(for: [.slack, .whatsapp]) == ["!slack", "!whatsapp"])
    }
    
    @Test
    func unknownLegacyAndManagementRoomsAreNeverIndexed() async {
        let sources = [source("!management", creators: [whatsappBot], serviceMembers: []),
                       source("!legacy", creators: [], serviceMembers: []),
                       source("!space", creators: [whatsappBot], serviceMembers: [whatsappBot], isSpace: true)]
        
        let snapshot = await WitlyPlatformIndex.scan(sources, ownUserID: own)
        
        #expect(snapshot?.status == .ready)
        #expect(snapshot?.roomIDs.isEmpty == true)
    }
    
    @Test
    func unreadableRoomsMakeTheResultPartial() async {
        let sources = [source("!whatsapp", creators: [whatsappBot], serviceMembers: [whatsappBot]),
                       WitlyPlatformRoomSource(id: "!unreadable") { nil }]
        
        let snapshot = await WitlyPlatformIndex.scan(sources, ownUserID: own)
        
        #expect(snapshot?.status == .partial(unresolvedRooms: 1))
        #expect(snapshot?.roomIDs[.whatsapp] == ["!whatsapp"])
    }
    
    @Test
    func concurrencyIsBounded() async {
        let counter = ConcurrencyCounter()
        let sources = (0..<40).map { index in
            WitlyPlatformRoomSource(id: "!room\(index)") {
                await counter.enter()
                try? await Task.sleep(for: .milliseconds(5))
                await counter.leave()
                return WitlyPlatformEvidence(id: "!room\(index)", creators: [], serviceMembers: [], isSpace: false)
            }
        }
        
        _ = await WitlyPlatformIndex.scan(sources, ownUserID: own, maxConcurrent: 4)
        
        #expect(await counter.maximum <= 4)
        #expect(await counter.maximum > 0)
    }
    
    @Test
    func cancelledScanNeverPublishes() async {
        let sources = (0..<20).map { index in
            WitlyPlatformRoomSource(id: "!room\(index)") {
                try? await Task.sleep(for: .milliseconds(50))
                return nil
            }
        }
        
        let task = Task { await WitlyPlatformIndex.scan(sources, ownUserID: own, maxConcurrent: 2) }
        task.cancel()
        
        #expect(await task.value == nil)
    }
    
    @Test
    func indexingUntilTheRoomListLoadsThenRescansOnProvenanceChange() async throws {
        let listing = StubListing(sources: [source("!whatsapp", creators: [whatsappBot], serviceMembers: [whatsappBot])])
        let signal = PassthroughSubject<WitlyPlatformIndexSignal, Never>()
        let index = WitlyPlatformIndex(listing: listing, ownUserID: own, signal: signal.eraseToAnyPublisher(), debounce: .milliseconds(1))
        
        #expect(index.snapshotPublisher.value.status == .indexing)
        
        signal.send(.init(isRoomListLoaded: false, platforms: [:]))
        try await Task.sleep(for: .milliseconds(100))
        #expect(index.snapshotPublisher.value.status == .indexing)
        #expect(index.snapshotPublisher.value.roomIDs.isEmpty)
        
        signal.send(.init(isRoomListLoaded: true, platforms: ["!whatsapp": .whatsapp]))
        try await Task.sleep(for: .milliseconds(200))
        #expect(index.snapshotPublisher.value.status == .ready)
        #expect(index.snapshotPublisher.value.roomIDs[.whatsapp] == ["!whatsapp"])
    }
    
    /// Such a chat stays on the phone for a while. An app that has no other was removed, and must not count as one with chats.
    @Test(arguments: [(Membership.joined, true), (.invited, true), (.knocked, true), (.left, false), (.banned, false)])
    func chatsThatTheUserLeftAreNotIndexed(membership: Membership, isIndexed: Bool) {
        let room = RoomSDKMock()
        room.idReturnValue = "!whatsapp"
        room.membershipReturnValue = membership
        let client = ClientSDKMock()
        client.roomsReturnValue = [room]
        
        #expect(WitlyClientRoomListing(client: client).rooms().map(\.id) == (isIndexed ? ["!whatsapp"] : []))
    }
    
    /// As after a sign-in. "All read" can only be said once the index was ready.
    @Test
    func theIndexIsReadyOnceNoMoreChatsArrive() async throws {
        let listing = StubListing(sources: [source("!whatsapp", creators: [whatsappBot], serviceMembers: [whatsappBot])])
        let signal = PassthroughSubject<WitlyPlatformIndexSignal, Never>()
        let index = WitlyPlatformIndex(listing: listing, ownUserID: own, signal: signal.eraseToAnyPublisher(), debounce: .milliseconds(100))
        
        let ready = deferFulfillment(index.snapshotPublisher) { $0.status == .ready }
        var platforms: [String: WitlyPlatformIdentity] = [:]
        for number in 0..<20 {
            platforms["!\(number)"] = .whatsapp
            signal.send(.init(isRoomListLoaded: true, platforms: platforms))
            try await Task.sleep(for: .milliseconds(10))
        }
        try await ready.fulfill()
        #expect(index.snapshotPublisher.value.roomIDs[.whatsapp] == ["!whatsapp"])
    }
    
    // MARK: - Helpers
    
    private func source(_ id: String, creators: [String], serviceMembers: [String], isSpace: Bool = false) -> WitlyPlatformRoomSource {
        WitlyPlatformRoomSource(id: id) {
            WitlyPlatformEvidence(id: id, creators: creators, serviceMembers: serviceMembers, isSpace: isSpace)
        }
    }
}

struct WitlyInboxFilterTests {
    private var index: WitlyPlatformIndexSnapshot {
        .init(status: .ready, roomIDs: [.whatsapp: ["!w1", "!w2"], .instagram: ["!i1"]])
    }
    
    @Test
    func noPlatformKeepsExistingFilters() {
        #expect(filter(platforms: []) == .all(filters: [.favourites]))
        #expect(filter(searchQuery: "Al", platforms: []) == .search(query: "Al"))
        #expect(filter(spaceRoomIDs: ["!s"], platforms: []) == .rooms(roomsIDs: ["!s"], filters: [.favourites]))
    }
    
    @Test
    func selectedPlatformsAreOrWithinPlatformsAndAndWithChips() {
        #expect(filter(platforms: [.whatsapp]) == .rooms(roomsIDs: ["!w1", "!w2"], filters: [.favourites]))
        #expect(filter(platforms: [.whatsapp, .instagram]) == .rooms(roomsIDs: ["!w1", "!w2", "!i1"], filters: [.favourites]))
    }
    
    @Test
    func platformsIntersectWithTheSelectedSpace() {
        #expect(filter(spaceRoomIDs: ["!w2", "!x"], platforms: [.whatsapp, .instagram]) == .rooms(roomsIDs: ["!w2"], filters: [.favourites]))
    }
    
    @Test
    func searchStaysFuzzyAndIsScopedToThePlatforms() {
        #expect(filter(searchQuery: "Al", platforms: [.instagram]) == .searchInRooms(query: "Al", roomsIDs: ["!i1"]))
    }
    
    @Test
    func selectedPlatformWithoutMatchesGivesAnExplicitEmptySetNotEverything() {
        let empty = WitlyPlatformIndexSnapshot(status: .indexing, roomIDs: [:])
        
        #expect(WitlyInboxFilter.providerFilter(searchQuery: nil, chips: [], spaceRoomIDs: nil, platforms: [.whatsapp], index: empty) == .rooms(roomsIDs: [], filters: []))
        #expect(filter(spaceRoomIDs: ["!other"], platforms: [.instagram]) == .rooms(roomsIDs: [], filters: [.favourites]))
    }
    
    private func filter(searchQuery: String? = nil,
                        spaceRoomIDs: Set<String>? = nil,
                        platforms: Set<WitlyPlatformIdentity>) -> RoomSummaryProviderFilter {
        WitlyInboxFilter.providerFilter(searchQuery: searchQuery,
                                        chips: [.favourites],
                                        spaceRoomIDs: spaceRoomIDs,
                                        platforms: platforms,
                                        index: index)
    }
}

private actor ConcurrencyCounter {
    private var current = 0
    private(set) var maximum = 0
    
    func enter() {
        current += 1
        maximum = max(maximum, current)
    }
    
    func leave() {
        current -= 1
    }
}

private nonisolated struct StubListing: WitlyPlatformRoomListing {
    let sources: [WitlyPlatformRoomSource]
    
    func rooms() -> [WitlyPlatformRoomSource] {
        sources
    }
}

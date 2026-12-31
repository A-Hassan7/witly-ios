//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// The `RoomInfo` fields platform provenance is derived from.
nonisolated struct WitlyPlatformEvidence: Equatable, Sendable {
    let id: String
    let creators: [String]
    let serviceMembers: [String]
    let isSpace: Bool
}

/// One locally known room and a way to read its evidence from the local store.
nonisolated struct WitlyPlatformRoomSource: Sendable {
    let id: String
    let loadEvidence: @Sendable () async -> WitlyPlatformEvidence?
}

/// Lists the rooms the client has locally (`Client.rooms()`), without those that the user left or was removed
/// from, and not just the visible room list pages.
nonisolated protocol WitlyPlatformRoomListing: Sendable {
    func rooms() -> [WitlyPlatformRoomSource]
}

/// What the room IDs of a platform currently are and how much of the account that covers.
nonisolated struct WitlyPlatformIndexSnapshot: Equatable, Sendable {
    enum Status: Equatable {
        /// No complete scan has finished yet, or a rescan is running; IDs may be incomplete.
        case indexing
        case ready
        /// Some rooms couldn't be read, so their provenance is unknown rather than proven.
        case partial(unresolvedRooms: Int)
    }
    
    var status: Status = .indexing
    var roomIDs: [WitlyPlatformIdentity: Set<String>] = [:]
    
    func roomIDs(for platforms: Set<WitlyPlatformIdentity>) -> Set<String> {
        platforms.reduce(into: Set<String>()) { $0.formUnion(roomIDs[$1] ?? []) }
    }
}

/// What makes the index stale: the room list loading state and the platform of every summary it has built.
/// Summaries are rebuilt from fresh room info on every change, so this only changes when provenance does.
nonisolated struct WitlyPlatformIndexSignal: Equatable, Sendable {
    let isRoomListLoaded: Bool
    let platforms: [String: WitlyPlatformIdentity]
}

/// A complete local index of which rooms belong to which bridged platform. Scans `Client.rooms()` with bounded
/// concurrency and no network, and rescans (cancelling any scan in flight) whenever the signal changes.
final class WitlyPlatformIndex {
    nonisolated static let maxConcurrentReads = 8
    
    private let listing: WitlyPlatformRoomListing
    private let ownUserID: String
    private let snapshotSubject = CurrentValueSubject<WitlyPlatformIndexSnapshot, Never>(.init())
    private var signalCancellable: AnyCancellable?
    private var scanTask: Task<Void, Never>?
    
    var snapshotPublisher: CurrentValuePublisher<WitlyPlatformIndexSnapshot, Never> {
        snapshotSubject.asCurrentValuePublisher()
    }
    
    init(listing: WitlyPlatformRoomListing,
         ownUserID: String,
         signal: AnyPublisher<WitlyPlatformIndexSignal, Never>,
         debounce: DispatchQueue.SchedulerTimeType.Stride = .seconds(1)) {
        self.listing = listing
        self.ownUserID = ownUserID
        
        signalCancellable = signal
            .removeDuplicates()
            .debounce(for: debounce, scheduler: DispatchQueue.main)
            .sink { [weak self] signal in
                self?.signalChanged(signal)
            }
    }
    
    deinit {
        scanTask?.cancel()
    }
    
    /// An index that never completes, for mocks and previews.
    static func inert() -> WitlyPlatformIndex {
        WitlyPlatformIndex(listing: EmptyListing(),
                           ownUserID: "",
                           signal: Empty<WitlyPlatformIndexSignal, Never>().eraseToAnyPublisher())
    }
    
    // MARK: - Private
    
    private func signalChanged(_ signal: WitlyPlatformIndexSignal) {
        scanTask?.cancel()
        scanTask = nil
        
        // Keep the previous IDs while rescanning so a selected platform doesn't flash empty.
        snapshotSubject.value.status = .indexing
        
        guard signal.isRoomListLoaded else { return }
        
        let sources = listing.rooms()
        let ownUserID = ownUserID
        scanTask = Task { [weak self] in
            guard let snapshot = await Self.scan(sources, ownUserID: ownUserID), !Task.isCancelled else { return }
            self?.snapshotSubject.send(snapshot)
        }
    }
    
    /// Returns nil if cancelled, so a stale scan can never publish.
    nonisolated static func scan(_ sources: [WitlyPlatformRoomSource],
                                 ownUserID: String,
                                 maxConcurrent: Int = maxConcurrentReads) async -> WitlyPlatformIndexSnapshot? {
        var roomIDs: [WitlyPlatformIdentity: Set<String>] = [:]
        var unresolved = 0
        
        await withTaskGroup(of: (String, WitlyPlatformEvidence?).self) { group in
            var iterator = sources.makeIterator()
            
            func addNext() {
                guard let source = iterator.next() else { return }
                group.addTask { await (source.id, source.loadEvidence()) }
            }
            
            for _ in 0..<max(1, maxConcurrent) {
                addNext()
            }
            
            for await (id, evidence) in group {
                if Task.isCancelled {
                    group.cancelAll()
                    continue
                }
                
                if let evidence {
                    let platform = WitlyPlatformIdentity.classify(creators: evidence.creators,
                                                                  serviceMembers: evidence.serviceMembers,
                                                                  isSpace: evidence.isSpace,
                                                                  ownUserID: ownUserID)
                    if platform != .unknown {
                        roomIDs[platform, default: []].insert(id)
                    }
                } else {
                    unresolved += 1
                }
                
                addNext()
            }
        }
        
        guard !Task.isCancelled else { return nil }
        
        return WitlyPlatformIndexSnapshot(status: unresolved == 0 ? .ready : .partial(unresolvedRooms: unresolved),
                                          roomIDs: roomIDs)
    }
    
    private nonisolated struct EmptyListing: WitlyPlatformRoomListing {
        func rooms() -> [WitlyPlatformRoomSource] {
            []
        }
    }
}

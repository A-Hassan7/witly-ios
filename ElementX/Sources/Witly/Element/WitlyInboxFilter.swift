//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Decides which Rust-side room list filter the inbox applies. Platform selection is resolved to room IDs from the
/// complete local index (not the loaded pages) and handed to the SDK's identifier filter, which runs before paging.
enum WitlyInboxFilter {
    /// - Parameters:
    ///   - searchQuery: non-nil while the user is searching (fuzzy search is kept as is).
    ///   - spaceRoomIDs: descendants of the selected space, if any.
    ///   - searchesAllPlatforms: whether a search leaves `platforms` aside.
    static func providerFilter(searchQuery: String?,
                               chips: Set<RoomListFilter>,
                               spaceRoomIDs: Set<String>?,
                               platforms: Set<WitlyPlatformIdentity>,
                               searchesAllPlatforms: Bool = false,
                               index: WitlyPlatformIndexSnapshot) -> RoomSummaryProviderFilter {
        if let searchQuery, searchesAllPlatforms {
            return .search(query: searchQuery)
        }
        
        let platformIDs = platforms.isEmpty ? nil : index.roomIDs(for: platforms)
        
        if let searchQuery {
            return platformIDs.map { .searchInRooms(query: searchQuery, roomsIDs: $0) } ?? .search(query: searchQuery)
        }
        
        let scopedIDs: Set<String>? = switch (spaceRoomIDs, platformIDs) {
        case let (space?, platform?): space.intersection(platform)
        case let (space?, nil): space
        case let (nil, platform?): platform
        case (nil, nil): nil
        }
        
        return scopedIDs.map { .rooms(roomsIDs: $0, filters: chips) } ?? .all(filters: chips)
    }
}

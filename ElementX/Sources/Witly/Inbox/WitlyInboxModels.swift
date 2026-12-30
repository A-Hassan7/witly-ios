//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Which chats the inbox shows. A chat has to fit every filter that is on, and the app.
struct WitlyInboxSelection: Equatable {
    var filters: Set<RoomListFilter> = []
    /// Nil for the chats of all apps.
    var app: WitlyPlatformIdentity?
    
    var isAll: Bool {
        filters.isEmpty && app == nil
    }
    
    mutating func toggle(_ filter: RoomListFilter) {
        filters.formSymmetricDifference([filter])
    }
}

/// What can be on in the row of filters.
enum WitlyInboxChip: Hashable {
    case all
    case filter(RoomListFilter)
    case apps
    
    /// Those that are on, from left to right.
    static func chosen(_ selection: WitlyInboxSelection) -> [WitlyInboxChip] {
        guard !selection.isAll else { return [.all] }
        let row: [WitlyInboxChip] = [.filter(.unreads), .filter(.rooms), .apps, .filter(.favourites)]
        return row.filter { chip in
            switch chip {
            case .all: false
            case .filter(let filter): selection.filters.contains(filter)
            case .apps: selection.app != nil
            }
        }
    }
    
    /// The one to scroll to: what was just turned on, or else the first that is on.
    static func toShow(_ selection: WitlyInboxSelection, after old: WitlyInboxSelection? = nil) -> WitlyInboxChip {
        let before = old.map(chosen) ?? []
        let now = chosen(selection)
        return now.first { !before.contains($0) } ?? now.first ?? .all
    }
}

extension HomeScreenViewStateBindings {
    /// The filters of the inbox, on top of those that Element's view model passes to the room list.
    var witlySelection: WitlyInboxSelection {
        get {
            .init(filters: filtersState.activeFilters.set, app: selectedPlatforms.first)
        }
        set {
            filtersState.clearFilters()
            for filter in newValue.filters {
                filtersState.activateFilter(filter)
            }
            selectedPlatforms = newValue.app.map { [$0] } ?? []
        }
    }
    
    /// What is typed into the field at the top. The view model only searches while it takes the field as focused, and
    /// shows no chats when that is so without any text.
    var witlySearch: String {
        get {
            searchQuery
        }
        set {
            searchQuery = newValue
            isSearchFieldFocused = !newValue.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }
}

/// What the inbox says when no chat fits.
enum WitlyInboxNoMatch: Equatable {
    /// Every chat was looked at, and none is unread.
    case allRead
    /// None is unread, of those that the other filters leave.
    case allReadHere
    case nothingHere
    
    init(_ selection: WitlyInboxSelection) {
        self = if selection == .init(filters: [.unreads]) {
            .allRead
        } else if selection.filters.contains(.unreads) {
            .allReadHere
        } else {
            .nothingHere
        }
    }
    
    var mascot: WitlyMascotState {
        self == .nothingHere ? .none : .read
    }
    
    var title: String {
        self == .nothingHere ? UntranslatedL10n.screenWitlyInboxNoMatchTitle : UntranslatedL10n.screenWitlyInboxAllReadTitle
    }
    
    var message: String {
        self == .allRead ? UntranslatedL10n.screenWitlyInboxAllReadMessage : UntranslatedL10n.screenWitlyInboxNoMatchMessage
    }
}

/// An app whose chats can be shown alone.
struct WitlyInboxApp: Identifiable, Equatable {
    let platform: WitlyPlatformIdentity
    let name: String
    
    var id: String {
        name
    }
    
    static func list(_ platforms: Set<WitlyPlatformIdentity>) -> [WitlyInboxApp] {
        WitlyPlatformIdentity.selectable.filter(platforms.contains).map { .init(platform: $0, name: $0.displayName ?? "") }
    }
    
    /// What the button shows: the chosen app, or up to three, as more logos would push the star off the screen. The menu has all.
    static func onButton(_ apps: [WitlyInboxApp], chosen: WitlyPlatformIdentity?) -> [WitlyInboxApp] {
        chosen.map { list([$0]) } ?? Array(apps.prefix(3))
    }
    
    /// The apps that have chats on the phone. The index knows them all, but only a while after the start, so the chats in the
    /// list count too. Until it is done nothing is taken away, as a filter may have shortened the list.
    static func platforms(known: Set<WitlyPlatformIdentity>,
                          index: WitlyPlatformIndexSnapshot,
                          listed: some Sequence<WitlyPlatformIdentity>) -> Set<WitlyPlatformIdentity> {
        let current = Set(index.roomIDs.filter { !$0.value.isEmpty }.keys).union(listed).subtracting([.unknown])
        return index.status == .ready ? current : known.union(current)
    }
}

/// Which rows are on the screen. The room list needs it to fetch the last messages of these chats and to load further ones.
enum WitlyInboxVisibleRows {
    /// - Parameters:
    ///   - offset: how far the content is scrolled, from its own top.
    ///   - header: the height of what is above the first row.
    static func range(offset: CGFloat, viewport: CGFloat, content: CGFloat, header: CGFloat, count: Int) -> Range<Int> {
        let rows = content - header
        guard count > 0, rows > 0, viewport > 0 else { return 0..<0 }
        // Not all rows are as high as each other, but nearly so.
        let rowHeight = rows / CGFloat(count)
        let first = min(max(0, Int((offset - header) / rowHeight)), count - 1)
        let end = min(max(first + 1, Int(((offset + viewport - header) / rowHeight).rounded(.up))), count)
        return first..<end
    }
}

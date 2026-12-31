//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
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
    /// Not a filter, so never on: it opens a page.
    case requests
    
    /// Those that are on, from left to right.
    static func chosen(_ selection: WitlyInboxSelection) -> [WitlyInboxChip] {
        guard !selection.isAll else { return [.all] }
        let row: [WitlyInboxChip] = [.filter(.unreads), .filter(.rooms), .apps, .filter(.favourites)]
        return row.filter { chip in
            switch chip {
            case .all, .requests: false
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
    /// shows no chats when that is so without any text. All chats are searched, and `witlySelection` is there again afterwards.
    var witlySearch: String {
        get {
            searchQuery
        }
        set {
            witlySearchesAllPlatforms = true
            searchQuery = newValue
            isSearchFieldFocused = !newValue.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }
}

/// What the room list is asked for. It answers a moment later.
struct WitlyInboxRequest: Equatable {
    let selection: WitlyInboxSelection
    /// Nil without a search.
    let search: String?
    /// The chats of the chosen app, as far as the index knows them. When it finds more, the room list is asked again.
    let chatsOfApp: Set<String>
    
    init(selection: WitlyInboxSelection = .init(), search: String? = nil, index: WitlyPlatformIndexSnapshot = .init()) {
        self.selection = selection
        self.search = search
        chatsOfApp = selection.app.map { index.roomIDs(for: [$0]) } ?? []
    }
}

extension RoomSummaryProviderProtocol {
    /// Whenever the list was brought up to date, also if no chat in it changed, and after the view model has taken it over.
    var witlyListUpdates: AnyPublisher<Void, Never> {
        roomListPublisher
            .dropFirst()
            .map { _ in () }
            // The view model takes one turn of the main queue, and may get the list after this.
            .receive(on: DispatchQueue.main)
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }
}

/// Which chats have new messages, of all chats and not only of those in the list.
enum WitlyInboxNews: Equatable {
    case none
    /// Only chats that the Unread filter leaves out, as they don't notify: muted, or only for mentions.
    case onlyQuiet
    /// Also chats that the Unread filter shows.
    case notifying
    /// Not all chats are there yet. They come a little later than the list.
    case unknown
    
    /// - Parameter requestIDs: the requests, which aren't in the list.
    init(_ allChats: [RoomSummary], requestIDs: Set<String> = []) {
        let withNews = allChats.witlyCustomerRooms.filter {
            $0.joinRequestType == nil && !$0.isSpace && !requestIDs.contains($0.id)
                && ($0.hasUnreadMessages || $0.hasUnreadNotifications || $0.hasUnreadMentions || $0.isMarkedUnread)
        }
        self = if allChats.isEmpty {
            .unknown
        } else if withNews.contains(where: { $0.hasUnreadNotifications || $0.isMarkedUnread }) {
            .notifying
        } else if withNews.contains(where: { $0.isMuted || $0.notificationMode == .mentionsAndKeywordsOnly }) {
            .onlyQuiet
        } else {
            // In a chat that notifies, what didn't is only a notice, such as one of the bridge.
            .none
        }
    }
}

extension StaticRoomSummaryProviderProtocol {
    /// For the provider with all chats, `staticRoomSummaryProvider`.
    /// - Parameters:
    ///   - index: it is done once no more chats were added for a second. After a sign-in they come in several parts.
    ///   - requestIDs: the requests, as `WitlyRequests` knows them.
    func witlyNews(index: some Publisher<WitlyPlatformIndexSnapshot, Never>,
                   requestIDs: some Publisher<Set<String>, Never> = Just([])) -> AnyPublisher<WitlyInboxNews, Never> {
        // It starts again with every new chat, which doesn't matter any more then.
        let hasAllChats = index.map { $0.status != .indexing }.scan(false) { $0 || $1 }.removeDuplicates()
        return roomListPublisher
            .combineLatest(hasAllChats, requestIDs)
            .map { chats, hasAllChats, requestIDs in hasAllChats ? WitlyInboxNews(chats, requestIDs: requestIDs) : .unknown }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }
}

/// What the inbox says when no chat fits.
enum WitlyInboxNoMatch: Equatable {
    /// No chat has new messages.
    case allRead
    /// Only chats that don't notify have new messages.
    case onlyQuiet
    /// No chat is unread that the other filters leave.
    case allReadHere
    /// No chat has new messages, but requests or invitations wait for an answer.
    case onlyRequests(Int)
    /// The same, and chats that don't notify have new messages.
    case onlyRequestsAndQuiet(Int)
    /// Without any filter: the user has no chats, only requests or invitations.
    case noChatsButRequests(Int)
    case nothingHere
    /// No chat is a favourite, and no other filter could be the reason.
    case noFavourites
    /// The chosen app is connected, and none of its chats is on the phone yet.
    case noChatsOfAppYet
    /// The same, while its chats are being brought in.
    case bringingInChatsOfApp
    
    /// Nil while it isn't known yet that no chat fits. All chats fit without a filter, so then they are still on their way, unless
    /// what waits is all there is.
    static func reason(_ selection: WitlyInboxSelection,
                       isAnswered: Bool,
                       indexStatus: WitlyPlatformIndexSnapshot.Status,
                       news: WitlyInboxNews,
                       requests: Int = 0,
                       appStatus: WitlyPlatformStatus? = nil) -> WitlyInboxNoMatch? {
        if selection.isAll {
            // With news in a chat, the list is about to show it.
            return isAnswered && requests > 0 && news == .none ? .noChatsButRequests(requests) : nil
        }
        guard isAnswered, selection.app == nil || indexStatus != .indexing else { return nil }
        if selection.filters.isEmpty, indexStatus == .ready {
            switch appStatus {
            case .connectedImportingHistory: return .bringingInChatsOfApp
            case .connected, .interrupted: return .noChatsOfAppYet
            default: break
            }
        }
        guard selection.filters.contains(.unreads) else {
            return selection == .init(filters: [.favourites]) ? .noFavourites : .nothingHere
        }
        return switch news {
        case .unknown: nil
        case .notifying where selection == .init(filters: [.unreads]): nil
        // While something waits, not all is read.
        case .none where requests > 0: .onlyRequests(requests)
        case .onlyQuiet where requests > 0: .onlyRequestsAndQuiet(requests)
        case .notifying where requests > 0: .nothingHere
        case _ where selection != .init(filters: [.unreads]): .allReadHere
        case .none: .allRead
        case .onlyQuiet: .onlyQuiet
        // The list is about to show it, or it was just read.
        case .notifying: nil
        }
    }
    
    /// Neither "All read" nor, while something waits, "No chats yet" can be said before all chats are there, so the list looks as it
    /// does while it loads.
    static func isLoading(_ selection: WitlyInboxSelection, news: WitlyInboxNews, requests: Int = 0) -> Bool {
        (selection.filters.contains(.unreads) || (selection.isAll && requests > 0)) && news == .unknown
    }
    
    var mascot: WitlyMascotState {
        switch self {
        case .allRead, .onlyQuiet, .allReadHere: .read
        case .onlyRequests, .onlyRequestsAndQuiet, .nothingHere, .noFavourites: .none
        case .noChatsOfAppYet, .noChatsButRequests: .rest
        case .bringingInChatsOfApp: .think
        }
    }
    
    var title: String {
        switch self {
        case .allRead, .onlyQuiet, .allReadHere: UntranslatedL10n.screenWitlyInboxAllReadTitle
        case .onlyRequests: UntranslatedL10n.screenWitlyInboxOnlyRequestsTitle
        case .onlyRequestsAndQuiet(let count): UntranslatedL10n.screenWitlyInboxOnlyRequestsMessage(count)
        case .nothingHere: UntranslatedL10n.screenWitlyInboxNoMatchTitle
        case .noFavourites: UntranslatedL10n.screenWitlyInboxNoFavouritesTitle
        case .noChatsOfAppYet, .noChatsButRequests: UntranslatedL10n.screenWitlyInboxEmptyNoneTitle
        case .bringingInChatsOfApp: UntranslatedL10n.screenWitlyInboxEmptyBringingInTitle
        }
    }
    
    var message: String {
        switch self {
        case .allRead: UntranslatedL10n.screenWitlyInboxAllReadMessage
        case .onlyQuiet, .onlyRequestsAndQuiet: UntranslatedL10n.screenWitlyInboxOnlyQuietMessage
        case .onlyRequests(let count), .noChatsButRequests(let count): UntranslatedL10n.screenWitlyInboxOnlyRequestsMessage(count)
        case .allReadHere, .nothingHere: UntranslatedL10n.screenWitlyInboxNoMatchMessage
        case .noFavourites: UntranslatedL10n.screenWitlyInboxNoFavouritesMessage
        case .noChatsOfAppYet: UntranslatedL10n.screenWitlyInboxEmptyNoneMessage
        case .bringingInChatsOfApp: UntranslatedL10n.screenWitlyInboxEmptyBringingInMessage
        }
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
    
    /// The apps in a list of chats, which has the newest chat first.
    static func newest(_ listed: some Sequence<WitlyPlatformIdentity>) -> [WitlyPlatformIdentity] {
        listed.reduce(into: []) { newest, platform in
            if platform != .unknown, !newest.contains(platform) {
                newest.append(platform)
            }
        }
    }
    
    /// What the button shows: the chosen app, or up to three, as more logos would push the star off the screen. The menu has all.
    /// - Parameter newest: the apps by their newest chat. Those three are shown, in the usual order, so that they don't change
    ///   places with every message.
    static func onButton(_ apps: [WitlyInboxApp], chosen: WitlyPlatformIdentity?, newest: [WitlyPlatformIdentity]) -> [WitlyInboxApp] {
        if let chosen {
            return list([chosen])
        }
        let byNewest = newest.compactMap { platform in apps.first { $0.platform == platform } } + apps.filter { !newest.contains($0.platform) }
        let shown = byNewest.prefix(3).map(\.id)
        return apps.filter { shown.contains($0.id) }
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

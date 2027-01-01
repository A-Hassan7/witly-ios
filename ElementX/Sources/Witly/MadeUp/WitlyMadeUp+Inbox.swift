//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import Foundation

extension WitlyMadeUp {
    /// A room list that filters as the SDK does. Element's mock only knows people and groups.
    /// - Parameter later: all of them after some time. `WITLY_LATER` says after how many seconds. Not together with a filter.
    static func roomList(_ summaries: [RoomSummary], later: [RoomSummary]? = nil) -> RoomSummaryProviderMock {
        let provider = RoomSummaryProviderMock(.init(state: .loaded(summaries)))
        let shown = CurrentValueSubject<[RoomSummary], Never>(summaries)
        provider.roomListPublisher = shown.asCurrentValuePublisher()
        provider.setFilterClosure = { filter in
            shown.send(summaries.filter { filter.shows($0) })
        }
        if let later {
            Task {
                try? await Task.sleep(for: .seconds(WitlyMadeUp.laterDelay))
                shown.send(later)
            }
        }
        return provider
    }
    
    /// The real one, which finds the apps by the bots in these chats.
    static func platformIndex(_ summaries: [RoomSummary]) -> WitlyPlatformIndex {
        let signal = WitlyPlatformIndexSignal(isRoomListLoaded: true, platforms: [:])
        // Not a Just: that ends at once, and the index's debounce then drops the value.
        return WitlyPlatformIndex(listing: PlatformListing(chats: summaries.map { ($0.id, $0.platform) }), ownUserID: me.id,
                                  signal: CurrentValueSubject(signal).eraseToAnyPublisher(), debounce: .zero)
    }
    
    enum PhoneWait {
        case none, always
        /// Until `laterDelay` is over.
        case atFirst
    }
    
    /// - Parameters:
    ///   - wait: when the bridge says that the import waits for the phone.
    ///   - isSyncingAtFirst: whether chats are being caught up on until `laterDelay` is over.
    static func phoneWait(_ wait: PhoneWait, isSyncingAtFirst: Bool = false) -> WitlyPhoneWait {
        let later = Date.now.addingTimeInterval(laterDelay)
        let trouble = CurrentValueSubject<WitlyConnectionTrouble?, Never>(isSyncingAtFirst ? .syncing : nil)
        if isSyncingAtFirst {
            Task {
                try? await Task.sleep(for: .seconds(laterDelay))
                trouble.send(nil)
            }
        }
        return WitlyPhoneWait(trouble: trouble.eraseToAnyPublisher(), interval: .seconds(1)) {
            switch wait {
            case .none: nil
            case .atFirst where Date.now > later: #"{"state": "importing", "phone_progress": 45}"#
            case .always, .atFirst: #"{"state": "importing", "waiting_for_phone": true, "phone_progress": 40}"#
            }
        }
    }
    
    /// For scrolling. The names count, so that a gap or a wrong place would be seen.
    static func manyChats(_ count: Int) -> [Chat] {
        (0..<count).map { index in
            let chat = chats[index % chats.count]
            return Chat(id: "!many\(index):example.com", name: "\(index + 1) \(chat.name)", platform: chat.platform, people: chat.people,
                        messages: chat.messages, unread: index % 5 == 0 ? chat.unread : 0, isFavourite: index % 11 == 0, isMuted: chat.isMuted)
        }
    }
}

private nonisolated struct PlatformListing: WitlyPlatformRoomListing {
    let chats: [(id: String, platform: WitlyPlatformIdentity)]
    
    func rooms() -> [WitlyPlatformRoomSource] {
        chats.map { id, platform in
            WitlyPlatformRoomSource(id: id) {
                let bots = ["@\(platform.rawValue)bot:example.com"]
                return .init(id: id, creators: bots, serviceMembers: bots, isSpace: false)
            }
        }
    }
}

private extension RoomSummaryProviderFilter {
    func shows(_ summary: RoomSummary) -> Bool {
        switch self {
        case .excludeAll: false
        case .search(let query): summary.name.localizedCaseInsensitiveContains(query)
        case .searchInRooms(let query, let roomsIDs): roomsIDs.contains(summary.id) && summary.name.localizedCaseInsensitiveContains(query)
        case .rooms(let roomsIDs, let filters): roomsIDs.contains(summary.id) && filters.allSatisfy { $0.shows(summary) }
        case .all(let filters): filters.allSatisfy { $0.shows(summary) }
        }
    }
}

private extension RoomListFilter {
    func shows(_ summary: RoomSummary) -> Bool {
        switch self {
        case .unreads: summary.unreadNotificationsCount > 0 || summary.isMarkedUnread
        case .favourites: summary.isFavourite
        case .rooms: !summary.isDirect
        case .people: summary.isDirect
        case .invites: summary.joinRequestType?.isInvite == true
        case .mentions, .lowPriority: false
        }
    }
}
#endif

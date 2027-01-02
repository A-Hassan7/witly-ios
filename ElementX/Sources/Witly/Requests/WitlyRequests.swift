//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What waits for the user's yes: message requests on Instagram, and invitations.
///
/// Only the bridge's note tells a request from another chat. An Instagram chat is asked about once, and a request again when
/// something may have changed it. Without an answer a chat stays with the others, and the page says so. Nothing is stored.
final class WitlyRequests: ObservableObject {
    /// For the note to change after a reply or a reaction, which takes the bridge a moment.
    nonisolated static let delaysAfterAnswer: [Duration] = [.seconds(3), .seconds(10), .seconds(30)]
    nonisolated static let delaysAfterFailure: [Duration] = [.seconds(30), .seconds(120), .seconds(600)]
    
    /// The newest first.
    @Published private(set) var requests: [HomeScreenRoom] = []
    @Published private(set) var requestIDs: Set<String> = []
    @Published private(set) var invitations: [HomeScreenRoom] = []
    /// Both together, the newest first.
    @Published private(set) var waiting: [HomeScreenRoom] = []
    /// There may be requests that aren't known yet.
    @Published private(set) var isLooking = true
    /// There may be requests that couldn't be asked about.
    @Published private(set) var isIncomplete = false
    /// Also while a chat is open over it.
    @Published var isPageOpen = false
    
    var count: Int {
        requests.count + invitations.count
    }
    
    private let read: ([String]) async -> [String: WitlyBridgeNote]
    private let delaysAfterAnswer: [Duration]
    private let delaysAfterFailure: [Duration]
    
    private var chats: [RoomSummary] = []
    /// By chat, as far as the bridge's notes were read.
    private var isRequest: [String: Bool] = [:]
    private var newestMessages: [String: Date] = [:]
    private var openChat: String?
    private var asked: Set<String> = []
    private var toRead: Set<String> = []
    private var failures = 0
    private var reading: Task<Void, Never>?
    private var retry: Task<Void, Never>?
    private var followUps: [String: Task<Void, Never>] = [:]
    private var cancellables: Set<AnyCancellable> = []
    
    /// - Parameters:
    ///   - chats: all chats, also those that a filter keeps from the inbox.
    ///   - openChat: the chat that is open, if any.
    ///   - returns: whenever the user comes back to the app.
    ///   - read: asks for the bridge's notes, and leaves out what it got no answer for.
    init(chats: some Publisher<[RoomSummary], Never>,
         openChat: some Publisher<String?, Never> = Empty(),
         returns: some Publisher<Void, Never> = Empty(),
         delaysAfterAnswer: [Duration] = WitlyRequests.delaysAfterAnswer,
         delaysAfterFailure: [Duration] = WitlyRequests.delaysAfterFailure,
         read: @escaping ([String]) async -> [String: WitlyBridgeNote]) {
        self.read = read
        self.delaysAfterAnswer = delaysAfterAnswer
        self.delaysAfterFailure = delaysAfterFailure
        
        chats
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.chatsChanged($0) }
            .store(in: &cancellables)
        openChat
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.openChatChanged(to: $0) }
            .store(in: &cancellables)
        returns
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.lookAgain() }
            .store(in: &cancellables)
    }
    
    deinit {
        reading?.cancel()
        retry?.cancel()
        followUps.values.forEach { $0.cancel() }
    }
    
    /// Asks about the requests again, as they can also be accepted in the other app, and about chats without an answer so far.
    func lookAgain() {
        failures = 0
        look(at: instagramChats.map(\.id).filter { isRequest[$0] != false })
    }
    
    // MARK: - Private
    
    private var instagramChats: [RoomSummary] {
        chats.filter { $0.platform == .instagram && $0.joinRequestType == nil && !$0.isSpace }
    }
    
    private func chatsChanged(_ all: [RoomSummary]) {
        chats = all.witlyCustomerRooms
        let instagram = instagramChats
        let ids = Set(instagram.map(\.id))
        isRequest = isRequest.filter { ids.contains($0.key) }
        asked.formIntersection(ids)
        
        for chat in instagram where isRequest[chat.id] == true && chat.lastMessageDate != newestMessages[chat.id] {
            newestMessages[chat.id] = chat.lastMessageDate
            follow(chat.id)
        }
        look(at: ids.subtracting(asked))
        update()
    }
    
    /// A reaction accepts a request too, and doesn't change the newest message.
    private func openChatChanged(to id: String?) {
        if let openChat, openChat != id, isRequest[openChat] == true {
            look(at: [openChat])
            follow(openChat)
        }
        openChat = id
    }
    
    private func update() {
        let requests = instagramChats.filter { isRequest[$0.id] == true }.map { HomeScreenRoom(summary: $0) }
        if requests != self.requests {
            self.requests = requests
            requestIDs = Set(requests.map(\.id))
        }
        let invitations = chats.filter { $0.joinRequestType?.isInvite == true }.map { HomeScreenRoom(summary: $0) }
        if invitations != self.invitations {
            self.invitations = invitations
        }
        // In the order of the chats, which is that of their newest message.
        let waiting = chats.filter { isRequest[$0.id] == true || $0.joinRequestType?.isInvite == true }.map { HomeScreenRoom(summary: $0) }
        if waiting != self.waiting {
            self.waiting = waiting
        }
        // Before the first chats have come, nothing is known.
        let isUnknown = instagramChats.contains { isRequest[$0.id] == nil }
        let isLooking = chats.isEmpty || !toRead.isEmpty || (reading != nil && isUnknown)
        if isLooking != self.isLooking {
            self.isLooking = isLooking
        }
        let isIncomplete = isUnknown && !isLooking
        if isIncomplete != self.isIncomplete {
            self.isIncomplete = isIncomplete
        }
    }
    
    private func look(at ids: some Sequence<String>) {
        toRead.formUnion(ids)
        guard !toRead.isEmpty else { return }
        // "Try again" shows at once that it does something.
        update()
        guard reading == nil else { return }
        reading = Task { [weak self, read] in
            // One question for all chats that come at the same time.
            try? await Task.sleep(for: .milliseconds(300))
            while !Task.isCancelled, let ids = self?.nextToRead() {
                let notes = await read(ids)
                guard !Task.isCancelled else { return }
                self?.received(notes, for: ids)
            }
        }
    }
    
    private func nextToRead() -> [String]? {
        // The newest first, in case that not all are answered.
        let ids = instagramChats.map(\.id).filter(toRead.contains)
        toRead = []
        asked.formUnion(ids)
        guard ids.isEmpty else { return ids }
        reading = nil
        update()
        return nil
    }
    
    private func received(_ notes: [String: WitlyBridgeNote], for ids: [String]) {
        for (id, note) in notes {
            if note.isRequest, isRequest[id] != true {
                newestMessages[id] = chats.first { $0.id == id }?.lastMessageDate
            } else if !note.isRequest {
                followUps.removeValue(forKey: id)?.cancel()
            }
            isRequest[id] = note.isRequest
        }
        update()
        if ids.contains(where: { notes[$0] == nil }) {
            tryLater()
        } else {
            failures = 0
        }
    }
    
    private func tryLater() {
        guard failures < delaysAfterFailure.count else { return }
        let delay = delaysAfterFailure[failures]
        failures += 1
        retry?.cancel()
        retry = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            look(at: instagramChats.map(\.id).filter { self.isRequest[$0] == nil })
        }
    }
    
    /// Asks again some time after a new message in a request, or after it was open, as the user may have answered.
    private func follow(_ id: String) {
        followUps[id]?.cancel()
        followUps[id] = Task { [weak self, delaysAfterAnswer] in
            for delay in delaysAfterAnswer {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                self?.look(at: [id])
            }
        }
    }
}

extension WitlyRequests {
    /// Those of the user's own homeserver.
    convenience init(clientProxy: ClientProxyProtocol, openChat: some Publisher<String?, Never>) {
        self.init(chats: clientProxy.staticRoomSummaryProvider.roomListPublisher,
                  openChat: openChat,
                  returns: NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification).map { _ in () }) { [weak clientProxy] ids in
            await (clientProxy as? ClientProxy)?.witlyBridgeNotes(of: ids) ?? [:]
        }
    }
    
    /// Never has any.
    static func inert() -> WitlyRequests {
        .init(chats: Empty<[RoomSummary], Never>()) { _ in [:] }
    }
}

/// The words for an invitation. One to a chat between two people is about the person, not about a group.
struct WitlyInvitation {
    let room: HomeScreenRoom
    
    private var inviterName: String? {
        room.witlyIsInvitedByBot ? nil : room.inviter.flatMap { WitlyPersonName.known($0.displayName, of: $0.id) }
    }
    
    var name: String {
        room.isDirect ? inviterName ?? room.name : room.name
    }
    
    /// Nil if the inviter has no name. Their ID isn't shown instead.
    var message: String? {
        room.isDirect ? UntranslatedL10n.screenWitlyRequestsInvitedYouToChat : inviterName.map(UntranslatedL10n.screenWitlyRequestsInvitedYou)
    }
    
    var question: String {
        room.isDirect ? UntranslatedL10n.screenWitlyRequestsChatTitle(name) : UntranslatedL10n.screenWitlyRequestsJoinTitle(name)
    }
    
    var inviter: String? {
        inviterName.map(UntranslatedL10n.screenWitlyRequestsJoinMessage)
    }
    
    /// As a chat in a list, with the invitation in the place of the last message.
    func row(hidesAvatar: Bool) -> HomeScreenRoom {
        // It waits, but isn't an unread message.
        .init(id: room.id, roomID: room.roomID, type: room.type,
              badges: .init(isDotShown: false, notificationCount: 0, isMentionShown: false, isMuteShown: false, callBadgeType: .none),
              name: name, isDirect: room.isDirect, isHighlighted: false, isFavourite: room.isFavourite, timestamp: room.timestamp,
              lastMessage: message.map { AttributedString($0) }, lastMessageState: nil,
              avatar: room.witlyInvitationAvatar(isHidden: hidesAvatar), statusEmoji: room.statusEmoji,
              canonicalAlias: room.canonicalAlias, isTombstoned: room.isTombstoned, platform: room.platform,
              witlyIsInvitedByBot: room.witlyIsInvitedByBot)
    }
    
    static func heading(count: Int) -> String {
        count == 1 ? UntranslatedL10n.screenWitlyRequestsInvitation : UntranslatedL10n.screenWitlyRequestsInvitations
    }
}

extension [HomeScreenRoom] {
    /// The rows of the inbox: without what the page Requests has, unless the user searches. A search finds everything.
    func witlyInboxRows(requestIDs: Set<String>, isSearching: Bool) -> [HomeScreenRoom] {
        isSearching ? self : filter { room in
            if case .invite = room.type {
                return false
            }
            return !requestIDs.contains(room.id)
        }
    }
    
    /// The places in this list of the rows that are on the screen. At the end of the rows that is the end of the list, or it
    /// wouldn't load further chats.
    func witlyRange(of visible: Range<Int>, in rows: [HomeScreenRoom]) -> Range<Int> {
        guard !visible.isEmpty, visible.upperBound <= rows.count,
              let first = firstIndex(where: { $0.id == rows[visible.lowerBound].id }),
              let last = lastIndex(where: { $0.id == rows[visible.upperBound - 1].id }), first <= last else { return 0..<0 }
        return first..<(visible.upperBound == rows.count ? count : last + 1)
    }
}

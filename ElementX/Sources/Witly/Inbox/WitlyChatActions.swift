//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What a chat in the inbox offers when it is swiped or held, and to VoiceOver. All of it is only about Witly.
enum WitlyChatAction: Hashable {
    case markAsRead
    case markAsUnread
    case favourite(Bool)
    case mute(Bool)
    case showInfo
    case report
    case remove(WitlyChatRemoval)
    
    static func read(_ room: HomeScreenRoom) -> Self {
        room.badges.isDotShown ? .markAsRead : .markAsUnread
    }
    
    static func favourite(_ room: HomeScreenRoom) -> Self {
        .favourite(!room.isFavourite)
    }
    
    static func mute(_ room: HomeScreenRoom) -> Self {
        .mute(!room.badges.isMuteShown)
    }
    
    /// A chat from no other app can be left in chat info.
    static func all(for room: HomeScreenRoom, canReport: Bool) -> [Self] {
        var actions: [Self] = [.read(room), .favourite(room), .mute(room), .showInfo]
        if canReport {
            actions.append(.report)
        }
        if let removal = WitlyLeaving(room.platform, isGroup: !room.isDirect).removal {
            actions.append(.remove(removal))
        }
        return actions
    }
    
    var title: String {
        switch self {
        case .markAsRead: L10n.screenRoomlistMarkAsRead
        case .markAsUnread: L10n.screenRoomlistMarkAsUnread
        case .favourite(true): UntranslatedL10n.screenWitlyInboxFavourite
        case .favourite(false): UntranslatedL10n.screenWitlyInboxUnfavourite
        case .mute(true): L10n.commonMute
        case .mute(false): L10n.commonUnmute
        case .showInfo: UntranslatedL10n.screenWitlyChatInfoTitle
        case .report: UntranslatedL10n.screenWitlyChatInfoReportAction
        case .remove: UntranslatedL10n.screenWitlyChatInfoRemoveAction
        }
    }
    
    /// For VoiceOver in the menu of a held chat, as chat info says it below its buttons.
    var hint: String? {
        switch self {
        case .favourite, .mute: UntranslatedL10n.screenWitlyChatInfoOnlyWitly
        default: nil
        }
    }
    
    /// In red, as in chat info.
    var isDanger: Bool {
        if case .remove = self {
            true
        } else {
            false
        }
    }
    
    /// Under the picture that a swipe shows.
    var shortTitle: String {
        switch self {
        case .markAsRead: UntranslatedL10n.screenWitlyInboxSwipeRead
        case .markAsUnread: L10n.screenRoomlistFilterUnreads
        default: title
        }
    }
}

/// Marks a chat as read or as a favourite, and mutes it, without the other app or the other person knowing.
@Observable
final class WitlyChatActions {
    struct Muted: Equatable {
        let id = UUID()
        let roomID: String
        /// What the user had chosen for this chat. Nil if it was like all others.
        let previousMode: RoomNotificationModeProxy?
    }
    
    struct Failure: Equatable {
        var id = UUID()
        /// Offered again once this was said: only that still knows what the user had chosen, and "Unmute" would give the
        /// chat the usual notifications.
        var muted: Muted?
    }
    
    /// What is said for a moment at the bottom.
    enum Notice: Equatable {
        /// With "Undo".
        case muted(Muted)
        case failed(Failure)
        
        var id: UUID {
            switch self {
            case .muted(let muted): muted.id
            case .failed(let failure): failure.id
            }
        }
        
        /// The mute that can still be undone, now or after the failure.
        var muted: Muted? {
            switch self {
            case .muted(let muted): muted
            case .failed(let failure): failure.muted
            }
        }
        
        var stay: Duration {
            switch self {
            case .muted: WitlyTokens.Stay.messageWithUndo
            case .failed: WitlyTokens.Stay.shortMessage
            }
        }
    }
    
    /// An inbox that appears this soon after the last one takes its place. Nobody opens a chat and comes back in that time.
    static let timeToReturn: Duration = .seconds(1)
    
    private(set) var notice: Notice? {
        didSet {
            if notice?.id != oldValue?.id {
                startTime()
            }
        }
    }
    
    /// Until the notice goes. Not a `.task` of its view: SwiftUI may keep that view for the next notice, whose time would
    /// then never start.
    @ObservationIgnored private var time: Task<Void, Never>?
    @ObservationIgnored private let stay: (Notice) -> Duration
    /// The inboxes on the screen. When a phone turns or a window gets narrower, SwiftUI makes a new one, which can appear before
    /// the old one disappears.
    @ObservationIgnored private var inboxes: Set<UUID> = []
    /// What showed when the last inbox disappeared, for one that takes its place at once.
    @ObservationIgnored private var left: (notice: Notice, time: ContinuousClock.Instant)?
    
    @ObservationIgnored private let clientProxy: ClientProxyProtocol
    /// Chats whose notifications are being changed. A second tap meanwhile would take that for what the user had before.
    @ObservationIgnored private var changing: Set<String> = []
    
    private struct Favourite {
        var isFavourite: Bool
        /// The server hasn't answered yet.
        var isAsking = true
    }
    
    /// What the user just chose, until the list knows it too, so that the star comes and goes at once.
    private var favourites: [String: Favourite] = [:]
    @ObservationIgnored private let timeForList: Duration
    
    /// - Parameters:
    ///   - stay: how long a notice shows. Shorter in tests.
    ///   - timeForList: how long the list may take to know what the server has taken. After that it is right, whatever it says.
    init(clientProxy: ClientProxyProtocol, stay: @escaping (Notice) -> Duration = { $0.stay }, timeForList: Duration = .seconds(30)) {
        self.clientProxy = clientProxy
        self.stay = stay
        self.timeForList = timeForList
    }
    
    /// The chats with the stars that the user has just given them or taken away.
    func shown(_ rooms: [HomeScreenRoom]) -> [HomeScreenRoom] {
        guard !favourites.isEmpty else { return rooms }
        return rooms.map { room in
            guard let isFavourite = favourites[room.id]?.isFavourite, isFavourite != room.isFavourite else { return room }
            return room.witly(isFavourite: isFavourite)
        }
    }
    
    /// From then on it counts again what the list says, as the star can also change on another device.
    func listChanged(_ rooms: [HomeScreenRoom]) {
        guard !favourites.isEmpty else { return }
        for room in rooms {
            if let favourite = favourites[room.id], !favourite.isAsking, favourite.isFavourite == room.isFavourite {
                favourites[room.id] = nil
            }
        }
    }
    
    /// Those that open a page aren't done here.
    func perform(_ action: WitlyChatAction, roomID: String) async {
        switch action {
        case .markAsRead: await failUnless(markAsRead(roomID))
        case .markAsUnread: await failUnless(markAsUnread(roomID))
        case .favourite(let isFavourite): await setFavourite(isFavourite, roomID)
        case .mute(true): await mute(roomID)
        case .mute(false): await unmute(roomID)
        case .showInfo, .report, .remove: break
        }
    }
    
    /// Gives the chat the notifications it had before.
    func undoMute() async {
        guard case .muted(let muted) = notice, !changing.contains(muted.roomID) else { return }
        notice = nil
        await change(muted.roomID, undoing: muted) { settings in
            if let mode = muted.previousMode {
                try await settings.setNotificationMode(roomId: muted.roomID, mode: mode)
            } else {
                try await settings.restoreDefaultNotificationMode(roomId: muted.roomID)
            }
        }
    }
    
    /// Its time is over. After a failure, "Undo" is there again for as long as the first time.
    func closeNotice(_ id: UUID) {
        guard let notice, notice.id == id else { return }
        if case .failed(let failure) = notice, let muted = failure.muted {
            self.notice = .muted(.init(roomID: muted.roomID, previousMode: muted.previousMode))
        } else {
            self.notice = nil
        }
    }
    
    /// A request can take a while to fail, and the user may have left the inbox by then.
    var isInboxShown: Bool {
        !inboxes.isEmpty
    }
    
    /// - Parameter id: another one for every inbox that SwiftUI makes.
    func inboxAppeared(_ id: UUID) {
        let wasShown = isInboxShown
        inboxes.insert(id)
        guard !wasShown else { return }
        if notice == nil, let left, left.time.duration(to: .now) < Self.timeToReturn {
            notice = left.notice
        } else {
            startTime()
        }
        left = nil
    }
    
    /// "Undo" shouldn't be back later, when the user comes back.
    func inboxDisappeared(_ id: UUID) {
        guard inboxes.remove(id) != nil, !isInboxShown else { return }
        left = notice.map { (notice: $0, time: .now) }
        notice = nil
    }
    
    // MARK: - Private
    
    /// Only while the user can see the notice.
    private func startTime() {
        time?.cancel()
        guard isInboxShown, let notice else { return }
        time = Task { [weak self, stay] in
            try? await Task.sleep(for: stay(notice))
            if !Task.isCancelled {
                self?.closeNotice(notice.id)
            }
        }
    }
    
    /// The swipe was felt, so it can't fail without a word. The row is as before: only a star shows before it is saved, and goes again.
    private func fail(undoing muted: Muted? = nil) {
        // Another chat may have been muted meanwhile. Its "Undo" is the newer one.
        // Away from the inbox only the message waits for the user.
        notice = .failed(.init(muted: isInboxShown ? notice?.muted ?? muted : nil))
    }
    
    private func failUnless(_ isDone: Bool) {
        if !isDone {
            fail()
        }
    }
    
    private func markAsRead(_ roomID: String) async -> Bool {
        guard let room = await room(roomID) else { return false }
        // Not `.read`: the bridge hands that on, and the sender would see in the other app that it was read.
        if case .failure(let error) = await room.markAsRead(receiptType: .readPrivate) {
            MXLog.error("Failed marking room \(roomID) as read with error: \(error)")
            return false
        }
        // Last, so that a chat that was marked by hand keeps its mark if the receipt fails.
        guard case .success = await room.flagAsUnread(false) else {
            MXLog.error("Failed taking the unread mark off room \(roomID)")
            return false
        }
        return true
    }
    
    private func markAsUnread(_ roomID: String) async -> Bool {
        guard let room = await room(roomID) else { return false }
        if case .failure(let error) = await room.flagAsUnread(true) {
            MXLog.error("Failed marking room \(roomID) as unread with error: \(error)")
            return false
        }
        return true
    }
    
    private func setFavourite(_ isFavourite: Bool, _ roomID: String) async {
        let isAsking = favourites[roomID]?.isAsking == true
        favourites[roomID] = .init(isFavourite: isFavourite)
        // One request at a time, so that the last tap counts. The one under way goes on with this.
        guard !isAsking else { return }
        var sent: Bool?
        while let wanted = favourites[roomID]?.isFavourite, wanted != sent {
            guard await saveFavourite(wanted, roomID) else {
                favourites[roomID] = nil
                return fail()
            }
            sent = wanted
        }
        favourites[roomID]?.isAsking = false
        Task { [weak self, timeForList] in
            try? await Task.sleep(for: timeForList)
            guard let self, favourites[roomID]?.isAsking == false else { return }
            favourites[roomID] = nil
        }
    }
    
    private func saveFavourite(_ isFavourite: Bool, _ roomID: String) async -> Bool {
        guard let room = await room(roomID) else { return false }
        if case .failure(let error) = await room.flagAsFavourite(isFavourite) {
            MXLog.error("Failed changing favourite of room \(roomID) with error: \(error)")
            return false
        }
        return true
    }
    
    private func mute(_ roomID: String) async {
        await change(roomID) { settings in
            let previousMode = try await settings.getUserDefinedRoomNotificationMode(roomId: roomID)
            guard previousMode != .mute else { return }
            try await settings.setNotificationMode(roomId: roomID, mode: .mute)
            if isInboxShown {
                notice = .muted(.init(roomID: roomID, previousMode: previousMode))
            }
        }
    }
    
    /// As in Chat info.
    private func unmute(_ roomID: String) async {
        guard let info = await room(roomID)?.infoPublisher.value else { return fail() }
        await change(roomID) { settings in
            try await settings.unmuteRoom(roomId: roomID, isEncrypted: info.isEncrypted, isOneToOne: info.activeMembersCount == 2)
            // There is nothing left to undo.
            guard let notice, notice.muted?.roomID == roomID else { return }
            switch notice {
            case .muted: self.notice = nil
            case .failed(let failure): self.notice = .failed(.init(id: failure.id))
            }
        }
    }
    
    private func change(_ roomID: String, undoing muted: Muted? = nil, _ change: (NotificationSettingsProxyProtocol) async throws -> Void) async {
        guard changing.insert(roomID).inserted else { return }
        defer { changing.remove(roomID) }
        do {
            try await change(clientProxy.notificationSettings)
        } catch {
            MXLog.error("Failed changing the notifications of room \(roomID) with error: \(error)")
            fail(undoing: muted)
        }
    }
    
    private func room(_ roomID: String) async -> JoinedRoomProxyProtocol? {
        guard case .joined(let room) = await clientProxy.roomForIdentifier(roomID) else {
            MXLog.error("Failed retrieving room for identifier: \(roomID)")
            return nil
        }
        return room
    }
}

private extension HomeScreenRoom {
    func witly(isFavourite: Bool) -> HomeScreenRoom {
        .init(id: id, roomID: roomID, type: type, badges: badges, name: name, isDirect: isDirect, isHighlighted: isHighlighted, isFavourite: isFavourite,
              timestamp: timestamp, lastMessage: lastMessage, lastMessageState: lastMessageState, avatar: avatar, statusEmoji: statusEmoji,
              canonicalAlias: canonicalAlias, isTombstoned: isTombstoned, platform: platform, witlyIsInvitedByBot: witlyIsInvitedByBot)
    }
}

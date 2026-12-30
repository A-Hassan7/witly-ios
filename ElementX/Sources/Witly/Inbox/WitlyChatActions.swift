//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// What a chat in the inbox offers when it is swiped or held, and to VoiceOver. All of it is only about Witly.
enum WitlyChatAction: Hashable {
    case markAsRead
    case markAsUnread
    case favourite(Bool)
    case mute(Bool)
    case showInfo
    case report
    
    static func read(_ room: HomeScreenRoom) -> Self {
        room.badges.isDotShown ? .markAsRead : .markAsUnread
    }
    
    static func favourite(_ room: HomeScreenRoom) -> Self {
        .favourite(!room.isFavourite)
    }
    
    static func mute(_ room: HomeScreenRoom) -> Self {
        .mute(!room.badges.isMuteShown)
    }
    
    static func all(for room: HomeScreenRoom, canReport: Bool) -> [Self] {
        [.read(room), .favourite(room), .mute(room), .showInfo] + (canReport ? [.report] : [])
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
    
    /// The chat that was just muted, for the notice with "Undo".
    private(set) var muted: Muted?
    /// Says what didn't work.
    @ObservationIgnored let failures = PassthroughSubject<String, Never>()
    
    @ObservationIgnored private let clientProxy: ClientProxyProtocol
    /// Chats whose notifications are being changed. A second tap meanwhile would take that for what the user had before.
    @ObservationIgnored private var changing: Set<String> = []
    
    init(clientProxy: ClientProxyProtocol) {
        self.clientProxy = clientProxy
    }
    
    /// Those that open a page aren't done here.
    func perform(_ action: WitlyChatAction, roomID: String) async {
        switch action {
        case .markAsRead: await sayIfFailed(markAsRead(roomID))
        case .markAsUnread: await sayIfFailed(markAsUnread(roomID))
        case .favourite(let isFavourite): await sayIfFailed(setFavourite(isFavourite, roomID))
        case .mute(true): await mute(roomID)
        case .mute(false): await unmute(roomID)
        case .showInfo, .report: break
        }
    }
    
    /// Gives the chat the notifications it had before. If that fails, the notice is back for another try: only it still knows
    /// them, and "Unmute" would give the chat the usual ones.
    func undoMute() async {
        guard let muted else { return }
        self.muted = nil
        let isUndone = await change(muted.roomID, failure: UntranslatedL10n.screenWitlyChatInfoUnmuteError) { settings in
            if let mode = muted.previousMode {
                try await settings.setNotificationMode(roomId: muted.roomID, mode: mode)
            } else {
                try await settings.restoreDefaultNotificationMode(roomId: muted.roomID)
            }
        }
        // Another chat may have been muted meanwhile.
        if !isUndone, self.muted == nil {
            self.muted = .init(roomID: muted.roomID, previousMode: muted.previousMode)
        }
    }
    
    /// Another chat may have been muted meanwhile.
    func closeNotice(_ id: UUID) {
        if muted?.id == id {
            muted = nil
        }
    }
    
    // MARK: - Private
    
    /// The swipe was felt, so it can't fail without a word.
    private func sayIfFailed(_ isDone: Bool) {
        if !isDone {
            failures.send(L10n.commonSomethingWentWrongMessage)
        }
    }
    
    private func markAsRead(_ roomID: String) async -> Bool {
        guard let room = await room(roomID) else { return false }
        guard case .success = await room.flagAsUnread(false) else {
            MXLog.error("Failed taking the unread mark off room \(roomID)")
            return false
        }
        // Not `.read`: the bridge hands that on, and the sender would see in the other app that it was read.
        if case .failure(let error) = await room.markAsRead(receiptType: .readPrivate) {
            MXLog.error("Failed marking room \(roomID) as read with error: \(error)")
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
    
    private func setFavourite(_ isFavourite: Bool, _ roomID: String) async -> Bool {
        guard let room = await room(roomID) else { return false }
        if case .failure(let error) = await room.flagAsFavourite(isFavourite) {
            MXLog.error("Failed changing favourite of room \(roomID) with error: \(error)")
            return false
        }
        return true
    }
    
    private func mute(_ roomID: String) async {
        await change(roomID, failure: UntranslatedL10n.screenWitlyChatInfoMuteError) { settings in
            let previousMode = try await settings.getUserDefinedRoomNotificationMode(roomId: roomID)
            guard previousMode != .mute else { return }
            try await settings.setNotificationMode(roomId: roomID, mode: .mute)
            muted = .init(roomID: roomID, previousMode: previousMode)
        }
    }
    
    /// As in Chat info.
    private func unmute(_ roomID: String) async {
        guard let info = await room(roomID)?.infoPublisher.value else { return }
        await change(roomID, failure: UntranslatedL10n.screenWitlyChatInfoUnmuteError) { settings in
            try await settings.unmuteRoom(roomId: roomID, isEncrypted: info.isEncrypted, isOneToOne: info.activeMembersCount == 2)
            if muted?.roomID == roomID {
                muted = nil
            }
        }
    }
    
    @discardableResult
    private func change(_ roomID: String, failure: String, _ change: (NotificationSettingsProxyProtocol) async throws -> Void) async -> Bool {
        guard changing.insert(roomID).inserted else { return false }
        defer { changing.remove(roomID) }
        do {
            try await change(clientProxy.notificationSettings)
            return true
        } catch {
            MXLog.error("Failed changing the notifications of room \(roomID) with error: \(error)")
            failures.send(failure)
            return false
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

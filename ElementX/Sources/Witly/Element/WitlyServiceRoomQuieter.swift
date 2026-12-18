//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Keeps infrastructure rooms out of the customer's notifications, unread totals and app badge.
///
/// Hiding a room from the lists is not enough: the app icon badge and pushes are computed by the homeserver from
/// every room's notification count, so a bridge notice in a management room would still raise them. Muting the room
/// (a per-room push rule) stops it counting, and a read receipt clears what is already counted. Nothing is left, deleted
/// or blocked, so Matrix and mautrix keep using the rooms normally.
final class WitlyServiceRoomQuieter {
    nonisolated static let maxReadAttempts = 3
    
    private let setMuted: (String) async -> Bool
    private let markRead: (String) async -> Bool
    private var muteRequested = Set<String>()
    private var readAttempts = [String: Int]()
    
    init(setMuted: @escaping (String) async -> Bool, markRead: @escaping (String) async -> Bool) {
        self.setMuted = setMuted
        self.markRead = markRead
    }
    
    convenience init(clientProxy: ClientProxyProtocol) {
        self.init(setMuted: { roomID in
            do {
                try await clientProxy.notificationSettings.setNotificationMode(roomId: roomID, mode: .mute)
                return true
            } catch {
                MXLog.error("Failed muting service room \(roomID): \(error)")
                return false
            }
        }, markRead: { roomID in
            guard case let .joined(roomProxy) = await clientProxy.roomForIdentifier(roomID) else { return false }
            return await (try? roomProxy.markAsRead(receiptType: .read).get()) != nil
        })
    }
    
    /// Idempotent: call it with the current service rooms on every room list update.
    func quiet(_ serviceRooms: [RoomSummary]) {
        for summary in serviceRooms where summary.joinRequestType == nil {
            let roomID = summary.id
            
            if !summary.isMuted, muteRequested.insert(roomID).inserted {
                Task { [weak self] in
                    guard let self, await setMuted(roomID) == false else { return }
                    // Retry on a later update, which only happens after the room list actually changes.
                    muteRequested.remove(roomID)
                }
            }
            
            let hasUnread = summary.hasUnreadNotifications || summary.hasUnreadMentions || summary.hasUnreadMessages
            guard hasUnread else {
                readAttempts[roomID] = nil
                continue
            }
            
            let attempts = readAttempts[roomID, default: 0]
            guard attempts < Self.maxReadAttempts else { continue }
            readAttempts[roomID] = attempts + 1
            Task { [markRead] in _ = await markRead(roomID) }
        }
    }
}

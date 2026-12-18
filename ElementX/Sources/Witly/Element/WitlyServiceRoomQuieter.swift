//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import MatrixRustSDK

/// Keeps infrastructure rooms out of the customer's notifications, unread totals and app badge.
///
/// Hiding a room from the lists is not enough: pushes and the app badge are computed by the homeserver from every
/// room's notification count. Muting the room (a per-room push rule) stops it counting and a read receipt clears what is
/// already counted. Nothing is left, deleted or blocked, so Matrix and mautrix keep using the rooms normally.
final class WitlyServiceRoomQuieter {
    nonisolated static let maxReadAttempts = 3
    
    private let setMuted: (String) async -> Bool
    private let markRead: (RoomSummary) async -> Void
    private var muteRequested = Set<String>()
    private var readAttempts = [String: Int]()
    private var cancellable: AnyCancellable?
    
    init(setMuted: @escaping (String) async -> Bool, markRead: @escaping (RoomSummary) async -> Void) {
        self.setMuted = setMuted
        self.markRead = markRead
    }
    
    /// Quiets the service rooms of `allRooms`, which must be the account's unfiltered room list.
    convenience init(notificationSettings: NotificationSettingsProxyProtocol, allRooms: some Publisher<[RoomSummary], Never>) {
        self.init(setMuted: { roomID in
            do {
                try await notificationSettings.setNotificationMode(roomId: roomID, mode: .mute)
                return true
            } catch {
                MXLog.error("Failed muting service room \(roomID): \(error)")
                return false
            }
        }, markRead: { summary in
            try? await summary.room.markAsRead(receiptType: .read)
        })
        
        cancellable = allRooms
            .receive(on: DispatchQueue.main)
            .sink { [weak self] rooms in
                self?.quiet(rooms.filter { !$0.isWitlyCustomerVisible })
            }
    }
    
    /// Idempotent: call it with the current service rooms on every room list update.
    func quiet(_ serviceRooms: [RoomSummary]) {
        for summary in serviceRooms where summary.joinRequestType == nil {
            let roomID = summary.id
            
            if !summary.isMuted, muteRequested.insert(roomID).inserted {
                Task { [weak self] in
                    guard let self, await setMuted(roomID) == false else { return }
                    // Retried on a later update, which only happens after the room list actually changes.
                    muteRequested.remove(roomID)
                }
            }
            
            guard summary.hasUnreadNotifications || summary.hasUnreadMentions || summary.hasUnreadMessages else {
                readAttempts[roomID] = nil
                continue
            }
            
            let attempts = readAttempts[roomID, default: 0]
            guard attempts < Self.maxReadAttempts else { continue }
            readAttempts[roomID] = attempts + 1
            Task { [markRead] in await markRead(summary) }
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
@preconcurrency import UserNotifications

/// A notification for a message that is on the locked screen or in the list of notifications.
nonisolated struct WitlyDeliveredAlert: Hashable {
    let id: String
    let roomID: String
    let eventID: String
    let date: Date
    
    init(id: String, roomID: String, eventID: String, date: Date) {
        self.id = id
        self.roomID = roomID
        self.eventID = eventID
        self.date = date
    }
    
    /// Nil if it isn't for a message of this account.
    init?(_ notification: UNNotification, receiverID: String) {
        let content = notification.request.content
        // One without a receiver wasn't processed by the extension, so it may be for any account.
        guard (content.receiverID ?? receiverID) == receiverID, let roomID = content.roomID, let eventID = content.eventID else { return nil }
        self.init(id: notification.request.identifier, roomID: roomID, eventID: eventID, date: content.eventDate ?? notification.date)
    }
}

/// The notifications that are on the phone. Tests give others.
nonisolated struct WitlyAlertCenter: Sendable {
    var delivered: @Sendable () async -> [UNNotification] = { await UNUserNotificationCenter.current().deliveredNotifications() }
    var remove: @Sendable ([String]) -> Void = { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: $0) }
}

/// Takes away the notifications of one account that are no longer true, whenever the extension runs: of messages that were read on
/// another device or deleted for everyone. It runs with the next message, as neither wakes it: after reading elsewhere the homeserver only
/// sends a new number for the icon, which iOS sets by itself.
nonisolated struct WitlyAlertCleaner: Sendable {
    let receiverID: String
    let server: WitlyAlertServer
    var center = WitlyAlertCenter()
    
    /// - Returns: How many it took away.
    @discardableResult
    func clean() async -> Int {
        let alerts = await center.delivered().compactMap { WitlyDeliveredAlert($0, receiverID: receiverID) }
        guard !alerts.isEmpty else { return 0 }
        
        async let readEventIDs = server.readEventIDs()
        async let deletedAlerts = server.deleted(of: alerts, limit: 10)
        let deleted = await Set(deletedAlerts)
        let read = await readEventIDs ?? []
        let gone = alerts.filter { read.contains($0.eventID) || deleted.contains($0) }
        guard !gone.isEmpty, !Task.isCancelled else { return 0 }
        
        center.remove(gone.map(\.id))
        return gone.count
    }
}

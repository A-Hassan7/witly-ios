//
// Copyright 2026 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

/// Sends text that the share sheet shares straight to some rooms of one account, carrying on past the rooms that fail.
struct RoomSelectionScreenShareSender {
    /// - Returns: How many of the rooms got the text.
    func send(text: String, toRoomIDs roomIDs: [String], using userSession: UserSessionProtocol) async -> Int {
        // WITLY SEAM (unsent-messages): the rooms get it one after the other, and any of them can hang.
        let witlySends = userSession.clientProxy.witlySends.announce(roomIDs.count)
        return await witlySends.send { await send(text: text, toRoomIDs: roomIDs, using: userSession, witlySends: witlySends) }
    }
    
    private func send(text: String, toRoomIDs roomIDs: [String], using userSession: UserSessionProtocol,
                      witlySends: WitlySendsInProgress.Announcement) async -> Int {
        var sentRoomCount = 0
        
        for roomID in roomIDs {
            guard case let .joined(roomProxy) = await userSession.clientProxy.roomForIdentifier(roomID) else {
                MXLog.error("Failed sharing to \(roomID), the room isn't joined.")
                witlySends.skip(1)
                continue
            }
            
            switch await roomProxy.timeline.sendMessage(text, html: nil, inReplyToEventID: nil, intentionalMentions: .empty) {
            case .success:
                sentRoomCount += 1
            case .failure(let error):
                MXLog.error("Failed sharing to \(roomID) with error: \(error)")
            }
        }
        
        return sentRoomCount
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// Reads the local rooms from the SDK client, not only the loaded pages of the list. `Client.rooms()` and
/// `Room.roomInfo()` are served from the local store, so this makes no network calls.
nonisolated struct WitlyClientRoomListing: WitlyPlatformRoomListing {
    let client: ClientProtocol
    
    /// Without the chats that the user left or was removed from: the phone still knows them, but they are in no list any more.
    func rooms() -> [WitlyPlatformRoomSource] {
        client.rooms().filter { !$0.membership().witlyIsOver }.map { room in
            let id = room.id()
            return WitlyPlatformRoomSource(id: id) {
                guard let info = try? await room.roomInfo() else { return nil }
                return WitlyPlatformEvidence(id: id,
                                             creators: info.creators ?? [],
                                             serviceMembers: info.serviceMembers,
                                             isSpace: info.isSpace)
            }
        }
    }
}

extension ClientProtocol {
    /// Whether the phone knows a room that the room list could show. The same rule as the base filter of
    /// `RoomSummaryProvider`: no left rooms, and a space only as an invite.
    var witlyHasListableRooms: Bool {
        rooms().contains { room in
            let membership = room.membership()
            return !membership.witlyIsOver && (membership == .invited || !room.isSpace())
        }
    }
}

private nonisolated extension Membership {
    var witlyIsOver: Bool {
        self == .left || self == .banned
    }
}

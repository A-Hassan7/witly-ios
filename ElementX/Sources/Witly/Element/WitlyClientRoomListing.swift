//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// Reads the full local room set from the SDK client. `Client.rooms()` and `Room.roomInfo()` are served from
/// the local store, so this makes no network calls.
nonisolated struct WitlyClientRoomListing: WitlyPlatformRoomListing {
    let client: ClientProtocol
    
    func rooms() -> [WitlyPlatformRoomSource] {
        client.rooms().map { room in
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

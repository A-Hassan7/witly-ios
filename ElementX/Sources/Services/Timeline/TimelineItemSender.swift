//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import MatrixRustSDK
import SwiftUI

nonisolated struct TimelineItemSender: Identifiable, Hashable {
    static let test = TimelineItemSender(id: "@test.matrix.org")
    
    let id: String
    let displayName: String?
    let isDisplayNameAmbiguous: Bool
    let avatarURL: URL?
    let status: UserStatus
    /// WITLY SEAM (no bot): the bot of one of the user's own bridges, whose name and picture never show. Set by `witlyMarked(ownUserID:)`.
    var witlyIsBot = false
    
    init(id: String,
         displayName: String? = nil,
         isDisplayNameAmbiguous: Bool = false,
         avatarURL: URL? = nil,
         status: UserStatus = .init()) {
        self.id = id
        self.displayName = WitlyPersonName.modelName(displayName, of: id) // WITLY SEAM (person names)
        // WITLY SEAM (person names): the ID stands beside a name that two people have only for people on Matrix, who choose their name.
        self.isDisplayNameAmbiguous = isDisplayNameAmbiguous && !WitlyBridgeIdentity.isFromAnotherApp(userID: id)
        self.avatarURL = avatarURL
        self.status = status
    }
    
    init(senderID: String, senderProfile: ProfileDetails) {
        switch senderProfile {
        case let .ready(displayName, isDisplayNameAmbiguous, avatarURL, status, call):
            self.init(id: senderID,
                      displayName: displayName,
                      isDisplayNameAmbiguous: isDisplayNameAmbiguous,
                      avatarURL: avatarURL.flatMap(URL.init(string:)),
                      status: .init(rustStatus: status, rustCall: call))
        default:
            self.init(id: senderID,
                      displayName: nil,
                      isDisplayNameAmbiguous: false,
                      avatarURL: nil)
        }
    }
    
    var disambiguatedDisplayName: String? {
        guard let displayName else {
            return nil
        }
        
        return isDisplayNameAmbiguous ? "\(displayName) (\(id))" : displayName
    }
}

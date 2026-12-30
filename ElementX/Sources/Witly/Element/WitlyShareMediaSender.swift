//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Sends the share sheet's media into a chat and says so, as the sheet can close meanwhile. See `ShareSheetFlowCoordinator`.
struct WitlyShareMediaSender: MediaSenderProtocol {
    let sender: MediaSenderProtocol
    let onStart: () -> Void
    let onFailure: () -> Void
    
    func sendMedia(_ mediaInfos: [MediaInfo], caption: String?, galleryEnabled: Bool) async -> Result<Int, TimelineProxyError> {
        onStart()
        let result = await sender.sendMedia(mediaInfos, caption: caption, galleryEnabled: galleryEnabled)
        if case .failure = result {
            onFailure()
        }
        return result
    }
}

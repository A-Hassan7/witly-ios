//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import MatrixRustSDK

/// Sends a picture into a chat as a reply to one message.
struct WitlyReplyMediaSender: MediaSenderProtocol {
    let timeline: TimelineProxyProtocol
    let eventID: String
    
    /// Whether the message was deleted since Send was tapped, as far as the chat knows.
    private var isDeleted: Bool {
        timeline.timelineItemProvider.itemProxies.contains { item in
            guard case .event(let event) = item, event.id.eventID == eventID, case .msgLike(let content) = event.content, case .redacted = content.kind else { return false }
            return true
        }
    }
    
    /// Only pictures. Anything else fails, as it would go without the reply.
    func sendMedia(_ mediaInfos: [MediaInfo], caption: String?, galleryEnabled: Bool) async -> Result<Int, TimelineProxyError> {
        guard !isDeleted else { return .failure(.sdkError(WitlyReplyError.deleted)) }
        var sentCount = 0
        for mediaInfo in mediaInfos {
            guard case let .image(url, thumbnailURL, imageInfo) = mediaInfo else { return .failure(.sdkError(WitlyReplyError.noPicture)) }
            if case .failure(let error) = await timeline.witlySendImage(url: url, thumbnailURL: thumbnailURL, imageInfo: imageInfo,
                                                                        caption: sentCount == 0 ? caption : nil, inReplyToEventID: eventID) {
                return .failure(error)
            }
            sentCount += 1
        }
        return .success(sentCount)
    }
    
    nonisolated enum WitlyReplyError: Error {
        case noPicture, deleted
    }
}

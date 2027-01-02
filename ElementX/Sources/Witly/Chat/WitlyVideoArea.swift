//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension VideoRoomTimelineItemContent {
    /// The shape of the video in the chat. Without a preview it is the video's own, as far as it leaves room for the time and the length,
    /// or a square.
    var witlyFrameSize: CGSize? {
        guard thumbnailSource == nil else { return thumbnailInfo?.size }
        guard let size = videoInfo.size, size.width > 0, size.height > 0 else { return CGSize(width: 200, height: 200) }
        let ratio = min(max(size.width / size.height, 9 / 16), 2)
        // As high as anything in a chat gets, so that a small video isn't a narrow strip.
        return CGSize(width: TimelineMediaFrame.maxMediaHeight * ratio, height: TimelineMediaFrame.maxMediaHeight)
    }
}

/// A video that came without a preview: its first picture once there is one, and a calm area until then.
struct WitlyVideoArea<PlayIcon: View>: View {
    @Environment(\.timelineContext) private var context
    @Environment(\.witlyBubble) private var bubble
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private let pictures = WitlyVideoPictures.shared
    
    let timelineItem: VideoRoomTimelineItem
    let playIcon: PlayIcon
    
    private var hidesMedia: Bool {
        context?.viewState.hideTimelineMedia ?? false
    }
    
    private var picture: UIImage? {
        hidesMedia ? nil : pictures.picture(for: timelineItem)
    }
    
    var body: some View {
        Rectangle()
            .fill(timelineItem.isOutgoing ? Color.compound._bgBubbleOutgoing : Color.compound._bgBubbleIncoming)
            .overlay {
                if let picture {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .overlay { playIcon }
            // With the largest text the length and the time don't fit beside each other.
            .overlay(alignment: dynamicTypeSize.isAccessibilitySize ? .topLeading : .bottomLeading) {
                if picture == nil, timelineItem.content.witlyPost == nil, timelineItem.content.videoInfo.duration > 0 {
                    length
                }
            }
            .contentShape(.rect)
            .task(id: LoadID(itemID: timelineItem.id, isNeeded: !hidesMedia && picture == nil)) {
                guard !hidesMedia, let mediaProvider = context?.mediaProvider, let permission = context?.viewState.witlyMessageChat?.videoPermission else { return }
                await pictures.load(timelineItem, from: mediaProvider, permission: permission)
            }
    }
    
    private var length: some View {
        Group {
            let text = Duration.seconds(timelineItem.content.videoInfo.duration).formatted(.time(pattern: .minuteSecond))
            if let bubble {
                WitlySendInfo(text: text, icon: nil, iconLabel: nil, isWarning: false, isFailed: false, bubble: bubble)
            } else {
                Text(text)
                    .font(.compound.bodyXS)
                    .foregroundStyle(.compound.textSecondary)
            }
        }
        .witlyInVideoCorner()
    }
    
    private struct LoadID: Hashable {
        let itemID: TimelineItemIdentifier
        let isNeeded: Bool
    }
}

extension View {
    /// As far from the edges as the time in a text bubble.
    func witlyInVideoCorner() -> some View {
        padding(.horizontal, 9)
            .padding(.vertical, 6)
    }
}

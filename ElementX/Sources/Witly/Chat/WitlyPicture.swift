//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// How large a photo or video is in a chat.
nonisolated struct WitlyPictureSize: Equatable {
    static let largest = CGSize(width: 280, height: 320)
    static let unknown: CGFloat = 200
    static let leastWidth: CGFloat = 120
    /// So that the words under it have room.
    static let leastWidthInBubble: CGFloat = 180
    /// Of a panorama, for the play button and the time.
    static let leastHeight: CGFloat = 100
    
    /// Nil if it isn't known.
    let shape: CGSize?
    /// The longest side of a small photo, which isn't made much larger than it is. Nil for a video.
    var longestSide: CGFloat?
    let isInBubble: Bool
    
    /// What is beyond the least width or height is cut in the middle.
    func fitting(width available: CGFloat?) -> CGSize {
        let largestWidth = min(Self.largest.width, available ?? .infinity)
        let leastWidth = isInBubble ? Self.leastWidthInBubble : Self.leastWidth
        guard let shape, shape.width > 0, shape.height > 0 else {
            let side = max(min(Self.unknown, largestWidth), leastWidth)
            return CGSize(width: side, height: side)
        }
        let fit = min(largestWidth / shape.width, Self.largest.height / shape.height)
        var scale = fit
        if let longestSide {
            scale = min(fit, max(longestSide / max(shape.width, shape.height), leastWidth / shape.width))
        }
        return CGSize(width: max((shape.width * scale).rounded(), leastWidth), height: max((shape.height * scale).rounded(), Self.leastHeight))
    }
}

/// A photo or video as the new look shows it: without a bubble, or with its words in one that is as wide as the picture.
struct WitlyPicture {
    let item: EventBasedTimelineItemProtocol
    let size: WitlyPictureSize
    /// A caption, or what came with a Reel.
    let hasWords: Bool
    
    var post: WitlyInstagramPost? {
        item.witlyPost
    }
    
    /// Also for the quote above a picture that is a reply.
    var isInBubble: Bool {
        size.isInBubble
    }
    
    /// A picture in place of a Reel's video, which the bridge didn't get. Of anything else the picture can be all there is.
    var isCover: Bool {
        item is ImageRoomTimelineItem && post?.kind == .reel
    }
    
    /// Nil for everything else, and with today's look.
    /// - Parameter isScanned: Where a server checks files first, Element's view says what it found.
    init?(_ item: RoomTimelineItemProtocol, isScanned: Bool, showsLook: Bool = WitlyRedesign.chatAccent() != nil) {
        guard showsLook, !isScanned, let item = item as? EventBasedTimelineItemProtocol else { return nil }
        let shape: CGSize?
        var longestSide: CGFloat?
        switch item {
        case let photo as ImageRoomTimelineItem:
            shape = photo.content.imageInfo.thumbnailInfo?.size ?? photo.content.imageInfo.size
            longestSide = photo.content.imageInfo.size.map { max($0.width, $0.height) }
        case let video as VideoRoomTimelineItem:
            // A preview can be tiny, or have another shape.
            shape = video.content.videoInfo.size ?? video.content.thumbnailInfo?.size
        default:
            return nil
        }
        self.item = item
        hasWords = item.hasMediaCaption
        size = .init(shape: shape, longestSide: longestSide, isInBubble: item.hasMediaCaption || item.properties.replyDetails != nil || item.properties.isThreaded)
    }
    
    init?(_ item: RoomTimelineItemProtocol, in context: TimelineViewModel.Context?) {
        self.init(item, isScanned: context?.contentScannerService != nil)
    }
    
    /// The sign that the user's own picture is on its way or was sent, which stands beside the time. Nil where it stands below the message:
    /// with words, as for a text.
    static func tick(for item: EventBasedTimelineItemProtocol, status: TimelineItemDeliveryStatus?,
                     in context: TimelineViewModel.Context) -> TimelineDeliveryStatusView.Status? {
        let state = context.viewState
        guard item.isOutgoing, state.timelineKind != .pinned, !(state.showReadReceipts && !item.properties.orderedReadReceipts.isEmpty),
              let picture = WitlyPicture(item, in: context), !picture.hasWords else { return nil }
        switch status {
        case .sending:
            return state.timelineState.witlyWaitingItemIDs.contains(item.id) ? nil : .sending
        case .sent, .none:
            return state.timelineState.uniqueIDs.last == item.id.uniqueID && item.properties.witlyUndelivered == nil ? .sent : nil
        case .sendingFailed:
            return nil
        }
    }
}

/// The picture, and under it the words, which are never wider.
struct WitlyChatPictureLayout: Layout {
    let size: WitlyPictureSize
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let picture = size.fitting(width: proposal.width)
        return CGSize(width: picture.width, height: picture.height + wordsHeight(subviews, width: picture.width))
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let words = wordsHeight(subviews, width: bounds.width)
        let height = bounds.height - words
        subviews.first?.place(at: bounds.origin, proposal: .init(width: bounds.width, height: height))
        subviews.dropFirst().first?.place(at: CGPoint(x: bounds.minX, y: bounds.minY + height), proposal: .init(width: bounds.width, height: words))
    }
    
    private func wordsHeight(_ subviews: Subviews, width: CGFloat) -> CGFloat {
        subviews.dropFirst().first?.sizeThatFits(.init(width: width, height: nil)).height ?? 0
    }
}

/// As wide as the picture below it, for a quote.
private struct WitlyPictureWidth: Layout {
    let size: WitlyPictureSize
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = size.fitting(width: proposal.width).width
        return CGSize(width: width, height: subviews.first?.sizeThatFits(.init(width: width, height: nil)).height ?? 0)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(width: bounds.width, height: bounds.height))
    }
}

extension View {
    /// What stands above a picture in its bubble, as far from the edges as in a text bubble. The picture itself goes to the edges.
    /// - Parameters:
    ///   - picture: Nil for everything that isn't one, which stays as it is.
    ///   - isFirst: Whether nothing is above it.
    @ViewBuilder
    func witlyAbovePicture(_ picture: WitlyPicture?, isFirst: Bool) -> some View {
        if let picture {
            WitlyPictureWidth(size: picture.size) {
                padding(.horizontal, 9)
                    .padding(.top, isFirst ? 10 : 0)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            self
        }
    }
}

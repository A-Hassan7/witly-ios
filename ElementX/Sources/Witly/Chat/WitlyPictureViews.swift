//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension EnvironmentValues {
    /// While a finger holds the message, from just before its menu opens. The menu shows a picture of it.
    @Entry var witlyIsHeld = false
    /// Called once a picture couldn't be loaded, with a connection.
    @Entry var witlyPictureFailed: (() -> Void)?
}

/// The row of a photo or video: the new look's, or Element's with today's look.
struct WitlyPictureTimelineView<ElementView: View>: View {
    @Environment(\.timelineContext) private var context
    
    let item: EventBasedTimelineItemProtocol
    @ViewBuilder let elementView: () -> ElementView
    
    var body: some View {
        if let picture = WitlyPicture(item, in: context) {
            TimelineStyler(timelineItem: item) {
                WitlyPictureMessage(picture: picture)
            }
        } else {
            elementView()
        }
    }
}

/// A photo or video with the button of its post and its words. The time comes from Element's `TimelineItemSendInfoLabel`.
private struct WitlyPictureMessage: View {
    @Environment(\.timelineContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.witlyIsHeld) private var isHeld
    @Environment(\.witlyBubble) private var bubble
    
    let picture: WitlyPicture
    
    private var isWithoutPicture: Bool {
        WitlyVideoPictures.shared.isWithoutPicture(picture.item, hidesMedia: context?.viewState.hideTimelineMedia ?? false)
    }
    
    var body: some View {
        WitlyChatPictureLayout(size: picture.size) {
            WitlyChatPicture(picture: picture, hasFade: !picture.hasWords && !isWithoutPicture)
                .clipShape(.rect(cornerRadius: picture.isInBubble ? 0 : WitlyTokens.Picture.corner))
                .contentShape(.rect)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(picture.item is VideoRoomTimelineItem ? L10n.commonVideo : L10n.commonImage)
                .onTapGesture {
                    if picture.isCover, let post = picture.post {
                        openURL(post.link)
                    } else {
                        context?.send(viewAction: .mediaTapped(itemID: picture.item.id))
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let post = picture.post {
                        WitlyPostButton(word: post.word) { openURL(post.link) }
                            .opacity(isHeld ? 0 : 1)
                            // At once, or it would show in the picture that the menu takes.
                            .animation(nil, value: isHeld)
                    }
                }
            
            if picture.hasWords {
                words
            }
        }
    }
    
    @ViewBuilder
    private var words: some View {
        if let item = picture.item as? EventBasedMessageTimelineItemProtocol, let caption = item.mediaCaption {
            Group {
                // One with a link is shown in full, so that the link can be seen and tapped.
                if picture.post != nil, item.formattedMediaCaption == nil {
                    Text(caption)
                        .font(.compound.bodyMD)
                        .foregroundStyle(bubble?.text ?? .compound.textPrimary)
                        .lineLimit(2)
                        .padding(.horizontal, 4)
                        // A text that is cut can't leave room beside its last line, so the time has a line of its own.
                        .padding(.bottom, item.trailingReservedSize.height)
                } else if let formatted = item.formattedMediaCaption {
                    FormattedBodyText(attributedString: formatted, trailingReservedSize: item.trailingReservedSize)
                } else {
                    FormattedBodyText(text: caption, trailingReservedSize: item.trailingReservedSize)
                }
            }
            // Element's text has 4 at its sides already.
            .padding(EdgeInsets(top: 8, leading: 9, bottom: 9, trailing: 9))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The picture of a photo or video alone, which fills the room it gets. What can't be seen is cut in the middle.
struct WitlyChatPicture: View {
    @Environment(\.timelineContext) private var context
    @ScaledMetric(relativeTo: .caption) private var fadeHeight: CGFloat = 40
    
    let picture: WitlyPicture
    /// Behind a white time at its lower edge.
    let hasFade: Bool
    
    var body: some View {
        Color.clear
            .overlay { content }
            .overlay(alignment: .bottom) {
                if hasFade {
                    LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                        .frame(height: fadeHeight)
                }
            }
            .clipped()
    }
    
    @ViewBuilder
    private var content: some View {
        switch picture.item {
        case let photo as ImageRoomTimelineItem:
            let info = photo.content.imageInfo
            let isGIF = photo.content.contentType == .gif
            LoadableImage(mediaSource: isGIF ? photo.content.source : info.thumbnailSource ?? photo.content.source,
                          mediaType: .timelineItem(uniqueID: photo.id.uniqueID),
                          blurhash: info.blurhash,
                          size: isGIF ? info.size : info.thumbnailInfo?.size ?? info.size,
                          mediaProvider: context?.mediaProvider) { image in
                // A GIF doesn't know its own shape.
                image.aspectRatio(isGIF ? ratio(of: info.size) : nil, contentMode: .fill)
            } placeholder: {
                placeholder
            }
        case let video as VideoRoomTimelineItem:
            if let thumbnail = video.content.thumbnailSource, !WitlyVideoPictures.shared.hasBrokenPreview(video) {
                LoadableImage(mediaSource: thumbnail,
                              mediaType: .timelineItem(uniqueID: video.id.uniqueID),
                              blurhash: video.content.blurhash,
                              size: video.content.thumbnailInfo?.size,
                              mediaProvider: context?.mediaProvider) { image in
                    image.scaledToFill().overlay { WitlyPlaySign() }
                } placeholder: {
                    placeholder
                }
                .environment(\.witlyPictureFailed, previewFailed(of: video))
            } else {
                WitlyVideoArea(timelineItem: video, playIcon: WitlyPlaySign())
            }
        default:
            EmptyView()
        }
    }
    
    private var placeholder: some View {
        Rectangle()
            .fill(picture.item.isOutgoing ? Color.compound._bgBubbleOutgoing : Color.compound._bgBubbleIncoming)
    }
    
    private func previewFailed(of video: VideoRoomTimelineItem) -> () -> Void {
        { WitlyVideoPictures.shared.previewFailed(of: video) }
    }
    
    private func ratio(of size: CGSize?) -> CGFloat? {
        size.flatMap { $0.width > 0 && $0.height > 0 ? $0.width / $0.height : nil }
    }
}

private struct WitlyPlaySign: View {
    var body: some View {
        Image.compound.playSolid
            .resizable()
            .frame(width: 24, height: 24)
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .background(WitlyTokens.Picture.play, in: .circle)
    }
}

/// Opens the post in Instagram. It is as wide as its content, and never wider than the picture less 16.
private struct WitlyPostButton: View {
    // All of it grows with the word.
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 32
    @ScaledMetric(relativeTo: .subheadline) private var wordSize: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) private var logoSize: CGFloat = 18
    @ScaledMetric(relativeTo: .subheadline) private var arrowSize: CGFloat = 11
    
    let word: String
    let action: () -> Void
    
    var body: some View {
        ViewThatFits(in: .horizontal) {
            label(hasArrow: true)
            label(hasArrow: false)
        }
        // The edge takes taps as well, which makes the area 48 high.
        .padding(8)
        .contentShape(.rect)
        // Not a `Button`, which could open the link when the message is held.
        .onTapGesture(perform: action)
        // VoiceOver has it as an action of the message.
        .accessibilityHidden(true)
    }
    
    private func label(hasArrow: Bool) -> some View {
        HStack(spacing: 6) {
            Image(asset: Asset.witlyInstagramMark)
                .resizable()
                .frame(width: logoSize, height: logoSize)
            Text(word)
                .font(.system(size: wordSize, weight: .semibold))
                .lineLimit(1)
                // Only where it doesn't fit without the arrow either.
                .minimumScaleFactor(0.5)
            if hasArrow {
                Image.compound.arrowUpRight
                    .resizable()
                    .frame(width: arrowSize, height: arrowSize)
            }
        }
        .foregroundStyle(WitlyTokens.ink)
        .padding(.leading, 7)
        .padding(.trailing, 10)
        .frame(height: height)
        .background(WitlyTokens.input, in: .capsule)
    }
}

// MARK: - VoiceOver

extension View {
    /// A picture or video that came with a post is one element, "Reel from Mia, 6:38 PM". What opens Instagram is an action of its own.
    func witlyPostAccessibility(_ item: EventBasedTimelineItemProtocol, post: WitlyInstagramPost) -> some View {
        modifier(WitlyPostAccessibility(item: item, post: post))
    }
}

private struct WitlyPostAccessibility: ViewModifier {
    @Environment(\.timelineContext) private var context
    @Environment(\.openURL) private var openURL
    
    let item: EventBasedTimelineItemProtocol
    let post: WitlyInstagramPost
    
    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(post.spoken(for: item))
            .accessibilityAction {
                if WitlyPicture(item, in: context)?.isCover == true {
                    openURL(post.link)
                } else {
                    context?.send(viewAction: .mediaTapped(itemID: item.id))
                }
            }
            .accessibilityAction(named: UntranslatedL10n.screenWitlyChatOpenInInstagram) { openURL(post.link) }
    }
}

extension WitlyInstagramPost {
    /// Such as "Your Reel, 6:38 PM", and then the text that came with it.
    func spoken(for item: EventBasedTimelineItemProtocol) -> String {
        let name = WitlyPersonName.spoken(item.sender.displayName, of: item.sender.id, isOwn: item.isOutgoing, isNewLook: true)
        let what = switch kind {
        case .reel: item.isOutgoing ? UntranslatedL10n.screenWitlyChatReelOwn : UntranslatedL10n.screenWitlyChatReelFrom(name)
        case .post: item.isOutgoing ? UntranslatedL10n.screenWitlyChatPostOwn : UntranslatedL10n.screenWitlyChatPostFrom(name)
        case .story: item.isOutgoing ? UntranslatedL10n.screenWitlyChatStoryOwn : UntranslatedL10n.screenWitlyChatStoryFrom(name)
        case .unclear where item is VideoRoomTimelineItem:
            item.isOutgoing ? UntranslatedL10n.screenWitlyChatVideoOwn : UntranslatedL10n.screenWitlyChatVideoFrom(name)
        case .unclear: item.isOutgoing ? UntranslatedL10n.screenWitlyChatPhotoOwn : UntranslatedL10n.screenWitlyChatPhotoFrom(name)
        }
        let words = (item as? EventBasedMessageTimelineItemProtocol)?.mediaCaption
        return [what, item.localizedSendInfo, words].compactMap(\.self).joined(separator: ", ")
    }
}

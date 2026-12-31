//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI
import UniformTypeIdentifiers

/// A photo is sent in an open chat, and its first address is gone before its picture was loaded from there, as after a quick upload.
/// `WITLY_SENT=video`, `gif` or `photos` sends that instead. Start it with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1` for the new look.
final class WitlyMadeUpSentPhotoScreen: WitlyMadeUpScreen {
    override class var name: String {
        "sentPhoto"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSentPhotoView(kind: ProcessInfo.witlySetting("WITLY_SENT").flatMap(WitlyMadeUpSentPhotoView.Kind.init(rawValue:)) ?? .photo))
    }
}

private struct WitlyMadeUpSentPhotoView: View {
    enum Kind: String {
        case photo, video, gif, photos
    }
    
    let kind: Kind
    
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0])
    
    init(kind: Kind) {
        self.kind = kind
    }
    
    var body: some View {
        chat.screen
            .task { await send() }
    }
    
    private func send() async {
        var wasAsked = false
        chat.loadPictures { url in
            switch url.host() {
            case Self.localHost:
                wasAsked = true
                return nil
            case Self.sentHost:
                return Self.picture(url.lastPathComponent == "1" ? 1 : 0)
            default: // The picture of a person.
                return nil
            }
        }
        await chat.waitUntilOpen()
        try? await Task.sleep(for: .seconds(1))
        
        chat.show(item(isSent: false))
        // Only then does the view have the first address.
        while !wasAsked, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
        try? await Task.sleep(for: .seconds(1))
        chat.show(item(isSent: true))
    }
    
    // MARK: - The message
    
    /// The SDK's for what is still being sent.
    private static let localHost = "send-queue.localhost"
    private static let sentHost = "sent.example.com"
    private static let size = CGSize(width: 400, height: 300)
    
    private func item(isSent: Bool) -> RoomTimelineItemProtocol {
        let id = TimelineItemIdentifier.event(uniqueID: .init("sent"), eventOrTransactionID: isSent ? .eventID("$sent") : .transactionID("sent"))
        let sender = TimelineItemSender(id: WitlyMadeUp.me.id, displayName: WitlyMadeUp.me.name)
        let properties = RoomTimelineItemProperties(deliveryStatus: isSent ? .sent : .sending)
        switch kind {
        case .photo, .gif:
            return ImageRoomTimelineItem(id: id, timestamp: .now, isOutgoing: true, isEditable: false, canBeRepliedTo: isSent, sender: sender,
                                         content: image(0, isSent: isSent), properties: properties)
        case .video:
            return VideoRoomTimelineItem(id: id, timestamp: .now, isOutgoing: true, isEditable: false, canBeRepliedTo: isSent, sender: sender,
                                         content: .init(filename: "karaoke.mp4", videoInfo: .mockVideo, thumbnailSource: source(0, isSent: isSent),
                                                        thumbnailInfo: thumbnailInfo, blurhash: blurhash(0)),
                                         properties: properties)
        case .photos:
            let photos = (0...1).map { GalleryItem.image(id: .init(timelineItemID: id, mediaIndex: $0), image($0, isSent: isSent)) }
            return GalleryRoomTimelineItem(id: id, timestamp: .now, isOutgoing: true, isEditable: false, canBeRepliedTo: isSent, sender: sender,
                                           content: .init(body: "karaoke", items: photos), properties: properties)
        }
    }
    
    private func image(_ number: Int, isSent: Bool) -> ImageRoomTimelineItemContent {
        let source = source(number, isSent: isSent)
        let info = ImageInfo(width: UInt64(Self.size.width), height: UInt64(Self.size.height), thumbnailInfo: thumbnailInfo, thumbnailSource: source, blurhash: blurhash(number))
        return .init(filename: "karaoke-\(number)", source: source, imageInfo: info, contentType: kind == .gif ? .gif : .jpeg)
    }
    
    private func source(_ number: Int, isSent: Bool) -> MediaSourceProxy {
        guard let url = URL(string: "mxc://\(isSent ? Self.sentHost : Self.localHost)/\(number)"),
              let source = try? MediaSourceProxy(url: url, mimeType: kind == .gif ? "image/gif" : "image/jpeg") else { fatalError("Not the address of a picture") }
        return source
    }
    
    private var thumbnailInfo: ThumbnailInfo {
        .init(width: UInt64(Self.size.width), height: UInt64(Self.size.height))
    }
    
    /// The stripes are too narrow for it, so blurred they are one colour.
    private func blurhash(_ number: Int) -> String? {
        Self.picture(number).blurHash(numberOfComponents: (3, 3))
    }
    
    /// Stripes in red and blue, or in green and magenta.
    private static func picture(_ number: Int) -> UIImage {
        let colors: [UIColor] = number == 0 ? [.red, .blue] : [.green, .magenta]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let width = size.width / 8
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            for stripe in 0..<8 {
                colors[stripe % 2].setFill()
                context.fill(CGRect(x: CGFloat(stripe) * width, y: 0, width: width, height: size.height))
            }
        }
    }
}
#endif

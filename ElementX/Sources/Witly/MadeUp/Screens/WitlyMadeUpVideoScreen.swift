//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// A video from somebody and one of the user's own, at the end of an open chat. `WITLY_VIDEO` says what came with them.
final class WitlyMadeUpVideoScreen: WitlyMadeUpScreen {
    override static var name: String {
        "chatVideo"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpVideoView(kind: ProcessInfo.witlySetting("WITLY_VIDEO").flatMap(WitlyMadeUpVideoView.Kind.init(rawValue:)) ?? .noSize))
    }
}

private struct WitlyMadeUpVideoView: View {
    /// All but `preview` came without a preview. Those with a small file get their first picture from it.
    enum Kind: String {
        case noSize, size, tall, wide, caption, preview
        /// A small file with and without a picture in it.
        case small, broken
    }
    
    @State private var chat: WitlyMadeUpOpenChat
    
    init(kind: Kind) {
        let chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[2], items: [Self.video(kind, isOutgoing: false), Self.video(kind, isOutgoing: true)])
        chat.loadFiles(Bundle.main.url(forResource: kind == .broken ? "preview_image.jpg" : "landscape_test_video.mov", withExtension: nil))
        _chat = State(initialValue: chat)
    }
    
    var body: some View {
        chat.screen
    }
    
    private static func video(_ kind: Kind, isOutgoing: Bool) -> VideoRoomTimelineItem {
        let sender = isOutgoing ? WitlyMadeUp.me : WitlyMadeUp.kofi
        let id = "\(kind.rawValue)-\(isOutgoing ? "own" : "theirs")"
        let size: (width: UInt64, height: UInt64)? = switch kind {
        case .noSize, .broken: nil
        case .size, .caption: (720, 1280)
        case .tall: (300, 2400)
        case .wide: (2400, 300)
        case .small, .preview: (1280, 720)
        }
        let hasPreview = kind == .preview
        let isSmall = kind == .small || kind == .broken
        return .init(id: .event(uniqueID: .init(id), eventOrTransactionID: .eventID("$\(id)")), timestamp: .now,
                     isOutgoing: isOutgoing, isEditable: false, canBeRepliedTo: true, sender: .init(id: sender.id, displayName: sender.name),
                     content: .init(filename: "karaoke.mov",
                                    caption: kind == .caption ? "the whole thing" : nil,
                                    videoInfo: .init(source: TimelineVideoInfo.mockVideo.source.underlyingSource,
                                                     // Instagram says no length.
                                                     duration: isOutgoing ? 42 : 0, width: size?.width, height: size?.height,
                                                     mimeType: "video/quicktime", fileSize: isSmall ? 1_000_000 : 50_000_000),
                                    thumbnailSource: hasPreview ? .mockVideoThumbnail : nil,
                                    thumbnailInfo: hasPreview ? .mockVideoThumbnail : nil))
    }
}
#endif

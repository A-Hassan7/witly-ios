//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Something shared in Instagram, or a plain photo or video, from both sides at the end of an open chat. `WITLY_REEL` says which.
/// Start it with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1` for the new look.
final class WitlyMadeUpReelsScreen: WitlyMadeUpScreen {
    override static var name: String {
        "reels"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpReelsView(kind: ProcessInfo.witlySetting("WITLY_REEL").flatMap(WitlyMadeUpReelsView.Kind.init(rawValue:)) ?? .video))
    }
}

private struct WitlyMadeUpReelsView: View {
    enum Kind: String {
        /// A Reel with its video, with only a picture in its place, and with a text.
        case video, cover, text
        /// A Reel whose text has a link that somebody typed.
        case link
        case post, story
        /// Not from a post.
        case wide, square, caption
        /// A video whose preview is gone.
        case broken
    }
    
    @State private var chat: WitlyMadeUpOpenChat
    
    init(kind: Kind) {
        let events = [WitlyMadeUp.kofi, WitlyMadeUp.me].compactMap { Self.event(kind, from: $0) }
        let chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[2], items: WitlyMadeUp.rows(of: events, in: .instagram))
        chat.loadPictures(Self.picture)
        _chat = State(initialValue: chat)
    }
    
    var body: some View {
        chat.screen
    }
    
    private static let goneHost = "gone.example.com"
    
    private static func event(_ kind: Kind, from sender: WitlyMadeUp.Person) -> TimelineItemProxy? {
        let size = switch kind {
        case .wide: CGSize(width: 1280, height: 720)
        case .square, .post: CGSize(width: 1080, height: 1080)
        case .caption: CGSize(width: 1200, height: 900)
        default: CGSize(width: 720, height: 1280)
        }
        let link: String? = switch kind {
        case .video, .cover, .text, .link: "https://www.instagram.com/reel/MadeUp/"
        case .post: "https://www.instagram.com/p/MadeUp/"
        case .story: "https://www.instagram.com/stories/made.up/1/"
        case .wide, .square, .caption, .broken: nil
        }
        let words: String? = switch kind {
        case .text: "the whole thing, all six minutes of it, with the guitar part that nobody asked for and a very long bow at the end"
        case .link: "the whole thing, all six minutes of it, with the guitar part that nobody asked for. The words are on https://example.com/song"
        case .caption: "the whole thing"
        default: nil
        }
        // The bridge writes the link below the text.
        let caption = [words, link].compactMap(\.self).joined(separator: "\n\n")
        let html = link.map { "\(words.map { "<p>\($0)</p>" } ?? "")<p><a href=\"\($0)\">\($0)</a></p>" }
        let isVideo = [.video, .text, .link, .wide, .square, .broken].contains(kind)
        return WitlyMadeUp.picture(size, isVideo: isVideo, id: "$\(kind.rawValue)-\(sender.name)", from: sender, caption: caption.isEmpty ? nil : caption, html: html,
                                   link: link, host: kind == .broken ? goneHost : "pictures.example.com", at: .now)
    }
    
    /// A sun over the sea, in the size that the address says.
    private static func picture(_ url: URL) -> UIImage? {
        let sides = url.lastPathComponent.split(separator: "x").compactMap { Double($0) }
        guard url.host() != goneHost, sides.count == 2 else { return nil }
        let size = CGSize(width: sides[0] / 2, height: sides[1] / 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 0.98, green: 0.75, blue: 0.55, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.95, green: 0.4, blue: 0.3, alpha: 1).setFill()
            let sun = min(size.width, size.height) / 2
            context.cgContext.fillEllipse(in: CGRect(x: (size.width - sun) / 2, y: size.height * 0.6 - sun / 2, width: sun, height: sun))
            UIColor(red: 0.2, green: 0.4, blue: 0.55, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: size.height * 0.6, width: size.width, height: size.height * 0.4))
        }
    }
}
#endif

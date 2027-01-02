//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// A Reel, post or story that somebody shared in Instagram. The bridge puts its link into a field of the event, beside the picture or video.
nonisolated struct WitlyInstagramPost: Hashable {
    nonisolated enum Kind: Hashable {
        case reel, post, story
        /// Anything else on Instagram, such as somebody's page.
        case unclear
    }
    
    let link: URL
    /// As the bridge wrote it, with the link. For Witly's suggestions, which read it as before.
    let bridgeCaption: String?
    
    var kind: Kind {
        let path = link.path()
        return if path.contains("/reel/") {
            .reel
        } else if path.contains("/p/") {
            .post
        } else if path.hasPrefix("/stories/") {
            .story
        } else {
            .unclear
        }
    }
    
    /// On the button.
    var word: String {
        switch kind {
        case .reel: UntranslatedL10n.screenWitlyChatReel
        case .post: UntranslatedL10n.screenWitlyChatPost
        case .story: UntranslatedL10n.screenWitlyChatStory
        case .unclear: WitlyPlatformIdentity.instagram.displayName ?? ""
        }
    }
    
    /// From what the bridge wrote beside the message. An edit has it with the new content.
    static func link(json: String?) -> URL? {
        let event = json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: Any]
        let content = event?["content"] as? [String: Any]
        let newContent = content?["m.new_content"] as? [String: Any]
        return ((newContent?["external_url"] ?? content?["external_url"]) as? String).flatMap(allowed)
    }
    
    /// Nil for what isn't a page of Instagram. Anybody can write this field, and "l.instagram.com" leads to any other website.
    static func allowed(_ link: String) -> URL? {
        guard let url = URL(string: link), url.scheme?.lowercased() == "https", ["instagram.com", "www.instagram.com"].contains(url.host()?.lowercased()),
              url.user() == nil, url.password() == nil, url.port == nil else { return nil }
        return url
    }
    
    /// The caption without the line that is only the link. The bridge writes that without what follows the "?".
    static func words(in caption: String, without link: URL) -> String? {
        var lines = caption.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if let index = lines.lastIndex(where: { isSame($0, link) }) {
            lines.remove(at: index)
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
    
    /// The same with its links, for a tap on one that somebody typed. Nil if it has none.
    static func wordsWithLinks(in caption: AttributedString, without link: URL) -> AttributedString? {
        var words = caption
        let lines = words.characters.split(whereSeparator: \.isNewline)
        if let line = lines.last(where: { isSame(String($0).trimmingCharacters(in: .whitespaces), link) }) {
            words.removeSubrange(line.startIndex..<line.endIndex)
        }
        while words.characters.last?.isWhitespace == true {
            words.removeSubrange(words.characters.index(before: words.endIndex)..<words.endIndex)
        }
        return words.runs[\.link].contains { $0.0 != nil } ? words : nil
    }
    
    private static func isSame(_ line: String, _ link: URL) -> Bool {
        func page(_ url: URL) -> String {
            url.path().trimmingCharacters(in: .init(charactersIn: "/"))
        }
        return allowed(line).map { page($0) == page(link) } ?? false
    }
}

/// What a photo and a video have in common here.
nonisolated protocol WitlyInstagramPostContent {
    var caption: String? { get set }
    var formattedCaption: AttributedString? { get set }
    var formattedCaptionHTMLString: String? { get set }
    var witlyPost: WitlyInstagramPost? { get set }
}

nonisolated extension WitlyInstagramPostContent {
    /// With the post that it came with, and without the link that the bridge wrote into the caption.
    /// - Parameters:
    ///   - json: Of the event. Only asked for in a chat from Instagram.
    ///   - hasButton: Without one for the link, it stays in the caption.
    ///   - showsLook: Today's look has no such button.
    func witlyWithPost(json: @autoclosure () -> String?, in platform: WitlyPlatformIdentity, hasButton: Bool,
                       showsLook: Bool = WitlyRedesign.showsLook && WitlyRedesign.showsIdeaCard) -> Self {
        guard showsLook, hasButton, platform == .instagram, let link = WitlyInstagramPost.link(json: json()) else { return self }
        var content = self
        content.witlyPost = .init(link: link, bridgeCaption: caption)
        // The plain caption has signs for bold text and links.
        let text = formattedCaption.map { String($0.characters) } ?? caption
        content.caption = text.flatMap { WitlyInstagramPost.words(in: $0, without: link) }
        content.formattedCaption = formattedCaption.flatMap { WitlyInstagramPost.wordsWithLinks(in: $0, without: link) }
        content.formattedCaptionHTMLString = nil
        return content
    }
}

nonisolated extension ImageRoomTimelineItemContent: WitlyInstagramPostContent { }
nonisolated extension VideoRoomTimelineItemContent: WitlyInstagramPostContent { }

extension RoomTimelineItemFactoryProtocol {
    /// The same for a list of messages that has a button for a post, or none.
    func witlyMaking(postButtons hasButtons: Bool) -> RoomTimelineItemFactoryProtocol {
        guard var factory = self as? RoomTimelineItemFactory else { return self }
        factory.witlyHasPostButtons = hasButtons
        return factory
    }
}

nonisolated extension EventBasedTimelineItemProtocol {
    var witlyPost: WitlyInstagramPost? {
        switch self {
        case let item as ImageRoomTimelineItem: item.content.witlyPost
        case let item as VideoRoomTimelineItem: item.content.witlyPost
        default: nil
        }
    }
}

//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

// swiftlint:disable large_tuple

/// Photos and videos in the new look, and what was shared in Instagram.
struct WitlyReelsTests {
    /// Also for the arguments of a test, which are made outside of the main actor.
    private nonisolated static let reel = "https://www.instagram.com/reel/MadeUp/"
    private static let tall = CGSize(width: 720, height: 1280)
    
    // MARK: - The link
    
    @Test("Only a page of Instagram is opened", arguments: [
        ("https://www.instagram.com/reel/MadeUp/?igsh=1", true),
        ("https://instagram.com/p/MadeUp/", true),
        ("HTTPS://WWW.Instagram.com/p/MadeUp/", true),
        ("http://www.instagram.com/reel/MadeUp/", false),
        ("https://l.instagram.com/?u=https%3A%2F%2Fexample.com", false),
        ("https://instagram.com.example.com/reel/MadeUp/", false),
        ("https://example.com/www.instagram.com/reel/MadeUp/", false),
        ("https://www.instagram.com@example.com/reel/MadeUp/", false),
        ("https://somebody@www.instagram.com/reel/MadeUp/", false),
        ("https://www.instagram.com:8443/reel/MadeUp/", false),
        ("instagram://reel/MadeUp", false),
        ("javascript:alert(1)", false),
        ("", false)
    ])
    func allowedLinks(link: String, isAllowed: Bool) {
        #expect((WitlyInstagramPost.allowed(link) != nil) == isAllowed)
    }
    
    @Test("The link comes from its field, and of an edit from the new content", arguments: [
        (#"{"content":{"external_url":"https://www.instagram.com/p/Old/"}}"#, "https://www.instagram.com/p/Old/"),
        (#"{"content":{"external_url":"https://www.instagram.com/p/Old/","m.new_content":{"external_url":"https://www.instagram.com/p/New/"}}}"#, "https://www.instagram.com/p/New/"),
        (#"{"content":{"body":"https://www.instagram.com/p/Old/"}}"#, nil),
        (#"{"content":{"external_url":7}}"#, nil),
        ("no event", nil),
        (nil, nil)
    ] as [(String?, String?)])
    func field(json: String?, link: String?) {
        #expect(WitlyInstagramPost.link(json: json)?.absoluteString == link)
    }
    
    @Test("The button has the word for what the link leads to", arguments: [
        ("https://www.instagram.com/reel/MadeUp/", "Reel"),
        ("https://www.instagram.com/made.up/reel/MadeUp/", "Reel"),
        ("https://www.instagram.com/p/MadeUp/", "Post"),
        ("https://www.instagram.com/stories/made.up/1/", "Story"),
        ("https://www.instagram.com/made.up/", "Instagram"),
        ("https://www.instagram.com/made.up/?next=/reel/", "Instagram")
    ])
    func word(link: String, word: String) throws {
        #expect(try post(link).word == word)
    }
    
    // MARK: - The caption
    
    @Test("The bridge's link isn't written out, and everything else stays", arguments: [
        ("https://www.instagram.com/reel/MadeUp/", nil),
        ("the whole thing\n\nhttps://www.instagram.com/reel/MadeUp", "the whole thing"),
        ("the whole thing", "the whole thing"),
        // Typed by somebody: within a line, of another post, or the first of two.
        ("look https://www.instagram.com/reel/MadeUp/ wow", "look https://www.instagram.com/reel/MadeUp/ wow"),
        ("https://www.instagram.com/reel/Other/", "https://www.instagram.com/reel/Other/"),
        ("https://www.instagram.com/reel/MadeUp/\nhttps://www.instagram.com/reel/MadeUp/", "https://www.instagram.com/reel/MadeUp/")
    ] as [(String, String?)])
    func words(caption: String, expected: String?) throws {
        let link = try #require(WitlyInstagramPost.allowed("\(Self.reel)?igsh=1"))
        #expect(WitlyInstagramPost.words(in: caption, without: link) == expected)
    }
    
    @Test("The words come from the formatted caption, and Witly's suggestions read the bridge's as before")
    func formattedCaption() throws {
        let caption = "**the whole thing**\n\n\(Self.reel)"
        let item = try video(caption: caption, html: "<p><strong>the whole thing</strong></p><p><a href=\"\(Self.reel)\">\(Self.reel)</a></p>", link: Self.reel)
        #expect(item.content.caption == "the whole thing")
        #expect(item.content.formattedCaption == nil)
        #expect(item.witlyPost?.link.absoluteString == Self.reel)
        #expect(item.body == caption)
    }
    
    @Test("A link that somebody typed stays a link, below the title and the text", arguments: [true, false])
    func typedLink(isFormatted: Bool) throws {
        let caption = "Kofi\n\nthe words are on https://example.com/song and more\n\n\(Self.reel)"
        let html = "<p><strong>Kofi</strong></p><p>the words are on https://example.com/song and more</p><p><a href=\"\(Self.reel)\">\(Self.reel)</a></p>"
        let content = try video(caption: caption, html: isFormatted ? html : nil, link: Self.reel).content
        let formatted = try #require(content.formattedCaption)
        #expect(formatted.runs[\.link].compactMap { $0.0?.absoluteString } == ["https://example.com/song"])
        #expect(String(formatted.characters).hasPrefix("Kofi"))
        #expect(String(formatted.characters).hasSuffix("and more"))
        #expect(content.caption == "Kofi\nthe words are on https://example.com/song and more")
    }
    
    @Test("A list of messages without the button tells the rows")
    func listWithoutButtons() {
        let factory = RoomTimelineItemFactory(userID: WitlyMadeUp.me.id,
                                              attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock),
                                              stateEventStringBuilder: RoomStateEventStringBuilder(userID: WitlyMadeUp.me.id))
        #expect((factory.witlyMaking(postButtons: false) as? RoomTimelineItemFactory)?.witlyHasPostButtons == false)
        #expect((factory.witlyMaking(postButtons: true) as? RoomTimelineItemFactory)?.witlyHasPostButtons == true)
    }
    
    @Test("Without the new look, without a button, in another app or with another link the message is as before", arguments: [
        (false, true, .instagram, Self.reel), (true, false, .instagram, Self.reel), (true, true, .whatsapp, Self.reel),
        (true, true, .instagram, "https://example.com/reel/MadeUp/"), (true, true, .instagram, nil)
    ] as [(Bool, Bool, WitlyPlatformIdentity, String?)])
    func unchanged(showsLook: Bool, hasButton: Bool, platform: WitlyPlatformIdentity, link: String?) throws {
        let plain = try made(isVideo: true, caption: Self.reel, html: nil, link: link) as VideoRoomTimelineItem
        let content = plain.content.witlyWithPost(json: json(link), in: platform, hasButton: hasButton, showsLook: showsLook)
        #expect(content == plain.content)
        #expect(content.caption == Self.reel)
    }
    
    // MARK: - The size
    
    @Test("A picture has its own shape within limits", arguments: [
        (CGSize(width: 720, height: 1280), false, CGSize(width: 180, height: 320)),
        (CGSize(width: 1280, height: 720), false, CGSize(width: 280, height: 158)),
        (CGSize(width: 1080, height: 1080), false, CGSize(width: 280, height: 280)),
        // Cut in the middle.
        (CGSize(width: 300, height: 2400), false, CGSize(width: 120, height: 320)),
        (CGSize(width: 300, height: 2400), true, CGSize(width: 180, height: 320)),
        (CGSize(width: 2400, height: 300), false, CGSize(width: 280, height: 100)),
        (nil, false, CGSize(width: 200, height: 200)),
        (.zero, true, CGSize(width: 200, height: 200))
    ] as [(CGSize?, Bool, CGSize)])
    func size(shape: CGSize?, isInBubble: Bool, expected: CGSize) {
        #expect(WitlyPictureSize(shape: shape, isInBubble: isInBubble).fitting(width: 320) == expected)
        #expect(WitlyPictureSize(shape: shape, isInBubble: isInBubble).fitting(width: nil) == expected)
    }
    
    @Test("On a narrow screen it is as wide as there is room")
    func narrowScreen() {
        let wide = WitlyPictureSize(shape: CGSize(width: 1280, height: 720), isInBubble: false)
        #expect(wide.fitting(width: 236) == CGSize(width: 236, height: 133))
    }
    
    @Test("A small photo isn't made larger than it needs to be")
    func smallPhoto() {
        #expect(WitlyPictureSize(shape: CGSize(width: 150, height: 150), longestSide: 150, isInBubble: false).fitting(width: 320) == CGSize(width: 150, height: 150))
        #expect(WitlyPictureSize(shape: CGSize(width: 40, height: 40), longestSide: 40, isInBubble: false).fitting(width: 320) == CGSize(width: 120, height: 120))
    }
    
    @Test("A video has its own shape, and not that of a small preview")
    func smallPreview() throws {
        let source = try MediaSourceProxy(url: #require(URL(string: "mxc://example.com/video")), mimeType: "video/mp4")
        let video = VideoRoomTimelineItem(id: .randomEvent, timestamp: .mock, isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: "@kofi:example.com"),
                                          content: .init(filename: "karaoke.mp4",
                                                         videoInfo: .init(source: source.underlyingSource, duration: 0, width: 720, height: 1280, mimeType: "video/mp4", fileSize: nil),
                                                         thumbnailSource: source, thumbnailInfo: .init(width: 64, height: 64)))
        let picture = try #require(WitlyPicture(video, isScanned: false, showsLook: true))
        #expect(picture.size.fitting(width: 320) == CGSize(width: 180, height: 320))
    }
    
    @Test("The bubble is as wide as the picture, however long the words are", arguments: ["ok", String(repeating: "the whole thing ", count: 20)])
    func bubbleWidth(words: String) {
        let size = WitlyPictureSize(shape: Self.tall, isInBubble: true)
        let controller = UIHostingController(rootView: WitlyChatPictureLayout(size: size) {
            Color.red
            Text(words).lineLimit(2)
        })
        let fitting = controller.sizeThatFits(in: CGSize(width: 320, height: 2000))
        #expect(fitting.width == 180)
        #expect(fitting.height > 320)
        #expect(fitting.height < 400)
    }
    
    // MARK: - What it is
    
    @Test("Only a picture in place of a Reel's video opens Instagram with a tap anywhere", arguments: [
        (false, "https://www.instagram.com/reel/MadeUp/", true),
        (true, "https://www.instagram.com/reel/MadeUp/", false),
        (false, "https://www.instagram.com/p/MadeUp/", false),
        (false, "https://www.instagram.com/stories/made.up/1/", false),
        (false, nil, false)
    ] as [(Bool, String?, Bool)])
    func cover(isVideo: Bool, link: String?, isCover: Bool) throws {
        let item: EventBasedTimelineItemProtocol = try isVideo ? video(link: link) : photo(link: link)
        #expect(try #require(WitlyPicture(item, isScanned: false, showsLook: true)).isCover == isCover)
    }
    
    @Test("Words make a bubble, and today's look and a server that checks files keep Element's view")
    func bubble() throws {
        let plain = try video(caption: Self.reel, link: Self.reel)
        let withWords = try video(caption: "the whole thing\n\n\(Self.reel)", link: Self.reel)
        #expect(try #require(WitlyPicture(plain, isScanned: false, showsLook: true)).isInBubble == false)
        #expect(try #require(WitlyPicture(withWords, isScanned: false, showsLook: true)).isInBubble)
        #expect(WitlyPicture(plain, isScanned: false, showsLook: false) == nil)
        #expect(WitlyPicture(plain, isScanned: true, showsLook: true) == nil)
        #expect(WitlyPicture(TextRoomTimelineItem(id: .randomEvent, timestamp: .mock, isOutgoing: false, isEditable: false, canBeRepliedTo: true,
                                                  sender: .init(id: "@kofi:example.com"), content: .init(body: "ok")), isScanned: false, showsLook: true) == nil)
    }
    
    // MARK: - VoiceOver
    
    @Test("VoiceOver says what it is, who it is from and when", arguments: [
        ("https://www.instagram.com/reel/MadeUp/", true, "Reel from Kofi", "Your Reel"),
        ("https://www.instagram.com/p/MadeUp/", false, "Post from Kofi", "Your post"),
        ("https://www.instagram.com/stories/made.up/1/", false, "Story from Kofi", "Your story"),
        ("https://www.instagram.com/made.up/", false, "Photo from Kofi", "Your photo"),
        ("https://www.instagram.com/made.up/", true, "Video from Kofi", "Your video")
    ])
    func spoken(link: String, isVideo: Bool, theirs: String, own: String) throws {
        for (sender, start) in [(WitlyMadeUp.kofi, theirs), (WitlyMadeUp.me, own)] {
            let item: EventBasedTimelineItemProtocol = try isVideo ? video(link: link, from: sender) : photo(link: link, from: sender)
            #expect(try post(link).spoken(for: item) == "\(start), \(Date.mock.formattedTime())")
        }
    }
    
    @Test("The text that came with it is read after the time")
    func spokenText() throws {
        let item = try video(caption: "the whole thing\n\n\(Self.reel)", link: Self.reel)
        #expect(try post(Self.reel).spoken(for: item) == "Reel from Kofi, \(Date.mock.formattedTime()), the whole thing")
    }
    
    // MARK: - Helpers
    
    private func post(_ link: String) throws -> WitlyInstagramPost {
        try .init(link: #require(WitlyInstagramPost.allowed(link)), bridgeCaption: nil)
    }
    
    private func video(caption: String? = nil, html: String? = nil, link: String?, from sender: WitlyMadeUp.Person = WitlyMadeUp.kofi) throws -> VideoRoomTimelineItem {
        let item = try made(isVideo: true, caption: caption, html: html, link: link, from: sender) as VideoRoomTimelineItem
        return .init(id: item.id, timestamp: item.timestamp, isOutgoing: item.isOutgoing, isEditable: item.isEditable, canBeRepliedTo: item.canBeRepliedTo, sender: item.sender,
                     content: item.content.witlyWithPost(json: json(link), in: .instagram, hasButton: true, showsLook: true))
    }
    
    private func photo(link: String?, from sender: WitlyMadeUp.Person = WitlyMadeUp.kofi) throws -> ImageRoomTimelineItem {
        let item = try made(isVideo: false, caption: nil, html: nil, link: link, from: sender) as ImageRoomTimelineItem
        return .init(id: item.id, timestamp: item.timestamp, isOutgoing: item.isOutgoing, isEditable: item.isEditable, canBeRepliedTo: item.canBeRepliedTo, sender: item.sender,
                     content: item.content.witlyWithPost(json: json(link), in: .instagram, hasButton: true, showsLook: true))
    }
    
    /// As the app makes it from an event, with today's look.
    private func made<Item>(isVideo: Bool, caption: String?, html: String?, link: String?, from sender: WitlyMadeUp.Person = WitlyMadeUp.kofi) throws -> Item {
        let event = try #require(WitlyMadeUp.picture(Self.tall, isVideo: isVideo, id: "$reel", from: sender, caption: caption, html: html, link: link))
        return try #require(WitlyMadeUp.rows(of: [event], in: .instagram).first as? Item)
    }
    
    private func json(_ link: String?) -> String? {
        link.map { #"{"content":{"external_url":"\#($0)"}}"# }
    }
}

// swiftlint:enable large_tuple

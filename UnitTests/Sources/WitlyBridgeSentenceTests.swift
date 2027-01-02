//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// The sentences are word for word those in the source of the bridges: mautrix-whatsapp 26.09 and 26.11, the Instagram bridge 26.11 and
/// 26.12, mautrix-slack 26.11, mautrix-go 0.33, and our own builds of WhatsApp and Slack 26.12.
struct WitlyBridgeSentenceTests {
    private static let photo = "Failed to bridge photo, please view it on the WhatsApp app"
    private static let retry = "Failed to bridge media after re-requesting it from your phone: "
    
    private let priya = WitlyMadeUp.priyaOnWhatsApp
    private let kofi = WitlyMadeUp.Person(name: "Kofi", id: "@instagram_1001:example.com")
    private let leila = WitlyMadeUp.Person(name: "Leila", id: "@slack_t1-u1:example.com")
    
    // MARK: - Old and new
    
    @Test("A sentence of WhatsApp's bridge shows exactly what its kind shows", arguments: [
        ("Failed to bridge photo, please view it on the WhatsApp app", "media_failed.photo", "failed"),
        ("Failed to bridge video attachment, please view it on the WhatsApp app", "media_failed.video", "failed"),
        ("Failed to bridge video message, please view it on the WhatsApp app", "media_failed.video", "failed"),
        ("Failed to bridge voice message, please view it on the WhatsApp app", "media_failed.voice", "failed"),
        ("Failed to bridge audio attachment, please view it on the WhatsApp app", "media_failed.audio", "failed"),
        ("Failed to bridge sticker sound, please view it on the WhatsApp app", "media_failed.audio", "failed"),
        ("Failed to bridge sticker, please view it on the WhatsApp app", "media_failed.sticker", "failed"),
        ("Failed to bridge file attachment, please view it on the WhatsApp app", "media_failed.file", "failed"),
        ("Old photo. Media will be requested from your phone automatically soon.", "media_failed.photo", "waiting_for_phone"),
        ("Old voice message. Media will be requested from your phone automatically overnight.", "media_failed.voice", "waiting_for_phone"),
        ("Old photo. Media will be requested from your phone automatically, one after the other.", "media_failed.photo", "waiting_for_phone"),
        ("Old video attachment. Requesting old media is not enabled on this bridge.", "media_failed.video", "failed"),
        ("Failed to bridge media after re-requesting it from your phone: media no longer available on phone", "media_failed.file", "not_on_phone"),
        ("Failed to bridge media after re-requesting it from your phone: phone sent error response: NOT_FOUND", "media_failed.file", "not_on_phone"),
        ("Failed to bridge media after re-requesting it from your phone: failed to decrypt notification", "media_failed.file", "failed"),
        ("Failed to reupload vcard", "media_failed.file", "failed"),
        ("Decrypting message from WhatsApp failed, waiting for sender to re-send... (learn more)", "waiting", ""),
        ("Decrypting message from WhatsApp failed, waiting for sender to re-send... ([learn more](https://faq.whatsapp.com/general))", "waiting", ""),
        ("You received a view once message. For added privacy, you can only open it on the WhatsApp app.", "view_once", ""),
        ("You sent a view once message from another device.", "view_once", ""),
        ("You received a one-time passcode. For added security, you can only see it on your primary device for WhatsApp. Learn more", "passcode", ""),
        ("This message is in a restricted chat, which WhatsApp only shows on your phone. (learn more)", "restricted", ""),
        ("This Meta AI message can only be viewed in WhatsApp on your phone.", "restricted", ""),
        ("Unknown message type, please view it on the WhatsApp app", "unsupported", ""),
        ("Contact array messages are not yet supported", "unsupported", ""),
        ("Failed to parse event message", "unsupported", ""),
        ("Failed to decrypt comment", "unsupported", ""),
        ("Started sharing live location\n\nUse the WhatsApp app to see the location.", "live_location", ""),
        ("An error occurred while processing an incoming message", "error", "")
    ])
    func whatsApp(text: String, kind: String, reason: String) throws {
        try expectSame(text, kind, reason, from: priya, in: .whatsapp)
        try expectSame(text, kind, reason, from: WitlyMadeUp.me, in: .whatsapp)
    }
    
    @Test("So does one of Slack's", arguments: [
        ("Too large file (300 MB)", "media_failed.file", "too_large"),
        ("Failed to transfer file", "media_failed.file", "failed"),
        ("Failed to download file from Slack", "media_failed.file", "failed"),
        ("Failed to fetch Slack Connect file", "media_failed.file", "failed"),
        ("File URL not found", "media_failed.file", "failed"),
        ("Failed to rename temp file", "media_failed.file", "failed"),
        ("Failed to bridge image", "media_failed.photo", "failed"),
        ("Failed to convert voice message", "media_failed.voice", "failed"),
        ("Failed to convert voice message: unsupported mime type", "media_failed.voice", "failed"),
        ("Unsupported external file", "unsupported", ""),
        ("Failed to convert Slack message blocks", "unsupported", ""),
        ("A huddle started\n\nJoin via the Slack app: https://app.slack.com/client/T0/C0", "huddle", "")
    ])
    func slack(text: String, kind: String, reason: String) throws {
        try expectSame(text, kind, reason, from: leila, in: .slack)
        try expectSame(text, kind, reason, from: WitlyMadeUp.me, in: .slack)
    }
    
    @Test("And one of Instagram's", arguments: [
        ("Too large attachment", "media_failed.file", "too_large"),
        ("Failed to transfer attachment", "media_failed.file", "failed"),
        ("This photo can only be viewed once. Use the Instagram app to view.", "view_once", ""),
        ("This video can only be replayed once. Use the Instagram app to view.", "view_once", ""),
        ("Unsupported message. Use the Instagram app to view.", "unsupported", ""),
        ("Unrecognized voice message attachment message. Use the Instagram app to view.", "unsupported", ""),
        ("Unrecognized image attachment type", "unsupported", "")
    ])
    func instagram(text: String, kind: String, reason: String) throws {
        try expectSame(text, kind, reason, from: kofi, in: .instagram)
        try expectSame(text, kind, reason, from: WitlyMadeUp.me, in: .instagram)
    }
    
    @Test("What somebody did is the same small line", arguments: [
        ("Pinned a message", "Priya pinned a message in WhatsApp"),
        ("Unpinned a message", "Priya unpinned a message in WhatsApp"),
        ("Kept a message", "Priya kept a message"),
        ("Unkept a message", "Priya stopped keeping a message"),
        ("Your security code with Priya changed.", "Priya’s WhatsApp security code changed"),
        ("Your security code with Priya (device #3) changed.", "Priya’s WhatsApp security code changed"),
        ("Mentioned this chat in a status", "Priya mentioned this chat in a status"),
        ("Priya sent message history to Kofi (3 messages), starting Jan 2, 2026 at 3:04 PM.", "A new member can see earlier messages"),
        ("Priya sent message history.", "A new member can see earlier messages")
    ])
    func line(text: String, line: String) throws {
        let row = try #require(WitlyMadeUp.rows(of: [WitlyMadeUp.sentence(text, id: "$1", from: priya)]).first as? StateRoomTimelineItem)
        #expect(row.body == line)
    }
    
    @Test("A security code of somebody without a name is anybody's")
    func securityCodeWithoutName() throws {
        let somebody = WitlyMadeUp.Person(name: "", id: "@whatsapp_lid-1001:example.com")
        let row = try #require(WitlyMadeUp.rows(of: [WitlyMadeUp.sentence("Your security code with 1001 changed.", id: "$1", from: somebody)]).first as? StateRoomTimelineItem)
        #expect(row.body == "A WhatsApp security code changed")
    }
    
    @Test("A call is the same bubble as its kind, without a second line", arguments: [
        "Incoming call. Use the WhatsApp app to answer.", "Incoming voice call. Use the WhatsApp app to answer.", "Incoming video call. Use the WhatsApp app to answer."
    ])
    func call(text: String) throws {
        let notice = try #require(row(WitlyMadeUp.call(text, id: "$1", from: priya))?.content.witlyNotice)
        #expect(notice.kind == .call)
        #expect(notice.title == "WhatsApp call")
        #expect(notice.secondLine == nil)
        #expect(notice.caption == nil)
    }
    
    @Test("Who writes the same as the line about a call keeps their message")
    func typedCall() {
        let words = "Incoming call. Use the WhatsApp app to answer."
        let typed = [WitlyMadeUp.call(words, id: "$1", from: priya, isMarked: false), WitlyMadeUp.call(words, id: "$2", from: WitlyMadeUp.me),
                     WitlyMadeUp.call(words, id: "$3", from: leila), WitlyMadeUp.call("Incoming or not, call. Use the WhatsApp app to answer.", id: "$4", from: priya)]
        #expect(WitlyMadeUp.rows(of: typed).compactMap { $0 as? TextRoomTimelineItem }.count == 4)
    }
    
    @Test("The timer is read from what stands beside the sentence", arguments: [
        ("Set the disappearing message timer to 7 days", 604_800_000, "Priya set disappearing messages to 7 days"),
        ("Automatically enabled disappearing message timer (1 day) because incoming message is disappearing", 86_400_000,
         "Priya set disappearing messages to 24 hours"),
        ("Turned off disappearing messages", 0, "Priya turned off disappearing messages"),
        ("Automatically turned off disappearing messages because incoming message is not disappearing", 0, "Priya turned off disappearing messages")
    ])
    func timer(text: String, milliseconds: Int, line: String) throws {
        let action: [String: Any] = ["type": "disappearing_timer", "timer": milliseconds]
        let row = try #require(WitlyMadeUp.rows(of: [WitlyMadeUp.sentence(text, id: "$1", from: priya, extra: ["com.beeper.action_message": action])]).first as? StateRoomTimelineItem)
        #expect(row.body == line)
        let bare = try #require(WitlyMadeUp.rows(of: [WitlyMadeUp.sentence(text, id: "$1", from: priya)]).first as? StateRoomTimelineItem)
        #expect(bare.body == "Disappearing messages changed")
    }
    
    @Test("A huddle that ended is a line, and an album has no row")
    func huddleAndAlbum() throws {
        let huddle = try #require(WitlyMadeUp.rows(of: [WitlyMadeUp.sentence("Huddle ended", id: "$1", from: leila)], in: .slack).first as? StateRoomTimelineItem)
        #expect(huddle.body == "Huddle ended")
        for album in ["Sent an album:", "Sent an album with 1 image:", "Sent an album with 2 images and 1 video:"] {
            #expect(WitlyMadeUp.rows(of: [WitlyMadeUp.sentence(album, id: "$1", from: priya)]).isEmpty)
        }
    }
    
    @Test("What a person wrote with it stays, and is all that can be copied")
    func caption() throws {
        for text in [Self.photo, "Old photo. Media will be requested from your phone automatically soon.", Self.retry + "media no longer available on phone"] {
            let row = try #require(row(WitlyMadeUp.sentence(text + "\n\nour dog\n\nand yours", id: "$1", from: priya)))
            #expect(row.body == "our dog\n\nand yours")
            #expect(row.content.witlyNotice?.caption == "our dog\n\nand yours")
            #expect(row.isCopyable)
            #expect(!row.isForwardable)
        }
        let location = "Started sharing live location: on my way\n\nUse the WhatsApp app to see the location."
        #expect(row(WitlyMadeUp.sentence(location, id: "$1", from: priya))?.body == "on my way")
    }
    
    @Test("So does what a person wrote with a file in Slack, which comes in the same message", arguments: [
        ("Too large file (300 MB)", "File didn’t load"),
        ("Failed to transfer file", "File didn’t load"),
        ("Failed to download file from Slack", "File didn’t load"),
        ("Failed to fetch Slack Connect file", "File didn’t load"),
        ("File URL not found", "File didn’t load"),
        ("Failed to rename temp file", "File didn’t load"),
        ("Failed to bridge image", "Photo didn’t load"),
        ("Failed to convert voice message", "Voice message didn’t load"),
        ("Failed to convert voice message: unsupported mime type", "Voice message didn’t load")
    ])
    func slackCaption(text: String, title: String) throws {
        let row = try #require(row(WitlyMadeUp.sentence(text + "\n\nhere is the contract\n\nplease sign", id: "$1", from: leila)))
        #expect(row.body == "here is the contract\n\nplease sign")
        #expect(row.content.witlyNotice?.caption == "here is the contract\n\nplease sign")
        #expect(row.content.witlyNotice?.title == title)
        #expect(row.isCopyable)
    }
    
    @Test("And with a file from elsewhere")
    func slackExternalCaption() throws {
        let row = try #require(row(WitlyMadeUp.sentence("Unsupported external file\n\nhere is the contract", id: "$1", from: leila)))
        #expect(row.body == "here is the contract")
        #expect(row.content.witlyNotice?.kind == .unsupported)
    }
    
    @Test("What was forwarded in WhatsApp has a mark before the sentence, which doesn't show", arguments: ["↷ Forwarded\n", "↷ Forwarded\n\n"])
    func forwarded(mark: String) throws {
        let photo = try #require(row(WitlyMadeUp.sentence(mark + Self.photo, id: "$1", from: priya)))
        #expect(photo.body.isEmpty)
        #expect(photo.content.witlyNotice?.kind == .mediaFailed(.photo))
        let captioned = try #require(row(WitlyMadeUp.sentence(mark + Self.photo + "\n\nour dog", id: "$1", from: priya)))
        #expect(captioned.body == "our dog")
        #expect(captioned.content.witlyNotice?.kind == .mediaFailed(.photo))
        #expect(WitlyMadeUp.rows(of: [WitlyMadeUp.sentence(mark + "Sent an album with 2 images:", id: "$1", from: priya)]).isEmpty)
        
        let typed = try #require(row(WitlyMadeUp.sentence(mark + "Your table is booked", id: "$1", from: priya)))
        #expect(typed.content.witlyNotice == nil, "Only before a sentence of the bridge's")
        let slack = try #require(row(WitlyMadeUp.sentence(mark + "Failed to transfer file", id: "$1", from: leila)))
        #expect(slack.content.witlyNotice == nil)
    }
    
    @Test("When the phone didn't have it either, the first message still says what it was")
    func mediumOfOriginal() throws {
        let event = WitlyMadeUp.sentence(Self.retry + "media no longer available on phone", id: "$1", from: priya,
                                         original: ["fi.mau.whatsapp.failed_media": ["type_description": "photo"]])
        let notice = try #require(row(event)?.content.witlyNotice)
        #expect(notice.title == "Photo didn’t load")
        #expect(notice.secondLine == "It’s no longer on your phone.")
    }
    
    // MARK: - What people write
    
    @Test("A person who writes the same words keeps their message", arguments: [
        "Failed to bridge photo, please view it on the WhatsApp app", "Pinned a message", "Huddle ended", "Sent an album:", "Too large attachment"
    ])
    func typed(text: String) throws {
        for sender in [priya, WitlyMadeUp.me] {
            let row = try #require(WitlyMadeUp.rows(of: [WitlyMadeUp.text(text, id: "$1", from: sender)]).first as? TextRoomTimelineItem)
            #expect(row.body == text)
        }
    }
    
    @Test("A notice of the user's own without the bridge's mark stays as it is")
    func withoutMark() throws {
        let row = try #require(row(WitlyMadeUp.sentence(Self.photo, id: "$1", from: WitlyMadeUp.me, isMarked: false)))
        #expect(row.body == Self.photo)
        #expect(row.content.witlyNotice == nil)
    }
    
    @Test("A notice from anybody but the user's own bridges stays as it is", arguments: [
        "@tess:example.com", "@whatsapp_1:elsewhere.com", "@whatsappbot:elsewhere.com"
    ])
    func stranger(sender: String) throws {
        let row = try #require(row(WitlyMadeUp.sentence(Self.photo, id: "$1", from: .init(name: "Tess", id: sender))))
        #expect(row.body == Self.photo)
        #expect(row.content.witlyNotice == nil)
    }
    
    @Test("Only the whole sentence counts, and only from the app that writes it", arguments: [
        "He said: Failed to bridge photo, please view it on the WhatsApp app",
        "Failed to bridge photo, please view it on the WhatsApp app please",
        "Failed to bridge photo, please view it on the WhatsApp app\nour dog",
        "Failed to transfer file", "Your table is booked for Friday", ""
    ])
    func otherNotice(text: String) throws {
        let row = try #require(row(WitlyMadeUp.sentence(text, id: "$1", from: priya)))
        #expect(row.body == text, "The words of a business in WhatsApp can come as a notice too")
        #expect(row.content.witlyNotice == nil)
    }
    
    // MARK: - From the bridge's bot
    
    @Test("A sentence of the bot that Witly doesn't know is something new, and its words never show")
    func unknownSentenceOfBot() throws {
        for text in ["Something the app has no words for", ""] {
            let row = try #require(row(WitlyMadeUp.sentence(text, id: "$1", from: WitlyMadeUp.whatsAppBot)))
            let notice = try #require(row.content.witlyNotice)
            #expect(notice.title == "Something new in WhatsApp")
            #expect(notice.secondLine == "See it in WhatsApp.")
            #expect(row.body.isEmpty)
        }
        let instagram = WitlyMadeUp.Person(name: "Instagram bridge bot", id: "@instagrambot:\(WitlyMadeUp.me.id.split(separator: ":")[1])")
        #expect(row(WitlyMadeUp.sentence("Something else", id: "$1", from: instagram))?.content.witlyNotice?.title == "Something new in Instagram")
    }
    
    @Test("The words of a business that the bot passed on stay, without who")
    func businessThroughBot() throws {
        let words = "Your table is booked for Friday"
        let row = try #require(row(WitlyMadeUp.sentence(words, id: "$1", from: WitlyMadeUp.whatsAppBot, extra: ["fi.mau.whatsapp.business_message_type": "template"])))
        #expect(row.body == words)
        #expect(row.content.witlyNotice == nil)
        #expect(row.sender.witlyIsBot)
    }
    
    @Test("One that it knows stands for what a person sent or did, without who")
    func knownSentenceOfBot() throws {
        let photo = try #require(row(WitlyMadeUp.sentence(Self.photo, id: "$1", from: WitlyMadeUp.whatsAppBot)))
        #expect(photo.content.witlyNotice?.title == "Photo didn’t load")
        let pin = WitlyMadeUp.rows(of: [WitlyMadeUp.sentence("Pinned a message", id: "$1", from: WitlyMadeUp.whatsAppBot)]).first
        #expect((pin as? StateRoomTimelineItem)?.body == "A message was pinned in WhatsApp")
    }
    
    @Test("Only the bot's rows are without a name and a picture, never a person's")
    func rowsOfBot() {
        func isOfBot(_ sender: WitlyMadeUp.Person) -> [Bool] {
            WitlyMadeUp.rows(of: [WitlyMadeUp.text("Hello", id: "$1", from: sender), WitlyMadeUp.sentence(Self.photo, id: "$2", from: sender)])
                .compactMap { ($0 as? EventBasedTimelineItemProtocol)?.sender.witlyIsBot }
        }
        #expect(isOfBot(WitlyMadeUp.whatsAppBot) == [true, true])
        #expect(isOfBot(priya) == [false, false])
        #expect(isOfBot(.init(name: "WhatsApp bridge bot", id: "@whatsappbot:elsewhere.com")) == [false, false])
    }
    
    @Test("What the bot wrote as a message may be a person's, so its words stay")
    func messageOfBot() {
        let row = WitlyMadeUp.rows(of: [WitlyMadeUp.text("Hello", id: "$1", from: WitlyMadeUp.whatsAppBot)]).first
        #expect((row as? TextRoomTimelineItem)?.body == "Hello")
    }
    
    // MARK: - Elsewhere
    
    @Test("A quote and a found message have the short text")
    func quote() {
        let factory = makeFactory()
        func quoted(_ message: MessageType, from sender: WitlyMadeUp.Person) -> String? {
            guard case .text(let content) = factory.buildMessageTimelineItemContent(messageType: message, senderID: sender.id, senderDisplayName: sender.name) else { return nil }
            return content.body
        }
        #expect(quoted(.notice(content: .init(body: Self.photo, formatted: nil)), from: priya) == "Photo")
        #expect(quoted(.notice(content: .init(body: Self.photo, formatted: nil)), from: WitlyMadeUp.me) == "Photo")
        #expect(quoted(.notice(content: .init(body: "Sent an album:", formatted: nil)), from: priya) == "Album")
        #expect(quoted(.text(content: .init(body: "Incoming voice call. Use the WhatsApp app to answer.", formatted: nil)), from: priya) == "WhatsApp call")
        #expect(quoted(.text(content: .init(body: Self.photo, formatted: nil)), from: priya) == Self.photo)
    }
    
    @Test("A quote of media that the phone didn't have any more says what it was once the chat has shown it")
    func quotedMissingMedia() {
        let id = "$\(UUID().uuidString)"
        let words = Self.retry + "media no longer available on phone"
        #expect(WitlyMissingMedia.medium(ofEvent: id) == nil)
        _ = WitlyMadeUp.rows(of: [WitlyMadeUp.sentence(words, id: id, from: priya,
                                                       original: ["fi.mau.whatsapp.failed_media": ["type_description": "voice message"]])])
        #expect(WitlyMissingMedia.medium(ofEvent: id) == .voice)
        let notice = WitlyNotice(.notice(content: .init(body: words, formatted: nil)), from: priya.id, ownUserID: WitlyMadeUp.me.id, roomPlatform: .whatsapp, medium: .voice)
        #expect(notice?.shortText(by: "Priya") == "Voice message")
    }
    
    @Test("The quote in the row of an answer says it too, and is a file until then")
    func quoteInAnAnswer() {
        let id = "$\(UUID().uuidString)"
        let event = WitlyMadeUp.sentence(Self.retry + "media no longer available on phone", id: id, from: priya,
                                         original: ["fi.mau.whatsapp.failed_media": ["type_description": "voice message"]])
        guard case .event(let quoted) = event else { return }
        let details = InReplyToDetailsSDKMock()
        details.eventIdReturnValue = id
        details.eventReturnValue = .ready(content: quoted.content, sender: priya.id, senderProfile: .pending, timestamp: 1,
                                          eventOrTransactionId: .eventId(eventId: id))
        let factory = makeFactory()
        func quote() -> String? {
            guard case .loaded(_, _, .message(.text(let content))) = factory.buildTimelineItemReply(details).details else { return nil }
            return content.body
        }
        #expect(quote() == "File")
        _ = WitlyMadeUp.rows(of: [event])
        #expect(quote() == "Voice message")
    }
    
    @Test("The inbox gets no answer at first, and then what the phone has of the chat", arguments: [
        ("photo", "photo"), ("video message", "video"), ("voice message", "voice"), ("audio attachment", "audio"), ("sticker", "sticker"),
        ("file attachment", "file")
    ])
    func lastMissingMedia(name: String, medium: String) async throws {
        let lookup = WitlyMissingMediaLookup(atOnce: 2, atMost: 40)
        let (room, last, timeline) = makeChat("!1", missing: name)
        let found = deferFulfillment(lookup.found) { $0 == "!1" }
        #expect(lookup.medium(ofLast: last, from: priya.id, at: 1, in: room) == nil)
        try await found.fulfill()
        for _ in 0..<2 {
            #expect(lookup.medium(ofLast: last, from: priya.id, at: 1, in: room)?.rawValue == medium)
        }
        #expect(timeline.addListenerListenerCallsCount == 1)
    }
    
    @Test("A chat that never answers holds up nothing but its own place, and no more than the limit are looked into")
    func lookupThatHangs() async throws {
        let lookup = WitlyMissingMediaLookup(atOnce: 2, atMost: 3)
        let (stuck, last, _) = makeChat("!stuck", missing: "photo")
        let (never, release) = AsyncStream<Void>.makeStream()
        stuck.timelineClosure = {
            for await _ in never { }
            throw CancellationError()
        }
        #expect(lookup.medium(ofLast: last, from: priya.id, at: 10, in: stuck) == nil)
        
        let chats = (1...3).map { makeChat("!\($0)", missing: "photo") }
        let found = deferFulfillment(lookup.found) { $0 == "!2" }
        for (index, (room, last, _)) in chats.enumerated() {
            #expect(lookup.medium(ofLast: last, from: priya.id, at: UInt64(index), in: room) == nil)
        }
        try await found.fulfill()
        #expect(lookup.medium(ofLast: chats[0].1, from: priya.id, at: 0, in: chats[0].0) == .photo)
        #expect(lookup.medium(ofLast: chats[2].1, from: priya.id, at: 2, in: chats[2].0) == nil)
        #expect(chats[2].2.addListenerListenerCallsCount == 0)
        release.finish()
    }
    
    @Test("Two chats are looked into at a time, and the next one once one of them has answered")
    func lookupTwoAtATime() async throws {
        let lookup = WitlyMissingMediaLookup(atOnce: 2, atMost: 40)
        let (started, start) = AsyncStream<Void>.makeStream()
        var releases = [AsyncStream<Void>.Continuation]()
        for index in 1...2 {
            let (stuck, last, _) = makeChat("!stuck\(index)", missing: "photo")
            let (answer, release) = AsyncStream<Void>.makeStream()
            releases.append(release)
            stuck.timelineClosure = {
                start.yield()
                for await _ in answer { }
                throw CancellationError()
            }
            #expect(lookup.medium(ofLast: last, from: priya.id, at: UInt64(index), in: stuck) == nil)
        }
        let (next, last, _) = makeChat("!next", missing: "photo")
        let found = deferFulfillment(lookup.found) { $0 == "!next" }
        #expect(lookup.medium(ofLast: last, from: priya.id, at: 3, in: next) == nil)
        
        var both = started.makeAsyncIterator()
        _ = await both.next()
        _ = await both.next()
        // Time for the third, if nothing held it back.
        try await Task.sleep(for: .milliseconds(200))
        #expect(next.timelineCallsCount == 0)
        
        releases[0].finish()
        try await found.fulfill()
        #expect(next.timelineCallsCount == 1)
        releases[1].finish()
    }
    
    @Test("Old chats leave the places that are kept for what fails after the launch")
    func lookupKeepsPlacesForNew() async throws {
        let lookup = WitlyMissingMediaLookup(atOnce: 2, atMost: 2, keptForNew: 1, start: 100)
        let old = (1...3).map { makeChat("!old\($0)", missing: "photo") }
        for (index, (room, last, _)) in old.enumerated() {
            #expect(lookup.medium(ofLast: last, from: priya.id, at: UInt64(index), in: room) == nil)
        }
        let (new, last, _) = makeChat("!new", missing: "video message")
        let found = deferFulfillment(lookup.found) { $0 == "!new" }
        #expect(lookup.medium(ofLast: last, from: priya.id, at: 100, in: new) == nil)
        try await found.fulfill()
        #expect(lookup.medium(ofLast: last, from: priya.id, at: 100, in: new) == .video)
        
        let (late, lateLast, _) = makeChat("!late", missing: "photo")
        #expect(lookup.medium(ofLast: lateLast, from: priya.id, at: 101, in: late) == nil)
        #expect(old[2].0.timelineCallsCount == 0)
        #expect(late.timelineCallsCount == 0)
    }
    
    @Test("A row that got no answer takes it from its chat once that was open")
    func lastMissingMediaOfOpenChat() async throws {
        let lookup = WitlyMissingMediaLookup.shared
        // Not used before, also if the test runs again.
        let date = Date(timeIntervalSince1970: TimeInterval(Int.random(in: 1...1_000_000_000)))
        let timestamp = UInt64(date.timeIntervalSince1970) * 1000
        let roomID = "!open\(timestamp)"
        let event = WitlyMadeUp.sentence(Self.retry + "media no longer available on phone", id: "$open\(timestamp)", from: priya,
                                         original: ["fi.mau.whatsapp.failed_media": ["type_description": "photo"]], at: date)
        guard case .event(let last) = event else { return }
        let (room, _) = makeRoom(roomID, [])
        #expect(lookup.medium(ofLast: last.content, from: priya.id, at: timestamp, in: room) == nil)
        
        let (other, _) = makeRoom("!other\(timestamp)", [])
        #expect(lookup.medium(ofLast: last.content, from: priya.id, at: timestamp, in: other) == nil)
        
        let found = deferFulfillment(lookup.found) { $0 == roomID }
        _ = WitlyMadeUp.rows(of: [event], roomID: roomID)
        try await found.fulfill()
        #expect(lookup.medium(ofLast: last.content, from: priya.id, at: timestamp, in: room) == .photo)
        // The same sender and second in another chat.
        #expect(lookup.medium(ofLast: last.content, from: priya.id, at: timestamp, in: other) == nil)
    }
    
    @Test("Two chats whose answers came in the same second each get their own")
    func lookupInTheSameSecond() async throws {
        let lookup = WitlyMissingMediaLookup(atOnce: 2, atMost: 40)
        let (first, photo, _) = makeChat("!photo", missing: "photo")
        let (second, voice, _) = makeChat("!voice", missing: "voice message")
        let foundPhoto = deferFulfillment(lookup.found) { $0 == "!photo" }
        let foundVoice = deferFulfillment(lookup.found) { $0 == "!voice" }
        #expect(lookup.medium(ofLast: photo, from: priya.id, at: 1000, in: first) == nil)
        #expect(lookup.medium(ofLast: voice, from: priya.id, at: 1000, in: second) == nil)
        try await foundPhoto.fulfill()
        try await foundVoice.fulfill()
        #expect(lookup.medium(ofLast: photo, from: priya.id, at: 1000, in: first) == .photo)
        #expect(lookup.medium(ofLast: voice, from: priya.id, at: 1000, in: second) == .voice)
        
        // Two in one chat: the newer one counts, and the row hears of it.
        let changed = deferFulfillment(lookup.found) { $0 == "!photo" }
        lookup.learn(.video, for: .init(roomID: "!photo", senderID: priya.id, timestamp: 1000))
        try await changed.fulfill()
        #expect(lookup.medium(ofLast: photo, from: priya.id, at: 1000, in: first) == .video)
    }
    
    @Test("The rows of an open chat know which chat it is")
    func factoryOfOpenChat() {
        let factory = makeFactory().witlyMaking(rowsOf: JoinedRoomProxyMock(.init(id: "!open:example.com"))) as? RoomTimelineItemFactory
        #expect(factory?.witlyRoomID == "!open:example.com")
    }
    
    @Test("No other message is looked up in the inbox")
    func lastMessageOfAnotherKind() {
        let lookup = WitlyMissingMediaLookup(atOnce: 2, atMost: 40)
        let events = [WitlyMadeUp.text("nice", id: "$1", from: priya), WitlyMadeUp.sentence(Self.photo, id: "$2", from: priya),
                      WitlyMadeUp.sentence(Self.retry + "media no longer available on phone\n\nour dog", id: "$3", from: priya)]
        let (room, _) = makeRoom("!other", events)
        for case .event(let event) in events {
            #expect(lookup.medium(ofLast: event.content, from: priya.id, at: 1, in: room) == nil)
        }
        #expect(room.timelineCallsCount == 0)
    }
    
    // MARK: - Helpers
    
    private func makeFactory() -> RoomTimelineItemFactory {
        RoomTimelineItemFactory(userID: WitlyMadeUp.me.id,
                                attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock),
                                stateEventStringBuilder: RoomStateEventStringBuilder(userID: WitlyMadeUp.me.id))
    }
    
    private func makeChat(_ roomID: String, missing name: String) -> (RoomSDKMock, TimelineItemContent, TimelineSDKMock) {
        let event = WitlyMadeUp.sentence(Self.retry + "media no longer available on phone", id: "$last\(roomID)", from: priya,
                                         original: ["fi.mau.whatsapp.failed_media": ["type_description": name]])
        guard case .event(let last) = event else { fatalError("Made up as an event") }
        let (room, timeline) = makeRoom(roomID, [event, WitlyMadeUp.text("nice", id: "$after", from: WitlyMadeUp.me)])
        return (room, last.content, timeline)
    }
    
    private func makeRoom(_ roomID: String, _ events: [TimelineItemProxy]) -> (RoomSDKMock, TimelineSDKMock) {
        let items = events.compactMap { event -> MatrixRustSDK.TimelineItem? in
            guard case .event(let event) = event else { return nil }
            let item = TimelineItemSDKMock()
            item.asEventReturnValue = event.item
            return item
        }
        let timeline = TimelineSDKMock()
        timeline.addListenerListenerClosure = { listener in
            listener.onUpdate(diff: [.reset(values: items)])
            return TaskHandleSDKMock()
        }
        let room = RoomSDKMock()
        room.idReturnValue = roomID
        room.timelineReturnValue = timeline
        return (room, timeline)
    }
    
    /// The old and the new one side by side.
    private func expectSame(_ text: String, _ kind: String, _ reason: String, from sender: WitlyMadeUp.Person, in platform: WitlyPlatformIdentity) throws {
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.sentence(text, id: "$old", from: sender),
                                         WitlyMadeUp.notice(kind, id: "$new", from: sender, field: reason.isEmpty ? [:] : ["reason": reason])], in: platform)
        #expect(rows.count == 2)
        let old = try #require(rows.first as? NoticeRoomTimelineItem)
        let new = try #require(rows.last as? NoticeRoomTimelineItem)
        #expect(old.content.witlyNotice != nil)
        #expect(old.content == new.content)
        #expect(old.body.isEmpty)
    }
    
    private func row(_ event: TimelineItemProxy) -> NoticeRoomTimelineItem? {
        WitlyMadeUp.rows(of: [event]).first as? NoticeRoomTimelineItem
    }
}

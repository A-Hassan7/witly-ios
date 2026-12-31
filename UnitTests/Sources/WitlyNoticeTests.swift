//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

struct WitlyNoticeTests {
    private let me = "@sam:example.com"
    private let priya = "@whatsapp_447700900001:example.com"
    private let kofi = "@instagram_1001:example.com"
    private let leila = "@slack_t1-u1:example.com"
    private let bot = "@whatsappbot-1a2b3c4d:example.com"
    
    // MARK: - Bubbles
    
    @Test("Media that didn't load says what it was, and the inbox only that", arguments: [
        ("photo", "Photo didn’t load", "Photo"),
        ("video", "Video didn’t load", "Video"),
        ("voice", "Voice message didn’t load", "Voice message"),
        ("audio", "Audio didn’t load", "Audio"),
        ("file", "File didn’t load", "File"),
        ("sticker", "Sticker didn’t load", "Sticker")
    ])
    func failedMedia(medium: String, title: String, inbox: String) throws {
        let notice = try #require(makeNotice("media_failed.\(medium)", from: priya))
        #expect(notice.title == title)
        #expect(notice.secondLine == "See it in WhatsApp.")
        #expect(notice.shortText(by: "Priya") == inbox)
    }
    
    @Test("Instagram doesn't say what a file was")
    func instagramAttachment() throws {
        let notice = try #require(makeNotice("media_failed.file", from: kofi))
        #expect(notice.title == "Attachment didn’t load")
        #expect(notice.shortText(by: "Kofi") == "Attachment")
    }
    
    @Test("The reason stands below, whoever sent it", arguments: [
        ("waiting_for_phone", "It may load once WhatsApp is open on your phone."),
        ("not_on_phone", "It’s no longer on your phone."),
        ("too_large", "It’s too big to show here. See it in WhatsApp."),
        ("failed", "See it in WhatsApp."),
        ("something_new", "See it in WhatsApp.")
    ])
    func failedMediaReason(reason: String, line: String) throws {
        for sender in [priya, me] {
            let notice = try #require(makeNotice("media_failed.photo", from: sender, field: #"{"v":1,"reason":"\#(reason)"}"#))
            #expect(notice.secondLine == line)
            #expect(notice.shortText(by: "Priya") == "Photo", "Never the reason")
        }
    }
    
    @Test("What the app can't show has a title, a line and a text for the inbox", arguments: [
        ("view_once", "View once message", "Open it in WhatsApp on your phone.", "View once message"),
        ("passcode", "One-time code", "To keep it safe, it only shows in WhatsApp on your phone.", "One-time code"),
        ("waiting", "Waiting for this message", "This can take a while.", "Waiting for a message"),
        ("unsupported", "Can’t show this message here", "See it in WhatsApp.", "New message"),
        ("restricted", "This one only shows on your phone", "See it in WhatsApp.", "New message"),
        ("live_location", "Live location", "See it in WhatsApp.", "Live location"),
        ("error", "A message didn’t come through", "See it in WhatsApp.", "New message"),
        ("other", "Something new in WhatsApp", "See it in WhatsApp.", "Something new in WhatsApp")
    ])
    func bubble(kind: String, title: String, line: String, inbox: String) throws {
        let notice = try #require(makeNotice(kind, from: priya))
        #expect(notice.title == title)
        #expect(notice.secondLine == line)
        #expect(notice.shortText(by: "Priya") == inbox)
        #expect(notice.line(by: "Priya") == nil)
    }
    
    @Test("A call has no second line, and a huddle leads to Slack")
    func callAndHuddle() throws {
        let call = try #require(makeNotice("call", from: priya))
        #expect(call.title == "WhatsApp call")
        #expect(call.secondLine == nil)
        let huddle = try #require(makeNotice("huddle", from: leila))
        #expect(huddle.title == "Huddle started")
        #expect(huddle.secondLine == "Join it in Slack.")
    }
    
    @Test("A kind that this app doesn't know is something new", arguments: ["something_new", "media_failed.hologram", "media_failed", ""])
    func unknownKind(kind: String) throws {
        let notice = try #require(makeNotice(kind, from: leila))
        #expect(notice.title == "Something new in Slack")
        #expect(notice.secondLine == "See it in Slack.")
    }
    
    @Test("What the user sent has no second line, and isn't new in the inbox")
    func ownNotice() throws {
        let unsupported = try #require(makeNotice("unsupported", from: me))
        #expect(unsupported.secondLine == nil)
        #expect(unsupported.shortText(by: "Sam") == "Message")
        #expect(try #require(makeNotice("view_once", from: me)).secondLine == nil)
    }
    
    @Test("A caption stands in the inbox in place of the short text")
    func caption() throws {
        let notice = try #require(makeNotice("media_failed.photo", from: priya, body: " our dog\n"))
        #expect(notice.caption == "our dog")
        #expect(notice.shortText(by: "Priya") == "our dog")
        #expect(notice.title == "Photo didn’t load")
    }
    
    @Test("Without a known app nothing names one")
    func unknownApp() throws {
        #expect(try #require(makeNotice("unsupported", from: me, in: .unknown)).secondLine == nil)
        #expect(try #require(makeNotice("media_failed.photo", from: me, in: .unknown)).title == "Photo didn’t load")
        let other = try #require(makeNotice("other", from: me, in: .unknown))
        #expect(other.title == nil)
        #expect(other.shortText(by: "Sam") == nil)
    }
    
    // MARK: - Lines
    
    @Test("What somebody did is one line with their name, or You", arguments: [
        ("pinned", "pinned a message in WhatsApp"),
        ("unpinned", "unpinned a message in WhatsApp"),
        ("kept", "kept a message"),
        ("unkept", "stopped keeping a message"),
        ("status_mention", "mentioned this chat in a status")
    ])
    func line(kind: String, words: String) throws {
        let theirs = try #require(makeNotice(kind, from: priya))
        #expect(theirs.line(by: "Priya") == "Priya \(words)")
        #expect(theirs.shortText(by: "Priya") == "Priya \(words)")
        #expect(theirs.title == nil)
        #expect(try #require(makeNotice(kind, from: me)).line(by: "Sam") == "You \(words)")
    }
    
    @Test("Two lines name nobody")
    func lineWithoutName() throws {
        #expect(try #require(makeNotice("huddle_ended", from: leila)).line(by: "Leila") == "Huddle ended")
        #expect(try #require(makeNotice("history_shared", from: priya)).line(by: "Priya") == "A new member can see earlier messages")
    }
    
    @Test("The timer says who set it to what", arguments: [
        (#"{"state":"on","seconds":86400}"#, "Priya set disappearing messages to 24 hours", "Disappearing messages set to 24 hours"),
        (#"{"state":"changed","seconds":604800}"#, "Priya set disappearing messages to 7 days", "Disappearing messages set to 7 days"),
        (#"{"state":"on"}"#, "Disappearing messages are on", "Disappearing messages are on"),
        (#"{"state":"on","seconds":0}"#, "Disappearing messages are on", "Disappearing messages are on"),
        (#"{"state":"off","seconds":0}"#, "Priya turned off disappearing messages", "Disappearing messages are off"),
        ("{}", "Disappearing messages changed", "Disappearing messages changed")
    ])
    func timer(field: String, byPriya: String, byBot: String) throws {
        #expect(try #require(makeNotice("timer", from: priya, field: field)).line(by: "Priya") == byPriya)
        #expect(try #require(makeNotice("timer", from: bot, field: field)).line(by: "WhatsApp bridge bot") == byBot)
    }
    
    @Test("A time is in its largest whole unit", arguments: [
        (1, "1 second"), (90, "90 seconds"), (300, "5 minutes"), (3600, "1 hour"), (86400, "24 hours"), (90000, "25 hours"), (7_776_000, "90 days")
    ])
    func time(seconds: Int, text: String) {
        #expect(WitlyNotice.time(seconds: seconds) == text)
    }
    
    // MARK: - Who and what
    
    @Test("Only the user, the people and the bot of their own bridges can send one", arguments: [
        "@tess:example.com", "@whatsapp_1:elsewhere.com", "@whatsappbot:elsewhere.com"
    ])
    func stranger(sender: String) {
        #expect(makeNotice("view_once", from: sender) == nil)
    }
    
    @Test("Every other type of message is left alone", arguments: ["m.notice", "com.witly.notice", "com.example.photo"])
    func otherType(type: String) {
        #expect(WitlyNotice.kind(of: type) == nil)
        #expect(!WitlyNotice.hasNoRow(type: type))
    }
    
    @Test("After an edit the newest content counts")
    func editedField() {
        let json = #"{"content":{"com.witly.notice":{"reason":"waiting_for_phone"},"m.new_content":{"com.witly.notice":{"reason":"not_on_phone"}}}}"#
        #expect(WitlyNoticeDetails(json: json).reason == "not_on_phone")
    }
    
    @Test("Details that can't be read are as if there were none", arguments: ["", "[]", #"{"content":1}"#, #"{"content":{"com.witly.notice":{"reason":5,"certain":"no"}}}"#])
    func unreadableField(json: String) {
        #expect(WitlyNoticeDetails(json: json) == WitlyNoticeDetails())
    }
    
    @Test("The app of a room is that of the one bot that made it")
    func platformOfRoom() {
        #expect(WitlyPlatformIdentity.ofRoom(creators: [bot], ownUserID: me) == .whatsapp)
        #expect(WitlyPlatformIdentity.ofRoom(creators: [me], ownUserID: me) == .unknown)
        #expect(WitlyPlatformIdentity.ofRoom(creators: ["@whatsappbot:elsewhere.com"], ownUserID: me) == .unknown)
        #expect(WitlyPlatformIdentity.ofRoom(creators: [bot, "@slackbot:example.com"], ownUserID: me) == .unknown)
    }
    
    // MARK: - Rows
    
    @Test("A bubble and a line go through the app's own way of making rows")
    func rows() throws {
        let priya = WitlyMadeUp.priyaOnWhatsApp
        let rows = WitlyMadeUp.rows(of: [WitlyMadeUp.notice("media_failed.photo", id: "$photo", from: priya, field: ["reason": "not_on_phone"], body: "our dog"),
                                         WitlyMadeUp.notice("pinned", id: "$pin", from: priya),
                                         WitlyMadeUp.notice("album", id: "$album", from: priya)])
        #expect(rows.count == 2, "An album has no row")
        let photo = try #require(rows.first as? NoticeRoomTimelineItem)
        #expect(photo.body == "our dog", "Only the person's words, which is what Witly reads")
        #expect(photo.content.witlyNotice?.secondLine == "It’s no longer on your phone.")
        #expect(!photo.isForwardable)
        #expect(photo.isCopyable)
        #expect(photo.canBeRepliedTo)
        #expect((rows.last as? StateRoomTimelineItem)?.body == "Priya pinned a message in WhatsApp")
    }
    
    @Test("Without a caption there is nothing to copy or to edit")
    func rowWithoutCaption() throws {
        let row = try #require(WitlyMadeUp.rows(of: [WitlyMadeUp.notice("view_once", id: "$once", from: WitlyMadeUp.me)]).first as? NoticeRoomTimelineItem)
        #expect(row.body.isEmpty)
        #expect(!row.isCopyable)
        #expect(!row.isEditable)
        #expect(row.timelineMenuDescription == "View once message")
    }
    
    // MARK: - Helpers
    
    private func makeNotice(_ kind: String, from sender: String, in room: WitlyPlatformIdentity = .whatsapp, field: String? = nil, body: String = "") -> WitlyNotice? {
        WitlyNotice(type: "com.witly.notice.\(kind)", body: body, from: sender, ownUserID: me, roomPlatform: room,
                    json: field.map { #"{"content":{"com.witly.notice":\#($0)}}"# })
    }
}

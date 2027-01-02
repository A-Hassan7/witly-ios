//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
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
        #expect(notice.shortText(by: "Priya", isUnread: true) == inbox)
        #expect(notice.shortText(by: "Priya") == (inbox == "New message" ? "Message" : inbox), "Nothing is unread, or nobody knows")
        #expect(notice.line(by: "Priya") == nil)
    }
    
    @Test("A call has no second line, and a huddle leads to Slack")
    func callAndHuddle() throws {
        let call = try #require(makeNotice("call", from: priya))
        #expect(call.title == "WhatsApp call")
        let instagramCall = try #require(makeNotice("call", from: kofi))
        #expect(instagramCall.title == "Instagram call")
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
        #expect(unsupported.shortText(by: "Sam", isUnread: true) == "Message")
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
    
    @Test("The bridge's bot and somebody without a name aren't named, and the line says what happened", arguments: [
        ("pinned", "A message was pinned in WhatsApp"),
        ("unpinned", "A message was unpinned in WhatsApp"),
        ("kept", "A message was kept"),
        ("unkept", "A message is no longer kept"),
        ("status_mention", "This chat was mentioned in a status")
    ])
    func lineWithoutPerson(kind: String, line: String) throws {
        let ofBot = try #require(makeNotice(kind, from: bot))
        #expect(ofBot.line(by: "WhatsApp bridge bot") == line)
        #expect(ofBot.shortText(by: "WhatsApp bridge bot") == line)
        let ofPriya = try #require(makeNotice(kind, from: priya))
        for name in ["", WitlyPersonName.unknown, priya] {
            #expect(ofPriya.line(by: name) == line)
        }
    }
    
    @Test("A pin names the app that it was in")
    func pinInOtherApps() throws {
        #expect(try #require(makeNotice("pinned", from: kofi)).line(by: "Kofi") == "Kofi pinned a message in Instagram")
        #expect(try #require(makeNotice("pinned", from: "@instagrambot:example.com")).line(by: "Bot") == "A message was pinned in Instagram")
        #expect(try #require(makeNotice("unpinned", from: leila)).line(by: "") == "A message was unpinned in Slack")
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
    
    // MARK: - Whole events
    
    // The SDK only hands over the type and the body, so all else has to come from the JSON of the event.
    
    @Test("A bubble from the event as the server has it", arguments: [
        (#""msgtype":"com.witly.notice.media_failed.photo","body":"Our dog","com.witly.notice":{"v":1,"reason":"waiting_for_phone","text":"Failed"}"#,
         "Photo didn’t load", "It may load once WhatsApp is open on your phone."),
        (#""msgtype":"com.witly.notice.media_failed.video","body":"","com.witly.notice":{"v":1,"reason":"not_on_phone","text":"Failed"}"#,
         "Video didn’t load", "It’s no longer on your phone."),
        (#""msgtype":"com.witly.notice.media_failed.voice","body":"","com.witly.notice":{"v":1,"reason":"too_large","text":"Failed"}"#,
         "Voice message didn’t load", "It’s too big to show here. See it in WhatsApp."),
        (#""msgtype":"com.witly.notice.media_failed.audio","body":"","com.witly.notice":{"v":1,"reason":"failed","text":"Failed"}"#,
         "Audio didn’t load", "See it in WhatsApp."),
        (#""msgtype":"com.witly.notice.media_failed.file","body":"","com.witly.notice":{"v":1,"reason":"failed","text":"Failed"}"#,
         "File didn’t load", "See it in WhatsApp."),
        (#""msgtype":"com.witly.notice.media_failed.sticker","body":"","com.witly.notice":{"v":1,"reason":"failed","text":"Failed"}"#,
         "Sticker didn’t load", "See it in WhatsApp."),
        (#""msgtype":"com.witly.notice.view_once","body":"","com.witly.notice":{"v":1,"text":"View once"}"#,
         "View once message", "Open it in WhatsApp on your phone."),
        (#""msgtype":"com.witly.notice.passcode","body":"","com.witly.notice":{"v":1,"text":"Code"}"#,
         "One-time code", "To keep it safe, it only shows in WhatsApp on your phone."),
        (#""msgtype":"com.witly.notice.waiting","body":"","com.witly.notice":{"v":1,"text":"Waiting"}"#,
         "Waiting for this message", "This can take a while."),
        (#""msgtype":"com.witly.notice.restricted","body":"","com.witly.notice":{"v":1,"text":"Phone only"}"#,
         "This one only shows on your phone", "See it in WhatsApp."),
        (#""msgtype":"com.witly.notice.unsupported","body":"","com.witly.notice":{"v":1,"text":"Unknown"}"#,
         "Can’t show this message here", "See it in WhatsApp."),
        (#""msgtype":"com.witly.notice.live_location","body":"on my way","com.witly.notice":{"v":1,"text":"Live"}"#,
         "Live location", "See it in WhatsApp."),
        (#""msgtype":"com.witly.notice.call","body":"","com.witly.notice":{"v":1,"text":"Call"}"#, "WhatsApp call", nil as String?),
        (#""msgtype":"com.witly.notice.error","body":"","com.witly.notice":{"v":1,"text":"Error"}"#,
         "A message didn’t come through", "See it in WhatsApp."),
        (#""msgtype":"com.witly.notice.other","body":"","com.witly.notice":{"v":1,"text":"New"}"#,
         "Something new in WhatsApp", "See it in WhatsApp.")
    ])
    func bubbleFromEvent(content: String, title: String, line: String?) throws {
        let row = try #require(WitlyMadeUp.rows(of: [event(content)]).first as? NoticeRoomTimelineItem)
        #expect(row.content.witlyNotice?.title == title)
        #expect(row.content.witlyNotice?.secondLine == line)
        #expect(row.body == (content.contains("Our dog") ? "Our dog" : content.contains("on my way") ? "on my way" : ""))
    }
    
    @Test("A line in the middle from the event as the server has it", arguments: [
        (#""msgtype":"com.witly.notice.pinned","body":"","com.witly.notice":{"v":1}"#, "Priya pinned a message in WhatsApp"),
        (#""msgtype":"com.witly.notice.unpinned","body":"","com.witly.notice":{"v":1}"#, "Priya unpinned a message in WhatsApp"),
        (#""msgtype":"com.witly.notice.kept","body":"","com.witly.notice":{"v":1}"#, "Priya kept a message"),
        (#""msgtype":"com.witly.notice.unkept","body":"","com.witly.notice":{"v":1}"#, "Priya stopped keeping a message"),
        (#""msgtype":"com.witly.notice.history_shared","body":"","com.witly.notice":{"v":1}"#, "A new member can see earlier messages"),
        (#""msgtype":"com.witly.notice.status_mention","body":"","com.witly.notice":{"v":1}"#, "Priya mentioned this chat in a status"),
        (#""msgtype":"com.witly.notice.timer","body":"","com.witly.notice":{"v":1,"state":"on","seconds":604800}"#, "Priya set disappearing messages to 7 days"),
        (#""msgtype":"com.witly.notice.timer","body":"","com.witly.notice":{"v":1,"state":"changed","seconds":86400}"#, "Priya set disappearing messages to 24 hours"),
        (#""msgtype":"com.witly.notice.timer","body":"","com.witly.notice":{"v":1,"state":"off","seconds":0}"#, "Priya turned off disappearing messages"),
        (#""msgtype":"com.witly.notice.huddle_ended","body":"","com.witly.notice":{"v":1}"#, "Huddle ended")
    ])
    func lineFromEvent(content: String, line: String) throws {
        let row = try #require(WitlyMadeUp.rows(of: [event(content)]).first as? StateRoomTimelineItem)
        #expect(row.body == line)
    }
    
    @Test("An edited one from its newest edit, which is what the SDK has then")
    func editedEvent() throws {
        let new = #""msgtype":"com.witly.notice.media_failed.photo","body":"","com.witly.notice":{"v":1,"reason":"not_on_phone"}"#
        let old = #""msgtype":"com.witly.notice.media_failed.photo","body":"* ","com.witly.notice":{"v":1,"reason":"failed"}"#
        let relation = #""m.relates_to":{"rel_type":"m.replace","event_id":"$event"}"#
        let row = try #require(WitlyMadeUp.rows(of: [event(#"\#(old),"m.new_content":{\#(new)},\#(relation)"#)]).first as? NoticeRoomTimelineItem)
        #expect(row.content.witlyNotice?.secondLine == "It’s no longer on your phone.")
    }
    
    @Test("Everything about what wasn't delivered from the event as the server has it")
    func undeliveredFromEvent() throws {
        func notices(_ field: String) throws -> WitlyUndeliveredNotices {
            let content = #""msgtype":"com.witly.notice.not_delivered","body":"","com.witly.notice":{"v":1,\#(field)},"m.relates_to":{"m.in_reply_to":{"event_id":"$failed"}}"#
            return try WitlyUndeliveredNotices(in: [event(content, from: bot, about: "$failed")], ownUserID: me)
        }
        let message = try #require(notices(#""what":"message","reason":"timeout","certain":false,"retry":true"#).marks["$failed"])
        #expect(message == .init(what: .message, failedEventID: "$failed", reason: "timeout", isCertain: false, mayRetry: true, app: "WhatsApp"))
        let edit = try #require(notices(#""what":"edit","reason":"unsupported","certain":true,"retry":false,"target":"$mine""#).marks["$mine"])
        #expect(edit == .init(what: .edit, failedEventID: "$failed", reason: "unsupported", isCertain: true, mayRetry: false, app: "WhatsApp"))
        #expect(try notices(#""what":"deletion","target":"$mine""#).marks["$mine"]?.what == .deletion)
        #expect(try notices(#""what":"reaction","target":"$theirs""#).reactions == ["$failed"])
        let kept = try #require(notices(#""what":"reaction_removal","target":"$r","reaction":"❤️","message":"$theirs","certain":false"#).keptReactions.first)
        #expect(kept.key == "❤️")
        #expect(kept.messageID == "$theirs")
        #expect(!kept.mark.isCertain)
        #expect(kept.mark.reactionID == "$r")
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
    
    /// An event as it comes from the server, handed over as the SDK does it: the type and the body, and beside them the whole JSON.
    private func event(_ content: String, from sender: String? = nil, about failedID: String? = nil) throws -> TimelineItemProxy {
        let sender = sender ?? priya
        let json = #"{"type":"m.room.message","event_id":"$event","sender":"\#(sender)","origin_server_ts":1798700000000,"room_id":"!a:example.com","unsigned":{"age":12},"content":{\#(content)}}"#
        let object = try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let content = try #require(object["content"] as? [String: Any])
        let shown = content["m.new_content"] as? [String: Any] ?? content
        return try WitlyMadeUp.event(type: #require(shown["msgtype"] as? String), body: #require(shown["body"] as? String), id: "$event",
                                     from: .init(name: "Priya", id: sender), json: json, about: failedID)
    }
    
    private func makeNotice(_ kind: String, from sender: String, in room: WitlyPlatformIdentity = .whatsapp, field: String? = nil, body: String = "") -> WitlyNotice? {
        WitlyNotice(type: "com.witly.notice.\(kind)", body: body, from: sender, ownUserID: me, roomPlatform: room,
                    json: field.map { #"{"content":{"com.witly.notice":\#($0)}}"# })
    }
}

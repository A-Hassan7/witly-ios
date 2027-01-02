//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation
import MatrixRustSDK

// Events as they come from a bridge that has kinds for its notices, so that a made-up chat goes the same way as a real one.

nonisolated extension WitlyMadeUp {
    static let whatsAppBot = Person(name: "WhatsApp bridge bot", id: "@whatsappbot:example.com")
    static let priyaOnWhatsApp = Person(name: "Priya", id: "@whatsapp_447700900001:example.com")
    
    /// - Parameters:
    ///   - kind: What follows `com.witly.notice.`.
    ///   - field: What the bridge says beside it.
    ///   - body: What the person wrote with it.
    ///   - failedID: For `not_delivered`, the event that it answers.
    static func notice(_ kind: String, id: String, from sender: Person, field: [String: Any] = [:], body: String = "", about failedID: String? = nil,
                       at date: Date = .mock) -> TimelineItemProxy {
        let content: [String: Any] = ["msgtype": WitlyNotice.typePrefix + kind, "body": body, WitlyNoticeDetails.field: field.merging(["v": 1]) { $1 }]
        let json = (try? JSONSerialization.data(withJSONObject: ["content": content])).flatMap { String(data: $0, encoding: .utf8) }
        return event(.other(msgtype: WitlyNotice.typePrefix + kind, body: body), body: body, id: id, from: sender, json: json, about: failedID, at: date)
    }
    
    /// What a bridge without kinds writes: an English sentence in an `m.notice`.
    /// - Parameters:
    ///   - extra: What the bridge puts beside it.
    ///   - original: The same of the message in whose place it came, if it is an edit.
    ///   - failedID: For what wasn't bridged, the event that it answers.
    ///   - isMarked: Whether what is from the user has the mark of the bridge.
    static func sentence(_ text: String, id: String, from sender: Person, extra: [String: Any] = [:], original: [String: Any]? = nil, about failedID: String? = nil,
                         isMarked: Bool = true, at date: Date = .mock) -> TimelineItemProxy {
        func json(_ extra: [String: Any]) -> String? {
            let mark: [String: Any] = sender == me && isMarked ? ["fi.mau.double_puppet_source": "mautrix-whatsapp"] : [:]
            let content = (["msgtype": "m.notice", "body": text] as [String: Any]).merging(mark) { $1 }.merging(extra) { $1 }
            let event: [String: Any] = ["content": content, "origin_server_ts": UInt64(date.timeIntervalSince1970 * 1000)]
            return (try? JSONSerialization.data(withJSONObject: event)).flatMap { String(data: $0, encoding: .utf8) }
        }
        return event(.notice(content: .init(body: text, formatted: nil)), body: text, id: id, from: sender, json: json(extra), originalJSON: original.flatMap(json),
                     about: failedID, at: date)
    }
    
    /// WhatsApp's line about a call, or what a person wrote in the same words.
    static func call(_ text: String, id: String, from sender: Person, isMarked: Bool = true, at date: Date = .mock) -> TimelineItemProxy {
        let json = isMarked ? #"{"content":{"com.beeper.action_message":{"type":"call","call_type":"voice"}}}"# : #"{"content":{}}"#
        return event(.text(content: .init(body: text, formatted: nil)), body: text, id: id, from: sender, json: json, about: nil, at: date)
    }
    
    /// Any type that the SDK doesn't know.
    static func event(type: String, body: String, id: String, from sender: Person, json: String, about failedID: String? = nil) -> TimelineItemProxy {
        event(.other(msgtype: type, body: body), body: body, id: id, from: sender, json: json, about: failedID, at: .mock)
    }
    
    /// - Parameters:
    ///   - firstID: The very first message that this one was sent again for.
    ///   - editID: Its newest edit.
    static func text(_ text: String, id: String, from sender: Person, retryOf firstID: String? = nil, editedBy editID: String? = nil, at date: Date = .mock) -> TimelineItemProxy {
        let retry = firstID.map { #""\#(WitlyResend.field)":"\#($0)""# } ?? ""
        let json = #"{"event_id":"\#(editID ?? id)","content":{\#(retry)}}"#
        return event(.text(content: .init(body: text, formatted: nil)), body: text, id: id, from: sender, json: json, about: nil, at: date)
    }
    
    /// A photo or a video with a preview. Its address says how large it is, so that a screen can draw it.
    /// - Parameters:
    ///   - size: In pixels.
    ///   - caption: As plain text.
    ///   - html: The same with its formatting.
    ///   - link: Of the post that it came with, as Instagram's bridge writes it beside the picture.
    ///   - host: Of its address.
    static func picture(_ size: CGSize, isVideo: Bool, id: String, from sender: Person, caption: String? = nil, html: String? = nil, link: String? = nil,
                        host: String = "pictures.example.com", at date: Date = .mock) -> TimelineItemProxy? {
        let (width, height) = (UInt64(size.width), UInt64(size.height))
        guard let source = try? MediaSource.fromUrl(url: "mxc://\(host)/\(width)x\(height)") else { return nil }
        let formatted = html.map { FormattedBody(format: .html, body: $0) }
        let preview = MatrixRustSDK.ThumbnailInfo(height: height, width: width, mimetype: "image/jpeg", size: nil)
        let type: MessageType = if isVideo {
            .video(content: .init(filename: "karaoke.mp4", caption: caption, formattedCaption: formatted, source: source,
                                  info: .init(duration: nil, height: height, width: width, mimetype: "video/mp4", size: nil,
                                              thumbnailInfo: preview, thumbnailSource: source, blurhash: nil)))
        } else {
            .image(content: .init(filename: "karaoke.jpg", caption: caption, formattedCaption: formatted, source: source,
                                  info: .init(height: height, width: width, mimetype: "image/jpeg", size: nil,
                                              thumbnailInfo: preview, thumbnailSource: source, blurhash: nil, isAnimated: nil)))
        }
        let content = link.map { ["external_url": $0] } ?? [:]
        let json = (try? JSONSerialization.data(withJSONObject: ["content": content])).flatMap { String(data: $0, encoding: .utf8) }
        return event(type, body: caption ?? "karaoke", id: id, from: sender, json: json, about: nil, at: date)
    }
    
    /// A message that the phone can't open.
    static func locked(id: String, from sender: Person, at date: Date = .mock, cause: UtdCause = .unknown) -> TimelineItemProxy {
        event(.unableToDecrypt(msg: .megolmV1AesSha2(sessionId: "made-up", cause: cause)), id: id, from: sender, json: nil, about: nil, at: date)
    }
    
    /// A reply to such a message.
    static func answer(_ text: String, id: String, from sender: Person, toLocked lockedID: String, of lockedSender: Person, sentAt lockedDate: Date,
                       at date: Date = .mock) -> TimelineItemProxy {
        let content = TimelineItemContent.msgLike(content: .init(kind: .unableToDecrypt(msg: .megolmV1AesSha2(sessionId: "made-up", cause: .unknown)),
                                                                 inReplyTo: nil, threadRoot: nil, threadSummary: nil))
        let profile = ProfileDetails.ready(displayName: lockedSender.name, displayNameAmbiguous: false, avatarUrl: nil, status: nil, call: nil)
        let quoted = EmbeddedEventDetails.ready(content: content, sender: lockedSender.id, senderProfile: profile,
                                                timestamp: UInt64(lockedDate.timeIntervalSince1970 * 1000), eventOrTransactionId: .eventId(eventId: lockedID))
        return event(.message(content: .init(msgType: .text(content: .init(body: text, formatted: nil)), body: text, isEdited: false, mentions: nil)),
                     id: id, from: sender, json: nil, reply: MadeUpReply(lockedID, quoting: quoted), at: date)
    }
    
    /// - Parameter deletionID: What deleted it. Nil if the phone doesn't know.
    static func deletedMessage(id: String, from sender: Person, deletedBy deletionID: String? = nil, at date: Date = .mock) -> TimelineItemProxy {
        let json = deletionID.map { #"{"event_id":"\#(id)","content":{},"unsigned":{"redacted_because":{"event_id":"\#($0)"}}}"# }
        return event(.redacted, id: id, from: sender, json: json, about: nil, at: date)
    }
    
    /// The rows as the app makes them.
    /// - Parameters:
    ///   - roomID: The open chat that they are in.
    ///   - unanswered: The failed events that may or may not have been sent again.
    ///   - answered: Those that were.
    static func rows(of events: [TimelineItemProxy], in platform: WitlyPlatformIdentity = .whatsapp, roomID: String? = nil, unanswered: Set<String> = [],
                     answered: Set<String> = []) -> [RoomTimelineItemProtocol] {
        var factory = RoomTimelineItemFactory(userID: me.id,
                                              attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock),
                                              stateEventStringBuilder: RoomStateEventStringBuilder(userID: me.id))
        factory.witlyPlatform = platform
        factory.witlyRoomID = roomID
        let rows = events.compactMap { event -> RoomTimelineItemProtocol? in
            if case .event(let event) = event { factory.buildTimelineItem(for: event, isDM: true) } else { nil }
        }
        return WitlyUndeliveredNotices(in: events, ownUserID: me.id, unanswered: unanswered, answered: answered).marked(rows)
    }
    
    // MARK: - Private
    
    private static func event(_ type: MessageType, body: String, id: String, from sender: Person, json: String?, originalJSON: String? = nil, about failedID: String?,
                              at date: Date) -> TimelineItemProxy {
        event(.message(content: .init(msgType: type, body: body, isEdited: false, mentions: nil)), id: id, from: sender, json: json, originalJSON: originalJSON, about: failedID,
              at: date)
    }
    
    private static func event(_ kind: MsgLikeKind, id: String, from sender: Person, json: String?, originalJSON: String? = nil, about failedID: String? = nil,
                              reply: MadeUpReply? = nil, at date: Date) -> TimelineItemProxy {
        let isOwn = sender == me
        let profile = ProfileDetails.ready(displayName: sender.name, displayNameAmbiguous: false, avatarUrl: nil, status: nil, call: nil)
        let content = TimelineItemContent.msgLike(content: .init(kind: kind, inReplyTo: reply ?? failedID.map { MadeUpReply($0) }, threadRoot: nil, threadSummary: nil))
        let item = EventTimelineItem(configuration: .init(eventID: id, sender: sender.id, senderProfile: profile, isOwn: isOwn, isEditable: isOwn,
                                                          canBeRepliedTo: true, latestJSON: json, originalJSON: originalJSON, timestamp: date, content: content))
        return .event(.init(item: item, uniqueID: .init(id)))
    }
}

/// Which event a made-up one answers.
private final nonisolated class MadeUpReply: InReplyToDetails, @unchecked Sendable {
    private let answeredID: String
    private let quoted: EmbeddedEventDetails
    
    init(_ answeredID: String, quoting quoted: EmbeddedEventDetails = .unavailable) {
        self.answeredID = answeredID
        self.quoted = quoted
        super.init(noHandle: .init())
    }
    
    required init(unsafeFromHandle handle: UInt64) {
        fatalError("Only for made-up events")
    }
    
    override func eventId() -> String {
        answeredID
    }
    
    override func event() -> EmbeddedEventDetails {
        quoted
    }
}
#endif

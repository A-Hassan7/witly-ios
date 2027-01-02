//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import MatrixRustSDK
import os

/// A sentence that a bridge wrote into a chat itself, in English and without a kind, such as "Failed to bridge photo, please view it on
/// the WhatsApp app". Chats are full of them from before the bridges had kinds. See `Witly/AGENTS.md`, §8.9.
///
/// The sentences are those in the source of the bridges that we run or ran, and the kinds are those of `notices.go` in witly-bridges. A
/// sentence alone is never enough, see `WitlyNotice.init(_:from:ownUserID:roomPlatform:item:)`.
nonisolated struct WitlyBridgeSentence: Hashable {
    let kind: WitlyNotice.Kind
    /// What else it says: why, and for `notBridged` also what.
    let details: WitlyNoticeDetails
    /// The app whose bridge writes this, `unknown` for what they all write.
    let platform: WitlyPlatformIdentity
    /// What a person wrote with it, which follows after an empty line. Or empty.
    let caption: String
    /// False for failed media of which the sentence doesn't say what it was.
    let namesMedium: Bool
    
    /// Nil for everything else, which stays as it is. Also in a WhatsApp chat: the words of a business can come as a notice as well.
    /// - Parameter platform: The app of who sent it. With `unknown` it may be any, but not for a bot, which is always of one app.
    init?(_ text: String, platform: WitlyPlatformIdentity, isFromBot: Bool) {
        let rules = Self.rules.filter { $0.platform == .unknown || $0.platform == platform || !isFromBot && platform == .unknown }
        let matches = rules.lazy.compactMap { rule in
            rule.pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).map { (rule, $0) }
        }
        // Nobody but the bot can say that something of the user's didn't arrive.
        guard let (rule, match) = matches.first, rule.kind != .notBridged || isFromBot else { return nil }
        func group(_ name: String) -> String? {
            Range(match.range(withName: name), in: text).map { String(text[$0]) }
        }
        
        let medium = group("media")
        kind = if case .mediaFailed = rule.kind, let medium { .mediaFailed(Self.medium(named: medium)) } else { rule.kind }
        namesMedium = medium != nil
        details = if rule.kind == .notBridged {
            Self.notBridged(group("what"), isCertain: group("certainty") == "was not", why: group("why") ?? "")
        } else {
            .init(reason: rule.reason)
        }
        self.platform = rule.platform
        caption = group("caption") ?? ""
    }
    
    /// By the name that a bridge has for it. Any other is a file.
    static func medium(named name: String) -> WitlyNotice.Medium {
        switch name {
        case "photo", "image": .photo
        case "video attachment", "video message": .video
        case "voice message": .voice
        case "audio attachment", "sticker sound": .audio
        case "sticker": .sticker
        default: .file
        }
    }
    
    /// WhatsApp's line about a call, which comes as an `m.text` like what people write.
    static func isCall(_ text: String) -> Bool {
        let (start, end) = ("Incoming ", "call. Use the WhatsApp app to answer.")
        guard text.hasPrefix(start), text.hasSuffix(end) else { return false }
        // Nothing, or one word for the kind of call.
        let middle = text.dropFirst(start.count).dropLast(end.count)
        return middle.isEmpty || middle.last == " " && !middle.dropLast().contains(" ")
    }
    
    // MARK: - Private
    
    /// In the words of the newer kind, `not_delivered`. Why is never shown, and of most reasons there is nothing to say.
    /// - Parameter what: The bridge calls an edit a message, and removing a reaction a redaction.
    private static func notBridged(_ what: String?, isCertain: Bool, why: String) -> WitlyNoticeDetails {
        func says(_ parts: [String]) -> Bool {
            parts.contains { why.localizedCaseInsensitiveContains($0) }
        }
        let reason: String? = if says(["media too large", "media duration too long", "voice message too long"]) {
            "too_large"
        } else if says(["not logged in"]) {
            "not_logged_in"
        } else if says(["unsupported message type", "unsupported media type", "unsupported view-limited type", "not supported here", "does not support",
                        "edits are not allowed", "too old to be edited", "edited too many times"]) {
            "unsupported"
        } else {
            nil
        }
        let name = switch what {
        case "reaction": "reaction"
        case "redaction": says(["reaction"]) ? "reaction_removal" : "deletion"
        default: says(["edit"]) ? "edit" : "message"
        }
        return .init(reason: reason, isCertain: isCertain, what: name)
    }
    
    private nonisolated struct Rule {
        let platform: WitlyPlatformIdentity
        let kind: WitlyNotice.Kind
        let reason: String?
        let pattern: NSRegularExpression
        
        /// - Parameter text: The whole sentence. The group `media` is what didn't load, and `caption` what a person wrote.
        init(_ platform: WitlyPlatformIdentity, _ kind: WitlyNotice.Kind, reason: String? = nil, _ text: String) {
            self.platform = platform
            self.kind = kind
            self.reason = reason
            // WhatsApp's bridge puts this before the text of everything that was forwarded, its own sentences too.
            let start = platform == .whatsapp ? #"(?:↷ Forwarded\n{1,2})?"# : ""
            do {
                pattern = try NSRegularExpression(pattern: #"\A\#(start)(?:\#(text))\z"#, options: .dotMatchesLineSeparators)
            } catch {
                fatalError("Not a pattern: \(text)")
            }
        }
    }
    
    private static let withCaption = #"(?:\n\n(?<caption>.*))?"#
    
    /// The first that fits counts.
    private static let rules: [Rule] = [
        .init(.unknown, .timer, #"Set the disappearing message timer to [^\n]*|Turned off disappearing messages(?:, but the change was ignored\.)?"#),
        .init(.unknown, .timer, #"Automatically (?:turned off disappearing messages|enabled disappearing message timer) [^\n]*"#),
        .init(.unknown, .notBridged,
              #"(?:\u26A0\uFE0F? )?(?:Your (?<what>message|reaction|redaction) (?<certainty>was not|may not have been) bridged|Handling your command panicked)(?:: (?<why>.*))?"#),
        .init(.unknown, .error, #"An error occurred while processing an incoming \w+"#),
        
        .init(.whatsapp, .mediaFailed(.file), reason: "not_on_phone",
              #"Failed to bridge media after re-requesting it from your phone: (?:media no longer available on phone|phone sent error response: \w*)\#(withCaption)"#),
        .init(.whatsapp, .mediaFailed(.file), reason: "failed", #"Failed to bridge media after re-requesting it from your phone: [^\n]*\#(withCaption)"#),
        .init(.whatsapp, .mediaFailed(.file), reason: "failed", #"Failed to bridge (?<media>[a-z ]+), please view it on the WhatsApp app\#(withCaption)"#),
        .init(.whatsapp, .mediaFailed(.file), reason: "waiting_for_phone",
              #"Old (?<media>[a-z ]+)\. Media will be requested from your phone automatically(?: soon| overnight|, one after the other)\.\#(withCaption)"#),
        .init(.whatsapp, .mediaFailed(.file), reason: "failed", #"Old (?<media>[a-z ]+)\. Requesting old media is not enabled on this bridge\.\#(withCaption)"#),
        .init(.whatsapp, .mediaFailed(.file), reason: "failed", "Failed to reupload vcard"),
        .init(.whatsapp, .waiting, #"Decrypting message from WhatsApp failed, waiting for sender to re-send\.\.\.[^\n]*"#),
        .init(.whatsapp, .restricted, #"This message is in a restricted chat, which WhatsApp only shows on your phone\.[^\n]*"#),
        .init(.whatsapp, .restricted, #"This Meta AI message can only be viewed in WhatsApp on your phone\."#),
        .init(.whatsapp, .viewOnce, #"You received a view once message\. For added privacy, you can only open it on the WhatsApp app\."#),
        .init(.whatsapp, .viewOnce, #"You sent a view once message from another device\."#),
        .init(.whatsapp, .passcode, #"You received a one-time passcode\. For added security, [^\n]*"#),
        .init(.whatsapp, .unsupported, "Unknown message type, please view it on the WhatsApp app|Contact array messages are not yet supported"),
        .init(.whatsapp, .unsupported, "Failed to parse event message|Failed to decrypt comment"),
        .init(.whatsapp, .liveLocation, #"Started sharing live location(?:: (?<caption>.*))?\n\nUse the WhatsApp app to see the location\."#),
        .init(.whatsapp, .pinned, "Pinned a message"),
        .init(.whatsapp, .unpinned, "Unpinned a message"),
        .init(.whatsapp, .kept, "Kept a message"),
        .init(.whatsapp, .unkept, "Unkept a message"),
        .init(.whatsapp, .statusMention, "Mentioned this chat in a status"),
        .init(.whatsapp, .album, #"Sent an album(?: with \d+ (?:image|video)s?(?: and \d+ videos?)?)?:"#),
        .init(.whatsapp, .historyShared, #"[^\n]+ sent message history(?: to [^\n]+)?(?: \(\d+ messages?\))?(?:, starting [^\n]+)?\."#),
        .init(.whatsapp, .securityCode, #"Your security code with [^\n]+ changed\."#),
        
        .init(.slack, .mediaFailed(.file), reason: "too_large", #"Too large (?<media>file) \(\d+ MB\)\#(withCaption)"#),
        .init(.slack, .mediaFailed(.file), reason: "failed", #"Failed to bridge (?<media>image)\#(withCaption)"#),
        .init(.slack, .mediaFailed(.file), reason: "failed", #"Failed to convert (?<media>voice message)(?:: [^\n]*)?\#(withCaption)"#),
        .init(.slack, .mediaFailed(.file), reason: "failed",
              #"(?:Failed to transfer file|Failed to download file from Slack|Failed to fetch Slack Connect file|File URL not found|Failed to rename temp file)\#(withCaption)"#),
        .init(.slack, .unsupported, #"Unsupported external file\#(withCaption)"#),
        .init(.slack, .unsupported, "Failed to convert Slack message blocks"),
        .init(.slack, .huddleEnded, "Huddle ended"),
        .init(.slack, .huddle, #".*\n\nJoin via the Slack app: https://app\.slack\.com/client/\w+/\w+"#),
        
        .init(.instagram, .mediaFailed(.file), reason: "too_large", "Too large attachment"),
        .init(.instagram, .mediaFailed(.file), reason: "failed", "Failed to transfer attachment"),
        .init(.instagram, .viewOnce, #"This \w+ can only be \w+ once\. Use the Instagram app to view\."#),
        .init(.instagram, .unsupported, #"Unsupported message\. Use the Instagram app to view\."#),
        .init(.instagram, .unsupported, #"Unrecognized [\w ]* ?attachment (?:message\. Use the Instagram app to view\.|type)"#)
    ]
}

nonisolated extension WitlyNotice {
    /// What a bridge says with this message, by its kind or by one of its sentences. Nil for what a person sent.
    ///
    /// A sentence only counts in an `m.notice`, as the bridges write all their own ones so and what people write as `m.text`, and only
    /// from a person or the bot of one of the user's own bridges, or from the user. What the bridge sends as the user has its mark.
    /// The one exception is WhatsApp's line about a call. An open chat asks for the mark that the bridge puts beside it.
    /// - Parameters:
    ///   - item: The whole event. Nil in the inbox and in a quote, which don't have it.
    ///   - medium: What is missing, if that is known from elsewhere (`WitlyMissingMedia`).
    ///   - roomID: The chat of the item, so that its row in Chats learns what is missing. Nil if it isn't known.
    init?(_ message: MessageType, from senderID: String, ownUserID: String, roomPlatform: WitlyPlatformIdentity, item: EventTimelineItem? = nil, medium: Medium? = nil,
          roomID: String? = nil) {
        switch message {
        case .other(let type, let body):
            guard Self.kind(of: type) != nil else { return nil }
            self.init(type: type, body: body, from: senderID, ownUserID: ownUserID, roomPlatform: roomPlatform, json: item?.lazyProvider.latestJson())
        case .notice(let content):
            let senderPlatform = WitlyBridgeIdentity.platform(ofBridge: senderID)
            let isFromBot = WitlyBridgeIdentity.isOwnBridgeBot(senderID, ownUserID: ownUserID)
            guard let sentence = WitlyBridgeSentence(content.body, platform: senderPlatform == .unknown ? roomPlatform : senderPlatform, isFromBot: isFromBot) else {
                // What the bot says is its own, so one that isn't known here is "Something new in WhatsApp". Only the words of a business can come so.
                guard isFromBot, item.map({ WitlyBridgeEvent(json: $0.lazyProvider.latestJson()).isFromBusiness }) != true else { return nil }
                self.init(kind: .other, details: WitlyNoticeDetails(), body: "", from: senderID, ownUserID: ownUserID, roomPlatform: roomPlatform)
                return
            }
            let event = item.map { WitlyBridgeEvent(json: $0.lazyProvider.latestJson()) }
            if senderID == ownUserID, let event, !event.isSentByBridge { return nil }
            
            var kind = sentence.kind
            if case .mediaFailed = kind, !sentence.namesMedium, let medium = medium ?? item.flatMap({ WitlyMissingMedia.medium(of: $0, in: roomID) }) {
                kind = .mediaFailed(medium)
            }
            var details = sentence.details
            if kind == .timer, let seconds = event?.timerSeconds {
                details.state = seconds == 0 ? "off" : "on"
                details.seconds = seconds
            }
            self.init(kind: kind, details: details, body: sentence.caption, from: senderID, ownUserID: ownUserID,
                      roomPlatform: roomPlatform == .unknown ? sentence.platform : roomPlatform)
        case .text(let content):
            guard WitlyBridgeSentence.isCall(content.body), WitlyBridgeIdentity.platform(ofGhost: senderID) == .whatsapp,
                  item.map({ WitlyBridgeEvent(json: $0.lazyProvider.latestJson()).isCall }) ?? true else { return nil }
            self.init(kind: .call, details: WitlyNoticeDetails(), body: "", from: senderID, ownUserID: ownUserID, roomPlatform: .whatsapp)
        default:
            return nil
        }
    }
}

/// What was missing of what WhatsApp's bridge asked the phone for in vain. Its last sentence doesn't say, only the first version of the
/// event does. A quote and the inbox don't have that, so what was read once is kept here until the app closes.
nonisolated enum WitlyMissingMedia {
    private static let known = OSAllocatedUnfairLock<[String: WitlyNotice.Medium]>(initialState: [:])
    
    /// Of an event that an open chat has shown.
    static func medium(ofEvent eventID: String) -> WitlyNotice.Medium? {
        known.withLock { $0[eventID] }
    }
    
    /// From the event itself. With its chat, the row in Chats learns it too.
    static func medium(of item: EventTimelineItem, in roomID: String? = nil) -> WitlyNotice.Medium? {
        guard let medium = WitlyBridgeEvent(json: item.lazyProvider.debugInfo().originalJson).failedMedium else { return nil }
        if case .eventId(let eventID) = item.eventOrTransactionId {
            known.withLock { $0[eventID] = medium }
        }
        if let roomID, let timestamp = WitlyBridgeEvent(json: item.lazyProvider.latestJson()).timestamp {
            WitlyMissingMediaLookup.shared.learn(medium, for: .init(roomID: roomID, senderID: item.sender, timestamp: timestamp))
        }
        return medium
    }
}

/// Finds out the same for the last message of a chat in the inbox, which comes without its event. It opens the timeline of the chat for
/// that, which can take long or never answer, so nothing ever waits for it: the row says "File" until `found` names its chat. What an
/// open chat shows is learned from that as well, so a row whose turn never came is right once its chat was opened.
final nonisolated class WitlyMissingMediaLookup: Sendable {
    static let shared = WitlyMissingMediaLookup(atOnce: 2, atMost: 40, keptForNew: 20)
    
    /// The last message of a chat. The chat has to be in it: WhatsApp answers in whole seconds and for many messages at once, and the
    /// user is the same sender everywhere.
    nonisolated struct Key: Hashable {
        let roomID: String
        let senderID: String
        let timestamp: UInt64
    }
    
    private struct Job {
        let key: Key
        let room: Room
        let text: String
    }
    
    private struct State {
        var known = [Key: WitlyNotice.Medium]()
        var asked = Set<Key>()
        /// Those that have a row in Chats.
        var rows = Set<Key>()
        var waiting = [Job]()
        var running = 0
    }
    
    private let atOnce: Int
    private let atMost: Int
    private let keptForNew: Int
    private let start: UInt64
    private let state = OSAllocatedUnfairLock<State>(uncheckedState: State())
    /// The ID of a chat whose row can say more now. Sent from any thread, which a subject allows.
    nonisolated(unsafe) let found = PassthroughSubject<String, Never>()
    
    /// - Parameters:
    ///   - atOnce: How many chats are looked into at a time. One that never answers keeps its place.
    ///   - atMost: How many are looked into until the app closes. The rest stay files until their chat is opened.
    ///   - keptForNew: How many more, only for what failed after `start`. Without these, old chats would use up every place at launch.
    ///   - start: In milliseconds since 1970, as the events have it.
    init(atOnce: Int, atMost: Int, keptForNew: Int = 0, start: UInt64 = UInt64(Date.now.timeIntervalSince1970 * 1000)) {
        self.atOnce = atOnce
        self.atMost = atMost
        self.keptForNew = keptForNew
        self.start = start
    }
    
    /// What is known by now. Returns at once, and looks the rest up later. Nil for every other message, at no cost.
    /// - Parameter timestamp: When the bridge gave up, not when the message was sent: the last message is the edit that says so.
    func medium(ofLast content: TimelineItemContent, from senderID: String, at timestamp: UInt64, in room: Room) -> WitlyNotice.Medium? {
        guard let text = Self.notice(in: content),
              let sentence = WitlyBridgeSentence(text, platform: WitlyBridgeIdentity.platform(ofBridge: senderID), isFromBot: false),
              sentence.platform == .whatsapp, case .mediaFailed = sentence.kind, !sentence.namesMedium, sentence.caption.isEmpty else { return nil }
        let job = Job(key: Key(roomID: room.id(), senderID: senderID, timestamp: timestamp), room: room, text: text)
        let isNew = timestamp >= start
        let medium = state.withLockUnchecked { state -> WitlyNotice.Medium? in
            state.rows.insert(job.key)
            if let medium = state.known[job.key] { return medium }
            if state.asked.count < (isNew ? atMost + keptForNew : atMost), state.asked.insert(job.key).inserted {
                state.waiting.insert(job, at: isNew ? 0 : state.waiting.endIndex)
            }
            return nil
        }
        startNext()
        return medium
    }
    
    /// From whoever found out, the lookup itself or an open chat. Two messages of one chat can have the same key. An open chat goes from
    /// old to new, so the last one counts.
    func learn(_ medium: WitlyNotice.Medium, for key: Key) {
        let changesRow = state.withLockUnchecked { state in
            state.known.updateValue(medium, forKey: key) != medium && state.rows.contains(key)
        }
        if changesRow { found.send(key.roomID) }
    }
    
    private func startNext() {
        let job = state.withLockUnchecked { state -> Job? in
            guard state.running < atOnce, !state.waiting.isEmpty else { return nil }
            state.running += 1
            return state.waiting.removeFirst()
        }
        guard let job else { return }
        Task.detached(priority: .utility) { [self] in
            let medium = await Self.look(for: job)
            state.withLockUnchecked { $0.running -= 1 }
            if let medium { learn(medium, for: job.key) }
            startNext()
        }
    }
    
    /// In what the phone has of the chat already.
    private static func look(for job: Job) async -> WitlyNotice.Medium? {
        guard let timeline = try? await job.room.timeline() else { return nil }
        let (updates, continuation) = AsyncStream<[TimelineDiff]>.makeStream()
        // What is there already comes before this returns.
        let handle = await timeline.addListener(listener: SDKListener { continuation.yield($0) })
        continuation.finish()
        defer { handle.cancel() }
        for await diffs in updates {
            for case .reset(let items) in diffs {
                let events = items.reversed().lazy.compactMap { $0.asEvent() }
                if let event = events.first(where: { $0.sender == job.key.senderID && notice(in: $0.content) == job.text }) {
                    return WitlyMissingMedia.medium(of: event)
                }
            }
        }
        return nil
    }
    
    private static func notice(in content: TimelineItemContent) -> String? {
        guard case .msgLike(let message) = content, case .message(let messageContent) = message.kind, case .notice(let notice) = messageContent.msgType else { return nil }
        return notice.body
    }
}

/// What the bridges put into an event beside the message itself.
nonisolated struct WitlyBridgeEvent {
    private let content: [String: Any]
    /// In milliseconds since 1970.
    let timestamp: UInt64?
    
    init(json: String?) {
        let event = json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: Any]
        timestamp = (event?["origin_server_ts"] as? NSNumber)?.uint64Value
        content = event?["content"] as? [String: Any] ?? [:]
    }
    
    /// On everything that a bridge sends as the user, for what they did in the other app.
    var isSentByBridge: Bool {
        content["fi.mau.double_puppet_source"] != nil
    }
    
    /// Of media that WhatsApp's bridge asks the phone for. The sentence in its place later doesn't say any more what it was.
    var failedMedium: WitlyNotice.Medium? {
        let media = content["fi.mau.whatsapp.failed_media"] as? [String: Any]
        return (media?["type_description"] as? String).map(WitlyBridgeSentence.medium(named:))
    }
    
    /// Of a business in WhatsApp. When its picture didn't load, the bridge writes its words as a notice.
    var isFromBusiness: Bool {
        content["fi.mau.whatsapp.business_message_type"] != nil
    }
    
    /// Whether an invitation from the bot says that somebody came into the chat. The bridge also invites whoever wrote a message and isn't
    /// in the chat any more, or never was, such as an integration in Slack. That invitation lacks the first mark, or for the user the name.
    func saysWasAdded(isYou: Bool) -> Bool {
        content["fi.mau.will_auto_accept"] as? Bool == true && !isFromSync && (!isYou || content["displayname"] is String)
    }
    
    /// Whether a removal by the bot says that somebody left the chat or was removed there.
    var saysIsGone: Bool {
        content["membership"] != nil && !isFromSync
    }
    
    /// The bridge compared its list of people with that of the app. Then it also takes out the old ID of somebody who has a new one in
    /// WhatsApp, and integrations in Slack that only wrote a message.
    private var isFromSync: Bool {
        content["com.beeper.exclude_from_timeline"] as? Bool == true || content["reason"] as? String == "User is not in remote chat"
    }
    
    var isCall: Bool {
        (content["com.beeper.action_message"] as? [String: Any])?["type"] as? String == "call"
    }
    
    /// Of disappearing messages, 0 when they were switched off.
    var timerSeconds: Int? {
        let action = content["com.beeper.action_message"] as? [String: Any]
        return (action?["timer"] as? Int).map { $0 / 1000 }
    }
}

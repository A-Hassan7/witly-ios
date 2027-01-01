//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// A sentence that a bridge wrote into a chat itself, in English and without a kind, such as "Failed to bridge photo, please view it on
/// the WhatsApp app". Chats are full of them from before the bridges had kinds. See `Witly/AGENTS.md`, §8.9.
///
/// The sentences are those in the source of the bridges that we run or ran, and the kinds are those of `notices.go` in witly-bridges. A
/// sentence alone is never enough, see `WitlyNotice.init(_:from:ownUserID:roomPlatform:item:)`.
nonisolated struct WitlyBridgeSentence: Hashable {
    let kind: WitlyNotice.Kind
    let reason: String?
    /// The app whose bridge writes this, `unknown` for what they all write.
    let platform: WitlyPlatformIdentity
    /// What a person wrote with it, which follows after an empty line. Or empty.
    let caption: String
    /// False for failed media of which the sentence doesn't say what it was.
    let namesMedium: Bool
    
    /// Nil for everything else, which stays as it is. Also in a WhatsApp chat: the words of a business can come as a notice as well.
    /// - Parameter platform: The app of who sent it. With `unknown` it may be any.
    init?(_ text: String, platform: WitlyPlatformIdentity, isFromBot: Bool) {
        let rules = Self.rules.filter { $0.platform == .unknown || !isFromBot && (platform == .unknown || $0.platform == platform) }
        let matches = rules.lazy.compactMap { rule in
            rule.pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).map { (rule, $0) }
        }
        guard let (rule, match) = matches.first else { return nil }
        func group(_ name: String) -> String? {
            Range(match.range(withName: name), in: text).map { String(text[$0]) }
        }
        
        let medium = group("media")
        kind = if case .mediaFailed = rule.kind, let medium { .mediaFailed(Self.medium(named: medium)) } else { rule.kind }
        namesMedium = medium != nil
        reason = rule.reason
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
    
    // MARK: - Private
    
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
        // There are no words for this one yet.
        .init(.whatsapp, .other, #"Your security code with [^\n]+ changed\."#),
        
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
    /// - Parameter item: The whole event. Nil in the inbox and in a quote, which don't have it.
    init?(_ message: MessageType, from senderID: String, ownUserID: String, roomPlatform: WitlyPlatformIdentity, item: EventTimelineItem? = nil) {
        switch message {
        case .other(let type, let body):
            guard Self.kind(of: type) != nil else { return nil }
            self.init(type: type, body: body, from: senderID, ownUserID: ownUserID, roomPlatform: roomPlatform, json: item?.lazyProvider.latestJson())
        case .notice(let content):
            let senderPlatform = WitlyBridgeIdentity.platform(ofBridge: senderID)
            guard let sentence = WitlyBridgeSentence(content.body, platform: senderPlatform == .unknown ? roomPlatform : senderPlatform,
                                                     isFromBot: WitlyBridgeIdentity.isOwnBridgeBot(senderID, ownUserID: ownUserID)) else { return nil }
            let event = item.map { WitlyBridgeEvent(json: $0.lazyProvider.latestJson()) }
            if senderID == ownUserID, let event, !event.isSentByBridge { return nil }
            
            var kind = sentence.kind
            if case .mediaFailed = kind, !sentence.namesMedium, let item,
               let medium = WitlyBridgeEvent(json: item.lazyProvider.debugInfo().originalJson).failedMedium {
                kind = .mediaFailed(medium)
            }
            var details = WitlyNoticeDetails(reason: sentence.reason)
            if kind == .timer, let seconds = event?.timerSeconds {
                details.state = seconds == 0 ? "off" : "on"
                details.seconds = seconds
            }
            self.init(kind: kind, details: details, body: sentence.caption, from: senderID, ownUserID: ownUserID,
                      roomPlatform: roomPlatform == .unknown ? sentence.platform : roomPlatform)
        default:
            return nil
        }
    }
}

/// What the bridges put into an event beside the message itself.
private nonisolated struct WitlyBridgeEvent {
    private let content: [String: Any]
    
    init(json: String?) {
        let event = json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: Any]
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
    
    /// Of disappearing messages, 0 when they were switched off.
    var timerSeconds: Int? {
        let action = content["com.beeper.action_message"] as? [String: Any]
        return (action?["timer"] as? Int).map { $0 / 1000 }
    }
}

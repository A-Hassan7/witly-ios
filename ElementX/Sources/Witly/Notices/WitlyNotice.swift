//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import MatrixRustSDK
import SwiftUI

/// What a bridge writes into a chat itself, such as that a photo didn't load. The bridge only says what happened, by the type of the
/// message, and the words are Witly's. See `Witly/AGENTS.md`, §8.9.
nonisolated struct WitlyNotice: Hashable {
    enum Medium: String {
        case photo, video, voice, audio, file, sticker
    }
    
    enum Kind: Hashable {
        case mediaFailed(Medium)
        case viewOnce, passcode, waiting, unsupported, restricted, liveLocation, call, huddle, error
        /// A message from before the account started fresh, which this phone can't open. The app says this itself, no bridge does.
        case locked
        /// Also every kind that this app doesn't know yet.
        case other
        // These don't count as a message, and are one small line in the middle.
        case huddleEnded, pinned, unpinned, kept, unkept, timer, historyShared, statusMention, securityCode
        /// What a bridge without kinds says in place of `notDelivered`. Only a line where nothing shows which message it is about.
        case notBridged
        // These have no row.
        case album, notDelivered
    }
    
    static let typePrefix = WitlyLastMessage.noticePrefix
    
    let kind: Kind
    let details: WitlyNoticeDetails
    /// The app it is about, `unknown` if nothing says.
    let platform: WitlyPlatformIdentity
    /// Whether the user did it, or sent the original.
    let isOwn: Bool
    /// The bridge's bot, which is nobody.
    let isFromBot: Bool
    /// What a person wrote with it.
    let caption: String?
    
    /// Nil if it isn't from one of the user's own bridges, as anybody on Matrix can send such a message.
    /// - Parameters:
    ///   - type: The `msgtype`.
    ///   - body: Only ever a person's words.
    ///   - roomPlatform: For what the user sent, as their ID doesn't say which app it is about.
    ///   - json: The whole event, for the details. Nil in the inbox, which doesn't have it.
    init?(type: String, body: String, from senderID: String, ownUserID: String, roomPlatform: WitlyPlatformIdentity, json: String? = nil) {
        guard let kind = Self.kind(of: type) else { return nil }
        self.init(kind: kind, details: .init(json: json), body: body, from: senderID, ownUserID: ownUserID, roomPlatform: roomPlatform)
    }
    
    /// The same for what is known already.
    init?(kind: Kind, details: WitlyNoticeDetails, body: String, from senderID: String, ownUserID: String, roomPlatform: WitlyPlatformIdentity) {
        isOwn = senderID == ownUserID
        isFromBot = WitlyBridgeIdentity.isOwnBridgeBot(senderID, ownUserID: ownUserID)
        guard isOwn || isFromBot || WitlyBridgeIdentity.isOnOwnServer(senderID, ownUserID: ownUserID) && WitlyBridgeIdentity.isBridgeGhost(userID: senderID) else {
            return nil
        }
        
        self.kind = kind
        self.details = details
        let senderPlatform = WitlyBridgeIdentity.platform(ofBridge: senderID)
        platform = senderPlatform == .unknown ? roomPlatform : senderPlatform
        let words = body.trimmingCharacters(in: .whitespacesAndNewlines)
        caption = words.isEmpty ? nil : words
    }
    
    /// In place of a message that is locked, whoever sent it.
    static func locked(from senderID: String, ownUserID: String, roomPlatform: WitlyPlatformIdentity) -> WitlyNotice {
        .init(locked: senderID, ownUserID: ownUserID, roomPlatform: roomPlatform)
    }
    
    private init(locked senderID: String, ownUserID: String, roomPlatform: WitlyPlatformIdentity) {
        kind = .locked
        details = .init()
        let isGhost = WitlyBridgeIdentity.isOnOwnServer(senderID, ownUserID: ownUserID) && WitlyBridgeIdentity.isBridgeGhost(userID: senderID)
        let senderPlatform = isGhost ? WitlyBridgeIdentity.platform(ofBridge: senderID) : .unknown
        platform = senderPlatform == .unknown ? roomPlatform : senderPlatform
        isOwn = senderID == ownUserID
        isFromBot = false
        caption = nil
    }
    
    /// Nil for every other type of message.
    static func kind(of type: String) -> Kind? {
        guard type.hasPrefix(typePrefix) else { return nil }
        let name = type.dropFirst(typePrefix.count)
        let mediaPrefix = "media_failed."
        if name.hasPrefix(mediaPrefix), let medium = Medium(rawValue: String(name.dropFirst(mediaPrefix.count))) {
            return .mediaFailed(medium)
        }
        return switch name {
        case "view_once": .viewOnce
        case "passcode": .passcode
        case "waiting": .waiting
        case "unsupported": .unsupported
        case "restricted": .restricted
        case "live_location": .liveLocation
        case "call": .call
        case "huddle": .huddle
        case "error": .error
        case "huddle_ended": .huddleEnded
        case "pinned": .pinned
        case "unpinned": .unpinned
        case "kept": .kept
        case "unkept": .unkept
        case "timer": .timer
        case "history_shared": .historyShared
        case "status_mention": .statusMention
        case "album": .album
        case "not_delivered": .notDelivered
        default: .other
        }
    }
    
    /// Whether a message of this type never has a row or a preview, whoever sent it.
    static func hasNoRow(type: String) -> Bool {
        switch kind(of: type) {
        case .album, .notDelivered: true
        default: false
        }
    }
}

/// What the bridge says about a notice beside its kind. All of it may be missing.
nonisolated struct WitlyNoticeDetails: Hashable {
    static let field = "com.witly.notice"
    
    var reason: String?
    /// False if it may have gone out all the same.
    var isCertain = true
    /// Whether trying again makes sense.
    var mayRetry = false
    /// What was not delivered: `message`, `edit`, `reaction`, `deletion` or `reaction_removal`.
    var what: String?
    /// The event that was edited, reacted to or removed.
    var target: String?
    /// Of a reaction that wasn't removed: its key, if the bridge knows it, and the message it is on. The reaction itself is empty by then.
    var reaction: String?
    var message: String?
    /// Of the timer: `on`, `off` or `changed`.
    var state: String?
    var seconds: Int?
}

nonisolated extension WitlyNoticeDetails {
    /// - Parameter json: The event as it is now. After an edit its newest content is in `m.new_content`.
    init(json: String?) {
        guard let json,
              let event = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let content = event["content"] as? [String: Any],
              let field = ((content["m.new_content"] as? [String: Any])?[Self.field] ?? content[Self.field]) as? [String: Any] else {
            self.init()
            return
        }
        self.init(reason: field["reason"] as? String,
                  isCertain: field["certain"] as? Bool ?? true,
                  mayRetry: field["retry"] as? Bool ?? false,
                  what: field["what"] as? String,
                  target: field["target"] as? String,
                  reaction: field["reaction"] as? String,
                  message: field["message"] as? String,
                  state: field["state"] as? String,
                  seconds: field["seconds"] as? Int)
    }
}

// MARK: - Words

nonisolated extension WitlyNotice {
    /// The first line of its bubble. Nil for one without a bubble, and if it would have to name an app that isn't known.
    var title: String? {
        switch kind {
        case .mediaFailed(let medium): failedTitle(of: medium)
        case .viewOnce: UntranslatedL10n.screenWitlyNoticeViewOnce
        case .passcode: UntranslatedL10n.screenWitlyNoticePasscode
        case .waiting: UntranslatedL10n.screenWitlyNoticeWaiting
        case .unsupported: UntranslatedL10n.screenWitlyNoticeUnsupported
        case .restricted: UntranslatedL10n.screenWitlyNoticeRestricted
        case .liveLocation: UntranslatedL10n.screenWitlyNoticeLiveLocation
        case .call: platform == .instagram ? UntranslatedL10n.screenWitlyNoticeInstagramCall : UntranslatedL10n.screenWitlyNoticeCall
        case .huddle: UntranslatedL10n.screenWitlyNoticeHuddle
        case .error: UntranslatedL10n.screenWitlyNoticeError
        case .locked: UntranslatedL10n.screenWitlyNoticeLocked
        case .other: platform.displayName.map { UntranslatedL10n.screenWitlyNoticeOther($0) }
        case .huddleEnded, .pinned, .unpinned, .kept, .unkept, .timer, .historyShared, .statusMention, .securityCode, .notBridged, .album, .notDelivered: nil
        }
    }
    
    /// The quiet line below the title. The user knows what they sent, so theirs only has one with a reason.
    var secondLine: String? {
        if case .mediaFailed = kind {
            return switch details.reason {
            case "waiting_for_phone": UntranslatedL10n.screenWitlyNoticeReasonPhone
            case "not_on_phone": UntranslatedL10n.screenWitlyNoticeReasonGone
            case "too_large": platform.displayName.map { UntranslatedL10n.screenWitlyNoticeReasonLarge($0) }
            default: seeItInApp
            }
        }
        guard !isOwn else { return nil }
        return switch kind {
        case .viewOnce: platform.displayName.map { UntranslatedL10n.screenWitlyNoticeViewOnceNote($0) }
        case .passcode: UntranslatedL10n.screenWitlyNoticePasscodeNote
        case .waiting: UntranslatedL10n.screenWitlyNoticeWaitingNote
        case .unsupported, .error, .other, .locked: seeItInApp
        case .restricted, .liveLocation: WitlyPlatformIdentity.whatsapp.displayName.map { UntranslatedL10n.screenWitlyNoticeSeeIt($0) }
        case .huddle: UntranslatedL10n.screenWitlyNoticeHuddleNote
        default: nil
        }
    }
    
    /// The small line in the middle. Nil for the other kinds.
    /// - Parameter name: Of who did it. A bridge's bot, and somebody without a name, isn't named in it.
    func line(by name: String) -> String? {
        let person = name
        let known = isOwn ? L10n.commonYou : isKnown(name) ? name : nil
        let name = isOwn ? L10n.commonYou : name
        return switch kind {
        case .securityCode: securityCodeLine(of: person)
        case .notBridged: notBridgedLine
        case .huddleEnded: UntranslatedL10n.screenWitlyNoticeHuddleEnded
        case .pinned: known.map { UntranslatedL10n.screenWitlyNoticePinned($0, pinApp) } ?? UntranslatedL10n.screenWitlyNoticePinnedUnnamed(pinApp)
        case .unpinned: known.map { UntranslatedL10n.screenWitlyNoticeUnpinned($0, pinApp) } ?? UntranslatedL10n.screenWitlyNoticeUnpinnedUnnamed(pinApp)
        case .kept: known.map { UntranslatedL10n.screenWitlyNoticeKept($0) } ?? UntranslatedL10n.screenWitlyNoticeKeptUnnamed
        case .unkept: known.map { UntranslatedL10n.screenWitlyNoticeUnkept($0) } ?? UntranslatedL10n.screenWitlyNoticeUnkeptUnnamed
        case .timer: timerLine(by: name)
        case .historyShared: UntranslatedL10n.screenWitlyNoticeHistoryShared
        case .statusMention: known.map { UntranslatedL10n.screenWitlyNoticeStatusMention($0) } ?? UntranslatedL10n.screenWitlyNoticeStatusMentionUnnamed
        default: nil
        }
    }
    
    /// In the inbox and in a quote: what the person wrote, else what it is, and never a reason.
    /// - Parameter isUnread: whether something in the chat is unread, as only then it is a "New message". False where that isn't known.
    func shortText(by name: String, isUnread: Bool = false) -> String? {
        if kind == .album {
            return UntranslatedL10n.screenWitlyNoticeAlbum
        }
        if kind == .notBridged, details.what == "message" {
            return details.isCertain ? UntranslatedL10n.screenWitlyNoticeNotSent : UntranslatedL10n.screenWitlyNoticeNotSentMaybe
        }
        if let line = line(by: name) {
            return line
        }
        guard title != nil else { return nil }
        if let caption {
            return caption
        }
        return switch kind {
        case .mediaFailed(let medium): shortName(of: medium)
        case .waiting: UntranslatedL10n.screenWitlyNoticeWaitingShort
        case .locked: UntranslatedL10n.screenWitlyNoticeLockedShort
        case .unsupported, .restricted, .error: WitlyLastMessage.unknownText(isOwn: isOwn, isUnread: isUnread)
        default: title
        }
    }
    
    // MARK: - Private
    
    /// Whether the name is that of a person.
    private func isKnown(_ name: String) -> Bool {
        !isFromBot && !name.isBlank && name != WitlyPersonName.unknown && !name.hasPrefix("@")
    }
    
    /// Where nothing says which app it is, it is WhatsApp: its bridge is the only one that tells of pins.
    private var pinApp: String {
        platform.displayName ?? WitlyPlatformIdentity.whatsapp.displayName ?? ""
    }
    
    private func securityCodeLine(of name: String) -> String {
        !isOwn && isKnown(name) ? UntranslatedL10n.screenWitlyNoticeSecurityCodeOf(name) : UntranslatedL10n.screenWitlyNoticeSecurityCode
    }
    
    private var notBridgedLine: String {
        guard let app = platform.displayName else {
            return details.isCertain ? UntranslatedL10n.screenWitlyNoticeNotSent : UntranslatedL10n.screenWitlyNoticeNotSentMaybe
        }
        return switch details.what {
        case "edit": details.isCertain ? UntranslatedL10n.screenWitlyUndeliveredEdit : UntranslatedL10n.screenWitlyUndeliveredEditMaybe
        case "deletion": UntranslatedL10n.screenWitlyUndeliveredDeletion(app)
        case "reaction": UntranslatedL10n.screenWitlyUndeliveredReaction
        case "reaction_removal":
            details.isCertain ? UntranslatedL10n.screenWitlyUndeliveredReactionRemoval : UntranslatedL10n.screenWitlyUndeliveredReactionRemovalMaybe
        default: details.isCertain ? UntranslatedL10n.screenWitlyNoticeNotReached(app) : UntranslatedL10n.screenWitlyNoticeNotReachedMaybe(app)
        }
    }
    
    private var seeItInApp: String? {
        platform.displayName.map { UntranslatedL10n.screenWitlyNoticeSeeIt($0) }
    }
    
    private func failedTitle(of medium: Medium) -> String {
        switch medium {
        case .photo: UntranslatedL10n.screenWitlyNoticeFailedPhoto
        case .video: UntranslatedL10n.screenWitlyNoticeFailedVideo
        case .voice: UntranslatedL10n.screenWitlyNoticeFailedVoice
        case .audio: UntranslatedL10n.screenWitlyNoticeFailedAudio
        // Instagram's bridge doesn't say what it was.
        case .file: platform == .instagram ? UntranslatedL10n.screenWitlyNoticeFailedAttachment : UntranslatedL10n.screenWitlyNoticeFailedFile
        case .sticker: UntranslatedL10n.screenWitlyNoticeFailedSticker
        }
    }
    
    private func shortName(of medium: Medium) -> String {
        switch medium {
        case .photo: UntranslatedL10n.screenWitlyMessagePhoto
        case .video: L10n.commonVideo
        case .voice: L10n.commonVoiceMessage
        case .audio: L10n.commonAudio
        case .file: platform == .instagram ? UntranslatedL10n.screenWitlyNoticeAttachment : L10n.commonFile
        case .sticker: L10n.commonSticker
        }
    }
    
    private func timerLine(by name: String) -> String {
        switch details.state {
        case "off":
            isFromBot ? UntranslatedL10n.screenWitlyNoticeTimerOff : UntranslatedL10n.screenWitlyNoticeTimerOffBy(name)
        case "on", "changed":
            if let time = details.seconds.flatMap(Self.time) {
                isFromBot ? UntranslatedL10n.screenWitlyNoticeTimerSet(time) : UntranslatedL10n.screenWitlyNoticeTimerSetBy(name, time)
            } else {
                UntranslatedL10n.screenWitlyNoticeTimerOn
            }
        default:
            // The inbox can't tell whether it is on.
            UntranslatedL10n.screenWitlyNoticeTimerChanged
        }
    }
    
    /// In the largest unit that fits without a rest: "7 days", but "24 hours" for one day.
    static func time(seconds: Int) -> String? {
        guard seconds > 0 else { return nil }
        let day = 86400
        // Without the changes to and from summer time.
        var calendar = Calendar.current
        calendar.timeZone = .gmt
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.unitsStyle = .full
        formatter.allowedUnits = if seconds > day, seconds.isMultiple(of: day) {
            .day
        } else if seconds.isMultiple(of: 3600) {
            .hour
        } else if seconds.isMultiple(of: 60) {
            .minute
        } else {
            .second
        }
        return formatter.string(from: TimeInterval(seconds))
    }
}

nonisolated extension MessageType {
    /// The same message in a form whose text doesn't name who wrote it: an emote is "* Name waves", and becomes "waves".
    var witlyWithoutSender: MessageType {
        guard case .emote(let content) = self else { return self }
        return .text(content: .init(body: content.body, formatted: content.formatted))
    }
}

#if IS_MAIN_APP

// MARK: - Look

extension WitlyNotice {
    /// Never a warning, as nothing went wrong for the user.
    var icon: KeyPath<CompoundIcons, Image> {
        switch kind {
        case .mediaFailed(.photo): \.image
        case .mediaFailed(.video): \.videoCall
        case .mediaFailed(.voice): \.micOnSolid
        case .mediaFailed(.audio): \.audio
        case .mediaFailed(.file): \.attachment
        case .mediaFailed(.sticker): \.sticker
        case .viewOnce: \.visibilityOn
        case .passcode, .locked: \.lock
        case .waiting: \.time
        case .restricted: \.mobile
        case .liveLocation: \.locationPin
        case .call: \.voiceCall
        case .huddle: \.headphonesSolid
        default: \.info
        }
    }
}

nonisolated extension WitlyPlatformIdentity {
    /// The app of a room by who made it, as a bridge's bot makes its rooms. For a room whose list of helpers isn't at hand; the inbox
    /// asks `classify`, which wants more proof.
    static func ofRoom(creators: [String], ownUserID: String) -> WitlyPlatformIdentity {
        let platforms = Set(creators.filter { WitlyBridgeIdentity.isOwnBridgeBot($0, ownUserID: ownUserID) }.map(WitlyBridgeIdentity.platform(ofBridge:)))
        return platforms.count == 1 ? platforms.first ?? .unknown : .unknown
    }
}

extension RoomTimelineItemFactoryProtocol {
    /// The same, and it knows the room and its app: for what a bridge reports, and for the names of people.
    func witlyMaking(rowsOf roomProxy: JoinedRoomProxyProtocol) -> RoomTimelineItemFactoryProtocol {
        guard var factory = self as? RoomTimelineItemFactory else { return self }
        factory.witlyPlatform = .ofRoom(roomProxy)
        factory.witlyRoomID = roomProxy.id
        return factory
    }
}

extension RoomEventStringBuilder {
    /// The same for a line about an event of the room.
    func witlyMaking(linesOf roomProxy: JoinedRoomProxyProtocol) -> RoomEventStringBuilder {
        var builder = self
        builder.witlyPlatform = .ofRoom(roomProxy)
        return builder
    }
}

extension WitlyPlatformIdentity {
    static func ofRoom(_ roomProxy: JoinedRoomProxyProtocol) -> WitlyPlatformIdentity {
        .ofRoom(creators: roomProxy.infoPublisher.value.creators, ownUserID: roomProxy.ownUserID)
    }
}
#endif

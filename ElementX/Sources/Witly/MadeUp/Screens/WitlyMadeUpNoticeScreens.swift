//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// A photo that didn't load, a view once message, a line in the middle, and a message of the user's that may not have gone out.
/// Start it with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1` for the new look.
final class WitlyMadeUpNoticesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-notices"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.noticesOfNote))
    }
}

/// The other bubbles, one after the other.
final class WitlyMadeUpMoreNoticesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-notices-more"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.otherNotices))
    }
}

/// What a bridge wrote before it had kinds for it, beside two with a kind. The last message is a person's own, with the same words.
final class WitlyMadeUpOldNoticesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-notices-old"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.oldNotices))
    }
}

/// The rest of what such a bridge writes: a call, a changed security code, and what it couldn't bridge.
final class WitlyMadeUpOldLinesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-notices-old-lines"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.oldLines))
    }
}

/// A group in which the bridge's bot writes between two people: bubbles and lines without a name.
final class WitlyMadeUpBotNoticesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-notices-bot"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.botNotices, in: WitlyMadeUp.chats[1]))
    }
}

/// Two messages from before the account started fresh, of a person's and of the user's, a reply that quotes one, and one that is still coming.
final class WitlyMadeUpLockedMessagesScreen: WitlyMadeUpScreen {
    override static var name: String {
        "chat-locked"
    }
    
    override var view: AnyView {
        // The rows are made at once, so the other screens aren't after a new start too.
        WitlyNewStart(userID: WitlyMadeUp.me.id).begin(at: WitlyMadeUp.lockedUntil)
        defer { WitlyNewStart.forget(userID: WitlyMadeUp.me.id, defaults: .standard) }
        return AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.lockedMessages))
    }
}

/// What didn't reach the other app: a message, an edit, a deletion, and a removed reaction.
final class WitlyMadeUpUndeliveredScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-notices-undelivered"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.undelivered))
    }
}

/// After a tap on "Might not have sent".
final class WitlyMadeUpMessageTapScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-notices-tap-message"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.noticesOfNote, tappedID: "$6"))
    }
}

/// After a tap on "Edit not sent".
final class WitlyMadeUpEditTapScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-notices-tap-edit"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.undelivered, tappedID: "$4"))
    }
}

/// After a tap on "Not deleted in WhatsApp".
final class WitlyMadeUpDeletionTapScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-notices-tap-deletion"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpNoticesView(events: WitlyMadeUp.undelivered, tappedID: "$6"))
    }
}

/// A chat with a notice above its message field that stays. "Undo" takes it away.
final class WitlyMadeUpNoticeAboveFieldScreen: WitlyMadeUpScreen {
    private let chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0])
    
    override class var name: String {
        "chat-notice-above-field"
    }
    
    override var view: AnyView {
        AnyView(chat.screen
            .overlay { WitlyUndoIndicatorView(indicator: .init(text: UntranslatedL10n.screenWitlyInboxMuted) { }) })
    }
}

private struct WitlyMadeUpNoticesView: View {
    @State private var chat: WitlyMadeUpOpenChat
    private let tappedItemID: TimelineItemIdentifier?
    
    /// - Parameter tappedID: The message whose mark is tapped once the chat is open.
    init(events: [TimelineItemProxy], in madeUpChat: WitlyMadeUp.Chat = WitlyMadeUp.chats[0], tappedID: String? = nil) {
        let rows = WitlyMadeUp.rows(of: events)
        tappedItemID = tappedID.flatMap { tappedID in rows.first { $0.id.eventID == tappedID }?.id }
        _chat = State(initialValue: WitlyMadeUpOpenChat(madeUpChat, items: rows))
    }
    
    var body: some View {
        chat.screen
            .task {
                guard let tappedItemID else { return }
                await chat.waitUntilOpen()
                // While the chat still slides in, nothing can be shown over it.
                try? await Task.sleep(for: .seconds(1))
                chat.tapSendInfo(of: tappedItemID)
            }
    }
}

private extension WitlyMadeUp {
    static var noticesOfNote: [TimelineItemProxy] {
        let priya = priyaOnWhatsApp
        return [
            text("look at this stage", id: "$1", from: priya, at: date("18:31")),
            notice("media_failed.photo", id: "$2", from: priya, field: ["reason": "waiting_for_phone"], at: date("18:31")),
            text("is that the karaoke place?", id: "$3", from: me, at: date("18:33")),
            notice("timer", id: "$4", from: priya, field: ["state": "on", "seconds": 86400], at: date("18:35")),
            notice("view_once", id: "$5", from: priya, at: date("18:36")),
            text("booked us in for friday", id: "$6", from: me, at: date("18:40")),
            notice("not_delivered", id: "$7", from: whatsAppBot, field: ["what": "message", "reason": "timeout", "certain": false, "retry": true], about: "$6", at: date("18:41"))
        ]
    }
    
    static var lockedUntil: Int64 {
        Int64(date("18:32").timeIntervalSince1970 * 1000)
    }
    
    static var lockedMessages: [TimelineItemProxy] {
        let priya = priyaOnWhatsApp
        return [
            locked(id: "$1", from: priya, at: date("18:30")),
            locked(id: "$2", from: me, at: date("18:31")),
            answer("yes, that one", id: "$3", from: priya, toLocked: "$1", of: priya, sentAt: date("18:30"), at: date("18:35")),
            text("great, see you there", id: "$4", from: me, at: date("18:36")),
            locked(id: "$5", from: priya, at: date("18:40"))
        ]
    }
    
    static var otherNotices: [TimelineItemProxy] {
        let priya = priyaOnWhatsApp
        return [
            notice("media_failed.voice", id: "$1", from: priya, field: ["reason": "not_on_phone"], at: date("18:20")),
            notice("media_failed.video", id: "$2", from: priya, field: ["reason": "too_large"], body: "the WHOLE thing", at: date("18:21")),
            notice("media_failed.file", id: "$3", from: me, field: ["reason": "failed"], at: date("18:22")),
            notice("waiting", id: "$4", from: priya, at: date("18:23")),
            notice("passcode", id: "$5", from: priya, at: date("18:24")),
            notice("restricted", id: "$6", from: priya, at: date("18:25")),
            notice("pinned", id: "$7", from: me, at: date("18:26")),
            notice("live_location", id: "$8", from: priya, at: date("18:27")),
            notice("call", id: "$9", from: priya, at: date("18:28")),
            notice("unsupported", id: "$10", from: priya, at: date("18:29")),
            notice("something_new", id: "$11", from: priya, at: date("18:30"))
        ]
    }
    
    static var oldNotices: [TimelineItemProxy] {
        let priya = priyaOnWhatsApp
        return [
            sentence("Failed to bridge photo, please view it on the WhatsApp app", id: "$1", from: priya, at: date("18:20")),
            notice("media_failed.photo", id: "$2", from: priya, field: ["reason": "failed"], at: date("18:21")),
            sentence("Old video attachment. Media will be requested from your phone automatically soon.\n\nthe WHOLE thing", id: "$3", from: priya, at: date("18:22")),
            sentence("Failed to bridge media after re-requesting it from your phone: media no longer available on phone", id: "$4", from: me,
                     original: ["fi.mau.whatsapp.failed_media": ["type_description": "photo"]], at: date("18:23")),
            sentence("Failed to bridge voice message, please view it on the WhatsApp app", id: "$5", from: priya, at: date("18:24")),
            sentence("Failed to bridge file attachment, please view it on the WhatsApp app", id: "$6", from: me, at: date("18:25")),
            sentence("Pinned a message", id: "$7", from: priya, at: date("18:26")),
            notice("pinned", id: "$8", from: priya, at: date("18:27")),
            sentence("Unknown message type, please view it on the WhatsApp app", id: "$9", from: priya, at: date("18:28")),
            text("Failed to bridge photo, please view it on the WhatsApp app", id: "$10", from: priya, at: date("18:29"))
        ]
    }
    
    static var oldLines: [TimelineItemProxy] {
        let priya = priyaOnWhatsApp
        return [
            call("Incoming voice call. Use the WhatsApp app to answer.", id: "$1", from: priya, at: date("18:20")),
            sentence("Your security code with Priya changed.", id: "$2", from: priya, at: date("18:21")),
            text("sorry, was on the tube", id: "$3", from: me, at: date("18:22")),
            sentence("⚠️ Your message was not bridged: not logged in", id: "$4", from: whatsAppBot, about: "$3", at: date("18:22")),
            text("call you at 7?", id: "$5", from: me, editedBy: "$edit", at: date("18:23")),
            sentence("⚠️ Your message was not bridged: server returned error 479", id: "$6", from: whatsAppBot, about: "$edit", at: date("18:24")),
            sentence("⚠️ Your message was not bridged: server returned error 479", id: "$7", from: whatsAppBot, about: "$older", at: date("18:25")),
            sentence("⚠️ Your message may not have been bridged: remote echo timed out", id: "$8", from: whatsAppBot, about: "$older", at: date("18:26")),
            sentence("⚠️ Your reaction was not bridged: not logged in", id: "$9", from: whatsAppBot, about: "$reaction", at: date("18:27"))
        ]
    }
    
    static var botNotices: [TimelineItemProxy] {
        let priya = priyaOnWhatsApp
        return [
            text("who has the tickets?", id: "$1", from: priya, at: date("18:20")),
            sentence("Failed to bridge photo, please view it on the WhatsApp app", id: "$2", from: whatsAppBot, at: date("18:21")),
            sentence("An error occurred while processing an incoming message", id: "$3", from: whatsAppBot, at: date("18:22")),
            text("me", id: "$4", from: me, at: date("18:23")),
            sentence("A sentence that Witly doesn't know", id: "$5", from: whatsAppBot, at: date("18:24")),
            text("see you there", id: "$6", from: priya, at: date("18:25")),
            notice("pinned", id: "$7", from: whatsAppBot, at: date("18:26")),
            notice("kept", id: "$8", from: whatsAppBot, at: date("18:27")),
            notice("status_mention", id: "$9", from: whatsAppBot, at: date("18:28")),
            sentence("⚠️ Your message was not bridged: not logged in", id: "$10", from: whatsAppBot, about: "$older", at: date("18:29"))
        ]
    }
    
    static var undelivered: [TimelineItemProxy] {
        [
            text("ok but who's telling him", id: "$1", from: priyaOnWhatsApp, at: date("18:42")),
            text("not me", id: "$2", from: me, at: date("18:43")),
            notice("not_delivered", id: "$3", from: whatsAppBot, field: ["what": "message", "reason": "failed", "retry": true], about: "$2", at: date("18:43")),
            text("you, obviously", id: "$4", from: me, at: date("18:44")),
            notice("not_delivered", id: "$5", from: whatsAppBot, field: ["what": "edit", "reason": "not_allowed", "target": "$4"], about: "$edit", at: date("18:45")),
            deletedMessage(id: "$6", from: me, at: date("18:46")),
            notice("not_delivered", id: "$7", from: whatsAppBot, field: ["what": "deletion", "reason": "failed", "target": "$6"], about: "$deletion", at: date("18:47")),
            notice("not_delivered", id: "$8", from: whatsAppBot, field: ["what": "reaction_removal", "reaction": "😂", "message": "$1"], about: "$removal", at: date("18:48"))
        ]
    }
    
    private static func date(_ time: String) -> Date {
        Message(id: "", sender: nil, text: "", time: time).date
    }
}
#endif

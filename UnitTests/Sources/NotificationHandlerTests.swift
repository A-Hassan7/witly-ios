//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing
import UserNotifications

/// From the push to what the extension hands to iOS.
struct NotificationHandlerTests {
    private static let roomID = "!room:example.com"
    private static let ownID = "@me:example.com"
    
    private let settings = UserSettings.mock(userID: Self.ownID)
    
    // MARK: - Words
    
    @Test("A message from one person has the name as its title and the message as its text")
    func person() async {
        let content = await alert(for: item(text("Hello")))
        #expect(content?.title == "Tess")
        #expect(content?.subtitle == "")
        #expect(content?.body == "Hello")
        #expect(content?.sound != nil)
    }
    
    @Test("A message in a group has the group as its title and says who wrote it")
    func group() async {
        let content = await alert(for: item(text("Hello"), group: "Football"))
        #expect(content?.title == "Football")
        #expect(content?.subtitle == "")
        #expect(content?.body == "Tess: Hello")
    }
    
    @Test("With the switch off only who wrote is said, in a group too")
    func textOff() async {
        settings.account.witlyShowsMessageText = false
        #expect(await alert(for: item(text("Hello")))?.body == "New message")
        #expect(await alert(for: item(text("Hello"), group: "Football"))?.body == "Tess: New message")
    }
    
    @Test("A photo that didn't load says what the chat list says", arguments: [
        MessageType.other(msgtype: "com.witly.notice.media_failed.photo", body: ""),
        .notice(content: .init(body: "Failed to bridge photo, please view it on the WhatsApp app", formatted: nil))
    ])
    func photoThatDidNotLoad(message: MessageType) async {
        #expect(await alert(for: item(message))?.body == "Photo")
        #expect(await alert(for: item(message, group: "Football"))?.body == "Tess: Photo")
    }
    
    @Test("A message that can't be decrypted still says who wrote")
    func undecryptable() async {
        let content = await alert(for: item(content: .roomEncrypted))
        #expect(content?.title == "Tess")
        #expect(content?.body == "New message")
        #expect(content?.sound != nil)
    }
    
    @Test("Without the message and the chat the title is the app's name")
    func unknown() async {
        let content = await alert(for: WitlyRoomAlertItem(roomID: Self.roomID, receiverID: Self.ownID))
        #expect(content?.title == InfoPlistReader(bundle: .app).bundleDisplayName)
        #expect(content?.body == "New message")
        #expect(content?.eventID == "$new")
    }
    
    @Test("When the time runs out, the notification says so much as is known")
    func timeExpiration() async {
        let room = RoomSDKMock()
        room.roomInfoReturnValue = .mock(id: Self.roomID)
        var delivered: [UNNotificationContent] = []
        let session = NSEUserSessionMock(.init(userID: Self.ownID, userSettings: settings, room: room))
        let handler = makeHandler(session: session) { delivered.append($0) }
        session.notificationItemProxyRoomIDEventIDClosure = { _, _ in
            handler.handleTimeExpiration()
            return nil
        }
        
        await handler.processEvent("$new", roomID: Self.roomID)
        
        #expect(delivered.first?.title == "Room")
        #expect(delivered.first?.body == "New message")
    }
    
    // MARK: - Sound
    
    @Test("A message that was sent more than 15 minutes ago makes no sound", arguments: [(14.0, true), (16.0, false)])
    func age(minutes: Double, hasSound: Bool) async {
        let content = await alert(for: item(text("Hello"), sent: .now - minutes * 60))
        #expect(content?.body == "Hello")
        #expect((content?.sound != nil) == hasSound)
    }
    
    @Test("The age also counts for a message that can't be read")
    func ageOfUnreadable() async {
        let time = Int((Date.now.timeIntervalSince1970 - 3600) * 1000)
        let content = await alert(for: WitlyRoomAlertItem(roomID: Self.roomID, receiverID: Self.ownID),
                                  server: .mock(events: ["$new": #"{"content":{},"origin_server_ts":\#(time)}"#]))
        #expect(content?.body == "New message")
        #expect(content?.sound == nil)
    }
    
    // MARK: - Instagram's own lines
    
    @Test("Instagram's line about a call or a poll shows in its own words, without a sound and without a second name", arguments: [
        (MessageType.notice(content: .init(body: "Tess started a video chat", formatted: nil)), "Tess started a video chat"),
        (.notice(content: .init(body: "Tess created a poll: Lunch?", formatted: nil)), "Tess created a poll: Lunch?"),
        (.notice(content: .init(body: "", formatted: nil)), "Something new in Instagram"),
        (.other(msgtype: "com.witly.notice.call", body: ""), "Instagram call")
    ] as [(MessageType, String)])
    func instagramLine(message: MessageType, words: String) async {
        for group in [nil, "Football"] {
            let content = await alert(for: item(message, sender: "@instagram_12:example.com", group: group))
            #expect(content?.title == group ?? "Tess")
            #expect(content?.body == words)
            #expect(content?.sound == nil)
        }
    }
    
    @Test("With the switch off Instagram's line says neither what nor who", arguments: [
        MessageType.notice(content: .init(body: "Tess started a video chat", formatted: nil)),
        .other(msgtype: "com.witly.notice.call", body: "")
    ])
    func instagramLineWithoutText(message: MessageType) async {
        settings.account.witlyShowsMessageText = false
        let content = await alert(for: item(message, sender: "@instagram_12:example.com", group: "Football"))
        #expect(content?.body == "Something new in Instagram")
        #expect(content?.sound == nil)
    }
    
    @Test("What a person sent on Instagram is no such line, also when it didn't load")
    func instagramMessage() async {
        let sender = "@instagram_12:example.com"
        let message = await alert(for: item(text("Hello"), sender: sender, group: "Football"))
        #expect(message?.body == "Tess: Hello")
        #expect(message?.sound != nil)
        
        let failed = await alert(for: item(.notice(content: .init(body: "Failed to transfer attachment", formatted: nil)), sender: sender, group: "Football"))
        #expect(failed?.body == "Tess: Attachment")
        #expect(failed?.sound != nil)
    }
    
    // MARK: - What never shows
    
    @Test("Small lines and what the bridge itself says don't alert", arguments: [
        ("@whatsapp_447700900142:example.com", MessageType.other(msgtype: "com.witly.notice.pinned", body: "")),
        ("@whatsapp_447700900142:example.com", .other(msgtype: "com.witly.notice.timer", body: "")),
        ("@whatsapp_447700900142:example.com", .other(msgtype: "com.witly.notice.not_known_yet", body: "")),
        ("@whatsapp_447700900142:example.com", .notice(content: .init(body: "Pinned a message", formatted: nil))),
        ("@whatsappbot:example.com", .notice(content: .init(body: "You are logged in", formatted: nil))),
        ("@tess:elsewhere.com", .other(msgtype: "com.witly.notice.media_failed.photo", body: ""))
    ] as [(String, MessageType)])
    func smallLines(sender: String, message: MessageType) async {
        #expect(await alert(for: item(message, sender: sender)) == nil)
    }
    
    @Test("In a muted chat nothing alerts, as the SDK leaves the message out")
    func mutedChat() async {
        #expect(await alert(for: nil) == nil)
    }
    
    @Test("An invitation doesn't alert")
    func invitation() async {
        let invitation = NotificationItemProxyMock(.init(event: .invite(sender: "@whatsappbot:example.com"), roomID: Self.roomID,
                                                         receiverID: Self.ownID, roomDisplayName: "Tess"))
        #expect(await alert(for: invitation) == nil)
    }
    
    @Test("The user's own message from another device doesn't alert")
    func ownMessage() async {
        #expect(await alert(for: item(text("Hello"), sender: Self.ownID)) == nil)
    }
    
    @Test("The mark beside the ciphertext, an edit and a deleted message don't alert", arguments: [
        #"{"content":{"uk.agchat.no_alert":true,"ciphertext":"x"}}"#,
        #"{"content":{"ciphertext":"x","m.relates_to":{"rel_type":"m.replace","event_id":"$old"}}}"#,
        #"{"content":{},"unsigned":{"redacted_because":{"type":"m.room.redaction"}}}"#
    ])
    func silentOuterEvent(event: String) async {
        #expect(await alert(for: item(text("Hello")), server: .mock(events: ["$new": event])) == nil)
        // It is the event that says so.
        #expect(await alert(for: item(text("Hello")), server: .mock(events: ["$new": #"{"content":{"ciphertext":"x"}}"#])) != nil)
    }
    
    @Test("Without an answer from the homeserver a message alerts")
    func serverWithoutAnswer() async {
        #expect(await alert(for: item(text("Hello")), server: .mock(events: [:]))?.body == "Hello")
    }
    
    // MARK: - What goes away
    
    @Test("A new message takes away the notifications that are no longer true, and counts them out")
    func cleaning() async throws {
        let center = try WitlyAlertCenterMock(["read": "$read", "deleted": "$deleted", "unread": "$unread"])
        settings.app.lastKnownBadgeCount = 3
        let server = WitlyAlertServer.mock(events: ["$deleted": #"{"content":{},"unsigned":{"redacted_because":{}}}"#, "$unread": #"{"content":{}}"#],
                                           read: ["$read"])
        
        let content = await alert(for: item(text("Hello")), server: server, center: center)
        
        #expect(center.removed == ["deleted", "read"])
        #expect(content?.badge == 2)
    }
    
    // MARK: - Helpers
    
    /// What iOS gets, nil for nothing to show.
    private func alert(for item: NotificationItemProxyProtocol?, server: WitlyAlertServer? = nil, center: WitlyAlertCenterMock? = nil) async -> UNNotificationContent? {
        var delivered: UNNotificationContent?
        let session = NSEUserSessionMock(.init(userID: Self.ownID, userSettings: settings, notificationItem: item, witlyServer: server))
        await makeHandler(session: session, center: center) { delivered = $0 }
            .processEvent("$new", roomID: Self.roomID)
        return delivered.flatMap { $0.body.isEmpty ? nil : $0 }
    }
    
    private func makeHandler(session: NSEUserSessionMock, center: WitlyAlertCenterMock? = nil,
                             contentHandler: @escaping (UNNotificationContent) -> Void) -> NotificationHandler {
        let content = UNMutableNotificationContent()
        content.roomID = Self.roomID
        content.eventID = "$new"
        return NotificationHandler(userSession: session, contentHandler: contentHandler, notificationContent: content, isRoomJoinedByOtherAccounts: false,
                                   witlyCenter: center?.center ?? .init(delivered: { [] }, remove: { _ in }), tag: "")
    }
    
    private func text(_ body: String) -> MessageType {
        .text(content: .init(body: body, formatted: nil))
    }
    
    private func item(_ message: MessageType, sender: String = "@whatsapp_447700900142:example.com", group: String? = nil,
                      sent: Date = .now) -> NotificationItemProxyMock {
        item(content: .roomMessage(messageType: message, inReplyToEventId: nil), sender: sender, group: group, sent: sent)
    }
    
    private func item(content: MessageLikeEventContent, sender: String = "@whatsapp_447700900142:example.com", group: String? = nil,
                      sent: Date = .now) -> NotificationItemProxyMock {
        let event = TimelineEventSDKMock()
        event.eventIdReturnValue = "$new"
        event.timestampReturnValue = Timestamp(sent.timeIntervalSince1970 * 1000)
        event.contentReturnValue = .messageLike(content: content)
        return NotificationItemProxyMock(.init(event: .timeline(event: event), senderID: sender, roomID: Self.roomID, receiverID: Self.ownID,
                                               senderDisplayName: "Tess", roomDisplayName: group ?? "Tess", roomJoinedMembers: group == nil ? 2 : 5,
                                               isRoomDirect: group == nil, isRoomPrivate: true, isNoisy: true))
    }
}

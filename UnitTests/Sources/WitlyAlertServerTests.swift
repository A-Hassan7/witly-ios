//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Synchronization
import Testing
@preconcurrency import UserNotifications

struct WitlyAlertServerTests {
    // MARK: - Requests
    
    @Test("The token only goes to the homeserver, over HTTPS, and an ID is one part of the path")
    func request() async {
        let requests = Mutex<[URLRequest]>([])
        for homeserver in ["https://one.example.com", "http://one.example.com"] {
            var server = WitlyAlertServer(homeserver: homeserver, accessToken: "secret")
            server.send = { request in
                requests.withLock { $0.append(request) }
                throw URLError(.badServerResponse)
            }
            #expect(await server.event("$a/b", in: "!room:example.com") == nil)
        }
        
        let sent = requests.withLock { $0 }
        #expect(sent.count == 1)
        #expect(sent.first?.url?.host() == "one.example.com")
        #expect(sent.first?.url?.path(percentEncoded: true).hasSuffix("a%2Fb") == true)
        #expect(sent.first?.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
    }
    
    @Test("A field that isn't as it should be counts as missing")
    func oddFields() async {
        let server = WitlyAlertServer.mock(events: ["$odd": #"{"content":{"uk.agchat.no_alert":"yes","m.relates_to":7},"unsigned":[],"origin_server_ts":"x"}"#])
        #expect(await server.event("$odd", in: "!room:example.com") == WitlyOuterEvent())
    }
    
    // MARK: - Read on another device
    
    @Test("What was read on another device goes away, and what is unread stays")
    func readElsewhere() async throws {
        let center = try WitlyAlertCenterMock(["read": "$read", "unread": "$unread"])
        let cleaner = WitlyAlertCleaner(receiverID: "@me:example.com", server: .mock(events: [:], read: ["$read"]), center: center.center)
        #expect(await cleaner.clean() == 1)
        #expect(center.removed == ["read"])
    }
    
    @Test("A homeserver that can't say what was read is believed when it says that nothing is unread", arguments: [(true, ["a", "b"]), (false, [])] as [(Bool, [String])])
    func serverWithoutList(isAllRead: Bool, removed: [String]) async throws {
        let center = try WitlyAlertCenterMock(["a": "$a", "b": "$b"])
        let cleaner = WitlyAlertCleaner(receiverID: "@me:example.com", server: .mock(events: [:]), center: center.center)
        await cleaner.clean(isAllRead: isAllRead)
        #expect(center.removed == removed)
    }
    
    @Test("The notifications of another account stay")
    func otherAccount() async throws {
        let center = try WitlyAlertCenterMock(["read": "$read"])
        let cleaner = WitlyAlertCleaner(receiverID: "@other:example.com", server: .mock(events: [:], read: ["$read"]), center: center.center)
        #expect(await cleaner.clean() == 0)
        #expect(center.removed.isEmpty)
    }
    
    @Test("A push with only a number isn't one for a message")
    func unreadCount() {
        let content = UNMutableNotificationContent()
        content.userInfo = ["unread_count": 2, NotificationConstants.UserInfoKey.pusherNotificationClientIdentifier: "phone"]
        #expect(WitlyUnreadCount(content)?.unread == 2)
        #expect(WitlyUnreadCount(content)?.clientID == "phone")
        
        content.roomID = "!room:example.com"
        content.eventID = "$new"
        #expect(WitlyUnreadCount(content) == nil)
    }
    
    // MARK: - What the SDK leaves out
    
    @Test("A photo that didn't load is shown although the SDK leaves it out, unless the chat is muted or only for mentions", arguments: [
        RoomNotificationMode.allMessages, .mute, .mentionsAndKeywordsOnly
    ])
    func notice(rule: RoomNotificationMode) async {
        let item = await notice(failedPhoto, rule: rule)
        #expect(item?.senderDisplayName == (rule == .allMessages ? "Tess" : nil))
    }
    
    @Test("A photo from a blocked person that didn't load stays left out")
    func noticeFromBlockedPerson() async {
        #expect(await notice(failedPhoto) != nil)
        #expect(await notice(failedPhoto, blocked: ["@whatsapp_447700900142:example.com"]) == nil)
    }
    
    @Test("A small line stays left out")
    func smallLine() async {
        #expect(await notice("Pinned a message") == nil)
    }
    
    private let failedPhoto = "Failed to bridge photo, please view it on the WhatsApp app"
    
    private func notice(_ sentence: String, rule: RoomNotificationMode = .allMessages, blocked: [String] = []) async -> WitlyRoomAlertItem? {
        let event = TimelineEventSDKMock()
        event.senderIdReturnValue = "@whatsapp_447700900142:example.com"
        event.contentReturnValue = .messageLike(content: .roomMessage(messageType: .notice(content: .init(body: sentence, formatted: nil)), inReplyToEventId: nil))
        let room = RoomSDKMock()
        room.idReturnValue = "!room:example.com"
        room.roomInfoReturnValue = .mock(id: "!room:example.com")
        room.loadOrFetchEventEventIdReturnValue = event
        room.memberDisplayNameUserIdReturnValue = "Tess"
        let settings = NotificationSettingsSDKMock()
        settings.getRoomNotificationSettingsRoomIdIsEncryptedIsOneToOneReturnValue = .init(mode: rule, isDefault: true)
        let client = ClientSDKMock()
        client.ignoredUsersReturnValue = blocked
        client.getNotificationSettingsReturnValue = settings
        return await WitlyRoomAlertItem.notice("$new", in: room, receiverID: "@me:example.com", client: client)
    }
}

// MARK: - Mocks

extension WitlyAlertServer {
    /// - Parameters:
    ///   - events: What the homeserver has, by ID. It doesn't answer for any other.
    ///   - read: Which notifications were read. Nil for a homeserver without that list.
    static func mock(events: [String: String], read: [String]? = nil) -> WitlyAlertServer {
        var server = WitlyAlertServer(homeserver: "https://one.example.com", accessToken: "")
        server.send = { request in
            let url = try #require(request.url)
            let answer = if url.lastPathComponent == "notifications" {
                read.map { ids in #"{"notifications":[\#(ids.map { #"{"read":true,"event":{"event_id":"\#($0)"}}"# }.joined(separator: ","))]}"# }
            } else {
                events[url.lastPathComponent]
            }
            let response = HTTPURLResponse(url: url, statusCode: answer == nil ? 404 : 200, httpVersion: nil, headerFields: nil)
            return try (Data((answer ?? "").utf8), #require(response))
        }
        return server
    }
}

/// Notifications that are on the phone.
final class WitlyAlertCenterMock {
    private let removedIDs: RemovedIDs
    let center: WitlyAlertCenter
    
    var removed: [String] {
        removedIDs.all.withLock { $0.sorted() }
    }
    
    /// - Parameter eventIDs: The message of each, by the ID of the notification.
    init(_ eventIDs: [String: String]) throws {
        let notifications = try eventIDs.map { id, eventID in
            try UNNotification.with(userInfo: [NotificationConstants.UserInfoKey.roomIdentifier: "!other:example.com",
                                               NotificationConstants.UserInfoKey.receiverIdentifier: "@me:example.com",
                                               NotificationConstants.UserInfoKey.eventIdentifier: eventID], identifier: id)
        }
        let removedIDs = RemovedIDs()
        self.removedIDs = removedIDs
        center = .init(delivered: { notifications }, remove: { ids in removedIDs.all.withLock { $0 += ids } })
    }
    
    private final nonisolated class RemovedIDs: Sendable {
        let all = Mutex<[String]>([])
    }
}

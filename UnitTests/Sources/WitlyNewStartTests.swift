//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// What an account that started fresh says of the messages from before. Every name and message is invented, and each test has a user of its own.
final class WitlyNewStartTests {
    private let userID = "@sam-\(UUID().uuidString.lowercased()):example.com"
    private let server = WitlyFirstDeviceServer()
    private let priya = WitlyMadeUp.priyaOnWhatsApp
    private let kofi = WitlyMadeUp.Person(name: "Kofi", id: "@instagram_1001:example.com")
    private let leila = WitlyMadeUp.Person(name: "Leila", id: "@slack_t1-u1:example.com")
    private let ana = WitlyMadeUp.Person(name: "Ana", id: "@ana:example.com")
    
    private let start = Date(timeIntervalSince1970: 1_798_884_000)
    private var before: Date {
        start.addingTimeInterval(-60)
    }
    
    private var me: WitlyMadeUp.Person {
        .init(name: "Sam", id: userID)
    }
    
    private var newStart: WitlyNewStart {
        .init(userID: userID)
    }
    
    private var session: Session {
        Session(accessToken: "invented-token", refreshToken: nil, userId: userID, deviceId: "FIRST",
                homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .unstable)
    }
    
    private var ownKeys: WitlyOwnKeys {
        .init(send: server.answer)
    }
    
    deinit {
        WitlyNewStart.forget(userID: userID, defaults: .standard)
    }
    
    // MARK: - In a chat
    
    @Test("A message from before says that it is locked and where it can be seen")
    func lockedBubble() throws {
        startFresh()
        for (sender, platform, line) in [(priya, WitlyPlatformIdentity.whatsapp, "See it in WhatsApp."), (kofi, .instagram, "See it in Instagram."),
                                         (leila, .slack, "See it in Slack.")] {
            let item = try #require(row(of: WitlyMadeUp.locked(id: "$1", from: sender, at: before), in: platform))
            #expect(item.body == "This message is locked")
            #expect(item.witlyLocked?.title == "This message is locked")
            #expect(item.witlyLocked?.secondLine == line)
        }
    }
    
    @Test("What the user sent, and a chat without another app, have no second line")
    func noSecondLine() throws {
        startFresh()
        for (sender, platform) in [(me, WitlyPlatformIdentity.whatsapp), (ana, .unknown)] {
            let locked = try #require(row(of: WitlyMadeUp.locked(id: "$1", from: sender, at: before), in: platform)?.witlyLocked)
            #expect(locked.title == "This message is locked")
            #expect(locked.secondLine == nil)
        }
    }
    
    @Test("A message from after the start can still come, and so can every one of an account that never started fresh", arguments: [true, false])
    func stillWaiting(hasStarted: Bool) throws {
        if hasStarted {
            startFresh()
        }
        for date in hasStarted ? [start, start.addingTimeInterval(60)] : [before, start] {
            let item = try #require(row(of: WitlyMadeUp.locked(id: "$1", from: priya, at: date)))
            #expect(item.witlyLocked == nil)
            #expect(item.body == L10n.commonWaitingForDecryptionKey)
        }
    }
    
    @Test("Where another reason is known, that one stays", arguments: [
        (UtdCause.unknown, true), (.malformed, true), (.historicalMessageAndBackupIsDisabled, true), (.historicalMessageAndDeviceIsUnverified, true),
        (.sentBeforeWeJoined, false), (.verificationViolation, false), (.unsignedDevice, false), (.unknownDevice, false),
        (.withheldForUnverifiedOrInsecureDevice, false), (.withheldBySender, false)
    ])
    func otherReasons(cause: UtdCause, isLocked: Bool) throws {
        startFresh()
        let item = try #require(row(of: WitlyMadeUp.locked(id: "$1", from: priya, at: before, cause: cause)))
        #expect((item.witlyLocked != nil) == isLocked)
        #expect((item.body == "This message is locked") == isLocked)
    }
    
    @Test("A reply that quotes one says so too, and only for one from before")
    func quote() {
        startFresh()
        for (date, isLocked) in [(before, true), (start, false)] {
            let reply = WitlyMadeUp.answer("see you there", id: "$2", from: priya, toLocked: "$1", of: ana, sentAt: date, at: start)
            guard case .event(let event) = reply, let item = factory().buildTimelineItem(for: event, isDM: true) as? TextRoomTimelineItem,
                  case .loaded(_, "$1", .message(.text(let quoted))) = item.properties.replyDetails else {
                Issue.record("It isn't a reply")
                return
            }
            #expect((quoted.body == "Locked message") == isLocked)
        }
    }
    
    // MARK: - When it was
    
    @Test("The time comes from the account, and a newer one replaces it but never an older one")
    func newestCounts() {
        #expect(newStart.date == nil)
        newStart.heard(Data(#"{"at":1798884000000}"#.utf8))
        #expect(newStart.date == start)
        newStart.heard(Data(#"{"at":1798883000000}"#.utf8))
        #expect(newStart.date == start)
        newStart.heard(Data(#"{"at":1798885000000,"something_later":"x"}"#.utf8))
        #expect(newStart.date == start.addingTimeInterval(1000))
        #expect(!newStart.isToBeSent)
    }
    
    @Test("What can't be read says nothing", arguments: ["", "{}", "[]", #"{"at":"yesterday"}"#, #"{"at":0}"#, #"{"at":-5}"#])
    func unreadable(content: String) {
        newStart.heard(Data(content.utf8))
        #expect(newStart.date == nil)
    }
    
    @Test("A time more than a day ahead says nothing, and the one from before stays")
    func timeAhead() {
        newStart.heard(Data(#"{"at":1798970400001}"#.utf8), now: start)
        #expect(newStart.date == nil)
        newStart.heard(Data(#"{"at":1798884000000}"#.utf8), now: start)
        newStart.heard(Data(#"{"at":9223372036854775807}"#.utf8), now: start)
        #expect(newStart.date == start)
        newStart.heard(Data(#"{"at":1798970400000}"#.utf8), now: start)
        #expect(newStart.date == start.addingTimeInterval(86400))
    }
    
    @Test("Without a connection the phone knows it already, and the homeserver hears of it later")
    func sentLater() async {
        server.state.withLock { $0.isOffline = true }
        startFresh()
        await newStart.send(to: session, with: ownKeys)
        #expect(newStart.isToBeSent)
        #expect(newStart.date == start)
        
        server.state.withLock { $0.isOffline = false }
        await newStart.send(to: session, with: ownKeys)
        #expect(!newStart.isToBeSent)
        #expect(server.state.withLock { $0.newStart } == #"{"at":1798884000000}"#)
        
        await newStart.send(to: session, with: ownKeys)
        #expect(server.state.withLock { $0.newStartWrites } == 1)
    }
    
    @Test("A newer start of another phone isn't written over")
    func newerElsewhere() async {
        server.state.withLock { $0.newStart = #"{"at":1798885000000}"# }
        startFresh()
        await newStart.send(to: session, with: ownKeys)
        #expect(server.state.withLock { $0.newStartWrites } == 0)
        #expect(newStart.date == start.addingTimeInterval(1000))
        #expect(!newStart.isToBeSent)
    }
    
    @Test("An older one is")
    func olderThere() async {
        server.state.withLock { $0.newStart = #"{"at":1798883000000}"# }
        startFresh()
        await newStart.send(to: session, with: ownKeys)
        #expect(server.state.withLock { $0.newStart } == #"{"at":1798884000000}"#)
        #expect(newStart.date == start)
    }
    
    @Test("What is on the screen hears of a new time, and only of that")
    func changes() async throws {
        let heard = deferFulfillment(WitlyNewStart.changes(for: userID).map { _ in true }) { $0 }
        startFresh()
        try await heard.fulfill()
        
        let nothing = deferFailure(WitlyNewStart.changes(for: userID).map { _ in true }, timeout: .milliseconds(200)) { $0 }
        newStart.heard(Data(#"{"at":1798884000000}"#.utf8))
        try await nothing.fulfill()
    }
    
    @Test("Once the account leaves the phone nothing of it stays")
    func signOut() {
        startFresh()
        WitlyNewStart.forget(userID: userID, defaults: .standard)
        #expect(newStart.date == nil)
        #expect(!newStart.isToBeSent)
    }
    
    // MARK: - Private
    
    private func startFresh() {
        newStart.begin(at: 1_798_884_000_000)
    }
    
    private func factory(_ platform: WitlyPlatformIdentity = .whatsapp) -> RoomTimelineItemFactory {
        var factory = RoomTimelineItemFactory(userID: userID,
                                              attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock),
                                              stateEventStringBuilder: RoomStateEventStringBuilder(userID: userID))
        factory.witlyPlatform = platform
        return factory
    }
    
    private func row(of event: TimelineItemProxy, in platform: WitlyPlatformIdentity = .whatsapp) -> EncryptedRoomTimelineItem? {
        guard case .event(let event) = event else { return nil }
        return factory(platform).buildTimelineItem(for: event, isDM: true) as? EncryptedRoomTimelineItem
    }
}

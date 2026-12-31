//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import Testing

/// "Draft:" in the lists of chats.
struct WitlyDraftsTests {
    #if DEBUG
    /// Other than those of the made-up app, as the changes reach every list.
    private let id = "!drafts-\(UUID().uuidString):example.com"
    
    @Test("A draft from before the app was started shows, and nothing else about the chat changes")
    func loadedDraft() async throws {
        let drafts = WitlyDrafts { _ in Self.draft("see you at 6") }
        let before = [room(), room(id: "!other:example.com")]
        #expect(drafts.shown(before) == before)
        
        drafts.look(in: before[0])
        try await waitUntil { drafts.shown(before)[0].witlyDraft == "see you at 6" }
        
        var shown = drafts.shown(before)
        #expect(shown.map(\.id) == before.map(\.id), "The chat doesn't move up")
        #expect(shown[0].badges == before[0].badges)
        shown[0].witlyDraft = nil
        #expect(shown == before)
    }
    
    @Test("The list follows the message field: a draft comes, changes and goes once it was sent or emptied")
    func savedDraft() async {
        let drafts = WitlyDrafts { _ in nil }
        let service = makeService()
        _ = await service.saveDraft(.init(plainText: "see you", htmlText: nil, draftType: .newMessage))
        #expect(drafts.shown([room()])[0].witlyDraft == "see you")
        _ = await service.saveDraft(.init(plainText: "see you at 6", htmlText: nil, draftType: .reply(eventID: "$1")))
        #expect(drafts.shown([room()])[0].witlyDraft == "see you at 6")
        _ = await service.clearDraft()
        #expect(drafts.shown([room()])[0].witlyDraft == nil)
    }
    
    @Test("Once the message field has the draft, the list lets go of it, and the draft itself stays")
    func draftInTheField() async throws {
        let drafts = WitlyDrafts { _ in nil }
        let roomProxy = JoinedRoomProxyMock(.init(id: id))
        roomProxy.loadDraftThreadRootEventIDReturnValue = .success(Self.draft("hello"))
        WitlyDrafts.changes.send(.init(roomID: id, text: "hello"))
        
        // A thread has a field of its own.
        _ = await makeService(roomProxy, threadRootEventID: "$root").loadDraft()
        #expect(drafts.shown([room()])[0].witlyDraft == "hello")
        roomProxy.loadDraftThreadRootEventIDReturnValue = .failure(.eventNotFound)
        _ = await makeService(roomProxy).loadDraft()
        #expect(drafts.shown([room()])[0].witlyDraft == "hello", "It couldn't be loaded, so the field doesn't have it")
        
        roomProxy.loadDraftThreadRootEventIDReturnValue = .success(Self.draft("hello"))
        let loaded = try await makeService(roomProxy).loadDraft().get()
        #expect(loaded?.plainText == "hello")
        #expect(drafts.shown([room()])[0].witlyDraft == nil)
        #expect(!roomProxy.saveDraftThreadRootEventIDCalled)
        #expect(!roomProxy.clearDraftThreadRootEventIDCalled)
    }
    
    @Test("What was typed in a thread isn't the draft of the chat")
    func threadDraft() async {
        let drafts = WitlyDrafts { _ in nil }
        _ = await makeService(threadRootEventID: "$root").saveDraft(.init(plainText: "in a thread", htmlText: nil, draftType: .newMessage))
        #expect(drafts.shown([room()])[0].witlyDraft == nil)
    }
    
    @Test("A draft that is still being loaded doesn't come back after it was sent")
    func sentWhileLoading() async throws {
        let (gate, open) = AsyncStream.makeStream(of: Void.self)
        var hasLoaded = false
        let drafts = WitlyDrafts { _ in
            for await _ in gate { break }
            defer { hasLoaded = true }
            return Self.draft("old")
        }
        drafts.look(in: room())
        WitlyDrafts.changes.send(.init(roomID: id, text: nil))
        open.yield()
        try await waitUntil { hasLoaded }
        // The rest of the same turn.
        try await Task.sleep(for: .milliseconds(50))
        #expect(drafts.shown([room()])[0].witlyDraft == nil)
    }
    
    @Test("A chat whose draft couldn't be loaded is looked up again, any other only once")
    func lookedUpAgain() async throws {
        var count = 0
        let drafts = WitlyDrafts { _ in
            count += 1
            if count == 1 {
                throw CancellationError()
            }
            return Self.draft("hello")
        }
        drafts.look(in: room())
        try await waitUntil { count == 1 }
        try await waitUntil {
            drafts.look(in: room())
            return drafts.shown([room()])[0].witlyDraft == "hello"
        }
        #expect(count == 2)
        drafts.look(in: room())
        try await Task.sleep(for: .milliseconds(50))
        #expect(count == 2)
    }
    
    @Test("A message that failed to send wins over the draft, which shows again once that is sent or deleted")
    func failedMessage() {
        let drafts = WitlyDrafts { _ in nil }
        WitlyDrafts.changes.send(.init(roomID: id, text: "hello"))
        #expect(drafts.shown([room(lastMessageState: .sending)])[0].witlyDraft == "hello")
        
        let failed = drafts.shown([room(lastMessageState: .failed)])[0]
        #expect(failed.witlyDraft == nil)
        #expect(failed.displayedLastMessage.map { String($0.characters) } == L10n.commonMessageFailedToSend)
        
        #expect(drafts.shown([room()])[0].witlyDraft == "hello")
    }
    
    @Test("The chat that is open beside the list shows its last message, as its field has the draft")
    func openChat() {
        let drafts = WitlyDrafts { _ in nil }
        WitlyDrafts.changes.send(.init(roomID: id, text: "hello"))
        #expect(drafts.shown([room()], openRoomID: id)[0].witlyDraft == nil)
        #expect(drafts.shown([room()], openRoomID: "!other:example.com")[0].witlyDraft == "hello")
    }
    
    @Test("A draft is one line, with names for mentions and without signs for its format")
    func listText() {
        func text(_ plain: String, html: String? = nil, _ type: ComposerDraftProxy.ComposerDraftType = .newMessage) -> String? {
            ComposerDraftProxy(plainText: plain, htmlText: html, draftType: type).witlyListText
        }
        #expect(text("one\n\n two ") == "one two")
        #expect(text("ask [Priya](https://matrix.to/#/@priya:example.com) first") == "ask Priya first")
        #expect(text("[a](https://example.com) 2*3*4") == "[a](https://example.com) 2*3*4", "The plain field sends it like that")
        #expect(text("**now**", html: "<strong>now</strong>") == "now")
        #expect(text(" \n") == nil)
        #expect(text("", .reply(eventID: "$1")) == nil)
        #expect(text("sent already", .edit(eventID: "$1")) == nil)
    }
    
    // MARK: - Helpers
    
    private static func draft(_ text: String) -> ComposerDraft {
        .init(plainText: text, htmlText: nil, draftType: .newMessage, attachments: [])
    }
    
    private func room(id: String? = nil, lastMessageState: HomeScreenRoom.LastMessageState? = nil) -> HomeScreenRoom {
        HomeScreenRoom(id: id ?? self.id, roomID: id ?? self.id, type: .room,
                       badges: .init(isDotShown: true, notificationCount: 3, isMentionShown: false, isMuteShown: false, callBadgeType: .none),
                       name: "Priya", isDirect: true, isHighlighted: true, isFavourite: false, timestamp: "18:42",
                       lastMessage: AttributedString("ok but who's telling him"), lastMessageState: lastMessageState,
                       avatar: .room(id: id ?? self.id, name: "Priya", avatarURL: nil), statusEmoji: nil, canonicalAlias: nil, isTombstoned: false)
    }
    
    private func makeService(_ roomProxy: JoinedRoomProxyMock? = nil, threadRootEventID: String? = nil) -> ComposerDraftService {
        let roomProxy = roomProxy ?? JoinedRoomProxyMock(.init(id: id))
        roomProxy.saveDraftThreadRootEventIDReturnValue = .success(())
        let factory = RoomTimelineItemFactory(userID: "@sam:example.com",
                                              attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock),
                                              stateEventStringBuilder: RoomStateEventStringBuilder(userID: "@sam:example.com"))
        return ComposerDraftService(roomProxy: roomProxy, timelineItemfactory: factory, threadRootEventID: threadRootEventID)
    }
    
    private func waitUntil(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        for _ in 0..<500 {
            if condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("It took too long", sourceLocation: sourceLocation)
    }
    #endif
}

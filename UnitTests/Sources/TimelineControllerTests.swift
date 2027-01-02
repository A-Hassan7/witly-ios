//
// Copyright 2026 Element Creations Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import Testing

@MainActor
struct TimelineControllerTests {
    private let roomProxy = JoinedRoomProxyMock(.init())
    
    @Test("Focusing on an event the live timeline has already loaded keeps the live timeline")
    func initialFocusOnLoadedEvent() async throws {
        let controller = makeController(liveTimeline: makeTimeline(eventIDs: ["$event"]), initialFocussedEventID: "$event")
        try await waitForTimelineItems(controller)
        
        #expect(!roomProxy.timelineFocusedOnEventEventIDNumberOfEventsCalled)
        #expect(controller.timelineKind == .live)
    }
    
    @Test("Focusing on an event the live timeline hasn't loaded loads a detached timeline")
    func initialFocusOnUnloadedEvent() async throws {
        let controller = makeController(liveTimeline: makeTimeline(eventIDs: ["$other"]), initialFocussedEventID: "$event")
        try await waitForTimelineItems(controller)
        
        #expect(roomProxy.timelineFocusedOnEventEventIDNumberOfEventsReceivedArguments?.eventID == "$event")
    }
    
    @Test("A thread whose focused event can't be found reports its live timeline as live")
    func initialFocusFailureInThread() async throws {
        let controller = makeController(liveTimeline: makeTimeline(kind: .thread(rootEventID: "$root"), eventIDs: ["$other"]),
                                        initialFocussedEventID: "$event")
        let deferred = deferFulfillment(isLivePublisher(of: controller)) { _ in true }
        
        #expect(try await deferred.fulfill())
    }
    
    @Test("Messages sent after returning to the live thread timeline go to the thread")
    func sendAfterFocusLiveInThread() async throws {
        let threadTimeline = makeTimeline(kind: .thread(rootEventID: "$root"), eventIDs: ["$other"])
        let controller = makeController(liveTimeline: threadTimeline,
                                        initialFocussedEventID: "$event",
                                        focussedTimeline: makeTimeline(kind: .detached, eventIDs: ["$event"]))
        try await waitForTimelineItems(controller)
        
        controller.focusLive()
        await controller.sendMessage("Hello", html: nil, inReplyToEventID: nil, intentionalMentions: .empty)
        
        let roomTimeline = try #require(roomProxy.timeline as? TimelineProxyMock)
        #expect(threadTimeline.sendMessageHtmlInReplyToEventIDIntentionalMentionsCalled)
        #expect(!roomTimeline.sendMessageHtmlInReplyToEventIDIntentionalMentionsCalled)
    }
    
    @Test("Returning to the live thread timeline reports it as live")
    func focusLiveInThreadIsLive() async throws {
        let controller = makeController(liveTimeline: makeTimeline(kind: .thread(rootEventID: "$root"), eventIDs: ["$other"]),
                                        initialFocussedEventID: "$event",
                                        focussedTimeline: makeTimeline(kind: .detached, eventIDs: ["$event"]))
        try await waitForTimelineItems(controller)
        
        let deferred = deferFulfillment(isLivePublisher(of: controller)) { _ in true }
        
        controller.focusLive()
        
        #expect(try await deferred.fulfill())
    }
    
    @Test("The back pagination indicator stays at the top until the start of the timeline is reached",
          arguments: [(PaginationState.idle, true), (.paginating, true), (.endReached, false)])
    func backPaginationIndicator(backwardPaginationState: PaginationState, isShown: Bool) async throws {
        let paginationState = TimelinePaginationState(backward: backwardPaginationState, forward: .endReached)
        let controller = makeController(liveTimeline: makeTimeline(eventIDs: ["$event"], paginationState: paginationState))
        try await waitForTimelineItems(controller)
        
        #expect((controller.timelineItems.first is PaginationIndicatorRoomTimelineItem) == isShown)
    }
    
    @Test("Sending media clears the composer only once at least one file went",
          arguments: [(failingFileCount: 1, clearsComposer: true), (2, false)])
    func mediaSend(failingFileCount: Int, clearsComposer: Bool) async throws {
        let timeline = makeTimeline(eventIDs: ["$event"])
        timeline.sendFileUrlFileInfoCaptionRequestHandleClosure = { [weak timeline] _, _, _, _ in
            let callCount = timeline?.sendFileUrlFileInfoCaptionRequestHandleCallsCount ?? 0
            return callCount <= failingFileCount ? .failure(.sdkError(ClientProxyMockError.generic)) : .success(())
        }
        let controller = makeController(liveTimeline: timeline)
        try await waitForTimelineItems(controller)
        
        var clearedComposer = false
        let cancellable = controller.callbacks.sink { callback in
            if case .messageSentOrEdited = callback {
                clearedComposer = true
            }
        }
        
        let result = await controller.sendMedia([file(), file()], caption: nil, galleryEnabled: false)
        cancellable.cancel()
        
        #expect(timeline.sendFileUrlFileInfoCaptionRequestHandleCallsCount == 2)
        #expect(clearedComposer == clearsComposer)
        #expect((try? result.get()) == (clearsComposer ? 1 : nil), "Only a send where no file went fails.")
    }
    
    @Test("A day with only hidden events has no line, and neither has the end of the chat")
    func dayWithOnlyHiddenEvents() async throws {
        func event(_ id: String, _ content: TimelineItemContent) -> TimelineItemProxy {
            .event(EventTimelineItemProxy(item: .init(configuration: .init(eventID: id, sender: "@bob:matrix.org", content: content)), uniqueID: .init(id)))
        }
        let newName = TimelineItemContent.profileChange(displayName: "Bob", prevDisplayName: "B", avatarUrl: nil, prevAvatarUrl: nil)
        let left = TimelineItemContent.roomMembership(userId: "@bob:matrix.org", userDisplayName: "Bob", change: .left, reason: nil)
        let controller = makeController(liveTimeline: makeTimeline(itemProxies: [.virtual(.dateDivider(ts: 0), uniqueID: .init("day 1")),
                                                                                 event("$name", newName),
                                                                                 .virtual(.dateDivider(ts: 86_400_000), uniqueID: .init("day 2")),
                                                                                 event("$left", left),
                                                                                 event("$again", newName),
                                                                                 .virtual(.readMarker, uniqueID: .init("new")),
                                                                                 event("$last", newName)],
                                                                   paginationState: .init(backward: .endReached, forward: .endReached)))
        try await waitForTimelineItems(controller)
        
        #expect(controller.timelineItems.map(\.id.uniqueID.value) == ["day 2", "$left"])
        #expect(controller.timelineItems.last is StateRoomTimelineItem, "One row that is left of several isn't folded")
    }
    
    @Test("When the newest event that was read is hidden, the closest one with a row counts as read")
    func hiddenFullyReadEvent() async throws {
        let newName = TimelineItemContent.profileChange(displayName: "Bob", prevDisplayName: "B", avatarUrl: nil, prevAvatarUrl: nil)
        let itemProxies = [TimelineItemProxy.event(.init(item: .init(configuration: .init(eventID: "$message")), uniqueID: .init("1"))),
                           .event(.init(item: .init(configuration: .init(eventID: "$name", content: newName)), uniqueID: .init("2")))]
        let timeline = makeTimeline(itemProxies: itemProxies, paginationState: .init(backward: .endReached, forward: .endReached))
        timeline.fullyReadEventID = "$name"
        let controller = makeController(liveTimeline: timeline)
        try await waitForTimelineItems(controller)
        
        #expect(controller.fullyReadEventID == "$message")
    }
    
    @Test("What loads while the list is still being made is in the list, whichever part comes last",
          arguments: [[WitlyMadeUpHistory.Step.asks, .messages, .start], [.start, .messages]])
    func updatesWhileBusy(steps: [WitlyMadeUpHistory.Step]) async throws {
        let history = WitlyMadeUpHistory(steps: steps)
        let controller = history.makeController(roomProxy: roomProxy)
        #expect(history.provider.itemProxies.count == 1)
        let deferred = deferFulfillment(controller.callbacks) { [weak controller] callback in
            guard case .paginationState(let state) = callback else { return false }
            return state.backward == .endReached && controller?.timelineItems.count == WitlyMadeUpHistory.texts.count
        }
        history.loadOnFirstUpdate(of: controller)
        
        try await deferred.fulfill()
        #expect(history.provider.itemProxies.count == WitlyMadeUpHistory.texts.count)
        #expect(controller.timelineItems.compactMap { ($0 as? TextRoomTimelineItem)?.body } == WitlyMadeUpHistory.texts)
    }
    
    @Test("An update that waits for a timeline that was left is never shown over the new one")
    func updateWaitingWhileSwitching() async throws {
        let endReached = TimelinePaginationState(backward: .endReached, forward: .endReached)
        let lateItems = makeTimeline(eventIDs: ["$late"]).timelineItemProvider.itemProxies
        let focussedTimeline = makeTimeline(kind: .detached, eventIDs: ["$event"], paginationState: endReached)
        let provider = try #require(focussedTimeline.timelineItemProvider as? TimelineItemProviderMock)
        let updates = CurrentValueSubject<([TimelineItemProxy], TimelinePaginationState), Never>((provider.itemProxies, endReached))
        provider.updatePublisher = updates.eraseToAnyPublisher()
        let controller = makeController(liveTimeline: makeTimeline(eventIDs: ["$live"], paginationState: endReached),
                                        initialFocussedEventID: "$event",
                                        focussedTimeline: focussedTimeline)
        
        var shown = [[String?]]()
        var switches = [Bool]()
        let cancellable = controller.callbacks.sink { [weak controller] callback in
            guard case .updatedTimelineItems(let items, let isSwitchingTimelines) = callback else { return }
            shown.append(items.map(\.id.eventID))
            switches.append(isSwitchingTimelines)
            guard shown.count == 1 else { return }
            // While the first list is handed over, so the update has to wait.
            updates.send((lateItems, endReached))
            controller?.focusLive()
        }
        defer { cancellable.cancel() }
        let late = deferFailure(controller.callbacks, timeout: .milliseconds(500)) { callback in
            guard case .updatedTimelineItems(let items, _) = callback else { return false }
            return items.contains { $0.id.eventID == "$late" }
        }
        
        try await late.fulfill()
        #expect(shown == [["$event"], ["$live"]])
        #expect(switches == [true, true])
        #expect(controller.timelineItems.map(\.id.eventID) == ["$live"])
    }
    
    // MARK: - Helpers
    
    @Test("A message that couldn't be deleted is reported", arguments: [false, true])
    func failedRedaction(fails: Bool) async throws {
        let timeline = makeTimeline(eventIDs: ["$event"])
        timeline.redactReasonReturnValue = fails ? .failure(.sdkError(ClientProxyMockError.generic)) : .success(())
        let controller = makeController(liveTimeline: timeline)
        try await waitForTimelineItems(controller)
        
        var failures = 0
        let cancellable = controller.callbacks.sink { callback in
            if case .witlyFailedRedacting = callback {
                failures += 1
            }
        }
        defer { cancellable.cancel() }
        await controller.redact(.eventID("$event"), reason: nil)
        #expect(failures == (fails ? 1 : 0))
    }
    
    @Test("Somebody that the bridge's bot added is one line in the chat")
    func addedByBot() async throws {
        roomProxy.ownUserID = "@alice:matrix.org"
        func membership(_ id: String, _ change: MembershipChange, from sender: String) -> TimelineItemProxy {
            let content = TimelineItemContent.roomMembership(userId: "@whatsapp_2:matrix.org", userDisplayName: "Leila", change: change, reason: nil)
            return .event(.init(item: .init(configuration: .init(eventID: id, sender: sender, latestJSON: #"{"content":{"membership":"invite","fi.mau.will_auto_accept":true}}"#,
                                                                 content: content)), uniqueID: .init(id)))
        }
        let timeline = makeTimeline(itemProxies: [WitlyMadeUp.text("hi", id: "$hi", from: WitlyMadeUp.priyaOnWhatsApp),
                                                  membership("$invited", .invited, from: "@whatsappbot:matrix.org"),
                                                  membership("$joined", .invitationAccepted, from: "@whatsapp_2:matrix.org")],
                                    paginationState: .init(backward: .endReached, forward: .endReached))
        let controller = makeController(liveTimeline: timeline)
        try await waitForTimelineItems(controller)
        #expect(controller.timelineItems.count == 2)
        #expect((controller.timelineItems.last as? StateRoomTimelineItem)?.body == "Leila is now in the group")
    }
    
    @Test("A reaction that only the other app still has is never sent again, and what comes while the chat is open is said once")
    func keptReaction() async throws {
        roomProxy.ownUserID = WitlyMadeUp.me.id
        func notRemoved(_ emoji: String, id: String, at date: Date, retry: Bool = false) -> TimelineItemProxy {
            WitlyMadeUp.notice("not_delivered", id: id, from: WitlyMadeUp.whatsAppBot, field: ["what": "reaction_removal", "reaction": emoji, "message": "$event", "target": "$of\(id)", "retry": retry],
                               about: "$removal\(id)", at: date)
        }
        let timeline = makeTimeline(itemProxies: [WitlyMadeUp.text("hi", id: "$event", from: WitlyMadeUp.priyaOnWhatsApp),
                                                  notRemoved("👍", id: "$old", at: Date(timeIntervalSince1970: 1000)), notRemoved("😂", id: "$new", at: .now)],
                                    paginationState: .init(backward: .idle, forward: .endReached))
        timeline.toggleReactionToReturnValue = .success(())
        let controller = makeController(liveTimeline: timeline)
        var said = [String]()
        let cancellable = controller.callbacks.sink { callback in
            if case .witlyReactionFailed(let words, _) = callback { said.append(words) }
        }
        defer { cancellable.cancel() }
        try await waitForTimelineItems(controller)
        
        await controller.toggleReaction("😂", to: .eventID("$event"))
        #expect(timeline.toggleReactionToCallsCount == 0)
        #expect(said == ["Reaction not removed", "Reaction not removed"], "Once as it came and once for the tap")
        
        await controller.toggleReaction("😂\u{FE0F}", to: .eventID("$event"))
        #expect(timeline.toggleReactionToCallsCount == 0, "The same emoji, as another app or the picker writes it")
        said = []
        
        await controller.toggleReaction("👍", to: .eventID("$event"))
        #expect(timeline.toggleReactionToCallsCount == 1, "In WhatsApp the newer one took its place")
        #expect(said.isEmpty)
    }
    
    @Test("A tap on a reaction that can be removed once more asks, and one that was goes at once")
    func removedAgain() async throws {
        let userID = "@removedagain:example.com"
        roomProxy.ownUserID = userID
        defer { WitlySentAgain.forget(userID: userID, defaults: .standard) }
        let notice = WitlyMadeUp.notice("not_delivered", id: "$notice", from: WitlyMadeUp.whatsAppBot,
                                        field: ["what": "reaction_removal", "reaction": "😂", "message": "$event", "target": "$reaction", "retry": true], about: "$removedAgain")
        let timeline = makeTimeline(itemProxies: [WitlyMadeUp.text("hi", id: "$event", from: WitlyMadeUp.priyaOnWhatsApp), notice],
                                    paginationState: .init(backward: .endReached, forward: .endReached))
        let controller = makeController(liveTimeline: timeline)
        var asked = [String?]()
        let cancellable = controller.callbacks.sink { callback in
            if case .witlyReactionFailed(_, .witlyUndelivered(let mark, _)?) = callback { asked.append(mark.reactionID) }
        }
        defer { cancellable.cancel() }
        try await waitForTimelineItems(controller)
        await controller.toggleReaction("😂", to: .eventID("$event"))
        #expect(asked == ["$reaction"])
        #expect(timeline.toggleReactionToCallsCount == 0)
        
        let sentAgain = WitlySentAgain(userID: userID)
        #expect(sentAgain.insert("$removedAgain"))
        let deferred = deferFulfillment(controller.callbacks) { callback in
            if case .updatedTimelineItems = callback { true } else { false }
        }
        sentAgain.setAnswered("$removedAgain")
        try await deferred.fulfill()
        #expect((controller.timelineItems.first as? TextRoomTimelineItem)?.properties.reactions.isEmpty == true)
    }
    
    @Test("The mark changes at once when the connection breaks off during Try again")
    func lostAnswer() async throws {
        let userID = "@lostanswer:example.com"
        roomProxy.ownUserID = userID
        defer { WitlySentAgain.forget(userID: userID, defaults: .standard) }
        let timeline = makeTimeline(itemProxies: [WitlyMadeUp.text("hi", id: "$lostAnswer", from: WitlyMadeUp.me),
                                                  WitlyMadeUp.notice("not_delivered", id: "$notice", from: WitlyMadeUp.whatsAppBot, about: "$lostAnswer")],
                                    paginationState: .init(backward: .endReached, forward: .endReached))
        let controller = makeController(liveTimeline: timeline)
        try await waitForTimelineItems(controller)
        #expect((controller.timelineItems.first as? TextRoomTimelineItem)?.localizedSendInfo == "Not sent")
        
        let sentAgain = WitlySentAgain(userID: userID)
        #expect(sentAgain.insert("$lostAnswer"))
        let deferred = deferFulfillment(controller.callbacks) { callback in
            if case .updatedTimelineItems = callback { true } else { false }
        }
        sentAgain.setAnswerLost("$lostAnswer")
        try await deferred.fulfill()
        #expect((controller.timelineItems.first as? TextRoomTimelineItem)?.localizedSendInfo == "Might not have sent")
    }
    
    private func file() -> MediaInfo {
        .file(fileURL: URL(filePath: "/tmp/file.pdf"), fileInfo: FileInfo(mimetype: "application/pdf", size: 1, thumbnailInfo: nil, thumbnailSource: nil))
    }
    
    private func makeTimeline(kind: TimelineKind = .live,
                              eventIDs: [String],
                              paginationState: TimelinePaginationState = TimelinePaginationState(backward: .idle, forward: .endReached)) -> TimelineProxyMock {
        let itemProxies = eventIDs.enumerated().map { index, eventID in
            TimelineItemProxy.event(EventTimelineItemProxy(item: .init(configuration: .init(eventID: eventID)), uniqueID: .init("\(index)")))
        }
        return makeTimeline(kind: kind, itemProxies: itemProxies, paginationState: paginationState)
    }
    
    private func makeTimeline(kind: TimelineKind = .live, itemProxies: [TimelineItemProxy], paginationState: TimelinePaginationState) -> TimelineProxyMock {
        let provider = TimelineItemProviderMock()
        provider.kind = kind
        provider.itemProxies = itemProxies
        provider.paginationState = paginationState
        provider.updatePublisher = CurrentValueSubject((itemProxies, paginationState)).eraseToAnyPublisher()
        
        return TimelineProxyMock(.init(timelineItemProvider: provider))
    }
    
    /// Without a `focussedTimeline`, focusing on the initial event fails as if it wasn't found.
    private func makeController(liveTimeline: TimelineProxyMock,
                                initialFocussedEventID: String? = nil,
                                focussedTimeline: TimelineProxyMock? = nil) -> TimelineController {
        if let focussedTimeline {
            roomProxy.timelineFocusedOnEventEventIDNumberOfEventsReturnValue = .success(focussedTimeline)
        } else {
            roomProxy.timelineFocusedOnEventEventIDNumberOfEventsReturnValue = .failure(.eventNotFound)
        }
        
        return TimelineController(roomProxy: roomProxy,
                                  timelineProxy: liveTimeline,
                                  initialFocussedEventID: initialFocussedEventID,
                                  timelineItemFactory: RoomTimelineItemFactory(userID: "@alice:matrix.org",
                                                                               attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(),
                                                                                                                                permalinkBuilder: .mock),
                                                                               stateEventStringBuilder: RoomStateEventStringBuilder(userID: "@alice:matrix.org")),
                                  mediaProvider: MediaProviderMock(.init()),
                                  userSettings: .mock())
    }
    
    /// The active timeline's items are only published once any initial focus attempt has finished.
    private func waitForTimelineItems(_ controller: TimelineController) async throws {
        let deferred = deferFulfillment(controller.callbacks) { callback in
            if case .updatedTimelineItems = callback {
                true
            } else {
                false
            }
        }
        try await deferred.fulfill()
    }
    
    private func isLivePublisher(of controller: TimelineController) -> AnyPublisher<Bool, Never> {
        controller.callbacks
            .compactMap { callback -> Bool? in
                if case let .isLive(isLive) = callback {
                    isLive
                } else {
                    nil
                }
            }
            .eraseToAnyPublisher()
    }
}

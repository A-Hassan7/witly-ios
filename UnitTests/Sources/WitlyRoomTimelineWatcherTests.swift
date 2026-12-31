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

/// When Witly writes replies by itself, with the real `TimelineController`: it is empty at first, and the messages the phone
/// already has come in as updates.
@MainActor
final class WitlyRoomTimelineWatcherTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let defaultsName = "answered-\(UUID().uuidString)"
    private let defaults: UserDefaults
    private lazy var answered = WitlyAnsweredMessages(userID: "@me:b", defaults: defaults, now: start)
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: defaultsName))
    }
    
    deinit {
        UserDefaults.standard.removePersistentDomain(forName: defaultsName)
    }
    
    @Test
    func openingAChatWithNothingNewStaysQuiet() async throws {
        // From before Witly kept dates, so none of the openings may count it.
        let stored = [message("Hello", at: -60), message("Are you there?", at: -30)]
        for _ in 0..<5 {
            #expect(try await openChat(stored).roundCount == 0)
        }
    }
    
    @Test
    func aMessageThatCameInMeanwhileGetsOneRound() async throws {
        let stored = [message("Hello", at: -60), message("Are you there?", at: 30)]
        #expect(try await openChat(stored).roundCount == 1)
        for _ in 0..<5 {
            #expect(try await openChat(stored).roundCount == 0)
        }
        #expect(try await openChat(stored + [message("Now?", at: 90)]).roundCount == 1)
    }
    
    @Test
    func itStaysQuietAfterTheAppWasClosed() async throws {
        let stored = [message("Are you there?", at: 30)]
        #expect(try await openChat(stored).roundCount == 1)
        
        answered = WitlyAnsweredMessages(userID: "@me:b", defaults: defaults, now: start.addingTimeInterval(500))
        #expect(try await openChat(stored).roundCount == 0)
        #expect(answered.date(for: "!other:b") == start, "The start doesn't move")
        #expect(WitlyAnsweredMessages(userID: "@else:b", defaults: defaults, now: start).date(for: "!a:b") == start)
    }
    
    @Test
    func aMessageInTheOpenChatGetsOneRound() async throws {
        let chat = try await openChat([message("Hello", at: -60)])
        try await chat.receive(message("Dinner?", at: 30))
        #expect(chat.newMessageCount == 1)
        #expect(chat.roundCount == 1)
        
        // The same items again, such as after a reaction.
        try await chat.show(chat.items)
        #expect(chat.roundCount == 1)
    }
    
    @Test
    func theUsersOwnLastMessageNeedsNoReply() async throws {
        let stored = [message("Dinner?", at: 30), message("Yes!", at: 60, isOwn: true)]
        let chat = try await openChat(stored)
        #expect(chat.roundCount == 0)
        
        try await chat.receive(message("At eight then", at: 90))
        #expect(chat.roundCount == 1)
        try await chat.receive(message("Good", at: 120, isOwn: true))
        #expect(chat.roundCount == 1)
        #expect(try await openChat(chat.items).roundCount == 0)
    }
    
    @Test
    func answeringInTimeCancelsTheRound() async throws {
        let chat = try await openChat([message("Hello", at: -60)], debounce: .milliseconds(400))
        try await chat.receive(message("Dinner?", at: 30))
        try await chat.receive(message("Yes!", at: 60, isOwn: true))
        try await Task.sleep(for: .milliseconds(500))
        #expect(chat.newMessageCount == 1)
        #expect(chat.roundCount == 0)
    }
    
    @Test("The user's own message is news once, and not again with the same items")
    func ownMessage() async throws {
        let chat = try await openChat([message("Dinner?", at: 30)])
        #expect(chat.ownMessageCount == 0)
        try await chat.receive(message("Yes!", at: 60, isOwn: true))
        #expect(chat.ownMessageCount == 1)
        try await chat.show(chat.items)
        #expect(chat.ownMessageCount == 1)
    }
    
    @Test("When the user deletes their newest message, the one before it is no news")
    func deletedOwnMessage() async throws {
        let first = message("Yes!", at: 60, isOwn: true)
        let chat = try await openChat([message("Dinner?", at: 30), first])
        #expect(chat.ownMessageCount == 1)
        try await chat.receive(message("At eight?", at: 90, isOwn: true))
        #expect(chat.ownMessageCount == 2)
        try await chat.show(Array(chat.items.dropLast()))
        #expect(chat.ownMessageCount == 2)
    }
    
    @Test
    func leavingBeforeTheRoundLeavesItForTheNextTime() async throws {
        let stored = [message("Dinner?", at: 30)]
        let chat = try await openChat(stored, debounce: .seconds(5))
        #expect(chat.newMessageCount == 1)
        chat.watcher.stop()
        #expect(try await openChat(stored).roundCount == 1)
    }
    
    @Test
    func olderMessagesAreNoNews() async throws {
        let stored = [message("Dinner?", at: 30)]
        #expect(try await openChat(stored).roundCount == 1)
        
        let chat = try await openChat(stored)
        try await chat.show([message("Long ago", at: -500), message("Hello", at: 20)] + stored)
        #expect(chat.roundCount == 0)
    }
    
    @Test
    func anOlderPartOfTheChatIsNoNews() async throws {
        #expect(try await openChat([message("From the search", at: 30)], kind: .detached).roundCount == 0)
        #expect(try await openChat([message("From the search", at: 30)]).roundCount == 1)
    }
    
    @Test
    func somebodyJoiningIsNoMessage() async throws {
        let timelineController = TimelineControllerMock(.init())
        let chat = OpenChat(timelineController: timelineController, answered: answered, debounce: .milliseconds(10))
        let joined = StateRoomTimelineItem(id: .event(uniqueID: .init("$1"), eventOrTransactionID: .eventID("$1")), body: "Sam joined",
                                           timestamp: start.addingTimeInterval(30), isOutgoing: false, isEditable: false,
                                           canBeRepliedTo: false, sender: .init(id: "@sam:b"))
        timelineController.callbacks.send(.updatedTimelineItems(timelineItems: [joined], isSwitchingTimelines: false))
        try await Task.sleep(for: .milliseconds(100))
        #expect(chat.newMessageCount == 0)
        #expect(chat.roundCount == 0)
    }
    
    @Test
    func askingCountsToo() async throws {
        let stored = [message("Dinner?", at: 30)]
        let chat = try await openChat(stored, debounce: .milliseconds(400))
        chat.watcher.answeredNewestMessage()
        try await Task.sleep(for: .milliseconds(500))
        #expect(chat.roundCount == 0, "The round the user asked for is enough")
        #expect(try await openChat(stored).roundCount == 0)
    }
    
    @Test
    func onlySuggestionsAboutTheChatCount() {
        let assistant = WitlyAssistant.inert()
        let date = Date.now.addingTimeInterval(60)
        let item = TextRoomTimelineItem(id: .event(uniqueID: .init("$1"), eventOrTransactionID: .eventID("$1")), timestamp: date,
                                        isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: "@sam:b"),
                                        content: .init(body: "Keys?"))
        let timelineController = TimelineControllerMock(.init(timelineItems: [item]))
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                      timelineController: timelineController,
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: WitlyStyleControlsStore(clientProxy: ClientProxyMock(.init())),
                                                      assistant: assistant)
        timelineController.callbacks.send(.updatedTimelineItems(timelineItems: [item], isSwitchingTimelines: false))
        
        viewModel.suggestReply(toEventID: "$1")
        #expect(assistant.answeredMessages.date(for: "!a:b") < date)
        
        viewModel.composerReplyChanged(eventID: nil)
        viewModel.regenerate()
        #expect(viewModel.state.phase == .generating)
        #expect(assistant.answeredMessages.date(for: "!a:b") == date)
        viewModel.stop()
    }
    
    @Test("The text for the AI has only messages, and not who left")
    func contextWithoutEvents() async throws {
        let left = EventTimelineItem(configuration: .init(sender: "@sam:b", content: .roomMembership(userId: "@sam:b", userDisplayName: "Sam",
                                                                                                     change: .left, reason: nil)))
        let chat = try await openChat([message("Hello", at: -60),
                                       .event(EventTimelineItemProxy(item: left, uniqueID: .init("left"))),
                                       message("Bye", at: -30, isOwn: true)])
        #expect(chat.watcher.recentContext().map(\.body) == ["Hello", "Bye"])
        #expect(chat.watcher.recentContext(limit: 2).count == 2, "The row takes no place of a message")
    }
    
    // MARK: - Private
    
    private func openChat(_ stored: [TimelineItemProxy], kind: TimelineKind = .live,
                          debounce: Duration = .milliseconds(10)) async throws -> OpenChat {
        let provider = ItemProvider(kind: kind)
        let timelineController = TimelineController(roomProxy: JoinedRoomProxyMock(.init(name: "Sam")),
                                                    timelineProxy: TimelineProxyMock(.init(timelineItemProvider: provider)),
                                                    initialFocussedEventID: nil,
                                                    timelineItemFactory: RoomTimelineItemFactory(userID: "@me:b",
                                                                                                 attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(),
                                                                                                                                                  permalinkBuilder: .mock),
                                                                                                 stateEventStringBuilder: RoomStateEventStringBuilder(userID: "@me:b")),
                                                    mediaProvider: MediaProviderMock(.init()),
                                                    userSettings: .mock())
        #expect(timelineController.timelineItems.isEmpty)
        let chat = OpenChat(timelineController: timelineController, provider: provider, answered: answered, debounce: debounce)
        try await chat.show(stored)
        return chat
    }
    
    private func message(_ body: String, at seconds: TimeInterval, isOwn: Bool = false) -> TimelineItemProxy {
        let content = TimelineItemContent.msgLike(content: .init(kind: .message(content: .init(msgType: .text(content: .init(body: body, formatted: nil)),
                                                                                               body: body, isEdited: false, mentions: nil)),
                                                                 inReplyTo: nil, threadRoot: nil, threadSummary: nil))
        var item = EventTimelineItem(configuration: .init(sender: isOwn ? "@me:b" : "@sam:b", isOwn: isOwn, content: content))
        item.timestamp = UInt64(start.addingTimeInterval(seconds).timeIntervalSince1970 * 1000)
        return .event(EventTimelineItemProxy(item: item, uniqueID: .init(UUID().uuidString)))
    }
}

/// A chat on the screen, and what happened in it by itself.
@MainActor
private final class OpenChat {
    let watcher: WitlyRoomTimelineWatcher
    private(set) var roundCount = 0
    private(set) var newMessageCount = 0
    private(set) var ownMessageCount = 0
    
    private let timelineController: TimelineControllerProtocol
    private let provider: ItemProvider?
    
    var items: [TimelineItemProxy] {
        provider?.itemProxies ?? []
    }
    
    init(timelineController: TimelineControllerProtocol, provider: ItemProvider? = nil, answered: WitlyAnsweredMessages, debounce: Duration) {
        self.timelineController = timelineController
        self.provider = provider
        watcher = WitlyRoomTimelineWatcher(roomID: "!a:b", timelineController: timelineController, answered: answered, debounce: debounce)
        watcher.onShouldGenerate = { [weak self] in self?.roundCount += 1 }
        watcher.onNewInboundMessage = { [weak self] in self?.newMessageCount += 1 }
        watcher.onNewOwnMessage = { [weak self] in self?.ownMessageCount += 1 }
    }
    
    /// Waits for the timeline to have them, and for a round that would follow.
    func show(_ items: [TimelineItemProxy]) async throws {
        try await Task.sleep(for: .milliseconds(20))
        provider?.itemProxies = items
        let end = ContinuousClock.now + .seconds(5)
        while timelineController.timelineItems.count(where: { $0 is EventBasedTimelineItemProtocol }) != items.count, ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(timelineController.timelineItems.count { $0 is EventBasedTimelineItemProtocol } == items.count)
        try await Task.sleep(for: .milliseconds(100))
    }
    
    func receive(_ item: TimelineItemProxy) async throws {
        try await show(items + [item])
    }
}

/// Starts empty, like the real one.
private final class ItemProvider: TimelineItemProviderProtocol {
    private let subject = CurrentValueSubject<[TimelineItemProxy], Never>([])
    let kind: TimelineKind
    let paginationState = TimelinePaginationState(backward: .idle, forward: .endReached)
    
    var itemProxies: [TimelineItemProxy] {
        get { subject.value }
        set { subject.value = newValue }
    }
    
    var updatePublisher: AnyPublisher<([TimelineItemProxy], TimelinePaginationState), Never> {
        subject.map { [paginationState] in ($0, paginationState) }.eraseToAnyPublisher()
    }
    
    init(kind: TimelineKind) {
        self.kind = kind
    }
}

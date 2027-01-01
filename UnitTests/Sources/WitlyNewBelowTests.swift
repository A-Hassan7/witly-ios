//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import MatrixRustSDK
import SwiftUI
import Testing

/// What the dot on the arrow of a chat stands for. `WitlyNewBelowUITests` looks at the dot itself.
@MainActor
struct WitlyNewBelowTests {
    private static let me = WitlyMadeUp.me.id
    private static let bot = "@whatsappbot-1a2b3c4d:example.com"
    private static let tess = "@whatsapp_447700900001:example.com"
    
    // MARK: - What counts
    
    @Test("Whatever somebody else sends counts, and nothing of one's own")
    func messages() {
        let text = message(.text(content: .init(body: "hi", formatted: nil)))
        let poll = content(.poll(question: "Pizza?", kind: .disclosed, maxSelections: 1, answers: [], votes: [:], endTime: nil, hasBeenEdited: false))
        for content in [text, poll, .callInvite] {
            #expect(WitlyLastMessage.counts(content, from: Self.tess, ownUserID: Self.me))
            #expect(!WitlyLastMessage.counts(content, from: Self.me, ownUserID: Self.me))
        }
    }
    
    @Test("Joining, settings, a new name and a removed message don't count")
    func noMessages() {
        let others: [TimelineItemContent] = [
            .roomMembership(userId: Self.tess, userDisplayName: nil, change: .joined, reason: nil),
            .profileChange(displayName: "T", prevDisplayName: "Tess", avatarUrl: nil, prevAvatarUrl: nil),
            .state(stateKey: "", content: .roomName(name: "Flat 4")),
            content(.redacted)
        ]
        for content in others {
            #expect(!WitlyLastMessage.counts(content, from: Self.tess, ownUserID: Self.me))
        }
    }
    
    @Test("A notice of a bridge counts as in Chats", arguments: [("media_failed.photo", true), ("view_once", true), ("huddle", true), ("huddle_ended", false),
                                                                 ("media_failedness", false), ("pinned", false), ("timer", false), ("not_delivered", false)])
    func notices(kind: String, counts: Bool) {
        let notice = message(.other(msgtype: WitlyLastMessage.noticePrefix + kind, body: ""))
        #expect(WitlyLastMessage.counts(notice, from: Self.bot, ownUserID: Self.me) == counts)
    }
    
    @Test("A plain notice counts unless it is from the bridge's bot")
    func plainNotice() {
        let notice = message(.notice(content: .init(body: "hi", formatted: nil)))
        #expect(WitlyLastMessage.counts(notice, from: Self.tess, ownUserID: Self.me))
        #expect(!WitlyLastMessage.counts(notice, from: Self.bot, ownUserID: Self.me))
    }
    
    // MARK: - When it is there
    
    @Test("It comes with a message from somebody else, and goes once the newest entry has been in view")
    func comesAndGoes() {
        var newBelow = opened(opensAtMessage: false)
        #expect(!newBelow.isThere)
        newBelow.update(liveItems: items(0..<10) + [own(10)])
        #expect(!newBelow.isThere, "The user's own message")
        newBelow.update(liveItems: items(0..<10) + [own(10), item(11)])
        #expect(newBelow.isThere)
        newBelow.sawNewest(eventID: "$11")
        #expect(!newBelow.isThere)
        newBelow.update(liveItems: items(0..<10) + [own(10)] + items(11..<13))
        #expect(newBelow.isThere)
    }
    
    @Test("A chat that opens at an older message has it from the start if it is unread, until its newest entry has been in view")
    func unread() {
        var newBelow = opened(opensAtMessage: true)
        #expect(!newBelow.isThere)
        newBelow.update(unreadCount: 2)
        #expect(newBelow.isThere)
        newBelow.update(unreadCount: 0)
        #expect(newBelow.isThere)
        newBelow.sawNewest(eventID: "$9")
        #expect(!newBelow.isThere)
        newBelow.update(unreadCount: 2)
        #expect(!newBelow.isThere)
    }
    
    @Test("A chat that opens in the usual way has none for being unread, as it opens at its newest message")
    func unreadInTheUsualWay() {
        var newBelow = opened(opensAtMessage: false)
        newBelow.update(unreadCount: 2)
        #expect(!newBelow.isThere)
    }
    
    @Test("An empty chat has none, whatever Chats says")
    func emptyChat() {
        var newBelow = WitlyNewBelow(ownUserID: Self.me, opensAtMessage: true)
        newBelow.update(unreadCount: 2)
        newBelow.update(liveItems: [])
        #expect(!newBelow.isThere)
        newBelow.update(liveItems: items(0..<1))
        #expect(newBelow.isThere, "Its messages have loaded")
    }
    
    @Test("Older messages that load and a list that is loaded anew bring none, and what is new in it does")
    func loading() {
        var newBelow = opened(opensAtMessage: false)
        newBelow.sawNewest(eventID: "$9")
        newBelow.update(liveItems: items(-20..<10))
        #expect(!newBelow.isThere)
        newBelow.update(liveItems: [])
        newBelow.update(liveItems: items(5..<10))
        #expect(!newBelow.isThere)
        newBelow.update(liveItems: items(30..<35))
        #expect(newBelow.isThere, "A list that starts after what was seen")
    }
    
    @Test("The newest message counts as seen in a timeline of its own too, also if the live one has it only later")
    func seenElsewhere() {
        var newBelow = opened(opensAtMessage: true)
        newBelow.update(unreadCount: 2)
        newBelow.sawEndElsewhere(eventID: "$10")
        #expect(newBelow.isThere, "The live timeline doesn't have it yet")
        newBelow.update(liveItems: items(0..<11))
        #expect(!newBelow.isThere)
        newBelow.update(liveItems: items(0..<12))
        #expect(newBelow.isThere)
        
        var hasIt = opened(opensAtMessage: true)
        hasIt.update(unreadCount: 2)
        hasIt.sawEndElsewhere(eventID: "$9")
        #expect(!hasIt.isThere)
    }
    
    @Test("The end of a timeline of its own that isn't the newest message leaves it there, and never brings it")
    func olderEndElsewhere() {
        var newBelow = opened(opensAtMessage: true)
        newBelow.update(unreadCount: 2)
        newBelow.sawEndElsewhere(eventID: "$5")
        #expect(newBelow.isThere)
        newBelow.update(liveItems: items(0..<12))
        newBelow.sawEndElsewhere(eventID: "$10")
        #expect(newBelow.isThere, "Message 11 came after it")
        
        var isRead = opened(opensAtMessage: true)
        isRead.sawEndElsewhere(eventID: "$5")
        #expect(!isRead.isThere)
    }
    
    @Test("It goes when the only new message is removed")
    func removed() {
        var newBelow = opened(opensAtMessage: false)
        newBelow.update(liveItems: items(0..<11))
        #expect(newBelow.isThere)
        newBelow.update(liveItems: items(0..<10) + [WitlyMadeUp.deletedMessage(id: "$10", from: WitlyMadeUp.priyaOnWhatsApp)])
        #expect(!newBelow.isThere)
    }
    
    @Test("What has no row can't be seen, so it isn't there for ever")
    func withoutRow() {
        var newBelow = opened(opensAtMessage: false)
        newBelow.update(liveItems: items(0..<10) + [WitlyMadeUp.notice("error", id: "$notice", from: .init(name: "Bot", id: Self.bot))])
        #expect(newBelow.isThere)
        // The newest row is still message 9.
        newBelow.sawNewest(eventID: "$9")
        #expect(!newBelow.isThere)
    }
    
    @Test("Nothing is new once the user has marked all as read")
    func markedAsRead() {
        var newBelow = opened(opensAtMessage: true)
        newBelow.update(unreadCount: 2)
        newBelow.update(liveItems: items(0..<12))
        newBelow.markAsRead()
        #expect(!newBelow.isThere)
    }
    
    // MARK: - Helpers
    
    private func opened(opensAtMessage: Bool) -> WitlyNewBelow {
        var newBelow = WitlyNewBelow(ownUserID: Self.me, opensAtMessage: opensAtMessage)
        newBelow.update(liveItems: [])
        newBelow.update(liveItems: items(0..<10))
        return newBelow
    }
    
    private func items(_ numbers: Range<Int>) -> [TimelineItemProxy] {
        numbers.map(item)
    }
    
    private func item(_ number: Int) -> TimelineItemProxy {
        WitlyMadeUp.text("Song \(number)", id: "$\(number)", from: WitlyMadeUp.priyaOnWhatsApp)
    }
    
    private func own(_ number: Int) -> TimelineItemProxy {
        WitlyMadeUp.text("Song \(number)", id: "$\(number)", from: WitlyMadeUp.me)
    }
    
    private func message(_ type: MessageType) -> TimelineItemContent {
        content(.message(content: .init(msgType: type, body: "", isEdited: false, mentions: nil)))
    }
    
    private func content(_ kind: MsgLikeKind) -> TimelineItemContent {
        .msgLike(content: .init(kind: kind, inReplyTo: nil, threadRoot: nil, threadSummary: nil))
    }
}

/// The same in an open chat.
@MainActor
struct WitlyNewBelowInChatTests {
    @Test("It comes with the arrow in both kinds of chat, whatever Element's setting for the jump to unread messages is",
          arguments: [(true, true), (true, false), (false, true), (false, false)])
    func newMessage(isLive: Bool, hasSetting: Bool) async throws {
        let chat = WitlyNewBelowChat(opensAt: isLive ? nil : WitlyNewBelowChat.source)
        let context = chat.viewModel.context
        chat.viewModel.state.jumpToReadMarkerEnabled = hasSetting
        if isLive {
            context.isScrolledToBottom = false
        } else {
            chat.viewModel.state.timelineState.isLive = false
        }
        // What was there when the chat opened comes in on the next turn.
        try await deferFailure(context.$viewState, timeout: .milliseconds(200)) { $0.witlyHasNewBelow }.fulfill()
        #expect(context.viewState.shouldShowScrollToBottomButton)
        
        let shown = deferFulfillment(context.$viewState) { $0.witlyShowsNewBelow }
        chat.live.send((WitlyNewBelowChat.items(0..<41), WitlyNewBelowChat.atEnd))
        try await shown.fulfill()
        
        chat.viewModel.state.timelineState.isLive = true
        context.isScrolledToBottom = true
        #expect(!context.viewState.witlyShowsNewBelow, "There is no dot without the arrow")
    }
    
    @Test("An unread chat that opens at a message has it from the start, and one that opens in the usual way doesn't", arguments: [true, false])
    func unread(opensAtMessage: Bool) async throws {
        let chat = WitlyNewBelowChat(opensAt: opensAtMessage ? WitlyNewBelowChat.source : nil, unreadCount: 3)
        if opensAtMessage {
            try await chat.dotIsThere()
        } else {
            try await deferFailure(chat.viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.witlyHasNewBelow }.fulfill()
        }
    }
    
    @Test("The moment at the end of the list before the jump doesn't count, and nor does the time in the background")
    func notInView() async throws {
        let chat = WitlyNewBelowChat(opensAt: WitlyNewBelowChat.source, unreadCount: 3)
        let context = chat.viewModel.context
        try await chat.dotIsThere()
        context.send(viewAction: .witlySawNewest(eventID: "$39"))
        #expect(context.viewState.witlyHasNewBelow)
        context.send(viewAction: .scrolledToFocussedItem)
        context.send(viewAction: .witlySawNewest(eventID: "$39"))
        #expect(!context.viewState.witlyHasNewBelow)
        
        let inBackground = WitlyNewBelowChat(opensAt: WitlyNewBelowChat.source, unreadCount: 3, appState: .background)
        try await inBackground.dotIsThere()
        inBackground.viewModel.context.send(viewAction: .scrolledToFocussedItem)
        inBackground.viewModel.context.send(viewAction: .witlySawNewest(eventID: "$39"))
        #expect(inBackground.viewModel.context.viewState.witlyHasNewBelow)
    }
    
    @Test("After a jump that failed, the newest message in view counts")
    func failedJump() async throws {
        let chat = WitlyNewBelowChat(opensAt: 400, unreadCount: 3)
        try await chat.dotIsThere()
        chat.viewModel.context.send(viewAction: .witlySawNewest(eventID: "$39"))
        #expect(!chat.viewModel.context.viewState.witlyHasNewBelow)
    }
    
    @Test("The list says so at its end, not at the message that it opened at, and not behind another tab")
    func list() async throws {
        let chat = WitlyNewBelowChat(opensAt: WitlyNewBelowChat.source, unreadCount: 3)
        let context = chat.viewModel.context
        try await chat.dotIsThere()
        let early = deferFailure(context.$viewState, timeout: .milliseconds(500)) { !$0.witlyHasNewBelow }
        try await chat.showList()
        try await early.fulfill()
        #expect(chat.table.contentOffset.y > 0)
        
        chat.goToAnotherTab()
        let behind = deferFailure(context.$viewState, timeout: .milliseconds(300)) { !$0.witlyHasNewBelow }
        chat.scrollToEnd()
        try await behind.fulfill()
        
        let seen = deferFulfillment(context.$viewState) { !$0.witlyHasNewBelow }
        chat.comeBack()
        try await seen.fulfill()
    }
    
    @Test("An unread chat that opens at its newest message, in a timeline of its own, has none once the phone has loaded that message")
    func opensAtNewestBeforeItHasLoaded() async throws {
        let chat = WitlyNewBelowChat(opensAt: 39, unreadCount: 3, liveItems: WitlyNewBelowChat.items(0..<39))
        let context = chat.viewModel.context
        chat.viewModel.state.timelineState.isLive = false
        try await chat.dotIsThere()
        let early = deferFailure(context.$viewState, timeout: .milliseconds(500)) { !$0.witlyHasNewBelow }
        try await chat.showList()
        try await early.fulfill()
        
        let seen = deferFulfillment(context.$viewState) { !$0.witlyHasNewBelow }
        chat.live.send((WitlyNewBelowChat.items(0..<40), WitlyNewBelowChat.atEnd))
        try await seen.fulfill()
        #expect(!context.viewState.timelineState.isLive)
        
        let isNew = deferFulfillment(context.$viewState) { $0.witlyShowsNewBelow }
        chat.live.send((WitlyNewBelowChat.items(0..<41), WitlyNewBelowChat.atEnd))
        try await isNew.fulfill()
    }
}

/// A chat with messages 0 to 39 from somebody else. With `showList()` they are in the app's own list, in a window.
@MainActor
final class WitlyNewBelowChat {
    nonisolated static let source = 20
    static let atEnd = TimelinePaginationState(backward: .endReached, forward: .endReached)
    
    let live: CurrentValueSubject<([TimelineItemProxy], TimelinePaginationState), Never>
    let timelineController: TimelineControllerMock
    let viewModel: TimelineViewModel
    let table: UITableView
    
    private let list: TimelineTableViewController
    private let window: UIWindow
    private var updates: AnyCancellable?
    
    /// - Parameters:
    ///   - number: The message that it opens at, or nil for its newest one.
    ///   - items: In place of the 40 messages, in the timeline of the chat and in the list.
    ///   - liveItems: What the timeline of the chat has loaded, if the list has others.
    init(opensAt number: Int? = nil, unreadCount: UInt = 0, appState: UIApplication.State = .active, items: [TimelineItemProxy] = WitlyNewBelowChat.items(0..<40),
         liveItems: [TimelineItemProxy]? = nil) {
        live = .init((liveItems ?? items, Self.atEnd))
        let roomProxy = JoinedRoomProxyMock(.init(name: ""))
        (roomProxy.infoPublisher.value as? RoomInfoProxyMock)?.unreadMessagesCount = unreadCount
        let provider = TimelineItemProviderMock()
        provider.kind = .live
        provider.itemProxies = liveItems ?? items
        provider.paginationState = Self.atEnd
        provider.updatePublisher = live.eraseToAnyPublisher()
        roomProxy.timeline = TimelineProxyMock(.init(timelineItemProvider: provider))
        
        timelineController = TimelineControllerMock(.init(timelineItems: WitlyMadeUp.rows(of: items)))
        let userSession = UserSessionMock(.init())
        viewModel = TimelineViewModel(roomProxy: roomProxy,
                                      focussedEventID: number.map { "$\($0)" },
                                      timelineController: timelineController,
                                      userSession: userSession,
                                      mediaPlayerProvider: MediaPlayerProviderMock(),
                                      userIndicatorController: UserIndicatorControllerMock(),
                                      appMediator: AppMediatorMock(.init(appState: appState)),
                                      analyticsService: AnalyticsServiceMock(.init()),
                                      emojiProvider: EmojiProvider(userSettings: .mock()),
                                      linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                      timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        let context = viewModel.context
        let list = TimelineTableViewController(coordinator: .init(viewModelContext: context),
                                               isScrolledToBottom: .init(get: { context.isScrolledToBottom }, set: { context.isScrolledToBottom = $0 }),
                                               isReadMarkerVisible: .constant(false),
                                               hasNewMessagesAtBottom: .constant(false),
                                               floatingDate: .constant(nil),
                                               scrollToBottomPublisher: .init(),
                                               scrollToFirstItemForDatePublisher: .init(),
                                               scrollToReadMarkerPublisher: .init(),
                                               witlyPageLoadedPublisher: .init())
        self.list = list
        window = UIWindow(frame: .init(x: 0, y: 0, width: 390, height: 700))
        table = list.view.subviews.compactMap { $0 as? UITableView }.first ?? .init()
    }
    
    static func items(_ numbers: Range<Int>) -> [TimelineItemProxy] {
        numbers.map { WitlyMadeUp.text("Song \($0)", id: "$\($0)", from: WitlyMadeUp.priyaOnWhatsApp) }
    }
    
    func dotIsThere() async throws {
        try await deferFulfillment(viewModel.context.$viewState) { $0.witlyHasNewBelow }.fulfill()
    }
    
    /// As SwiftUI does it: the page is there before its messages. Comes back once the list is at the message that the chat opens at.
    func showList() async throws {
        window.windowScene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window.isHidden = false
        comeBack()
        let coordinator = TimelineViewRepresentable.Coordinator(viewModelContext: viewModel.context)
        updates = viewModel.context.$viewState
            .receive(on: DispatchQueue.main)
            .sink { [list] _ in coordinator.update(tableViewController: list) }
        let state = viewModel.context.viewState.timelineState
        if let eventID = state.focussedEvent?.eventID, state.hasLoadedItem(with: eventID) {
            try await deferFulfillment(viewModel.context.$viewState) { $0.timelineState.focussedEvent?.appearance == .hasAppeared }.fulfill()
        }
    }
    
    /// The chat and its list have these now.
    func receive(_ items: [TimelineItemProxy]) {
        live.send((items, Self.atEnd))
        timelineController.callbacks.send(.updatedTimelineItems(timelineItems: WitlyMadeUp.rows(of: items), isSwitchingTimelines: false))
    }
    
    func goToAnotherTab() {
        window.rootViewController = UIViewController()
    }
    
    func comeBack() {
        window.rootViewController = list
        window.layoutIfNeeded()
    }
    
    /// As `WindowManager` does it for the PIN page.
    func lock() {
        window.isHidden = true
    }
    
    func unlock() {
        window.isHidden = false
    }
    
    /// With a finger.
    func scrollToEnd() {
        list.scrollViewWillBeginDragging(table)
        table.contentOffset.y = -1
        table.layoutIfNeeded()
        list.scrollViewDidScroll(table)
        list.scrollViewDidEndDragging(table, willDecelerate: false)
    }
}

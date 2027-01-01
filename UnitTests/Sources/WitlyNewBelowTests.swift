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

/// The same in an open chat, with the app's own list of 40 messages.
@MainActor
struct WitlyNewBelowInChatTests {
    private typealias Live = CurrentValueSubject<([TimelineItemProxy], TimelinePaginationState), Never>
    
    private static let source = 20
    private static let atEnd = TimelinePaginationState(backward: .endReached, forward: .endReached)
    private let live = Live((Self.items(0..<40), Self.atEnd))
    
    @Test("It comes with the arrow in both kinds of chat, whatever Element's setting for the jump to unread messages is",
          arguments: [(true, true), (true, false), (false, true), (false, false)])
    func newMessage(isLive: Bool, hasSetting: Bool) async throws {
        let viewModel = makeViewModel(opensAt: isLive ? nil : Self.source)
        viewModel.state.jumpToReadMarkerEnabled = hasSetting
        if isLive {
            viewModel.context.isScrolledToBottom = false
        } else {
            viewModel.state.timelineState.isLive = false
        }
        try await liveItemsHaveCome(to: viewModel)
        #expect(viewModel.context.viewState.shouldShowScrollToBottomButton)
        #expect(!viewModel.context.viewState.witlyShowsNewBelow)
        
        let shown = deferFulfillment(viewModel.context.$viewState) { $0.witlyShowsNewBelow }
        live.send((Self.items(0..<41), Self.atEnd))
        try await shown.fulfill()
        
        viewModel.state.timelineState.isLive = true
        viewModel.context.isScrolledToBottom = true
        #expect(!viewModel.context.viewState.witlyShowsNewBelow, "There is no dot without the arrow")
    }
    
    @Test("An unread chat that opens at a message has it from the start, and one that opens in the usual way doesn't", arguments: [true, false])
    func unread(opensAtMessage: Bool) async throws {
        let viewModel = makeViewModel(opensAt: opensAtMessage ? Self.source : nil, unreadCount: 3)
        if opensAtMessage {
            try await deferFulfillment(viewModel.context.$viewState) { $0.witlyHasNewBelow }.fulfill()
        } else {
            try await deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.witlyHasNewBelow }.fulfill()
        }
    }
    
    @Test("The moment at the end of the list before the jump doesn't count, and nor does the time in the background")
    func notInView() async throws {
        let viewModel = makeViewModel(opensAt: Self.source, unreadCount: 3)
        try await deferFulfillment(viewModel.context.$viewState) { $0.witlyHasNewBelow }.fulfill()
        viewModel.context.send(viewAction: .witlySawNewest(eventID: "$39"))
        #expect(viewModel.context.viewState.witlyHasNewBelow)
        viewModel.context.send(viewAction: .scrolledToFocussedItem)
        viewModel.context.send(viewAction: .witlySawNewest(eventID: "$39"))
        #expect(!viewModel.context.viewState.witlyHasNewBelow)
        
        let inBackground = makeViewModel(opensAt: Self.source, unreadCount: 3, appState: .background)
        try await deferFulfillment(inBackground.context.$viewState) { $0.witlyHasNewBelow }.fulfill()
        inBackground.context.send(viewAction: .scrolledToFocussedItem)
        inBackground.context.send(viewAction: .witlySawNewest(eventID: "$39"))
        #expect(inBackground.context.viewState.witlyHasNewBelow)
    }
    
    @Test("After a jump that failed, the newest message in view counts")
    func failedJump() async throws {
        let viewModel = makeViewModel(opensAt: 400, unreadCount: 3)
        try await deferFulfillment(viewModel.context.$viewState) { $0.witlyHasNewBelow }.fulfill()
        viewModel.context.send(viewAction: .witlySawNewest(eventID: "$39"))
        #expect(!viewModel.context.viewState.witlyHasNewBelow)
    }
    
    @Test("The list says so at its end, not at the message that it opened at, and not behind another tab")
    func list() async throws {
        let viewModel = makeViewModel(opensAt: Self.source, unreadCount: 3)
        try await deferFulfillment(viewModel.context.$viewState) { $0.witlyHasNewBelow }.fulfill()
        let list = makeList(viewModel)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = list
        window.isHidden = false
        window.layoutIfNeeded()
        let table = try #require(list.view.subviews.compactMap { $0 as? UITableView }.first)
        
        let early = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(500)) { !$0.witlyHasNewBelow }
        let appeared = deferFulfillment(viewModel.context.$viewState) { $0.timelineState.focussedEvent?.appearance == .hasAppeared }
        list.timelineItemsDictionary = viewModel.context.viewState.timelineState.itemsDictionary
        list.focussedEvent = viewModel.context.viewState.timelineState.focussedEvent
        try await appeared.fulfill()
        list.focussedEvent = viewModel.context.viewState.timelineState.focussedEvent
        try await early.fulfill()
        #expect(table.contentOffset.y > 0)
        
        window.rootViewController = UIViewController()
        #expect(list.view.window == nil)
        let behind = deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { !$0.witlyHasNewBelow }
        list.scrollViewWillBeginDragging(table)
        table.contentOffset.y = -1
        list.scrollViewDidScroll(table)
        list.scrollViewDidEndDragging(table, willDecelerate: false)
        try await behind.fulfill()
        
        let seen = deferFulfillment(viewModel.context.$viewState) { !$0.witlyHasNewBelow }
        window.rootViewController = list
        window.layoutIfNeeded()
        try await seen.fulfill()
        withExtendedLifetime(window) { }
    }
    
    // MARK: - Helpers
    
    private static func items(_ numbers: Range<Int>) -> [TimelineItemProxy] {
        numbers.map { WitlyMadeUp.text("Song \($0)", id: "$\($0)", from: WitlyMadeUp.priyaOnWhatsApp) }
    }
    
    /// What was there when the chat opened is taken over on the next turn.
    private func liveItemsHaveCome(to viewModel: TimelineViewModel) async throws {
        try await deferFailure(viewModel.context.$viewState, timeout: .milliseconds(200)) { $0.witlyHasNewBelow }.fulfill()
    }
    
    private func makeViewModel(opensAt number: Int?, unreadCount: UInt = 0, appState: UIApplication.State = .active) -> TimelineViewModel {
        let roomProxy = JoinedRoomProxyMock(.init(name: ""))
        (roomProxy.infoPublisher.value as? RoomInfoProxyMock)?.unreadMessagesCount = unreadCount
        let provider = TimelineItemProviderMock()
        provider.kind = .live
        provider.itemProxies = live.value.0
        provider.paginationState = Self.atEnd
        provider.updatePublisher = live.eraseToAnyPublisher()
        roomProxy.timeline = TimelineProxyMock(.init(timelineItemProvider: provider))
        
        let rows = (0..<40).map { number in
            TextRoomTimelineItem(id: .event(uniqueID: .init("\(number)"), eventOrTransactionID: .eventID("$\(number)")), timestamp: .mock, isOutgoing: false,
                                 isEditable: false, canBeRepliedTo: true, sender: .init(id: WitlyMadeUp.priyaOnWhatsApp.id), content: .init(body: "Song \(number)"))
        }
        let userSession = UserSessionMock(.init())
        return TimelineViewModel(roomProxy: roomProxy,
                                 focussedEventID: number.map { "$\($0)" },
                                 timelineController: TimelineControllerMock(.init(timelineItems: rows)),
                                 userSession: userSession,
                                 mediaPlayerProvider: MediaPlayerProviderMock(),
                                 userIndicatorController: UserIndicatorControllerMock(),
                                 appMediator: AppMediatorMock(.init(appState: appState)),
                                 analyticsService: AnalyticsServiceMock(.init()),
                                 emojiProvider: EmojiProvider(userSettings: .mock()),
                                 linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                 timelineControllerFactory: TimelineControllerFactoryMock(.init()))
    }
    
    private func makeList(_ viewModel: TimelineViewModel) -> TimelineTableViewController {
        TimelineTableViewController(coordinator: .init(viewModelContext: viewModel.context),
                                    isScrolledToBottom: .constant(true),
                                    isReadMarkerVisible: .constant(false),
                                    hasNewMessagesAtBottom: .constant(false),
                                    floatingDate: .constant(nil),
                                    scrollToBottomPublisher: .init(),
                                    scrollToFirstItemForDatePublisher: .init(),
                                    scrollToReadMarkerPublisher: .init(),
                                    witlyPageLoadedPublisher: .init())
    }
}

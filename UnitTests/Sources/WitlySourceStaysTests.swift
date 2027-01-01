//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import SwiftUI
import Testing

/// A chat that opens at a message stays there until the user scrolls. `WitlySourceStaysUITests` does it with a finger.
@MainActor
struct WitlySourceStaysTests {
    private let sourceID = "$34"
    private let timelineController: TimelineControllerMock
    private let viewModel: TimelineViewModel
    private let list: TimelineTableViewController
    private let table: UITableView
    private let window: UIWindow
    private let asked = PassthroughSubject<Void, Never>()
    private let wentLive = PassthroughSubject<Void, Never>()
    
    init() throws {
        let items = (0..<40).map { number in
            TextRoomTimelineItem(id: .event(uniqueID: .init("\(number)"), eventOrTransactionID: .eventID("$\(number)")), timestamp: .mock, isOutgoing: false,
                                 isEditable: false, canBeRepliedTo: true, sender: .init(id: "@priya:example.com"), content: .init(body: "Song \(number)"))
        }
        timelineController = TimelineControllerMock(.init(timelineItems: items))
        timelineController.paginateForwardsRequestSizeClosure = { [asked] _ in
            asked.send(())
            return .success(())
        }
        timelineController.focusLiveClosure = { [wentLive] in wentLive.send(()) }
        let userSession = UserSessionMock(.init())
        viewModel = TimelineViewModel(roomProxy: JoinedRoomProxyMock(.init(name: "")),
                                      focussedEventID: "$34",
                                      timelineController: timelineController,
                                      userSession: userSession,
                                      mediaPlayerProvider: MediaPlayerProviderMock(),
                                      userIndicatorController: UserIndicatorControllerMock(),
                                      appMediator: AppMediatorMock(.init()),
                                      analyticsService: AnalyticsServiceMock(.init()),
                                      emojiProvider: EmojiProvider(userSettings: .mock()),
                                      linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                      timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        list = TimelineTableViewController(coordinator: .init(viewModelContext: viewModel.context),
                                           isScrolledToBottom: .constant(true),
                                           isReadMarkerVisible: .constant(false),
                                           hasNewMessagesAtBottom: .constant(false),
                                           floatingDate: .constant(nil),
                                           scrollToBottomPublisher: .init(),
                                           scrollToFirstItemForDatePublisher: .init(),
                                           scrollToReadMarkerPublisher: .init(),
                                           witlyPageLoadedPublisher: .init())
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.rootViewController = list
        window.isHidden = false
        window.layoutIfNeeded()
        table = try #require(list.view.subviews.compactMap { $0 as? UITableView }.first)
    }
    
    @Test("At the message that it opened at, a chat asks for nothing newer until the user scrolls")
    func opening() async throws {
        let early = deferFailure(asked, timeout: .milliseconds(500)) { true }
        try await openAtSource(forward: .idle)
        try await early.fulfill()
        #expect(table.contentOffset.y > 0)
        #expect(table.contentOffset.y < table.visibleSize.height, "So near the newest that it would ask")
        
        let later = deferFulfillment(asked) { true }
        list.scrollViewWillBeginDragging(table)
        list.scrollViewDidScroll(table)
        list.scrollViewDidEndDragging(table, willDecelerate: false)
        try await later.fulfill()
    }
    
    @Test("A list that is loaded anew is at the message again, and at its newest one after the user has scrolled",
          arguments: [(false, true), (true, false)])
    func loadedAnew(hasScrolled: Bool, isAtSource: Bool) async throws {
        try await openAtSource(forward: .idle)
        let distance = try distanceToSource()
        let rows = list.timelineItemsDictionary
        if hasScrolled {
            list.scrollViewWillBeginDragging(table)
            list.scrollViewDidEndDragging(table, willDecelerate: false)
        }
        
        list.timelineItemsDictionary = [:]
        table.layoutIfNeeded()
        list.timelineItemsDictionary = rows
        table.layoutIfNeeded()
        
        #expect(try (abs(distanceToSource() - distance) < 2) == isAtSource)
    }
    
    @Test("Once all newer messages are there, the chat goes live from its newest message and from nowhere else")
    func endReached() async throws {
        try await openAtSource(forward: .endReached)
        let early = deferFailure(wentLive, timeout: .milliseconds(500)) { true }
        list.scrollViewWillBeginDragging(table)
        list.scrollViewDidScroll(table)
        list.scrollViewDidEndDragging(table, willDecelerate: false)
        try await early.fulfill()
        
        let later = deferFulfillment(wentLive) { true }
        table.contentOffset.y = -1
        try await later.fulfill()
    }
    
    @Test("The end of the newer messages alone doesn't take a chat to the live timeline")
    func lastPage() async throws {
        let isAtEnd = deferFulfillment(viewModel.context.$viewState) { $0.timelineState.paginationState.forward == .endReached && !$0.timelineState.isLive }
        timelineController.callbacks.send(.isLive(false))
        timelineController.callbacks.send(.paginationState(.init(backward: .endReached, forward: .endReached)))
        try await isAtEnd.fulfill()
        
        let early = deferFailure(wentLive, timeout: .milliseconds(300)) { true }
        viewModel.context.send(viewAction: .paginateForwards)
        try await early.fulfill()
        #expect(timelineController.paginateForwardsRequestSizeCallsCount == 1)
    }
    
    // MARK: - Helpers
    
    /// As `TimelineViewRepresentable.Coordinator` does it, in its order.
    private func openAtSource(forward: PaginationState) async throws {
        let appeared = deferFulfillment(viewModel.context.$viewState) { $0.timelineState.focussedEvent?.appearance == .hasAppeared }
        list.timelineItemsDictionary = viewModel.context.viewState.timelineState.itemsDictionary
        list.paginationState = .init(backward: .endReached, forward: forward)
        list.isLive = false
        list.focussedEvent = .init(eventID: sourceID, appearance: .immediate)
        try await appeared.fulfill()
        list.focussedEvent = viewModel.context.viewState.timelineState.focussedEvent
        table.layoutIfNeeded()
    }
    
    /// From the lower edge of the chat, as the list is upside down.
    private func distanceToSource() throws -> CGFloat {
        let rows = try #require(table.dataSource as? UITableViewDiffableDataSource<TimelineTableViewController.TimelineSection, TimelineItemIdentifier.UniqueID>)
        return try table.rectForRow(at: #require(rows.indexPath(for: .init("34")))).minY - table.contentOffset.y
    }
}

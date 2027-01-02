//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import MatrixRustSDK
import OrderedCollections
import SwiftUI
import Testing

/// A chat that opens at a message stays there until the user scrolls. `WitlySourceStaysUITests` does it with a finger.
@MainActor
struct WitlySourceStaysTests {
    enum Jump: CaseIterable {
        /// A source, search result or link in a chat that isn't open.
        case opening
        case quotedMessage
        /// A pin, or a search result or link in the open chat.
        case loadedMessage, messageThatIsNotLoaded
    }
    
    private final class ShownDate {
        var date: Date?
    }
    
    private static let source = 20
    /// Taller than the page.
    private static let longOne = 10
    private let timelineController: TimelineControllerMock
    private let viewModel: TimelineViewModel
    private let coordinator: TimelineViewRepresentable.Coordinator
    private let list: TimelineTableViewController
    private let table: UITableView
    private let window: UIWindow
    private let asked = PassthroughSubject<Void, Never>()
    private let wentLive = PassthroughSubject<Void, Never>()
    private let toLine = PassthroughSubject<TimelineItemIdentifier.UniqueID, Never>()
    private let shownDate = ShownDate()
    
    init() throws {
        timelineController = TimelineControllerMock(.init(timelineItems: Self.songs(0..<40)))
        timelineController.paginateForwardsRequestSizeClosure = { [asked] _ in
            asked.send(())
            return .success(())
        }
        timelineController.focusLiveClosure = { [wentLive] in wentLive.send(()) }
        let userSession = UserSessionMock(.init())
        viewModel = TimelineViewModel(roomProxy: JoinedRoomProxyMock(.init(name: "")),
                                      focussedEventID: "$\(Self.source)",
                                      timelineController: timelineController,
                                      userSession: userSession,
                                      mediaPlayerProvider: MediaPlayerProviderMock(),
                                      userIndicatorController: UserIndicatorControllerMock(),
                                      appMediator: AppMediatorMock(.init()),
                                      analyticsService: AnalyticsServiceMock(.init()),
                                      emojiProvider: EmojiProvider(userSettings: .mock()),
                                      linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                      timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        coordinator = .init(viewModelContext: viewModel.context)
        list = TimelineTableViewController(coordinator: coordinator,
                                           isScrolledToBottom: .constant(true),
                                           isReadMarkerVisible: .constant(false),
                                           hasNewMessagesAtBottom: .constant(false),
                                           floatingDate: .init(get: { [shownDate] in shownDate.date }, set: { [shownDate] in shownDate.date = $0 }),
                                           scrollToBottomPublisher: .init(),
                                           scrollToFirstItemForDatePublisher: .init(),
                                           scrollToReadMarkerPublisher: toLine,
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
          arguments: [(false, false, true), (false, true, false), (true, false, true), (true, true, false)])
    func loadedAnew(isLive: Bool, hasScrolled: Bool, isAtSource: Bool) async throws {
        try await openAtSource(isLive: isLive, forward: .idle)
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
    
    @Test("The message is near the middle, and one among the newest is still above the arrow", arguments: [20, 36, 38, 39])
    func clearOfArrow(number: Int) async throws {
        try await openAtSource(number, forward: .endReached)
        let (below, height) = try (distanceToSource(number), heightOfSource(number))
        let middle = (table.bounds.height - height) / 2
        #expect(below >= list.witlyArrowSpace - 2)
        #expect(below + height <= table.bounds.height)
        #expect(below <= middle + 2)
        if number == Self.source {
            #expect(below >= middle - 2)
        }
    }
    
    @Test("A message taller than the page starts at its top")
    func tallMessage() async throws {
        try await openAtSource(Self.longOne, forward: .idle)
        let (below, height) = try (distanceToSource(Self.longOne), heightOfSource(Self.longOne))
        #expect(height > table.bounds.height)
        #expect(abs(below + height - table.bounds.height) < 2)
    }
    
    /// This passes without the repair too. The fault shows in the UI test
    /// `WitlySourceStaysUITests.testAChatStaysAtTheMessageItOpenedAtWithTheLargestText`.
    @Test("At the largest text the message is in its place too")
    func largestText() async throws {
        list.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        try await openAtSource(forward: .idle)
        try await Task.sleep(for: .milliseconds(300))
        #expect(try heightOfSource() > 60, "The text isn't large")
        try checkIsInTheMiddle()
    }
    
    @Test("When the rows get taller after the chat has opened, the message stays in its place")
    func tallerRows() async throws {
        try await openAtSource(forward: .idle)
        let height = try heightOfSource()
        list.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        try await Task.sleep(for: .milliseconds(500))
        #expect(try heightOfSource() > height)
        try checkIsInTheMiddle()
    }
    
    @Test("But not once the user has scrolled")
    func tallerRowsAfterScrolling() async throws {
        try await openAtSource(forward: .idle)
        list.scrollViewWillBeginDragging(table)
        table.contentOffset.y = -1
        table.layoutIfNeeded()
        list.scrollViewDidEndDragging(table, willDecelerate: false)
        try await Task.sleep(for: .milliseconds(200))
        list.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        try await Task.sleep(for: .milliseconds(500))
        #expect(table.contentOffset.y <= 0)
    }
    
    @Test("Under a finger that rests on the list nothing moves, and the message is in its place again once it is gone")
    func restingFinger() async throws {
        try await openAtSource(forward: .idle)
        try await Task.sleep(for: .milliseconds(200))
        var isTouched = true
        list.witlyIsTouched = { isTouched }
        list.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        try await Task.sleep(for: .milliseconds(500))
        let (below, height) = try (distanceToSource(), heightOfSource())
        #expect(abs(below - (table.bounds.height - height) / 2) > 2, "The list moved under the finger")
        
        isTouched = false
        try await Task.sleep(for: .milliseconds(500))
        try checkIsInTheMiddle()
    }
    
    @Test("After a jump to the message that the chat is at already, it still stays in its place")
    func jumpWithoutWay() async throws {
        try await openAtSource(isLive: true, forward: .endReached)
        try await Task.sleep(for: .milliseconds(200))
        list.focussedEvent = .init(eventID: "$\(Self.source)", appearance: .animated)
        try await Task.sleep(for: .milliseconds(50))
        list.focussedEvent = .init(eventID: "$\(Self.source)", appearance: .hasAppeared)
        try await Task.sleep(for: .milliseconds(800))
        list.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        try await Task.sleep(for: .milliseconds(500))
        try checkIsInTheMiddle()
    }
    
    @Test("The message is in its place in the turn in which the rows come in, so the newest ones aren't seen first", arguments: [false, true])
    func placedAtOnce(hasRowsFirst: Bool) throws {
        list.isLive = false
        if hasRowsFirst {
            list.timelineItemsDictionary = viewModel.context.viewState.timelineState.itemsDictionary
            list.focussedEvent = .init(eventID: "$\(Self.source)", appearance: .immediate)
        } else {
            list.focussedEvent = .init(eventID: "$\(Self.source)", appearance: .immediate)
            list.timelineItemsDictionary = viewModel.context.viewState.timelineState.itemsDictionary
        }
        try checkIsInTheMiddle()
    }
    
    @Test("With the accessibility text sizes a jump shows no date, and the first scroll after it does. With the others both do",
          arguments: Jump.allCases, [UIContentSizeCategory.large, .accessibilityMedium, .accessibilityExtraExtraExtraLarge])
    func dateOfJump(jump: Jump, textSize: UIContentSizeCategory) async throws {
        list.traitOverrides.preferredContentSizeCategory = textSize
        // As SwiftUI does it, one turn after each change.
        let updates = viewModel.context.$viewState
            .receive(on: DispatchQueue.main)
            .sink { [coordinator, list] _ in coordinator.update(tableViewController: list) }
        defer { updates.cancel() }
        try await Task.sleep(for: .milliseconds(800))
        
        if jump != .opening {
            try await scroll()
            try #require(shownDate.date != nil)
            try await go(jump)
            try await Task.sleep(for: .milliseconds(800))
        }
        #expect(viewModel.context.viewState.timelineState.focussedEvent?.appearance == .hasAppeared)
        #expect(table.contentOffset.y > 30, "At the end there is never a date")
        #expect((shownDate.date == nil) == textSize.isAccessibilityCategory)
        
        try await scroll()
        #expect(shownDate.date != nil)
    }
    
    @Test("The arrow up puts the line for new messages at the top, with the first of them below, and keeps it there when heights change",
          arguments: [20, 11, 10], [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
    func lineForNewMessages(firstNew: Int, textSize: UIContentSizeCategory) async throws {
        list.traitOverrides.preferredContentSizeCategory = textSize
        list.timelineItemsDictionary = Self.rows(newFrom: firstNew)
        list.isLive = true
        table.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        #expect(table.contentOffset.y <= 0)
        
        toLine.send(.init("new"))
        try await waitForRest()
        try checkStartsWithLine(firstNew: firstNew)
        
        list.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
        try await waitForRest()
        try checkStartsWithLine(firstNew: firstNew)
    }
    
    @Test("So it does when the line isn't loaded yet", arguments: [20, 10], [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
    func lineThatIsNotLoaded(firstNew: Int, textSize: UIContentSizeCategory) async throws {
        list.traitOverrides.preferredContentSizeCategory = textSize
        list.isLive = false
        list.focussedEvent = .init(eventID: "$\(firstNew - 1)", appearance: .immediate, witlyGoesToLine: true)
        list.timelineItemsDictionary = Self.rows(newFrom: firstNew)
        try await Task.sleep(for: .milliseconds(200))
        list.focussedEvent = .init(eventID: "$\(firstNew - 1)", appearance: .hasAppeared, witlyGoesToLine: true)
        try await Task.sleep(for: .milliseconds(300))
        try checkStartsWithLine(firstNew: firstNew)
    }
    
    @Test("It gets there with one movement, however far off the first guess of the heights was", arguments: [20, 11, 10])
    func lineAfterOneMovement(firstNew: Int) async throws {
        list.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        list.timelineItemsDictionary = Self.rows(newFrom: firstNew)
        list.isLive = true
        table.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        
        toLine.send(.init("new"))
        try await Task.sleep(for: .milliseconds(50))
        // As if the movement was over by now.
        list.scrollViewDidEndScrollingAnimation(table)
        try checkStartsWithLine(firstNew: firstNew)
    }
    
    /// That VoiceOver then goes there takes a look by hand.
    @Test("With VoiceOver the line is there at once, and the cursor goes to the first new message, not to the day or the line before it",
          arguments: [false, true], [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
    func cursorAfterLine(isLoaded: Bool, textSize: UIContentSizeCategory) async throws {
        var taken = [String]()
        var hasArrow = [Bool]()
        list.witlyMayHold = { false }
        standWithVoiceOver { taken.contains($0) }
        list.witlyVoiceOverCursor.onTaken = { [context = viewModel.context] in
            taken.append($0)
            hasArrow.append(context.viewState.witlyShowsArrowUp)
        }
        viewModel.context.witlyKeepsArrow = true
        list.traitOverrides.preferredContentSizeCategory = textSize
        list.isLive = isLoaded
        if isLoaded {
            list.timelineItemsDictionary = Self.rows(newFrom: 20, hasDay: true)
            table.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(200))
            toLine.send(.init("new"))
        } else {
            list.focussedEvent = .init(eventID: "$19", appearance: .immediate, witlyGoesToLine: true)
            list.timelineItemsDictionary = Self.rows(newFrom: 20, hasDay: true)
        }
        try await Task.sleep(for: .milliseconds(600))
        
        #expect(taken == ["$20"])
        // If it goes with the cursor on it, VoiceOver takes the list to its newest messages.
        #expect(hasArrow == [true])
        #expect(!viewModel.context.viewState.witlyShowsArrowUp)
        #expect(try abs(frameOfRow("new").maxY - table.contentOffset.y - table.bounds.height) < 2)
        #expect(try frameOfSource(20).minY >= table.contentOffset.y)
        
        // What VoiceOver scrolls afterwards stays as it is.
        table.contentOffset.y += 100
        let offset = table.contentOffset.y
        list.scrollViewDidEndScrollingAnimation(table)
        #expect(table.contentOffset.y == offset)
    }
    
    /// As with VoiceOver and Switch Control, which a test can't switch on.
    @Test("It does too when the list may hold nothing", arguments: [20, 11, 10], [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
    func lineWithoutHold(firstNew: Int, textSize: UIContentSizeCategory) async throws {
        list.witlyMayHold = { false }
        list.traitOverrides.preferredContentSizeCategory = textSize
        list.timelineItemsDictionary = Self.rows(newFrom: firstNew)
        list.isLive = true
        table.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        
        toLine.send(.init("new"))
        try await Task.sleep(for: .milliseconds(1000))
        try checkStartsWithLine(firstNew: firstNew)
        
        // From then on the list is left alone.
        table.contentOffset.y += 100
        let offset = table.contentOffset.y
        try await Task.sleep(for: .milliseconds(300))
        #expect(table.contentOffset.y == offset)
    }
    
    @Test("Pinned messages and the bar for a shared live location don't cover the line", arguments: [(true, false), (false, true), (true, true)])
    func lineBelowBanners(hasPins: Bool, sharesLocation: Bool) async throws {
        // Until the chat has heard of its room, which has no pins.
        try await Task.sleep(for: .milliseconds(200))
        viewModel.state.pinnedEventIDs = hasPins ? ["$1"] : []
        viewModel.context.witlyLocationBarHeight = sharesLocation ? 66 : 0
        list.timelineItemsDictionary = Self.rows(newFrom: Self.source)
        list.isLive = true
        table.layoutIfNeeded()
        toLine.send(.init("new"))
        try await Task.sleep(for: .milliseconds(1000))
        #expect(list.witlyBannerSpace > (hasPins ? 60 : 0) + (sharesLocation ? 60 : 0))
        try checkStartsWithLine(firstNew: Self.source)
    }
    
    @Test("With only a few new messages the list stays at its end, with the line in sight")
    func lineNearTheEnd() async throws {
        list.timelineItemsDictionary = Self.rows(newFrom: 38)
        list.isLive = true
        table.layoutIfNeeded()
        toLine.send(.init("new"))
        try await Task.sleep(for: .milliseconds(1000))
        #expect(table.contentOffset.y <= 0)
        #expect(try frameOfRow("new").maxY < table.contentOffset.y + table.bounds.height)
    }
    
    @Test("A later jump to the message before the line puts it in the middle, as any other")
    func jumpAfterLine() async throws {
        list.timelineItemsDictionary = Self.rows(newFrom: Self.source + 1)
        list.isLive = true
        table.layoutIfNeeded()
        toLine.send(.init("new"))
        try await Task.sleep(for: .milliseconds(1000))
        list.focussedEvent = .init(eventID: "$\(Self.source)", appearance: .immediate)
        try await Task.sleep(for: .milliseconds(200))
        try checkIsInTheMiddle()
    }
    
    /// That VoiceOver then goes there takes a look by hand, as a test can't switch it on.
    @Test("With VoiceOver the row of the message takes the cursor, and only once", arguments: Jump.allCases)
    func cursorAfterJump(jump: Jump) async throws {
        var taken = [String]()
        list.witlyVoiceOverCursor.onTaken = { taken.append($0) }
        standWithVoiceOver { taken.contains($0) }
        let updates = viewModel.context.$viewState
            .receive(on: DispatchQueue.main)
            .sink { [coordinator, list] _ in coordinator.update(tableViewController: list) }
        defer { updates.cancel() }
        try await Task.sleep(for: .milliseconds(800))
        #expect(taken == ["$\(Self.source)"])
        
        if jump != .opening {
            taken = []
            try await go(jump)
            try await Task.sleep(for: .milliseconds(1000))
            #expect(taken == [jump == .messageThatIsNotLoaded ? "$75" : "$15"])
        }
        #expect(list.witlyVoiceOverCursor.request == nil)
    }
    
    /// VoiceOver puts the cursor on "Back" once a page has come in, whatever was asked for before.
    @Test("A row is asked only once the page is there, nothing is over it, and VoiceOver has found its first place on it")
    func cursorAfterFirstPlace() async throws {
        var taken = [String]()
        var isClear = false
        list.witlyVoiceOverCursor.onTaken = { taken.append($0) }
        standWithVoiceOver { taken.contains($0) }
        list.witlyVoiceOverCursor.timeForFirstPlace = .seconds(60)
        list.witlyVoiceOverCursor.isPageClear = { isClear }
        try await openAtSource(forward: .idle)
        // In the sheet that is over the page.
        NotificationCenter.default.post(name: UIAccessibility.elementFocusedNotification, object: nil,
                                        userInfo: [UIAccessibility.focusedElementUserInfoKey: table])
        try await Task.sleep(for: .milliseconds(900))
        #expect(taken.isEmpty)
        
        isClear = true
        try await Task.sleep(for: .milliseconds(900))
        #expect(taken.isEmpty)
        
        NotificationCenter.default.post(name: UIAccessibility.elementFocusedNotification, object: nil,
                                        userInfo: [UIAccessibility.focusedElementUserInfoKey: table])
        try await Task.sleep(for: .milliseconds(200))
        #expect(taken.isEmpty)
        try await Task.sleep(for: .milliseconds(800))
        #expect(taken == ["$\(Self.source)"])
    }
    
    @Test("If the cursor doesn't come, the row is asked once more and then no longer")
    func cursorThatDoesNotCome() async throws {
        var taken = [String]()
        list.witlyVoiceOverCursor.onTaken = { taken.append($0) }
        standWithVoiceOver { _ in false }
        try await openAtSource(forward: .idle)
        try await Task.sleep(for: .milliseconds(800))
        #expect(taken.count == 1)
        try await Task.sleep(for: .milliseconds(4000))
        #expect(taken == ["$\(Self.source)", "$\(Self.source)"])
    }
    
    @Test("A page that goes takes its wish for the cursor along")
    func cursorOfPageThatGoes() async throws {
        var taken = [String]()
        list.witlyVoiceOverCursor.onTaken = { taken.append($0) }
        standWithVoiceOver { taken.contains($0) }
        list.witlyVoiceOverCursor.isPageClear = { false }
        try await openAtSource(forward: .idle)
        try await Task.sleep(for: .milliseconds(200))
        list.witlyVoiceOverCursor.pageGoes()
        list.witlyVoiceOverCursor.isPageClear = { true }
        list.witlyVoiceOverCursor.pageCame()
        try await Task.sleep(for: .milliseconds(400))
        #expect(taken.isEmpty)
    }
    
    @Test("Without VoiceOver no row is asked to take the cursor")
    func noCursorWithoutVoiceOver() async throws {
        var taken = [String]()
        list.witlyVoiceOverCursor.onTaken = { taken.append($0) }
        list.witlyHasVoiceOver = { false }
        try await openAtSource(forward: .idle)
        try await Task.sleep(for: .milliseconds(300))
        #expect(taken.isEmpty)
        #expect(list.witlyVoiceOverCursor.request == nil)
    }
    
    @Test("A row that isn't a bubble takes the cursor too, also a second time", arguments: [0, 1, 2, 3])
    func cursorOnOtherRows(kind: Int) async throws {
        let id = TimelineItemIdentifier.event(uniqueID: .init("row"), eventOrTransactionID: .eventID("$row"))
        let sender = TimelineItemSender(id: "@priya:example.com")
        let state = StateRoomTimelineItem(id: id, body: "Priya joined", timestamp: .mock, isOutgoing: false, isEditable: false, canBeRepliedTo: false, sender: sender)
        let item: RoomTimelineItemProtocol = switch kind {
        case 0: state
        case 1: CollapsibleTimelineItem(items: [state])
        case 2: CallInviteRoomTimelineItem(id: id, timestamp: .mock, isEditable: false, canBeRepliedTo: false, sender: sender)
        default: CallNotificationRoomTimelineItem(id: id, timestamp: .mock, sender: sender, isDM: true, isVoiceCall: true,
                                                  callState: .tombstoned(isDeclinedByMe: false, isDeclined: false))
        }
        var taken = [String]()
        var wanted = 0
        list.witlyVoiceOverCursor.onTaken = { taken.append($0) }
        standWithVoiceOver { _ in taken.count == wanted }
        list.timelineItemsDictionary = [id.uniqueID: .init(item: item, groupStyle: .single)]
        table.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        
        for count in 1...2 {
            wanted = count
            list.witlyVoiceOverCursor.move(to: "$row")
            try await Task.sleep(for: .milliseconds(200))
            #expect(taken.count == count)
        }
    }
    
    @Test("With the keyboard open the message is still above the arrow")
    func lessRoom() async throws {
        try await openAtSource(forward: .idle)
        list.view.frame.size.height /= 2
        list.view.layoutIfNeeded()
        let (below, height) = try (distanceToSource(), heightOfSource())
        #expect(table.bounds.height == list.view.bounds.height)
        #expect(below >= list.witlyArrowSpace - 2)
        #expect(below + height <= table.bounds.height)
    }
    
    @Test("A live chat at its end shows new messages, and stays at the newest when the keyboard opens")
    func newMessages() async throws {
        try await openAtSource(39, isLive: true, forward: .endReached)
        #expect(table.contentOffset.y <= 0)
        for number in 40..<50 {
            let item = TextRoomTimelineItem(id: .event(uniqueID: .init("\(number)"), eventOrTransactionID: .eventID("$\(number)")), timestamp: .mock,
                                            isOutgoing: false, isEditable: false, canBeRepliedTo: true, sender: .init(id: "@priya:example.com"),
                                            content: .init(body: "Song \(number)"))
            list.timelineItemsDictionary[item.id.uniqueID] = .init(item: item, groupStyle: .single)
        }
        table.layoutIfNeeded()
        #expect(table.contentOffset.y <= 0)
        
        list.view.frame.size.height /= 2
        list.view.layoutIfNeeded()
        #expect(table.bounds.height == list.view.bounds.height)
        #expect(table.contentOffset.y <= 0)
    }
    
    // MARK: - Helpers
    
    private static func songs(_ numbers: Range<Int>) -> [TextRoomTimelineItem] {
        numbers.map { number in
            TextRoomTimelineItem(id: .event(uniqueID: .init("\(number)"), eventOrTransactionID: .eventID("$\(number)")), timestamp: .mock, isOutgoing: false,
                                 isEditable: false, canBeRepliedTo: true, sender: .init(id: "@priya:example.com"),
                                 content: .init(body: number == longOne ? Array(repeating: "Song", count: 100).joined(separator: "\n") : "Song \(number)"))
        }
    }
    
    private static func rows(newFrom firstNew: Int, hasDay: Bool = false) -> OrderedDictionary<TimelineItemIdentifier.UniqueID, RoomTimelineItemViewState> {
        var items: [RoomTimelineItemProtocol] = songs(0..<40)
        if hasDay {
            items.insert(SeparatorRoomTimelineItem(id: .virtual(uniqueID: .init("day")), timestamp: .mock), at: firstNew)
        }
        items.insert(ReadMarkerRoomTimelineItem(id: .virtual(uniqueID: .init("new"))), at: firstNew)
        return .init(uniqueKeysWithValues: items.map { ($0.id.uniqueID, RoomTimelineItemViewState(item: $0, groupStyle: .single)) })
    }
    
    /// The first new message is right below the line, and all of it is in sight if it fits.
    private func checkStartsWithLine(firstNew: Int) throws {
        let (line, message) = try (frameOfRow("new"), frameOfSource(firstNew))
        let top = table.contentOffset.y + table.bounds.height - list.witlyBannerSpace
        #expect(abs(line.maxY - top) < 2, "The line isn't at the top")
        #expect(abs(message.maxY - line.minY) < 1)
        #expect(message.minY >= table.contentOffset.y || message.height + line.height > table.bounds.height - list.witlyBannerSpace)
    }
    
    private func go(_ jump: Jump) async throws {
        switch jump {
        case .opening:
            break
        case .quotedMessage:
            viewModel.context.send(viewAction: .focusOnEventID("$15"))
        case .loadedMessage:
            await viewModel.focusOnEvent(eventID: "$15")
        case .messageThatIsNotLoaded:
            timelineController.focusOnEventTimelineSizeClosure = { [timelineController] _, _ in
                timelineController.callbacks.send(.updatedTimelineItems(timelineItems: Self.songs(60..<100), isSwitchingTimelines: true))
                timelineController.callbacks.send(.isLive(false))
                return .success(())
            }
            await viewModel.focusOnEvent(eventID: "$75")
        }
    }
    
    /// A little, with a finger.
    private func scroll() async throws {
        list.scrollViewWillBeginDragging(table)
        table.contentOffset.y -= 20
        list.scrollViewDidEndDragging(table, willDecelerate: false)
        try await Task.sleep(for: .milliseconds(100))
    }
    
    /// Until nothing has changed for half a second. How long the list takes depends on the heights and on how busy the Mac is.
    private func waitForRest() async throws {
        var last = (offset: table.contentOffset.y, height: table.contentSize.height)
        var quiet = 0
        for _ in 0..<200 where quiet < 10 {
            try await Task.sleep(for: .milliseconds(50))
            let now = (offset: table.contentOffset.y, height: table.contentSize.height)
            quiet = now == last ? quiet + 1 : 0
            last = now
        }
        #expect(quiet >= 10, "The list didn't come to rest within ten seconds")
    }
    
    private func checkIsInTheMiddle() throws {
        let (below, height) = try (distanceToSource(), heightOfSource())
        #expect(abs(below - max((table.bounds.height - height) / 2, list.witlyArrowSpace)) < 2)
        #expect(below + height <= table.bounds.height)
    }
    
    /// As on a page that has been there for a while. The cursor comes when the test says so, as there is none.
    private func standWithVoiceOver(isOnMessage: @escaping (String) -> Bool) {
        list.witlyHasVoiceOver = { true }
        let cursor = list.witlyVoiceOverCursor
        cursor.timeForFirstPlace = .zero
        cursor.isPageClear = { true }
        cursor.isOnMessage = { eventID, _ in isOnMessage(eventID) }
        cursor.pageCame()
    }
    
    /// As `TimelineViewRepresentable.Coordinator` does it, in its order.
    private func openAtSource(_ number: Int = source, isLive: Bool = false, forward: PaginationState) async throws {
        let appeared = deferFulfillment(viewModel.context.$viewState) { $0.timelineState.focussedEvent?.appearance == .hasAppeared }
        list.timelineItemsDictionary = viewModel.context.viewState.timelineState.itemsDictionary
        list.paginationState = .init(backward: .endReached, forward: forward)
        list.isLive = isLive
        list.focussedEvent = .init(eventID: "$\(number)", appearance: .immediate)
        try await appeared.fulfill()
        list.focussedEvent = .init(eventID: "$\(number)", appearance: .hasAppeared)
        table.layoutIfNeeded()
    }
    
    /// From the lower edge of the chat, as the list is upside down.
    private func distanceToSource(_ number: Int = source) throws -> CGFloat {
        try frameOfSource(number).minY - table.contentOffset.y
    }
    
    private func heightOfSource(_ number: Int = source) throws -> CGFloat {
        try frameOfSource(number).height
    }
    
    private func frameOfSource(_ number: Int) throws -> CGRect {
        try frameOfRow("\(number)")
    }
    
    private func frameOfRow(_ id: String) throws -> CGRect {
        let rows = try #require(table.dataSource as? UITableViewDiffableDataSource<TimelineTableViewController.TimelineSection, TimelineItemIdentifier.UniqueID>)
        return try table.rectForRow(at: #require(rows.indexPath(for: .init(id))))
    }
}

/// Whatever is sent from a chat that opened at a message takes it to its newest messages, as a text does. With the app's own controller.
@MainActor
struct WitlySendFromSourceTests {
    enum Way: CaseIterable {
        case text, reply, file, voice, voiceReply, sticker, location, poll
    }
    
    private let roomProxy = JoinedRoomProxyMock(.init(name: ""))
    
    @Test("The chat goes live with what was sent", arguments: Way.allCases)
    func goesLive(way: Way) async throws {
        let detached = timeline(.detached, eventID: "$source")
        detached.sendFileUrlFileInfoCaptionRequestHandleReturnValue = .success(())
        detached.sendVoiceMessageUrlAudioInfoWaveformInReplyToEventIDRequestHandleReturnValue = .success(())
        detached.sendStickerReturnValue = .success(())
        detached.sendLocationBodyGeoURIDescriptionZoomLevelAssetTypeReturnValue = .success(())
        roomProxy.timelineFocusedOnEventEventIDNumberOfEventsReturnValue = .success(detached)
        let controller = TimelineController(roomProxy: roomProxy,
                                            timelineProxy: timeline(.live, eventID: "$newest"),
                                            initialFocussedEventID: "$source",
                                            timelineItemFactory: RoomTimelineItemFactory(userID: roomProxy.ownUserID,
                                                                                         attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(),
                                                                                                                                          permalinkBuilder: .mock),
                                                                                         stateEventStringBuilder: RoomStateEventStringBuilder(userID: roomProxy.ownUserID)),
                                            mediaProvider: MediaProviderMock(.init()),
                                            userSettings: .mock())
        let viewModel = makeViewModel(controller, focussedEventID: "$source")
        let opened = deferFulfillment(viewModel.context.$viewState) { !$0.timelineState.isLive && $0.timelineState.hasLoadedItem(with: "$source") }
        try await opened.fulfill()
        
        let live = deferFulfillment(viewModel.context.$viewState) { $0.timelineState.isLive && $0.timelineState.hasLoadedItem(with: "$newest") }
        try await send(way, from: viewModel, controller)
        try await live.fulfill()
        #expect(controller.timelineKind == .live)
        #expect(viewModel.context.viewState.timelineState.focussedEvent == nil)
    }
    
    /// `WitlySendAtOnce` calls it for a creation of Make and for a GIF, and `WitlySendAtOnceTests` checks when.
    @Test("What the chat sends at once takes it to its newest messages")
    func sendAtOnce() async throws {
        let controller = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = try await makeDetachedViewModel(controller)
        let live = deferFulfillment(viewModel.context.$viewState) { $0.timelineState.isLive }
        viewModel.context.send(viewAction: .scrollToBottom)
        try await live.fulfill()
        #expect(controller.focusLiveCallsCount == 1)
    }
    
    @Test("A message that the other app didn't get and that is sent again is a new one, unless that failed", arguments: [(true, 1), (false, 0)])
    func sentAgain(hasWorked: Bool, count: Int) async throws {
        let mark = WitlyUndelivered(what: .message, failedEventID: "$source", reason: nil, isCertain: true, mayRetry: true, app: "WhatsApp")
        var properties = RoomTimelineItemProperties()
        properties.witlyUndelivered = mark
        let item = TextRoomTimelineItem(id: .event(uniqueID: .init("source"), eventOrTransactionID: .eventID("$source")), timestamp: .mock, isOutgoing: true,
                                        isEditable: false, canBeRepliedTo: true, sender: .init(id: roomProxy.ownUserID), content: .init(body: "hi"),
                                        properties: properties)
        let controller = TimelineControllerMock(.init(timelineItems: [item]))
        let viewModel = try await makeDetachedViewModel(controller)
        let tries = PassthroughSubject<Void, Never>()
        viewModel.state.witlyMessageChat = .init(platform: { .unknown }, editCount: { _ in nil }, retry: { _ in nil },
                                                 resend: { _, _, _ in tries.send(())
                                                     return hasWorked
                                                 }, wasSentAgain: { _ in false },
                                                 videoPermission: .init(roomID: roomProxy.id, blockedUsers: { [] }, readNote: { nil }))
        
        let asks = deferFulfillment(viewModel.context.$viewState) { $0.bindings.alertInfo != nil }
        controller.callbacks.send(.witlyReactionFailed(words: "", question: .witlyUndelivered(mark, itemID: item.id)))
        try await asks.fulfill()
        let tried = deferFulfillment(tries) { true }
        let live = hasWorked ? deferFulfillment(viewModel.context.$viewState) { $0.timelineState.isLive } : nil
        let stays = hasWorked ? nil : deferFailure(viewModel.context.$viewState, timeout: .milliseconds(300)) { $0.timelineState.isLive }
        try #require(viewModel.context.viewState.bindings.alertInfo?.verticalButtons?.first).action?()
        try await tried.fulfill()
        try await live?.fulfill()
        try await stays?.fulfill()
        #expect(controller.focusLiveCallsCount == count)
    }
    
    // MARK: - Helpers
    
    private func send(_ way: Way, from viewModel: TimelineViewModel, _ controller: TimelineController) async throws {
        let url = URL(filePath: "/tmp/made-up")
        switch way {
        case .text:
            viewModel.process(composerAction: .sendMessage(plain: "hi", html: nil, mode: .default, intentionalMentions: .empty))
        case .reply:
            viewModel.process(composerAction: .sendMessage(plain: "hi", html: nil,
                                                           mode: .reply(eventID: "$source", replyDetails: .notLoaded(eventID: "$source"), isThread: false),
                                                           intentionalMentions: .empty))
        case .file:
            // As `MediaUploadPreviewScreenViewModel` does for photos, videos, GIFs and files.
            _ = try await controller.sendMedia([.file(fileURL: url, fileInfo: .init(mimetype: "application/pdf", size: 1, thumbnailInfo: nil, thumbnailSource: nil))],
                                               caption: nil, galleryEnabled: false).get()
        case .voice, .voiceReply:
            try await controller.sendVoiceMessage(url: url, audioInfo: .init(duration: 1, size: 1, mimetype: "audio/ogg"), waveform: [],
                                                  inReplyToEventID: way == .voiceReply ? "$source" : nil) { _ in }.get()
        case .sticker:
            try await controller.sendSticker(.init(shortcode: "cat", body: "cat", mediaSource: .init(url: #require(URL(string: "mxc://example.com/cat")), mimeType: nil))).get()
        case .location:
            try await controller.sendLocation(body: "Here", geoURI: .init(latitude: 1, longitude: 2), description: nil, zoomLevel: nil, assetType: nil).get()
        case .poll:
            try await controller.createPoll(question: "Friday?", answers: ["Yes", "No"], maxSelections: 1, pollKind: .disclosed).get()
        }
    }
    
    private func timeline(_ kind: TimelineKind, eventID: String) -> TimelineProxyMock {
        let items = [WitlyMadeUp.text("hi", id: eventID, from: WitlyMadeUp.priyaOnWhatsApp)]
        let state = TimelinePaginationState(backward: .endReached, forward: .endReached)
        let provider = TimelineItemProviderMock()
        provider.kind = kind
        provider.itemProxies = items
        provider.paginationState = state
        provider.updatePublisher = CurrentValueSubject((items, state)).eraseToAnyPublisher()
        return TimelineProxyMock(.init(timelineItemProvider: provider))
    }
    
    private func makeDetachedViewModel(_ controller: TimelineControllerMock) async throws -> TimelineViewModel {
        let viewModel = makeViewModel(controller, focussedEventID: nil)
        let detached = deferFulfillment(viewModel.context.$viewState) { !$0.timelineState.isLive }
        controller.callbacks.send(.isLive(false))
        try await detached.fulfill()
        return viewModel
    }
    
    private func makeViewModel(_ controller: TimelineControllerProtocol, focussedEventID: String?) -> TimelineViewModel {
        let userSession = UserSessionMock(.init())
        return TimelineViewModel(roomProxy: roomProxy,
                                 focussedEventID: focussedEventID,
                                 timelineController: controller,
                                 userSession: userSession,
                                 mediaPlayerProvider: MediaPlayerProviderMock(),
                                 userIndicatorController: UserIndicatorControllerMock(),
                                 appMediator: AppMediatorMock(.init()),
                                 analyticsService: AnalyticsServiceMock(.init()),
                                 emojiProvider: EmojiProvider(userSettings: .mock()),
                                 linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                 timelineControllerFactory: TimelineControllerFactoryMock(.init()))
    }
}

//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Algorithms
import Combine
import Compound
import MatrixRustSDK
import OrderedCollections
import SwiftUI

/// A table view cell that displays a timeline item in a room. The cell is intended
/// to be configured to display a SwiftUI view and not use any UIKit.
class TimelineItemCell: UITableViewCell {
    static let reuseIdentifier = "TimelineItemCell"
    
    var item: RoomTimelineItemViewState?
    
    override func prepareForReuse() {
        item = nil
    }
}

/// A table view cell that displays member typing notifications. The cell is intended
/// to be configured to display a SwiftUI view and not use any UIKit.
class TimelineTypingIndicatorCell: UITableViewCell {
    static let reuseIdentifier = "TimelineTypingIndicatorCell"
}

class TypingMembersObservableObject: ObservableObject {
    @Published var members: [String] = []
    
    init(members: [String]) {
        self.members = members
    }
}

/// A table view controller that displays the timeline of a room.
///
/// This class subclasses `UIViewController` as `UITableViewController` adds some
/// extra keyboard handling magic that wasn't playing well with SwiftUI (as of iOS 16.1).
/// Also this TableViewController uses a **flipped tableview**
class TimelineTableViewController: UIViewController {
    private let coordinator: TimelineViewRepresentable.Coordinator
    private let tableView = UITableView(frame: .zero, style: .plain)
    
    var timelineItemsDictionary = OrderedDictionary<TimelineItemIdentifier.UniqueID, RoomTimelineItemViewState>() {
        didSet {
            guard canApplySnapshot else {
                hasPendingItems = true
                return
            }
            
            applySnapshot()
            
            sendLastVisibleItemReadReceipt()
        }
    }
    
    /// Whether or not it is safe to update the data source with the latest items.
    private var canApplySnapshot: Bool {
        if isLive {
            // Backward pagination jumps if items are inserted whilst actively dragging.
            !isDraggingScrollView
        } else {
            // Forward pagination breaks inertial scrolling when fixing the offset.
            !scrollViewIsScrolling
        }
    }
    
    /// There are pending items in `timelineItemsDictionary` that haven't been applied to the data source.
    private var hasPendingItems = false
    
    /// The scroll view is scrolling either directly with a drag or indirectly with inertia.
    private var scrollViewIsScrolling = false {
        didSet {
            if !scrollViewIsScrolling, hasPendingItems, !isLive {
                hasPendingItems = false
                applySnapshot()
            }
        }
    }
    
    /// The scroll view is being dragged by the user (doesn't include scrolling with inertia)
    private var isDraggingScrollView = false {
        didSet {
            if !isDraggingScrollView, hasPendingItems, isLive {
                hasPendingItems = false
                applySnapshot()
            }
        }
    }
    
    /// Whether or not the current timeline is live or built around an event ID.
    var isLive = true {
        didSet {
            witlyKeepEndClearOfArrow() // WITLY SEAM (stays there)
            // Update isScrolledToBottom when switching back to a live timeline.
            if isLive {
                scrollViewDidScroll(tableView)
            }
        }
    }
    
    /// The state of pagination (in both directions) of the current timeline.
    var paginationState: TimelinePaginationState = .initial {
        didSet {
            // Paginate again if the threshold hasn't been satisfied.
            paginatePublisher.send(())
        }
    }
    
    /// Whether the table view is about to load items from a new timeline or not.
    var isSwitchingTimelines = false
    
    /// The focussed event if navigating to an event permalink within the room.
    var focussedEvent: TimelineState.FocussedEvent? {
        didSet {
            witlyHold(focussedEvent) // WITLY SEAM (stays there)
            guard let focussedEvent, focussedEvent.appearance != .hasAppeared else { return }
            scrollToItem(eventID: focussedEvent.eventID, animated: focussedEvent.appearance == .animated)
        }
    }
    
    /// WITLY SEAM (stays there): the event that was jumped to, until the user scrolls. Until then nothing moves the list away from it.
    private var witlyHeldEventID: String? {
        didSet { witlyUnheldLineEventID = nil }
    }
    
    /// WITLY SEAM (stays there): the message before the line while the list moves to that and may hold nothing. Then it is put in place once, at the end.
    private var witlyUnheldLineEventID: String?
    /// WITLY SEAM (stays there): the list moves to that event with an animation, which nothing may cut short.
    private var witlyIsMovingToEvent = false
    /// WITLY SEAM (stays there): for each jump, so that rows whose heights never settle can't keep the list moving.
    private var witlyCorrectionsLeft = 0
    private var witlyWillLookAgain = false // WITLY SEAM (stays there)
    /// WITLY SEAM (stays there): the last jump went to the line for new messages. The message it goes by is then the one before the line, which
    /// stands right above the page, so the page starts with the line.
    private var witlyGoesToLine = false
    /// WITLY SEAM (stays there): a finger is on the list, also one that hasn't moved. Only tests replace it.
    lazy var witlyIsTouched: () -> Bool = { [tableView] in tableView.isTracking }
    
    var hideTimelineMedia = false {
        didSet {
            guard let snapshot = dataSource?.snapshot() else { return }
            dataSource?.applySnapshotUsingReloadData(snapshot)
        }
    }
    
    /// Used to hold an observable object that the typing indicator can use
    let typingMembers = TypingMembersObservableObject(members: [])
    
    /// Updates the typing members but also updates table view items
    func setTypingMembers(_ members: [String]) {
        DispatchQueue.main.async {
            // Avoid `Publishing changes from within view update` warnings
            self.typingMembers.members = members
        }
    }
    
    @Binding private var isScrolledToBottom: Bool
    @Binding private var isReadMarkerVisible: Bool
    @Binding private var hasNewMessagesAtBottom: Bool
    @Binding private var floatingDate: Date?
    
    /// The unique ID of the read marker (NEW banner) currently in the timeline, if any.
    /// Updated by `TimelineViewRepresentable.updateUIViewController` whenever it changes.
    var readMarkerUniqueID: TimelineItemIdentifier.UniqueID?
    
    /// A work item used to auto-hide the floating date badge after scrolling stops.
    private var floatingDateHideWorkItem: DispatchWorkItem?
    
    private var timelineItemsIDs: [TimelineItemIdentifier.UniqueID] {
        timelineItemsDictionary.keys.elements.reversed()
    }
    
    /// The table's diffable data source.
    private var dataSource: UITableViewDiffableDataSource<TimelineSection, TimelineItemIdentifier.UniqueID>?
    /// The IDs of the pagination indicators, which aren't part of the timeline's content.
    private static let paginationIndicatorIDs: Set<TimelineItemIdentifier.UniqueID> = [PaginationIndicatorRoomTimelineItem(position: .start).id.uniqueID,
                                                                                       PaginationIndicatorRoomTimelineItem(position: .end).id.uniqueID]
    private var cancellables = Set<AnyCancellable>()
    /// WITLY SEAM (background tap): the line for who is typing is empty most of the time, and nothing happens in the others.
    private lazy var witlyBackgroundTap = WitlyChatBackgroundTap(on: tableView) { [weak self] indexPath in
        guard let self, let id = dataSource?.itemIdentifier(for: indexPath) else { return false }
        if id == TimelineItemIdentifier.UniqueID(TimelineTypingIndicatorCell.reuseIdentifier) { return true }
        switch timelineItemsDictionary[id]?.type {
        case .separator, .state, .readMarker, .paginationIndicator: return true
        default: return false
        }
    }
    
    /// A publisher used to throttle back pagination requests.
    ///
    /// Our view actions get wrapped in a `Task` so it is possible that a second call in
    /// quick succession can execute before ``paginationState`` acknowledges that
    /// pagination is in progress.
    private let paginatePublisher = PassthroughSubject<Void, Never>()
    
    /// A value to determine the scroll velocity threshold to detect a change in direction of the scroll view
    private let scrollVelocityThreshold: CGFloat = 50.0
    /// A publisher used to throttle scroll direction changes
    private let scrollDirectionPublisher = PassthroughSubject<ScrollDirection, Never>()
    /// Whether or not the view has been shown on screen yet.
    private var hasAppearedOnce = false
    
    init(coordinator: TimelineViewRepresentable.Coordinator,
         isScrolledToBottom: Binding<Bool>,
         isReadMarkerVisible: Binding<Bool>,
         hasNewMessagesAtBottom: Binding<Bool>,
         floatingDate: Binding<Date?>,
         scrollToBottomPublisher: PassthroughSubject<Void, Never>,
         scrollToFirstItemForDatePublisher: PassthroughSubject<Void, Never>,
         scrollToReadMarkerPublisher: PassthroughSubject<TimelineItemIdentifier.UniqueID, Never>,
         witlyPageLoadedPublisher: PassthroughSubject<Void, Never>) {
        self.coordinator = coordinator
        _isScrolledToBottom = isScrolledToBottom
        _isReadMarkerVisible = isReadMarkerVisible
        _hasNewMessagesAtBottom = hasNewMessagesAtBottom
        _floatingDate = floatingDate
        
        super.init(nibName: nil, bundle: nil)
        
        tableView.register(TimelineItemCell.self, forCellReuseIdentifier: TimelineItemCell.reuseIdentifier)
        tableView.register(TimelineTypingIndicatorCell.self, forCellReuseIdentifier: TimelineTypingIndicatorCell.reuseIdentifier)
        tableView.separatorStyle = .none
        tableView.allowsSelection = false
        tableView.keyboardDismissMode = .onDrag
        // Background is rendered via Witly's theme (color/gradient/pattern) — see applyWitlyRoomBackground().
        tableView.backgroundColor = .clear
        applyWitlyRoomBackground()
        NotificationCenter.default.publisher(for: .witlyThemeDidChange)
            .sink { [weak self] _ in self?.applyWitlyRoomBackground() }
            .store(in: &cancellables)
        
        // The tableview is flipped to display the newest items at the bottom.
        tableView.transform = CGAffineTransform(scaleX: 1, y: -1)
        view.addSubview(tableView)
        
        // Prevents XCUITest from invoking the diffable dataSource's cellProvider
        // for each possible cell, causing layout issues
        tableView.accessibilityElementsHidden = ProcessInfo.shouldDisableTimelineAccessibility
        
        scrollToBottomPublisher
            .sink { [weak self] _ in
                self?.scrollToNewestItem(animated: true)
            }
            .store(in: &cancellables)
        
        scrollToFirstItemForDatePublisher
            .sink { [weak self] _ in
                self?.scrollToFirstItemForCurrentDate()
            }
            .store(in: &cancellables)
        
        scrollToReadMarkerPublisher
            .sink { [weak self] uniqueID in
                self?.scrollToItem(uniqueID: uniqueID, animated: true)
            }
            .store(in: &cancellables)
        
        // WITLY SEAM (hidden rows): a page of only hidden rows changes nothing here, so check whether another one is needed.
        witlyPageLoadedPublisher
            .sink { [weak self] _ in
                self?.paginatePublisher.send(())
            }
            .store(in: &cancellables)
        
        paginatePublisher
            .collect(.byTime(DispatchQueue.main, 0.1))
            .sink { [weak self] _ in
                self?.paginateIfNeeded()
            }
            .store(in: &cancellables)
        
        scrollDirectionPublisher
            .throttle(for: 0.5, scheduler: DispatchQueue.main, latest: true)
            .removeDuplicates()
            .sink { direction in
                coordinator.send(viewAction: .hasScrolled(direction: direction))
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                self?.sendLastVisibleItemReadReceipt()
                self?.witlySayNewestInView() // WITLY SEAM (new below)
            }
            .store(in: &cancellables)
        
        // WITLY SEAM (read once seen): unlocking with the PIN only shows the window again, while the app is active already.
        NotificationCenter.default.publisher(for: UIWindow.didBecomeVisibleNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let self, let window = view.window, notification.object as? UIWindow === window else { return }
                sendLastVisibleItemReadReceipt()
                witlySayNewestInView()
            }
            .store(in: &cancellables)
        
        // WITLY SEAM (stays there): a row has its real height only once it has been in sight, which can be after the list went to the message.
        tableView.publisher(for: \.contentSize)
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.witlyKeepHeldEventInPlace()
                self?.witlySayWhetherAtTop() // WITLY SEAM (older wheel)
            }
            .store(in: &cancellables)
        
        configureDataSource()
        // WITLY SEAM (stays there)
        witlyVoiceOverCursor.isPageClear = { [weak self] in self?.witlyIsPageClear ?? false }
        witlyVoiceOverCursor.isOnMessage = { [weak self] in self?.witlyHasCursor(onMessage: $0, before: $1) ?? false }
        witlyVoiceOverCursor.onEnd = { [weak self] in self?.witlyLetArrowGo() }
        _ = witlyBackgroundTap // WITLY SEAM (background tap)
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not available.")
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        sendLastVisibleItemReadReceipt()
        
        guard !hasAppearedOnce else { return }
        tableView.contentOffset.y = -1
        hasAppearedOnce = true
        paginatePublisher.send()
    }
    
    /// WITLY SEAM (new below): back from another tab or page, with what came in meanwhile.
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        sendLastVisibleItemReadReceipt() // WITLY SEAM (read once seen)
        witlySayNewestInView()
        witlyVoiceOverCursor.pageCame() // WITLY SEAM (stays there)
    }
    
    /// WITLY SEAM (stays there)
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        witlyVoiceOverCursor.pageGoes()
    }
    
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        
        guard tableView.frame.size != view.frame.size else {
            return
        }
        
        tableView.frame = CGRect(origin: .zero, size: view.frame.size)
        // WITLY SEAM (stays there): also when the keyboard takes half of the page, and when the rows were there before the list had a size.
        if let focussedEvent, focussedEvent.appearance == .immediate {
            witlyPlaceAtOnce(eventID: focussedEvent.eventID)
        }
        witlyReturnToHeldEvent()
    }
    
    /// Configures a diffable data source for the timeline's table view.
    private func configureDataSource() {
        dataSource = .init(tableView: tableView) { [weak self] tableView, indexPath, id in
            switch id {
            case TimelineItemIdentifier.UniqueID(TimelineTypingIndicatorCell.reuseIdentifier):
                let cell = tableView.dequeueReusableCell(withIdentifier: TimelineTypingIndicatorCell.reuseIdentifier, for: indexPath)
                guard let self else {
                    return cell
                }
                
                cell.contentConfiguration = UIHostingConfiguration {
                    TypingIndicatorView(typingMembers: self.typingMembers)
                }
                .margins(.vertical, 0)
                .minSize(height: 0)
                .background(Color.clear)
                
                // Flipping the cell can create some issues with cell resizing, so flip the content View
                cell.contentView.transform = CGAffineTransform(scaleX: 1, y: -1)
                cell.accessibilityElements = [cell.contentView] // Ensure VoiceOver reads the content view only
                
                return cell
            default:
                let cell = tableView.dequeueReusableCell(withIdentifier: TimelineItemCell.reuseIdentifier, for: indexPath)
                guard let self, let cell = cell as? TimelineItemCell else { return cell }
                
                let viewState = timelineItemsDictionary[id]
                cell.item = viewState
                guard let viewState else {
                    return cell
                }
                
                cell.contentConfiguration = UIHostingConfiguration { [coordinator, hideTimelineMedia, witlyVoiceOverCursor] in
                    RoomTimelineItemView(viewState: viewState)
                        .id(id)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environmentObject(coordinator.context) // Attempted fix at a crash in TimelineItemContextMenu
                        .environment(\.timelineContext, coordinator.context)
                        .environment(\.shouldAutomaticallyLoadImages, !hideTimelineMedia)
                        .environment(\.witlyVoiceOverCursor, witlyVoiceOverCursor) // WITLY SEAM (stays there)
                }
                .margins(.all, 0) // Margins are handled in the stylers
                .minSize(height: 1)
                .background(Color.clear)
                
                // Flipping the cell can create some issues with cell resizing, so flip the content View
                cell.contentView.transform = CGAffineTransform(scaleX: 1, y: -1)
                return cell
            }
        }
        
        // We only animate when there's a new last message, so its safe
        // to animate from the bottom (which is the top as we're flipped).
        dataSource?.defaultRowAnimation = (UIAccessibility.isReduceMotionEnabled ? .none : .top)
        tableView.delegate = self
        
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(accessibilityReduceMotionDidChange),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification,
                                               object: nil)
    }
    
    @objc private func accessibilityReduceMotionDidChange() {
        dataSource?.defaultRowAnimation = (UIAccessibility.isReduceMotionEnabled ? .none : .top)
    }
    
    /// Updates the table view with the latest items from the ``timelineItems`` array. After
    /// updating the data, the table will be scrolled to the bottom if it was visible otherwise
    /// the scroll position will be updated to maintain the position of the last visible item.
    private func applySnapshot() {
        guard let dataSource else { return }
        
        var snapshot = NSDiffableDataSourceSnapshot<TimelineSection, TimelineItemIdentifier.UniqueID>()
        
        // We don't want to display the typing notification in this timeline
        if coordinator.context.viewState.timelineKind != .pinned {
            snapshot.appendSections([.typingIndicator])
            snapshot.appendItems([TimelineItemIdentifier.UniqueID(TimelineTypingIndicatorCell.reuseIdentifier)])
        }
        snapshot.appendSections([.main])
        snapshot.appendItems(timelineItemsIDs)
        
        let currentSnapshot = dataSource.snapshot()
        
        // We only animate when new items come at the end of a live timeline, ignoring transitions through empty.
        // A timeline that only shows its pagination indicators is still empty, its first items aren't new messages.
        let snapshotMainItemIDs = snapshot.mainItemIdentifiers.trimming { Self.paginationIndicatorIDs.contains($0) }
        let currentMainItemIDs = currentSnapshot.mainItemIdentifiers.trimming { Self.paginationIndicatorIDs.contains($0) }
        let newestItemIDChanged = !snapshotMainItemIDs.isEmpty && !currentMainItemIDs.isEmpty && snapshotMainItemIDs.first != currentMainItemIDs.first
        let animated = isLive && !isSwitchingTimelines && newestItemIDChanged
        
        let layout: Layout? = if !isLive, newestItemIDChanged {
            snapshotLayout()
        } else {
            nil
        }
        
        // WITLY SEAM (stays there): at its end a live list shows new messages as ever, and the jump is over with the first of them.
        // A list that is loaded anew stands there too, but without the message.
        let witlyFollowsNewest = isLive && tableView.contentOffset.y <= 0 && witlyHasHeldEvent(in: currentMainItemIDs)
        if witlyFollowsNewest, newestItemIDChanged, let newest = snapshotMainItemIDs.first, !currentMainItemIDs.contains(newest) {
            witlyHeldEventID = nil
        }
        
        dataSource.apply(snapshot, animatingDifferences: animated)
        
        if let focussedEvent, focussedEvent.appearance != .hasAppeared {
            scrollToItem(eventID: focussedEvent.eventID, animated: focussedEvent.appearance == .animated)
        } else if let layout {
            restoreLayout(layout)
        } else if isSwitchingTimelines {
            scrollToNewestItem(animated: false)
        }
        
        if !witlyFollowsNewest {
            witlyReturnToHeldEvent() // WITLY SEAM (stays there)
        }
        
        if isSwitchingTimelines {
            coordinator.send(viewAction: .hasSwitchedTimeline)
        }
        
        // Re-evaluate after the snapshot has been applied so the new layout is reflected.
        DispatchQueue.main.async { [weak self] in
            self?.updateReadMarkerVisibility()
            self?.witlySayNewestInView() // WITLY SEAM (new below)
            self?.witlySayWhetherAtTop() // WITLY SEAM (older wheel)
            
            // Make sure we paginate with the final timeline geometry
            self?.paginatePublisher.send(())
        }
    }
    
    /// Scrolls to the newest item in the timeline.
    private func scrollToNewestItem(animated: Bool) {
        witlyHeldEventID = nil // WITLY SEAM (stays there)
        guard !timelineItemsIDs.isEmpty else {
            return
        }
        tableView.scrollToRow(at: IndexPath(item: 0, section: 0), at: .top, animated: animated)
        scrollDirectionPublisher.send(.bottom)
    }
    
    /// Scrolls to the oldest item in the timeline.
    private func scrollToOldestItem(animated: Bool) {
        witlyHeldEventID = nil // WITLY SEAM (stays there)
        // The data source can lag behind timelineItemsIDs, so scroll against the table's actual
        // contents to avoid targeting a section or row that doesn't exist yet.
        guard tableView.numberOfSections > 1,
              tableView.numberOfRows(inSection: 1) > 0 else {
            return
        }
        tableView.scrollToRow(at: IndexPath(item: tableView.numberOfRows(inSection: 1) - 1, section: 1), at: .bottom, animated: animated)
        scrollDirectionPublisher.send(.top)
    }
    
    /// Scrolls to the item with the corresponding unique ID. Used to jump to virtual items like
    /// the read marker that have no event ID. Positions the item near the middle of the viewport
    /// so the user can see what's above and below the marker.
    private func scrollToItem(uniqueID: TimelineItemIdentifier.UniqueID, animated: Bool) {
        witlyHeldEventID = nil // WITLY SEAM (stays there)
        DispatchQueue.main.async { [weak self] in
            guard let self, let indexPath = dataSource?.indexPath(for: uniqueID) else { return }
            witlyGoToLine(at: indexPath, animated: animated) // WITLY SEAM (stays there): Element puts the line in the middle.
        }
    }
    
    /// WITLY SEAM (stays there): the line at the top of the page, so that there is as much room as can be for the first new message.
    private func witlyGoToLine(at line: IndexPath, animated: Bool) {
        let older = (line.item + 1..<max(tableView.numberOfRows(inSection: line.section), line.item + 1)).lazy
            .map { IndexPath(item: $0, section: line.section) }
            .first { self.witlyEventID(at: $0) != nil }
        guard let older, let eventID = witlyEventID(at: older) else {
            witlyLetArrowGo()
            tableView.scrollToRow(at: line, at: .bottom, animated: animated)
            return
        }
        witlyGoesToLine = true
        // With VoiceOver there is no way, as the cursor can only go to a row that is there.
        let hasVoiceOver = witlyHasVoiceOver()
        let moves = animated && !hasVoiceOver
        if witlyMayHold() {
            witlyHeldEventID = eventID
            witlyCorrectionsLeft = 30
        } else if moves {
            witlyUnheldLineEventID = eventID
        }
        witlyHideDateOfJump()
        guard moves else {
            witlyPlace(older)
            if hasVoiceOver {
                let id = dataSource?.itemIdentifier(for: older)
                DispatchQueue.main.async { [weak self] in
                    guard let self, let id, let indexPath = dataSource?.indexPath(for: id) else { return }
                    witlyMoveCursor(to: indexPath)
                }
            }
            return
        }
        witlyMove(to: older)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.witlyEndMoveWithoutAnimation()
        }
    }
    
    /// WITLY SEAM (stays there)
    private func witlyEventID(at indexPath: IndexPath) -> String? {
        dataSource?.itemIdentifier(for: indexPath).flatMap { timelineItemsDictionary[$0]?.identifier.eventID }
    }
    
    /// WITLY SEAM (stays there): after a jump to the line that is the first new message. The line is one swipe back from there.
    /// VoiceOver doesn't take a notification with the cell, so the row takes the cursor itself. Without VoiceOver it is as Element does it.
    private func witlyMoveCursor(to indexPath: IndexPath) {
        var target = indexPath
        if witlyGoesToLine {
            let newer = (0..<indexPath.item).reversed().lazy.map { IndexPath(item: $0, section: indexPath.section) }
            target = newer.first { self.witlyEventID(at: $0) != nil } ?? witlyRowInSight(for: indexPath)
        }
        guard let cell = tableView.cellForRow(at: target) else {
            witlyLetArrowGo()
            return
        }
        if witlyHasVoiceOver(), let eventID = witlyEventID(at: target) {
            witlyVoiceOverCursor.move(to: eventID)
        } else {
            UIAccessibility.post(notification: .layoutChanged, argument: cell)
            witlyLetArrowGo()
        }
    }
    
    /// WITLY SEAM (stays there): it was kept for VoiceOver's cursor, which has left it or won't.
    private func witlyLetArrowGo() {
        if coordinator.context.witlyKeepsArrow {
            coordinator.context.witlyKeepsArrow = false
        }
    }
    
    /// WITLY SEAM (stays there)
    private func witlyMove(to indexPath: IndexPath) {
        witlyIsMovingToEvent = true
        tableView.setContentOffset(CGPoint(x: 0, y: witlyOffset(for: indexPath)), animated: true)
    }
    
    /// Scrolls to the item with the corresponding event ID if loaded in the timeline.
    private func scrollToItem(eventID: String, animated: Bool) {
        if !animated {
            witlyPlaceAtOnce(eventID: eventID) // WITLY SEAM (stays there)
        }
        DispatchQueue.main.async { [weak self] in // Fixes #2805
            guard let self else { return }
            witlyHideDateOfJump() // WITLY SEAM (stays there)
            if let kvPair = timelineItemsDictionary.first(where: { $0.value.identifier.eventID == eventID }),
               let indexPath = dataSource?.indexPath(for: kvPair.key) {
                // WITLY SEAM (stays there): Element scrolls to `.top`, the lower edge, where the arrow covers it.
                if animated, witlyGoesToLine {
                    witlyMove(to: indexPath)
                    witlyArrived(at: kvPair.key, animated: true)
                } else if animated {
                    let fits = tableView.rectForRow(at: indexPath).height <= tableView.bounds.height - witlyArrowSpace
                    witlyIsMovingToEvent = true
                    tableView.scrollToRow(at: indexPath, at: fits ? .middle : .bottom, animated: true)
                    witlyArrived(at: kvPair.key, animated: true)
                } else {
                    witlyPlace(indexPath)
                    // Once more when the rows around it have been laid out, before the chat counts as being there. Also with VoiceOver.
                    DispatchQueue.main.async { [weak self] in
                        guard let self, focussedEvent?.eventID == eventID else { return }
                        if !witlyIsTouched(), !tableView.isDragging, witlyHeldEventID == eventID || !witlyMayHold(), let indexPath = dataSource?.indexPath(for: kvPair.key) {
                            witlyPlace(indexPath)
                        }
                        witlyArrived(at: kvPair.key, animated: false)
                    }
                }
            }
        }
    }
    
    /// WITLY SEAM (stays there): Element's own lines, in a function of their own.
    private func witlyArrived(at id: TimelineItemIdentifier.UniqueID, animated: Bool) {
        coordinator.send(viewAction: .scrolledToFocussedItem)
        sendLastVisibleItemReadReceipt() // WITLY SEAM (read once seen): none was sent on the way.
        witlySayNewestInView() // WITLY SEAM (new below): one of the newest messages leaves the list at its end.
        // Ensure VoiceOver focus happens after the scroll animation (if any)
        DispatchQueue.main.asyncAfter(deadline: .now() + (animated ? 0.5 : 0.0)) { [weak self] in
            self?.witlyEndMoveWithoutAnimation()
            if let self, let indexPath = dataSource?.indexPath(for: id) {
                witlyMoveCursor(to: indexPath) // WITLY SEAM (stays there)
            }
        }
    }
    
    /// Re-renders the timeline's background to match the active Witly theme; re-invoked whenever the
    /// theme changes (see the `.witlyThemeDidChange` subscription in `init`).
    private func applyWitlyRoomBackground() {
        tableView.backgroundView = WitlyThemeStore.shared.current.roomBackground
            .makeBackgroundView()
    }
    
    /// Checks whether or not pagination is needed in either direction and requests one if so.
    ///
    /// **Note:** Prefer not to call this directly, instead using ``paginatePublisher`` to throttle requests.
    private func paginateIfNeeded() {
        guard !hasPendingItems else { return }
        
        if paginationState.backward == .idle,
           tableView.contentOffset.y > tableView.contentSize.height - tableView.visibleSize.height * 2.0 {
            coordinator.send(viewAction: .paginateBackwards)
        }
        guard !isLive, witlyHeldEventID == nil || !witlyMayHold() else { return } // WITLY SEAM (stays there)
        if paginationState.forward == .idle,
           tableView.contentOffset.y < tableView.visibleSize.height {
            coordinator.send(viewAction: .paginateForwards)
        } else if paginationState.forward == .endReached, !timelineItemsIDs.isEmpty, tableView.contentOffset.y <= 0 {
            // WITLY SEAM (stays there): the live timeline starts at its newest message, so only from there.
            coordinator.send(viewAction: .focusLive)
        }
    }
    
    /// WITLY SEAM (older wheel): goes by the rows that the list has, as older messages wait while a finger drags it.
    private func witlySayWhetherAtTop() {
        guard let olderMessages = coordinator.context.viewState.witlyOlderMessages, let dataSource,
              let section = dataSource.snapshot().indexOfSection(.main) else { return }
        // The list is flipped, so its top is where it ends.
        let oldest = (0..<tableView.numberOfRows(inSection: section)).last { row in
            dataSource.itemIdentifier(for: .init(row: row, section: section)).map { !Self.paginationIndicatorIDs.contains($0) } ?? false
        }
        // Also when a pull takes the only message of a short chat out of view.
        let isAtTop = oldest.map { tableView.rectForRow(at: .init(row: $0, section: section)).minY < tableView.bounds.maxY } ?? false
        olderMessages.update(isAtTop: isAtTop)
    }
    
    /// WITLY SEAM (older wheel): whether this drag can bring the wheel back. Not one in which it went, as the list got shorter under the finger.
    private var witlyCanPull = false
    
    /// WITLY SEAM (older wheel)
    private func witlyNoticePull() {
        guard isDraggingScrollView, let olderMessages = coordinator.context.viewState.witlyOlderMessages else { return }
        if olderMessages.isShown {
            witlyCanPull = false
        }
        let insets = tableView.adjustedContentInset
        let highest = max(tableView.contentSize.height + insets.bottom - tableView.bounds.height, -insets.top)
        if witlyCanPull, tableView.contentOffset.y > highest + 8 {
            olderMessages.pulled()
        }
    }
    
    /// WITLY SEAM (stays there)
    let witlyVoiceOverCursor = WitlyVoiceOverCursor()
    /// WITLY SEAM (stays there): the page doesn't move in or out, and no sheet or menu is over it, also none that is just closing.
    private var witlyIsPageClear: Bool {
        guard transitionCoordinator == nil, var top = viewIfLoaded?.window?.rootViewController else { return false }
        while let next = top.presentedViewController {
            top = next
        }
        return sequence(first: self as UIViewController, next: \.parent).contains(top)
    }
    
    /// WITLY SEAM (stays there): goes by the place on the page, as VoiceOver's element says nothing about its row. What the cursor was on before,
    /// such as an arrow, can be over the message.
    private func witlyHasCursor(onMessage eventID: String, before: NSObject?) -> Bool {
        guard let element = WitlyVoiceOverCursor.element, element !== before,
              let id = timelineItemsDictionary.first(where: { $0.value.identifier.eventID == eventID })?.key,
              let indexPath = dataSource?.indexPath(for: id),
              let cell = tableView.cellForRow(at: indexPath) else { return false }
        // Without what is under the bars.
        let row = cell.convert(cell.bounds, to: view).intersection(view.safeAreaLayoutGuide.layoutFrame)
        let frame = element.accessibilityFrame
        return UIAccessibility.convertToScreenCoordinates(row, in: view).contains(CGPoint(x: frame.midX, y: frame.midY))
    }
    
    /// WITLY SEAM (stays there): asked each time, as it can be switched on later. Only tests replace it.
    var witlyHasVoiceOver: () -> Bool = { UIAccessibility.isVoiceOverRunning }
    
    /// WITLY SEAM (stays there): what VoiceOver and Switch Control scroll can't be told from what the list does itself, so they hold nothing.
    /// Asked each time, as they can be switched on later. Only tests replace it.
    var witlyMayHold: () -> Bool = { !UIAccessibility.isVoiceOverRunning && !UIAccessibility.isSwitchControlRunning }
    
    /// WITLY SEAM (stays there)
    private func witlyHold(_ event: TimelineState.FocussedEvent?) {
        if let event, event.appearance != .hasAppeared {
            witlyGoesToLine = event.witlyGoesToLine
        }
        guard let event, witlyMayHold() else {
            witlyHeldEventID = nil
            return
        }
        if event.appearance != .hasAppeared {
            witlyHeldEventID = event.eventID
            witlyCorrectionsLeft = 30
        } else {
            // Heights that changed before the list heard that it is there.
            DispatchQueue.main.async { [weak self] in self?.witlyKeepHeldEventInPlace() }
        }
    }
    
    /// WITLY SEAM (stays there): the user's finger ends the hold, so this never moves the list against it.
    private func witlyKeepHeldEventInPlace() {
        guard witlyHeldEventID != nil, !witlyIsMovingToEvent, witlyCorrectionsLeft > 0 else { return }
        let offset = tableView.contentOffset.y
        witlyReturnToHeldEvent()
        if abs(tableView.contentOffset.y - offset) > 1 {
            witlyCorrectionsLeft -= 1
        }
    }
    
    /// WITLY SEAM (stays there): nothing tells when a finger that hasn't moved is gone.
    private func witlyLookAgain() {
        guard !witlyWillLookAgain else { return }
        witlyWillLookAgain = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.witlyWillLookAgain = false
            self?.witlyKeepHeldEventInPlace()
        }
    }
    
    /// WITLY SEAM (stays there): a jump to where the list is already has no animation, so nothing says that it is over.
    private func witlyEndMoveWithoutAnimation() {
        guard witlyIsMovingToEvent, !tableView.isScrollAnimating else { return }
        witlyIsMovingToEvent = false
        witlyKeepHeldEventInPlace()
        witlyPlaceUnheldLine()
    }
    
    /// WITLY SEAM (stays there): the list moved to a guess, and now the heights around the line are known. Only once, right after the list's own
    /// movement, so it isn't against anybody's scrolling.
    private func witlyPlaceUnheldLine() {
        guard let eventID = witlyUnheldLineEventID else { return }
        witlyPlaceAtOnce(eventID: eventID)
        witlyUnheldLineEventID = nil
    }
    
    /// WITLY SEAM (stays there): found by its event, as its row may be a new one. Nil before the list has gone to it.
    /// The jump to a line that is loaded has no focussed event, or still the one of an earlier jump.
    private var witlyHeldItemID: TimelineItemIdentifier.UniqueID? {
        guard let witlyHeldEventID, focussedEvent?.appearance == .hasAppeared || focussedEvent?.eventID != witlyHeldEventID else { return nil }
        return timelineItemsDictionary.first { $0.value.identifier.eventID == witlyHeldEventID }?.key
    }
    
    /// WITLY SEAM (stays there)
    private func witlyHasHeldEvent(in ids: some Collection<TimelineItemIdentifier.UniqueID>) -> Bool {
        witlyHeldItemID.map { ids.contains($0) } ?? false
    }
    
    /// WITLY SEAM (stays there)
    private func witlyReturnToHeldEvent(animated: Bool = false) {
        guard witlyMayHold(), let id = witlyHeldItemID, let indexPath = dataSource?.indexPath(for: id) else { return }
        guard !witlyIsTouched() else {
            witlyLookAgain()
            return
        }
        if animated {
            let offset = witlyOffset(for: indexPath)
            if abs(offset - tableView.contentOffset.y) > 1 {
                witlyIsMovingToEvent = true
                tableView.setContentOffset(CGPoint(x: 0, y: offset), animated: true)
            }
        } else {
            witlyPlace(indexPath)
        }
    }
    
    /// WITLY SEAM (stays there)
    private func witlyPlace(_ indexPath: IndexPath) {
        witlyIsMovingToEvent = false
        let rowInSight = witlyRowInSight(for: indexPath)
        if tableView.indexPathsForVisibleRows?.contains(rowInSight) != true {
            tableView.scrollToRow(at: rowInSight, at: .middle, animated: false)
        }
        // The height of a row is a guess until it has been in sight, and so is where the message is. With large text the guess is far off,
        // so each step brings new rows into sight. It ends once a step changes nothing.
        for _ in 0..<10 {
            tableView.layoutIfNeeded()
            let offset = witlyOffset(for: indexPath)
            guard abs(offset - tableView.contentOffset.y) > 1 else { return }
            tableView.contentOffset.y = offset
        }
    }
    
    /// WITLY SEAM (stays there): in the turn in which the rows come in, so that the end of the list isn't seen first.
    private func witlyPlaceAtOnce(eventID: String) {
        guard !tableView.bounds.isEmpty, !witlyIsTouched(),
              let id = timelineItemsDictionary.first(where: { $0.value.identifier.eventID == eventID })?.key,
              let indexPath = dataSource?.indexPath(for: id) else { return }
        witlyPlace(indexPath)
    }
    
    /// WITLY SEAM (stays there): with the accessibility text sizes the date would cover the message that the list went to, so it waits until the
    /// user scrolls. With VoiceOver it stays, as a thread reads it out. With Switch Control nothing is held, so there it waits for the jump alone.
    private var witlyJumpHidesDate: Bool {
        guard traitCollection.preferredContentSizeCategory.isAccessibilityCategory, !UIAccessibility.isVoiceOverRunning else { return false }
        let isOnItsWay = focussedEvent.map { $0.appearance != .hasAppeared } ?? false
        return witlyHeldEventID != nil || witlyIsMovingToEvent || witlyUnheldLineEventID != nil || (isOnItsWay && !witlyMayHold())
    }
    
    /// WITLY SEAM (stays there): the one from the scrolling before the jump.
    private func witlyHideDateOfJump() {
        guard witlyJumpHidesDate, floatingDate != nil else { return }
        floatingDateHideWorkItem?.cancel()
        floatingDate = nil
    }
    
    /// WITLY SEAM (stays there): in the middle if the message fits above the arrow, else with its top at the top. The list is upside down.
    private func witlyOffset(for indexPath: IndexPath) -> CGFloat {
        let message = tableView.rectForRow(at: indexPath)
        if witlyGoesToLine {
            return witlyWithinList(message.minY + witlyBannerSpace - tableView.bounds.height)
        }
        let room = tableView.bounds.height - witlyBannerSpace - message.height
        let below = min(max(room / 2, witlyArrowSpace), room)
        return witlyWithinList(message.minY - below)
    }
    
    /// WITLY SEAM (stays there): as far as the list goes.
    private func witlyWithinList(_ offset: CGFloat) -> CGFloat {
        let highest = tableView.contentSize.height - tableView.bounds.height
        return max(min(offset, highest), -max(tableView.contentInset.top, 1))
    }
    
    /// WITLY SEAM (stays there): the one after the message, if the page starts there. The list is upside down.
    private func witlyRowInSight(for indexPath: IndexPath) -> IndexPath {
        witlyGoesToLine && indexPath.item > 0 ? IndexPath(item: indexPath.item - 1, section: indexPath.section) : indexPath
    }
    
    /// WITLY SEAM (stays there): what the arrow of `RoomScreen` takes at the lower edge, with the one to the unread messages above it.
    var witlyArrowSpace: CGFloat {
        let arrow = UIFontMetrics(forTextStyle: .title1).scaledValue(for: 36)
        return 16 + (arrow + 16) * (coordinator.context.viewState.jumpToReadMarkerEnabled ? 2 : 1)
    }
    
    /// WITLY SEAM (stays there): what the pinned messages and the bar for a shared live location cover at the top.
    var witlyBannerSpace: CGFloat {
        let context = coordinator.context
        guard [.live, .detached].contains(context.viewState.timelineKind) else { return 0 }
        let pinned = context.viewState.pinnedEventIDs.isEmpty ? 0 : 32 + UIFontMetrics(forTextStyle: .subheadline).scaledValue(for: 38)
        return pinned + context.witlyLocationBarHeight
    }
    
    /// WITLY SEAM (stays there): a timeline that isn't live always has the arrow, so its newest message can be moved up from there.
    private func witlyKeepEndClearOfArrow() {
        tableView.contentInset.top = isLive ? 0 : witlyArrowSpace
        if isLive, tableView.contentOffset.y < -1 {
            tableView.contentOffset.y = -1
        }
    }
    
    /// Updates the `isReadMarkerVisible` binding based on whether the read marker is currently
    /// on screen or below the viewport (already scrolled past).
    ///
    /// In the flipped table view, "above the viewport" means a higher index path. The marker is
    /// considered "visible or below" iff its index path ≤ the maximum visible index path.
    private func updateReadMarkerVisibility() {
        let isVisible: Bool = {
            guard let readMarkerUniqueID,
                  let readMarkerIndexPath = dataSource?.indexPath(for: readMarkerUniqueID),
                  let visibleIndexPaths = tableView.indexPathsForVisibleRows,
                  let maxVisibleIndexPath = visibleIndexPaths.max() else {
                return false
            }
            return readMarkerIndexPath <= maxVisibleIndexPath
        }()
        
        if isReadMarkerVisible != isVisible {
            isReadMarkerVisible = isVisible
        }
    }
    
    /// WITLY SEAM (new below): said again with each new message. The end of a timeline that isn't live may not be the newest one.
    private func witlySayNewestInView() {
        guard !hasPendingItems, tableView.contentOffset.y <= 0, witlyIsOnScreen else { return }
        let newest = timelineItemsDictionary.values.reversed().lazy.compactMap { viewState -> String? in
            if case .group(let group) = viewState.type {
                group.itemIDs.last { $0.eventID != nil }?.eventID
            } else {
                viewState.identifier.eventID
            }
        }.first
        coordinator.send(viewAction: .witlySawNewest(eventID: newest, isLive: isLive))
    }
    
    /// WITLY SEAM (read once seen): behind another tab or page the list has no window, and behind the PIN page its window is hidden.
    private var witlyIsOnScreen: Bool {
        view.window?.isHidden == false
    }
    
    private func sendLastVisibleItemReadReceipt() {
        guard witlyIsOnScreen else { return } // WITLY SEAM (read once seen)
        // Find the last visible timeline item and send a read receipt for it
        guard let visibleIndexPaths = tableView.indexPathsForVisibleRows else {
            return
        }
        
        // These are already in reverse order because the table view is flipped
        for indexPath in visibleIndexPaths {
            if let visibleItemUniqueID = dataSource?.itemIdentifier(for: indexPath),
               let visibleItemID = timelineItemsDictionary[visibleItemUniqueID]?.identifier {
                coordinator.send(viewAction: .sendReadReceiptIfNeeded(visibleItemID))
                return
            }
        }
    }
}

// MARK: - UITableViewDelegate

extension TimelineTableViewController: UITableViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        paginatePublisher.send(())
        let witlyHidesDate = witlyJumpHidesDate // WITLY SEAM (stays there): asked now, as the jump can be over in the next turn.
        
        // Dispatch to fix runtime warning about making changes during a view update.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            
            let isScrolledToBottom = scrollView.contentOffset.y <= 0
            
            // Only update the binding on changes to avoid needlessly recomputing the hierarchy when scrolling.
            if self.isScrolledToBottom != isScrolledToBottom {
                self.isScrolledToBottom = isScrolledToBottom
                if isScrolledToBottom, self.hasNewMessagesAtBottom {
                    self.hasNewMessagesAtBottom = false
                }
            }
            
            if !isScrolledToBottom, !witlyHidesDate, !witlyJumpHidesDate {
                updateFloatingDate()
            }
            
            updateReadMarkerVisibility()
            witlySayNewestInView() // WITLY SEAM (new below)
            witlySayWhetherAtTop() // WITLY SEAM (older wheel)
            witlyNoticePull() // WITLY SEAM (older wheel)
        }
        
        // We never want the table view to be fully at the bottom to allow the status bar tap to work properly
        if scrollView.contentOffset.y == 0 {
            scrollView.contentOffset.y = -1
        }
        
        let velocity = scrollView.panGestureRecognizer.velocity(in: scrollView.superview).y
        if velocity > scrollVelocityThreshold {
            scrollDirectionPublisher.send(.top)
        } else if velocity < -scrollVelocityThreshold {
            scrollDirectionPublisher.send(.bottom)
        }
    }
    
    func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
        scrollToOldestItem(animated: true)
        return false
    }
    
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        witlyHeldEventID = nil // WITLY SEAM (stays there)
        witlyIsMovingToEvent = false
        witlyCanPull = coordinator.context.viewState.witlyOlderMessages?.isShown == false // WITLY SEAM (older wheel)
        isDraggingScrollView = true
        scrollViewIsScrolling = true
    }
    
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        sendLastVisibleItemReadReceipt()
        
        isDraggingScrollView = false
        if !decelerate {
            scrollViewIsScrolling = false
        }
    }
    
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        sendLastVisibleItemReadReceipt()
        scrollViewIsScrolling = false
    }
    
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        witlyIsMovingToEvent = false
        // WITLY SEAM (stays there): now that the heights on the way are known. The line can be far up, and with large text each movement would
        // end at another guess, so there is only one and then it is put in place.
        witlyReturnToHeldEvent(animated: !witlyGoesToLine)
        witlyPlaceUnheldLine()
        sendLastVisibleItemReadReceipt()
    }
}

// MARK: - Floating Date Badge

extension TimelineTableViewController {
    /// Computes the timestamp for the topmost visible timeline item
    /// and updates the floating date binding.
    func updateFloatingDate() {
        guard let date = newestVisibleDate() else {
            return
        }
        
        // Before updating it already schedule it's removal or the future.
        // The schedule needs to happen regardless of a value change
        // to extend the display duration of the floating date.
        scheduleFloatingDateHide()
        
        // Only update when the calendar day changes to avoid needless SwiftUI recomputation.
        if floatingDate.map({ !Calendar.current.isDate($0, inSameDayAs: date) }) ?? true {
            floatingDate = date
        }
    }
    
    /// Schedules the floating date badge to be hidden after a delay.
    func scheduleFloatingDateHide() {
        floatingDateHideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.floatingDate = nil
        }
        floatingDateHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: workItem)
    }
    
    /// Scrolls to the first (oldest) item on the same calendar day as the current floating date.
    private func scrollToFirstItemForCurrentDate() {
        guard let floatingDate else { return }
        witlyHeldEventID = nil // WITLY SEAM (stays there)
        // timelineItemsDictionary is ordered oldest-first; the first match is the earliest item for that day.
        for uniqueID in timelineItemsDictionary.keys {
            if let timestamp = timelineItemsDictionary[uniqueID]?.timestamp,
               Calendar.current.isDate(timestamp, inSameDayAs: floatingDate),
               let indexPath = dataSource?.indexPath(for: uniqueID) {
                // The table view is flipped, so .bottom aligns the cell to the visual top.
                tableView.scrollToRow(at: indexPath, at: .bottom, animated: true)
                return
            }
        }
    }
    
    /// Returns the timestamp of the newest visible timeline item.
    ///
    /// The table view is flipped, so the "newest" visible cell on screen is
    /// actually the *last* index path in `indexPathsForVisibleRows`.
    private func newestVisibleDate() -> Date? {
        guard let visibleIndexPaths = tableView.indexPathsForVisibleRows,
              !visibleIndexPaths.isEmpty else {
            return nil
        }
        
        // In a flipped table view the last index path is the topmost item on screen.
        let orderedPaths = visibleIndexPaths.reversed()
        
        // Walk from topmost downward and return the timestamp of the first item that has one.
        for indexPath in orderedPaths {
            if let uniqueID = dataSource?.itemIdentifier(for: indexPath),
               let timestamp = timelineItemsDictionary[uniqueID]?.timestamp {
                return timestamp
            }
        }
        
        return nil
    }
}

// MARK: - Layout

extension TimelineTableViewController {
    /// The sections of the table view used in the diffable data source.
    nonisolated enum TimelineSection {
        case main
        case typingIndicator
    }
    
    /// A representation of the table's layout based on a particular item.
    private struct Layout {
        let id: TimelineItemIdentifier
        let frame: CGRect
    }
    
    /// The current layout of the table, based on the newest timeline item.
    private func snapshotLayout() -> Layout? {
        guard let newestItemID = newestVisibleItemID(),
              let newestCellFrame = cellFrame(for: newestItemID.uniqueID) else {
            return nil
        }
        return Layout(id: newestItemID, frame: newestCellFrame)
    }
    
    /// Restores the timeline's layout from an old snapshot.
    private func restoreLayout(_ layout: Layout) {
        if let indexPath = dataSource?.indexPath(for: layout.id.uniqueID) {
            // Scroll the item into view.
            tableView.scrollToRow(at: indexPath, at: .top, animated: false)
            
            // Remove any unwanted offset that was added by scrollToRow.
            if let frame = cellFrame(for: layout.id.uniqueID) {
                let deltaY = frame.maxY - layout.frame.maxY
                if deltaY != 0 {
                    tableView.contentOffset.y -= deltaY
                }
            }
        }
    }
    
    /// Returns the frame of the cell for a particular timeline item.
    private func cellFrame(for uniqueID: TimelineItemIdentifier.UniqueID) -> CGRect? {
        guard let timelineCell = tableView.visibleCells.first(where: { ($0 as? TimelineItemCell)?.item?.identifier.uniqueID == uniqueID }) else {
            return nil
        }
        
        return tableView.convert(timelineCell.frame, to: tableView.superview)
    }
    
    /// The item ID of the newest visible item in the timeline.
    private func newestVisibleItemID() -> TimelineItemIdentifier? {
        guard let timelineCell = tableView.visibleCells.first(where: {
            guard let cell = $0 as? TimelineItemCell else { return false }
            return !(cell.item?.type is PaginationIndicatorRoomTimelineItem)
        }) else {
            return nil
        }
        return (timelineCell as? TimelineItemCell)?.item?.identifier
    }
}

private extension NSDiffableDataSourceSnapshot<TimelineTableViewController.TimelineSection, TimelineItemIdentifier.UniqueID> {
    var mainItemIdentifiers: [TimelineItemIdentifier.UniqueID] {
        guard sectionIdentifiers.contains(.main) else { return [] }
        return itemIdentifiers(inSection: .main)
    }
}

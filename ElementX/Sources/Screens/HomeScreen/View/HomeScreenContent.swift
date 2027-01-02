//
// Copyright 2025 Element Creations Ltd.
// Copyright 2024-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import Sentry
import SwiftUI
import SwiftUIIntrospect

struct HomeScreenContent: View {
    @ObservedObject var context: HomeScreenViewModel.Context
    let scrollViewAdapter: ScrollViewAdapter
    // WITLY SEAM (empty-inbox)
    let emptyInbox: WitlyEmptyInbox
    let onConnectApp: () -> Void
    
    @State private var topSectionHeight: CGFloat = 0
    
    var body: some View {
        roomList
            .sentryTrace("\(Self.self)")
    }
    
    private var roomList: some View {
        GeometryReader { geometry in
            ScrollView {
                switch context.viewState.roomListMode {
                case .awaitingCachedRooms, .skeletons:
                    skeletons
                        // Laid out but hidden while awaiting so the rooms replace it without a growing animation.
                        .opacity(context.viewState.roomListMode == .awaitingCachedRooms ? 0 : 1)
                case .empty where emptyInbox.state == nil: // WITLY SEAM (empty-inbox)
                    skeletons
                case .empty:
                    HomeScreenEmptyStateLayout(minHeight: geometry.size.height) {
                        topSection
                        
                        HomeScreenEmptyStateView(emptyInbox: emptyInbox, onConnectApp: onConnectApp) // WITLY SEAM (empty-inbox)
                            .layoutPriority(1)
                    }
                case .rooms:
                    LazyVStack(spacing: 0) {
                        Section {
                            if context.viewState.shouldShowEmptyFilterState {
                                RoomListFiltersEmptyStateView(state: context.filtersState)
                                    .frame(maxWidth: .infinity, minHeight: max(0, geometry.size.height - topSectionHeight))
                            } else {
                                HomeScreenRoomList(context: context)
                                    .accessibilityAddTraits(.updatesFrequently)
                            }
                        } header: {
                            topSection
                        }
                    }
                    .roomListSearchable(isEnabled: context.viewState.isRoomListSearchEnabled,
                                        isSearchFieldFocused: $context.isSearchFieldFocused,
                                        searchQuery: $context.searchQuery)
                }
            }
            .introspect(.scrollView, on: .supportedVersions) { scrollView in
                guard scrollView != scrollViewAdapter.scrollView else { return }
                scrollViewAdapter.scrollView = scrollView
            }
            .onReceive(scrollViewAdapter.didScroll) { _ in
                sendVisibleRange()
            }
            .onReceive(scrollViewAdapter.isScrolling) { _ in
                updateVisibleRange()
            }
            .onChange(of: context.searchQuery) {
                updateVisibleRange()
            }
            .onChange(of: context.viewState.visibleRooms) {
                updateVisibleRange()
                
                // We have been seeing a lot of issues around the room list not updating properly after
                // rooms shifting around:
                // * Tapping on the room list doesn't always take you to the right room  - https://github.com/element-hq/element-x-ios/issues/2386
                // * Big blank gaps in the room list - https://github.com/element-hq/element-x-ios/issues/3026
                //
                // We initially thought it's caused by the filters header or the geometry reader but
                // the problem is still reproducible without those.
                //
                // As a last attempt we will manually force it to update by shifting the
                // inner scroll view by a point every time the room list is updated
                DispatchQueue.main.async {
                    guard !scrollViewAdapter.isScrolling.value, let scrollView = scrollViewAdapter.scrollView else {
                        return
                    }
                    
                    let oldOffset = scrollView.contentOffset
                    var newOffset = scrollView.contentOffset
                    newOffset.y += 1
                    
                    scrollView.setContentOffset(newOffset, animated: false)
                    scrollView.setContentOffset(oldOffset, animated: false)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .scrollDisabled(context.viewState.roomListMode == .skeletons || context.viewState.roomListMode == .awaitingCachedRooms)
            .scrollBounceBehavior(context.viewState.roomListMode == .empty ? .basedOnSize : .automatic)
            .animation(.elementDefault, value: context.viewState.roomListMode)
            .animation(.elementDefault, value: emptyInbox.state) // WITLY SEAM (empty-inbox)
            .witlyEmptyInbox(emptyInbox, isEmpty: context.viewState.roomListMode == .empty)
            .animation(.none, value: context.viewState.visibleRooms)
        }
    }
    
    private var skeletons: some View {
        LazyVStack(spacing: 0) {
            ForEach(context.viewState.placeholderRooms) { room in
                HomeScreenRoomCell(room: room, isSelected: false, mediaProvider: context.mediaProvider, action: context.send)
                    .redacted(reason: .placeholder)
                    .shimmer() // Putting this directly on the LazyVStack creates an accordion animation on iOS 16.
            }
        }
        .disabled(true)
        .accessibilityRepresentation {
            Text(L10n.commonLoading)
        }
    }
    
    @ViewBuilder
    private var topSection: some View {
        // An empty VStack causes glitches within the room list
        if context.viewState.shouldShowFilters || context.viewState.shouldShowBanner || WitlyWayBackNotice.shared.isShown || WitlyWasThisYouNotice.shared.freshStart != nil { // WITLY SEAM (start-fresh)
            VStack(spacing: 0) {
                WitlyWayBackNoticeView() // WITLY SEAM (start-fresh)
                WitlyWasThisYouNoticeView() // WITLY SEAM (start-fresh)
                if context.viewState.shouldShowFilters {
                    RoomListFiltersView(state: $context.filtersState,
                                        isFilterVisible: { WitlyInbox.isFilterVisible($0, hasInvites: context.filtersState.hasInvites) },
                                        leadingChip: AnyView(WitlyPlatformFilterChip(selection: $context.selectedPlatforms,
                                                                                     status: context.viewState.platformIndexStatus)),
                                        hasLeadingSelection: !context.selectedPlatforms.isEmpty,
                                        clearLeadingSelection: { context.selectedPlatforms = [] })
                    
                    if !context.selectedPlatforms.isEmpty, context.viewState.platformIndexStatus != .ready {
                        WitlyPlatformIndexStatusView(status: context.viewState.platformIndexStatus)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                
                Group {
                    if case let .show(state) = context.viewState.securityBannerMode {
                        HomeScreenRecoveryKeyConfirmationBanner(state: state, context: context)
                    } else if context.viewState.shouldShowNewSoundBanner {
                        HomeScreenNewSoundBanner { context.send(viewAction: .dismissNewSoundBanner) }
                    } else if context.viewState.shouldShowMultiAccountGestureBanner {
                        HomeScreenMultiAccountGestureBanner { context.send(viewAction: .dismissMultiAccountGestureBanner) }
                    } else if context.viewState.witlyShowsCodeReminder { // WITLY SEAM (kept-code)
                        HomeScreenRecoveryKeyConfirmationBanner(state: context.viewState.witlyHasUnseenCode ? .witlyUnseenCode : .witlyKeepCode, context: context)
                    }
                }
                .padding(.horizontal, 16)
            }
            .background(Color.compound.bgCanvasDefault)
            .readHeight($topSectionHeight)
        }
    }
    
    /// Often times the scroll view's content size isn't correct yet when this method is called e.g. when cancelling a search
    /// Dispatch it with a delay to allow the UI to update and the computations to be correct
    /// Once we move to iOS 17 we should remove all of this and use scroll anchors instead
    /// Update: We're on iOS 26 now and the scroll achors still don't work properly.
    private func updateVisibleRange() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { delayedUpdateVisibleRange() }
    }
    
    private func delayedUpdateVisibleRange() {
        guard scrollViewAdapter.isScrolling.value == false else {
            // Scrolling reports live through didScroll
            return
        }
        sendVisibleRange()
    }
    
    private func sendVisibleRange() {
        guard let scrollView = scrollViewAdapter.scrollView,
              context.searchQuery.isEmpty == true, // Ignore while filtering
              !context.viewState.visibleRooms.isEmpty else {
            return
        }
        
        guard scrollView.contentSize.height > scrollView.bounds.height else {
            // This list never scrolls, publish the range manually.
            context.send(viewAction: .updateVisibleItemRange(0..<context.viewState.visibleRooms.count))
            return
        }
        
        let adjustedContentSize = max(scrollView.contentSize.height - scrollView.contentInset.top - scrollView.contentInset.bottom, scrollView.bounds.height)
        let cellHeight = adjustedContentSize / Double(context.viewState.visibleRooms.count)
        
        let firstIndex = Int(max(0.0, scrollView.contentOffset.y + scrollView.contentInset.top) / cellHeight)
        let lastIndex = Int(max(0.0, scrollView.contentOffset.y + scrollView.bounds.height) / cellHeight)
        
        // This will be deduped and throttled on the view model layer
        context.send(viewAction: .updateVisibleItemRange(firstIndex..<lastIndex))
    }
}

private extension View {
    @ViewBuilder
    func roomListSearchable(isEnabled: Bool, isSearchFieldFocused: Binding<Bool>, searchQuery: Binding<String>) -> some View {
        if isEnabled {
            isSearching(isSearchFieldFocused)
                .searchable(text: searchQuery,
                            placement: .navigationBarDrawer(displayMode: .always),
                            prompt: UntranslatedL10n.screenRoomlistSearchPrompt)
                .compoundSearchField()
                .disableAutocorrection(true)
                .introspect(.viewController, on: .supportedVersions) { controller in
                    // WITLY SEAM: iOS 26 moves toolbar-integrated search to the bottom; keep it stacked above the filters.
                    if #available(iOS 26.0, *) {
                        controller.navigationItem.searchBarPlacementAllowsToolbarIntegration = false
                        controller.navigationItem.preferredSearchBarPlacement = .stacked
                    }
                }
        } else {
            self
        }
    }
}

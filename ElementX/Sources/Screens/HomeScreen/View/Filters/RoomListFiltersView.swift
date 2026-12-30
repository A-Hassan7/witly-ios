//
// Copyright 2025 Element Creations Ltd.
// Copyright 2024-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

struct RoomListFiltersView: View {
    let leadingID = "leading"
    @Binding var state: RoomListFiltersState
    /// Opt-in chip policy; every filter is shown by default.
    var isFilterVisible: (RoomListFilter) -> Bool = { _ in true }
    /// Witly: an extra chip placed first in the row, and whether it should enable the clear button.
    var leadingChip: AnyView?
    var hasLeadingSelection = false
    var clearLeadingSelection: () -> Void = { }
    @Namespace private var namespace
    
    private var visibleActiveFilters: [RoomListFilter] {
        state.activeFilters.elements.filter(isFilterVisible)
    }
    
    private var visibleAvailableFilters: [RoomListFilter] {
        state.availableFilters.filter(isFilterVisible)
    }
    
    /// When you connect a mouse on macOS the scrollbars aren't hidden. This is some extra padding
    /// applied to the scroll view content to make sure the bars don't overlap the filters.
    private var macScrollBarPadding: CGFloat {
        ProcessInfo.processInfo.isiOSAppOnMac ? 16 : 0
    }
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    // Using an empty view makes the scroll a bit clunky, better a 0 frame spacer
                    Spacer()
                        .frame(width: 0, height: 0)
                        .id(leadingID)
                    
                    HStack(spacing: 8) {
                        if state.isFiltering || hasLeadingSelection {
                            clearButton(scrollViewProxy: proxy)
                        }
                        
                        leadingChip
                        
                        ForEach(visibleActiveFilters) { filter in
                            RoomListFilterView(filter: filter,
                                               isActive: getBinding(for: filter, scrollViewProxy: proxy))
                                .matchedGeometryEffect(id: filter.id, in: namespace)
                                // This will make the animation always render the enabled ones on top
                                .zIndex(1)
                        }
                        ForEach(visibleAvailableFilters) { filter in
                            RoomListFilterView(filter: filter,
                                               isActive: getBinding(for: filter, scrollViewProxy: proxy))
                                .matchedGeometryEffect(id: filter.id, in: namespace)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, macScrollBarPadding)
                }
            }
            .scrollIndicators(.hidden)
            .padding(.vertical, 12)
            .padding(.bottom, -macScrollBarPadding)
        }
    }
    
    private func clearButton(scrollViewProxy: ScrollViewProxy) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2).disabledDuringTests()) {
                state.clearFilters()
                clearLeadingSelection()
                scrollViewProxy.scrollTo(leadingID, anchor: .leading)
            }
        } label: {
            CompoundIcon(\.close, size: .xSmall, relativeTo: .compound.bodyLG)
                .foregroundStyle(.compound.iconOnSolidPrimary)
                .padding(4)
                .background(.compound.bgActionPrimaryRest, in: .circle)
        }
        .accessibilityLabel(L10n.screenRoomlistClearFilters)
    }
    
    private func getBinding(for filter: RoomListFilter, scrollViewProxy: ScrollViewProxy) -> Binding<Bool> {
        Binding<Bool>(get: {
            state.isFilterActive(filter)
        }, set: { isEnabled, _ in
            withAnimation(.easeInOut(duration: 0.2).disabledDuringTests()) {
                if isEnabled {
                    state.activateFilter(filter)
                    scrollViewProxy.scrollTo(leadingID, anchor: .leading)
                } else {
                    state.deactivateFilter(filter)
                }
            }
        })
    }
}

// MARK: - Previews

struct RoomListFiltersView_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        RoomListFiltersView(state: .constant(.init(userSettings: .mock())))
        RoomListFiltersView(state: .constant(.init(activeFilters: [.rooms, .favourites],
                                                   userSettings: .mock())))
        RoomListFiltersView(state: .constant(.init(activeFilters: [.lowPriority],
                                                   userSettings: .mock())))
        RoomListFiltersView(state: .constant(.init(hasInvites: true,
                                                   userSettings: .mock())))
        RoomListFiltersView(state: .constant(.init(hasInvites: false,
                                                   userSettings: .mock())))
        RoomListFiltersView(state: .constant(.init(activeFilters: [.invites],
                                                   hasInvites: true,
                                                   userSettings: .mock())))
    }
}

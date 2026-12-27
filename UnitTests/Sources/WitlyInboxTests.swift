//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

struct WitlyInboxTests {
    @Test
    func onlyUnreadsFavouritesAndGroupsChipsAreOffered() {
        let state = RoomListFiltersState(appSettings: .volatile())
        #expect(visibleAvailable(state) == [.unreads, .favourites, .rooms])
    }
    
    @Test
    func enablingHiddenUpstreamFlagsDoesNotRevealOtherChips() {
        let settings = AppSettings.volatile()
        settings.mentionsFilterEnabled = true
        settings.lowPriorityFilterEnabled = true
        
        let state = RoomListFiltersState(appSettings: settings)
        #expect(visibleAvailable(state) == [.unreads, .favourites, .rooms])
    }
    
    @Test
    func activeChipHidesIncompatibleChipsAndClearRestoresAll() {
        var state = RoomListFiltersState(appSettings: .volatile())
        state.activateFilter(.favourites)
        #expect(state.activeFilters.elements.filter(WitlyInbox.isFilterVisible) == [.favourites])
        #expect(visibleAvailable(state) == [.unreads, .rooms])
        
        state.clearFilters()
        #expect(!state.isFiltering)
        #expect(visibleAvailable(state) == [.unreads, .favourites, .rooms])
    }
    
    @Test
    func upstreamFilterStateStillOffersEveryFilter() {
        let state = RoomListFiltersState(appSettings: .volatile())
        #expect(state.availableFilters.contains(.people))
        #expect(state.availableFilters.contains(.invites))
    }
    
    @Test
    func roomsFilterIsLabelledGroups() {
        #expect(RoomListFilter.rooms.localizedName == "Groups")
    }
    
    @Test
    func newInstallDefaultsAreOn() {
        let settings = AppSettings.volatile()
        #expect(settings.roomListNotificationCountEnabled)
        #expect(settings.fuzzyRoomListSearchEnabled)
    }
    
    @Test
    func explicitExistingPreferencesAreKept() {
        let settings = AppSettings.volatile()
        settings.roomListNotificationCountEnabled = false
        settings.fuzzyRoomListSearchEnabled = false
        
        #expect(!settings.roomListNotificationCountEnabled)
        #expect(!settings.fuzzyRoomListSearchEnabled)
    }
    
    @Test
    func onlyUnreadPreviewsStandOut() {
        #expect(WitlyInboxPreviewTone(isUnread: true, hasFailed: false) == .unread)
        #expect(WitlyInboxPreviewTone(isUnread: false, hasFailed: false) == .read)
        #expect(WitlyInboxPreviewTone(isUnread: true, hasFailed: true) == .failed)
        #expect(WitlyInboxPreviewTone(isUnread: false, hasFailed: true) == .failed)
    }
    
    @Test
    func unreadCountIsReadOut() {
        #expect(WitlyInbox.unreadCountLabel("5") == "\(L10n.a11yNotificationsNewMessages), 5")
    }
    
    // The same predicate `HomeScreenContent` passes to `RoomListFiltersView`.
    private func visibleAvailable(_ state: RoomListFiltersState) -> [RoomListFilter] {
        state.availableFilters.filter(WitlyInbox.isFilterVisible)
    }
}

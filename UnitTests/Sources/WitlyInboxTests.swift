//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

struct WitlyInboxTests {
    @Test
    func onlyUnreadsFavouritesAndGroupsAreOffered() {
        let state = RoomListFiltersState(appSettings: .volatile())
        #expect(state.availableFilters == [.unreads, .favourites, .rooms])
    }
    
    @Test
    func enablingHiddenUpstreamFlagsDoesNotRevealOtherFilters() {
        let settings = AppSettings.volatile()
        settings.mentionsFilterEnabled = true
        settings.lowPriorityFilterEnabled = true
        
        let state = RoomListFiltersState(appSettings: settings)
        #expect(state.availableFilters == [.unreads, .favourites, .rooms])
    }
    
    @Test
    func activeFilterStillHidesIncompatibleOnes() {
        var state = RoomListFiltersState(appSettings: .volatile())
        state.activateFilter(.favourites)
        #expect(state.availableFilters == [.unreads, .rooms])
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
}

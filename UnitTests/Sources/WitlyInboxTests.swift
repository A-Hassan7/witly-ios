//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

struct WitlyInboxTests {
    @Test
    func onlyUnreadsFavouritesAndGroupsChipsAreOffered() {
        let state = RoomListFiltersState(userSettings: .mock())
        #expect(visibleAvailable(state) == [.unreads, .favourites, .rooms])
    }
    
    @Test
    func enablingHiddenUpstreamFlagsDoesNotRevealOtherChips() {
        let settings = UserSettings.mock()
        settings.app.mentionsFilterEnabled = true
        settings.app.lowPriorityFilterEnabled = true
        
        let state = RoomListFiltersState(userSettings: settings)
        #expect(visibleAvailable(state) == [.unreads, .favourites, .rooms])
    }
    
    @Test
    func activeChipHidesIncompatibleChipsAndClearRestoresAll() {
        var state = RoomListFiltersState(userSettings: .mock())
        state.activateFilter(.favourites)
        #expect(state.activeFilters.elements.filter { WitlyInbox.isFilterVisible($0, hasInvites: state.hasInvites) } == [.favourites])
        #expect(visibleAvailable(state) == [.unreads, .rooms])
        
        state.clearFilters()
        #expect(!state.isFiltering)
        #expect(visibleAvailable(state) == [.unreads, .favourites, .rooms])
    }
    
    @Test
    func invitesChipComesFirstWhileAnInvitationWaits() {
        var state = RoomListFiltersState(hasInvites: true, userSettings: .mock())
        #expect(visibleAvailable(state) == [.invites, .unreads, .favourites, .rooms])
        
        state.activateFilter(.invites)
        #expect(visibleAvailable(state).isEmpty)
        
        // The last one was answered: the chip can still be switched off, and then it is gone.
        state.hasInvites = false
        #expect(state.activeFilters.elements.filter { WitlyInbox.isFilterVisible($0, hasInvites: state.hasInvites) } == [.invites])
        state.deactivateFilter(.invites)
        #expect(visibleAvailable(state) == [.unreads, .favourites, .rooms])
    }
    
    @Test
    func upstreamFilterStateStillOffersEveryFilter() {
        let state = RoomListFiltersState(userSettings: .mock())
        #expect(state.availableFilters.contains(.people))
        #expect(state.availableFilters.contains(.invites))
    }
    
    @Test
    func roomsFilterIsLabelledGroups() {
        #expect(RoomListFilter.rooms.localizedName == "Groups")
    }
    
    @Test
    func newInstallHasWitlysDefaults() {
        let settings = AppSettings.volatile()
        #expect(settings.fuzzyRoomListSearchEnabled)
        #expect(!settings.globalSearchEnabled, "It would add a Search tab")
        #expect(settings.prominentInvitesFilterEnabled)
    }
    
    /// It would ask the user's homeserver for more, and nobody has measured how much. Only the last message of a chat is looked for, with a limit.
    @Test
    func olderMessagesAreNotLoadedByThemselves() async throws {
        let builder = ClientBuilderSDKMock(.init())
        let builderFactory = ClientBuilderFactoryMock()
        builderFactory.makeBuilderReturnValue = builder
        let factory = ClientFactory(clientBuilderFactory: builderFactory)
        
        _ = try await factory.makeAuthenticationClient(serverNameOrBaseURL: "https://one.example.com", sessionDirectories: .init(), passphrase: Data("test".utf8),
                                                       clientSessionDelegate: KeychainControllerMock(), appSettings: .volatile(), appHooks: AppHooks())
        let session = Session(accessToken: "invented-token", refreshToken: nil, userId: "@one:one.example.com", deviceId: "FIRST",
                              homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .unstable)
        let token = RestorationToken(session: session, sessionDirectories: .init(), passphrase: Data("test".utf8), pusherNotificationClientIdentifier: nil)
        _ = try await factory.makeAppClient(credentials: .init(userID: session.userId, restorationToken: token),
                                            clientSessionDelegate: KeychainControllerMock(), appSettings: .volatile(), appHooks: AppHooks())
        #expect(builder.enableAutomaticBackPaginationEnableAutomaticBackPaginationReceivedInvocations == [false, false])
        #expect(builder.latestEventBackPaginationLimitLimitReceivedInvocations == [5, 5])
        
        // Which notices of a bridge count as a message.
        let notices = builder.restrictedMessageTypesPrefixCountedReceivedInvocations
        #expect(notices.map(\.prefix) == ["com.witly.notice.", "com.witly.notice."])
        #expect(notices.allSatisfy { $0.counted == WitlyLastMessage.countedNotices })
        #expect(WitlyLastMessage.countedNotices.contains("media_failed"))
        #expect(!WitlyLastMessage.countedNotices.contains("not_delivered"))
    }
    
    @Test
    func explicitExistingPreferencesAreKept() {
        let settings = AppSettings.volatile()
        settings.fuzzyRoomListSearchEnabled = false
        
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
        #expect(WitlyInbox.unreadCountLabel(5) == "\(L10n.a11yNotificationsNewMessages), 5")
    }
    
    // The same predicate `HomeScreenContent` passes to `RoomListFiltersView`.
    private func visibleAvailable(_ state: RoomListFiltersState) -> [RoomListFilter] {
        state.availableFilters.filter { WitlyInbox.isFilterVisible($0, hasInvites: state.hasInvites) }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import Testing

/// The tests run in the normal app, without `WITLY_DEV`. What Witly Dev has is asked for here.
struct WitlyDevOnlyTests {
    private let witlyDev = WitlyUserSessionHook(showsCalls: true).makeUserHooks(for: ClientProxyMock(.init()))
    /// What `WitlyAppHooks` registers.
    private let normalApp: UserHooks
    
    init() {
        let appHooks = AppHooks()
        WitlyAppHooks.install(into: appHooks)
        normalApp = appHooks.userSessionHook.makeUserHooks(for: ClientProxyMock(.init()))
    }
    
    // MARK: - Calls
    
    @Test("No call can be started or joined from a chat, in either look", arguments: [false, true])
    func chat(hasCall: Bool) {
        let state = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], hasCall: hasCall).room.context.viewState
        for isNewLook in [false, true] {
            #expect(!normalApp.roomScreenHook.update(state).witlyShowsCallControls(isNewLook: isNewLook))
            #expect(witlyDev.roomScreenHook.update(state).witlyShowsCallControls(isNewLook: isNewLook) == (hasCall || !isNewLook))
        }
    }
    
    @Test
    func chatDetails() {
        let viewModel = RoomDetailsScreenViewModel(roomProxy: WitlyMadeUp.chats[0].roomProxy,
                                                   userSession: WitlyMadeUp.sessionWithPriya,
                                                   analyticsService: AnalyticsServiceMock(.init()),
                                                   userIndicatorController: UserIndicatorControllerMock(),
                                                   notificationSettingsProxy: NotificationSettingsProxyMock(with: .init()),
                                                   attributedStringBuilder: AttributedStringBuilder(mentionBuilder: MentionBuilder(), permalinkBuilder: .mock))
        var state = viewModel.context.viewState
        state.canJoinCall = true
        #expect(!normalApp.roomDetailsScreenHook.update(state).shortcuts.contains(.videoCall))
        #expect(!normalApp.roomDetailsScreenHook.update(state).shortcuts.contains(.voiceCall))
        #expect(witlyDev.roomDetailsScreenHook.update(state).shortcuts.contains(.videoCall))
    }
    
    @Test
    func pagesOfAPerson() {
        for (hooks, hasCalls) in [(normalApp, false), (witlyDev, true)] {
            let session = WitlyMadeUp.sessionWithPriya
            session.userHooks = hooks
            let member = RoomMemberDetailsScreenViewModel(userID: WitlyMadeUp.priya.id, roomProxy: WitlyMadeUp.chats[1].roomProxy, userSession: session,
                                                          analytics: AnalyticsServiceMock(.init()), userIndicatorController: UserIndicatorControllerMock())
            #expect(member.context.viewState.isCallingEnabled == hasCalls)
            let profile = UserProfileScreenViewModel(userID: WitlyMadeUp.priya.id, isPresentedModally: false, userSession: session,
                                                     analytics: AnalyticsServiceMock(.init()), userIndicatorController: UserIndicatorControllerMock())
            #expect(profile.context.viewState.isCallingEnabled == hasCalls)
        }
    }
    
    @Test("Nor from the row of a call in a chat, nor from the Phone app")
    func elsewhere() {
        #expect(!WitlyDevOnly.showsCalls)
    }
    
    // MARK: - Developer options
    
    @Test("Also not for somebody who had them before the update")
    func todaysSettings() {
        let userSettings = UserSettings.mock()
        userSettings.app.developerOptionsEnabled = true
        let viewModel = SettingsScreenViewModel(userSession: UserSessionMock(.init(userSettings: userSettings)),
                                                availableSessionsPublisher: .init([]), isInSecondaryWindow: false,
                                                userIndicatorController: UserIndicatorControllerMock())
        let state = viewModel.context.viewState
        #expect(state.showDeveloperOptions)
        #expect(!state.witlyShowsDeveloperOptions())
        #expect(state.witlyShowsDeveloperOptions(hasThem: true))
    }
    
    @Test("Neither on Help and about nor in Find a setting")
    func you() {
        var parameters = WitlyMadeUp.boardParameters()
        parameters.userSession.userSettings.app.developerOptionsEnabled = true
        #expect(!parameters.hasDeveloperOptions)
        let hidden = WitlyBoardCoordinator(parameters: parameters).hiddenSettings
        #expect(hidden.contains(.developerOptions))
        #expect(!WitlySetting.matching("Developer options", hidden: hidden).contains(.developerOptions))
        
        parameters.hasDeveloperOptions = true
        #expect(!WitlyBoardCoordinator(parameters: parameters).hiddenSettings.contains(.developerOptions))
    }
}
#endif

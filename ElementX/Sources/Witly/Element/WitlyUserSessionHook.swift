//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import MatrixRustSDK

/// Element's hooks for a signed-in user, with Witly's in place of some.
nonisolated struct WitlyUserSessionHook: UserSessionHookProtocol {
    /// Witly Dev has a row of its own there. Without somebody signed in, as on Element's own sign-in, Developer options ask `AppHooks` itself.
    var developerOptionsScreenHook: DeveloperOptionsScreenHookProtocol = DefaultDeveloperOptionsScreenHook()
    var showsCalls = WitlyDevOnly.showsCalls
    
    func makeUserHooks(for clientProxy: ClientProxyProtocol) -> UserHooks {
        #if !WITLY_DEV
        if !showsCalls {
            let noCalls = WitlyNoCallsHook()
            return UserHooks(roomScreenHook: noCalls, roomDetailsScreenHook: noCalls, roomMemberDetailsScreenHook: noCalls, userProfileScreenHook: noCalls,
                             createRoomScreenHook: WitlyCreateRoomScreenHook(), developerOptionsScreenHook: developerOptionsScreenHook)
        }
        #endif
        return UserHooks(createRoomScreenHook: WitlyCreateRoomScreenHook(), developerOptionsScreenHook: developerOptionsScreenHook)
    }
    
    func updateRestoredClient(_ client: ClientProtocol) async { }
    
    func configure(_ userSettings: UserSettings, forHomeserver homeserver: String) -> UserSettings {
        userSettings
    }
}

/// A new group is private, and with that encrypted. "Public" isn't offered. The same page makes a space, so a new one is private too.
struct WitlyCreateRoomScreenHook: CreateRoomScreenHookProtocol {
    func update(_ viewState: CreateRoomScreenViewState) -> CreateRoomScreenViewState {
        var viewState = viewState
        viewState.isPublicAccessAllowed = false
        return viewState
    }
    
    func update(_ createRoomParameters: CreateRoomParameters) -> CreateRoomParameters {
        createRoomParameters
    }
}

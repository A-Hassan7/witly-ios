//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What Witly Dev keeps for testers and the normal app doesn't have. Not a part of the redesign: it is the same in both looks.
nonisolated enum WitlyDevOnly {
    /// Starting a call, "Join" where one runs, and the sign of a call on a chat in a list. A debug build of the normal app
    /// has them with `WITLY_CALLS=1`.
    static let showsCalls = isOn("WITLY_CALLS")
    /// Developer options, and the seven taps on the version that show them. In a debug build of the normal app with
    /// `WITLY_DEVELOPER_OPTIONS=1`.
    static let showsDeveloperOptions = isOn("WITLY_DEVELOPER_OPTIONS")
    /// The rows for a privacy policy and terms, until Witly has its own to show. In a debug build of the normal app with
    /// `WITLY_POLICIES=1`.
    static let showsPolicies = isOn("WITLY_POLICIES")
    
    private static func isOn(_ variable: String) -> Bool {
        #if WITLY_DEV
        true
        #elseif DEBUG
        ProcessInfo.witlySetting(variable) == "1"
        #else
        false
        #endif
    }
}

// MARK: - Calls

// Witly Dev isn't built with this, so its release build has nothing by this name.
#if !WITLY_DEV
/// Takes the buttons for calls off a chat, its details and the two pages of a person.
struct WitlyNoCallsHook: RoomScreenHookProtocol, RoomDetailsScreenHookProtocol, RoomMemberDetailsScreenHookProtocol, UserProfileScreenHookProtocol {
    func update(_ viewState: RoomScreenViewState) -> RoomScreenViewState {
        var viewState = viewState
        viewState.isCallingEnabled = false
        return viewState
    }
    
    func update(_ viewState: RoomDetailsScreenViewState) -> RoomDetailsScreenViewState {
        var viewState = viewState
        viewState.isCallingEnabled = false
        return viewState
    }
    
    func update(_ viewState: RoomMemberDetailsScreenViewState) -> RoomMemberDetailsScreenViewState {
        var viewState = viewState
        viewState.isCallingEnabled = false
        return viewState
    }
    
    func update(_ viewState: UserProfileScreenViewState) -> UserProfileScreenViewState {
        var viewState = viewState
        viewState.isCallingEnabled = false
        return viewState
    }
    
    func supplementarySecurityRowsPublisher(roomProxy: JoinedRoomProxyProtocol) -> AnyPublisher<AnyView?, Never> {
        Just(nil).eraseToAnyPublisher()
    }
    
    func update(_ createRoomParameters: CreateRoomParameters) -> CreateRoomParameters {
        createRoomParameters
    }
}
#endif

nonisolated extension RoomSummary {
    /// The same chat, as if no call ran in it. The list draws the sign of a call from nothing else.
    var witlyWithoutCall: RoomSummary {
        RoomSummary(room: room,
                    id: id,
                    joinRequestType: joinRequestType,
                    isJoined: isJoined,
                    name: name,
                    isDirect: isDirect,
                    isSpace: isSpace,
                    avatarURL: avatarURL,
                    heroes: heroes,
                    activeMembersCount: activeMembersCount,
                    lastMessage: lastMessage,
                    lastMessageDate: lastMessageDate,
                    lastMessageState: lastMessageState,
                    unreadMessagesCount: unreadMessagesCount,
                    unreadMentionsCount: unreadMentionsCount,
                    unreadNotificationsCount: unreadNotificationsCount,
                    notificationMode: notificationMode,
                    canonicalAlias: canonicalAlias,
                    alternativeAliases: alternativeAliases,
                    hasOngoingCall: false,
                    activeCallIntent: nil,
                    isMarkedUnread: isMarkedUnread,
                    isFavourite: isFavourite,
                    isTombstoned: isTombstoned,
                    platform: platform,
                    serviceRoom: serviceRoom,
                    witlyIsInvitedByBot: witlyIsInvitedByBot)
    }
}

// MARK: - Developer options

extension SettingsScreenViewState {
    /// The row in today's settings. Without them it stays away, also if the taps showed it before an update.
    func witlyShowsDeveloperOptions(hasThem: Bool = WitlyDevOnly.showsDeveloperOptions) -> Bool {
        hasThem && showDeveloperOptions
    }
}

extension View {
    /// Seven taps show Developer options, and seven more hide them. A release build of the normal app has no such taps.
    func witlyDeveloperOptionsTaps(isOn: Bool = WitlyDevOnly.showsDeveloperOptions, perform action: @escaping () -> Void) -> some View {
        #if DEBUG || WITLY_DEV
        modifier(WitlyDeveloperOptionsTaps(isOn: isOn, action: action))
        #else
        self
        #endif
    }
}

#if DEBUG || WITLY_DEV
private struct WitlyDeveloperOptionsTaps: ViewModifier {
    let isOn: Bool
    let action: () -> Void
    
    func body(content: Content) -> some View {
        if isOn {
            content.onTapGesture(count: 7, perform: action)
        } else {
            content
        }
    }
}
#endif

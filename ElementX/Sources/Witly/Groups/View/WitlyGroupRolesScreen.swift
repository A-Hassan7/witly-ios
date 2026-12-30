//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Roles and permissions" of a group. The pages behind it are Element's.
struct WitlyGroupRolesScreen: View {
    @Bindable var context: RoomRolesAndPermissionsScreenViewModel.Context
    /// The app that the group comes from.
    let platform: WitlyPlatformIdentity
    /// Whether a bridge's account is in it. Then it comes from another app, also if that isn't known.
    let isFromAnotherApp: Bool
    
    @State private var oneTap = WitlyOneTap()
    
    private var state: RoomRolesAndPermissionsScreenViewState {
        context.viewState
    }
    
    init(context: RoomRolesAndPermissionsScreenViewModel.Context, members: [RoomMemberProxyProtocol]) {
        self.context = context
        platform = members.witlyPlatform
        isFromAnotherApp = members.contains { WitlyBridgeIdentity.isBridgeIdentity(userID: $0.userID) }
    }
    
    var body: some View {
        WitlyInChatPage(title: UntranslatedL10n.screenWitlyChatInfoRoles) {
            if let text = Self.onlyInWitly(platform: platform, isFromAnotherApp: isFromAnotherApp) {
                WitlyChatPageFoot(text: text)
            }
            roles
            if let permissions = state.permissions {
                WitlyBoardGroup(title: L10n.screenRoomRolesAndPermissionsPermissionsHeader) {
                    permissionRow(\.userAdd, L10n.screenRoomChangePermissionsInvitePeople, level: permissions.invite)
                    permissionRow(\.edit, UntranslatedL10n.screenWitlyRolesEditDetails, level: permissions.roomName)
                }
            }
            WitlyBoardGroup {
                WitlyBoardRow(icon: .compound(\.restart), title: L10n.screenRoomRolesAndPermissionsReset, isDanger: true, leads: false) {
                    context.send(viewAction: .reset)
                }
            }
        }
        .alert(item: $context.alertInfo)
        .onAppear { oneTap.appeared() }
    }
    
    /// Creators have no role of their own to change, as on Element's page.
    private var roles: some View {
        let isCreator = state.ownPowerLevel.role == .creator
        return WitlyBoardGroup(title: L10n.commonPeople) {
            row(\.admin, isCreator ? L10n.screenRoomRolesAndPermissionsAdminsAndOwners : L10n.screenRoomRolesAndPermissionsAdmins,
                value: (isCreator ? state.administratorsAndOwnersCount : state.administratorCount).map(String.init), .editRoles(.administrators))
                .accessibilityIdentifier(A11yIdentifiers.roomRolesAndPermissionsScreen.administrators)
            row(\.user, L10n.screenRoomRolesAndPermissionsModerators, value: state.moderatorCount.map(String.init), .editRoles(.moderators))
                .accessibilityIdentifier(A11yIdentifiers.roomRolesAndPermissionsScreen.moderators)
            if !isCreator {
                WitlyBoardRow(icon: .compound(\.userProfile), title: L10n.screenRoomRolesAndPermissionsChangeMyRole, leads: false) {
                    context.send(viewAction: .editOwnUserRole)
                }
            }
        }
    }
    
    private func permissionRow(_ icon: KeyPath<CompoundIcons, Image>, _ title: String, level: Int64) -> some View {
        row(icon, title, value: Self.whoMay(level: level), .editPermissions)
    }
    
    private func row(_ icon: KeyPath<CompoundIcons, Image>, _ title: String, value: String?, _ action: RoomRolesAndPermissionsScreenViewAction) -> some View {
        WitlyBoardRow(icon: .compound(icon), title: title, value: value) {
            oneTap.open { context.send(viewAction: action) }
        }
    }
    
    /// Nil for a group of Witly's own, as nobody manages it anywhere else.
    static func onlyInWitly(platform: WitlyPlatformIdentity, isFromAnotherApp: Bool) -> String? {
        if let app = platform.displayName {
            UntranslatedL10n.screenWitlyRolesOnlyWitly(app)
        } else if isFromAnotherApp {
            UntranslatedL10n.screenWitlyRolesOnlyWitlyNoApp
        } else {
            nil
        }
    }
    
    /// Who has a permission: "Admins", "Moderators" or "Members".
    static func whoMay(level: Int64) -> String {
        switch RoomRole(powerLevelValue: level) {
        case .user: L10n.screenRoomMemberListModeMembers
        case .moderator: L10n.screenRoomRolesAndPermissionsModerators
        case .administrator, .owner, .creator: L10n.screenRoomRolesAndPermissionsAdmins
        }
    }
}

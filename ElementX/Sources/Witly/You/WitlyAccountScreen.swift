//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Account: the user's profile, how they sign in, their devices, and the ways to leave.
struct WitlyAccountScreen: View {
    let context: WitlyAccountManagementScreenViewModel.Context
    let model: WitlyBoardModel
    let accountService: WitlyAccountServiceProtocol
    let onOpen: (WitlySetting) -> Void
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var identity = WitlyProfileIdentityState.loading
    
    var body: some View {
        WitlyPage(title: WitlySetting.account.title) {
            WitlyBoardGroup { profileRow }
            signInDetails
            WitlyBoardGroup {
                WitlyBoardRow(icon: WitlySetting.devices.icon, title: WitlySetting.devices.title, value: model.devicesText) { onOpen(.devices) }
                    .accessibilityIdentifier(WitlyDevicesA11yIdentifiers.settingsRow)
            }
            WitlyBoardGroup(foot: UntranslatedL10n.screenWitlyAccountLogOutFoot) {
                WitlyBoardRow(icon: .compound(\.leave), title: UntranslatedL10n.screenWitlyAccountLogoutTitle, leads: false,
                              isBusy: context.viewState.isCheckingLogout) {
                    context.send(viewAction: .logout)
                }
                .accessibilityIdentifier(WitlyAccountManagementA11yIdentifiers.logout)
            }
            if context.viewState.canDeleteAccount {
                WitlyBoardGroup {
                    WitlyBoardRow(icon: WitlySetting.deleteAccount.icon, title: WitlySetting.deleteAccount.title, isDanger: true) {
                        context.send(viewAction: .deleteAccount)
                    }
                    .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.settingsRow)
                }
            }
        }
        // 12 below it, 6 of them the page's own.
        .witlyMakesRoomForConnectionNotice(on: WitlyTokens.paper, space: 6)
        .task { await model.refreshDevices() }
        .task { identity = await WitlyProfileIdentityState(identity: try? accountService.identity()) }
    }
    
    /// With a larger picture than the shared row has room for.
    private var profileRow: some View {
        WitlySteadyButton { onOpen(.profile) } label: {
            if dynamicTypeSize.isAccessibilitySize {
                WitlyBoardRowLayout(isPicture: true) {
                    profileText
                } icon: {
                    picture(size: WitlyRowPicture.largeSize)
                } end: {
                    WitlyBoardChevron()
                }
            } else {
                HStack(spacing: 14) {
                    picture(size: 40)
                    profileText
                    WitlyBoardChevron()
                }
                .padding(.leading, 10)
                .padding(.trailing, WitlyTokens.Space.insideRowHorizontal)
                .padding(.vertical, WitlyTokens.Space.insideRowVertical)
                .frame(minHeight: 60)
                .contentShape(.rect)
            }
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(.profile))
    }
    
    private var profileText: some View {
        WitlyBoardRowText(title: WitlySetting.profile.title, value: model.profile.displayName)
    }
    
    private func picture(size: CGFloat) -> some View {
        LoadableAvatarImage(url: model.profile.avatarURL, name: model.profile.displayName, contentID: model.profile.id,
                            avatarSize: .custom(size), mediaProvider: model.mediaProvider)
            // It would grow with the text and take its room.
            .dynamicTypeSize(.large)
            .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var signInDetails: some View {
        switch identity {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 60)
                .accessibilityLabel(L10n.commonLoading)
        case .unavailable:
            WitlyBoardFoot(text: UntranslatedL10n.screenWitlyAccountIdentityUnavailable)
        case .available(let identity):
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyAccountSignInTitle, foot: UntranslatedL10n.screenWitlyAccountSignInFoot) {
                if let provider = identity.provider {
                    WitlyBoardRow(icon: .compound(\.user), title: UntranslatedL10n.screenWitlyProfileIdentityMethod, value: provider.displayName)
                        .accessibilityIdentifier(WitlyAccountManagementA11yIdentifiers.signInMethod)
                }
                if let email = identity.verifiedEmail {
                    WitlyBoardRow(icon: .compound(\.email), title: UntranslatedL10n.screenWitlyAccountIdentityEmail, value: email)
                        .accessibilityIdentifier(WitlyAccountManagementA11yIdentifiers.email)
                }
                if let phone = identity.verifiedPhone {
                    WitlyBoardRow(icon: .compound(\.voiceCall), title: UntranslatedL10n.screenWitlyAccountIdentityPhone, value: WitlyContactText.phone(phone))
                }
            }
        }
    }
}

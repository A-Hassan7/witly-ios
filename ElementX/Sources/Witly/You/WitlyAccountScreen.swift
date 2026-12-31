//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Account: how the user signs in, their devices, and the ways to leave.
struct WitlyAccountScreen: View {
    let context: WitlyAccountManagementScreenViewModel.Context
    let model: WitlyBoardModel
    let accountService: WitlyAccountServiceProtocol
    let onOpenDevices: () -> Void
    
    @State private var identity = WitlyProfileIdentityState.loading
    
    var body: some View {
        WitlyPage(title: WitlySetting.account.title) {
            signInDetails
            WitlyBoardGroup {
                WitlyBoardRow(icon: WitlySetting.devices.icon, title: WitlySetting.devices.title, value: model.devicesText, action: onOpenDevices)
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
        .task { await model.refreshDevices() }
        .task { identity = await WitlyProfileIdentityState(identity: try? accountService.identity()) }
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
                }
                if let email = identity.verifiedEmail {
                    WitlyBoardRow(icon: .compound(\.email), title: UntranslatedL10n.screenWitlyAccountIdentityEmail, value: email)
                }
                if let phone = identity.verifiedPhone {
                    WitlyBoardRow(icon: .compound(\.voiceCall), title: UntranslatedL10n.screenWitlyAccountIdentityPhone, value: WitlyContactText.phone(phone))
                }
            }
        }
    }
}

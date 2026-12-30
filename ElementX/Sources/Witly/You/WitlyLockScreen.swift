//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Lock Witly, once there is a PIN. Without one, Element's flow asks for a new one instead of opening this page, and with one
/// it asks for it first.
struct WitlyLockScreen: View {
    @ObservedObject var context: AppLockSetupSettingsScreenViewModel.Context
    
    var body: some View {
        WitlyPage(title: WitlySetting.lock.title) {
            WitlyPageHero(title: UntranslatedL10n.screenWitlySettingsLockTitle, message: UntranslatedL10n.screenWitlySettingsLockMessage) {
                WitlyPageHeroIcon(icon: \.lock)
            }
            WitlyBoardGroup {
                if context.viewState.supportsBiometrics {
                    WitlyToggleRow(icon: .system(context.viewState.biometryType.systemSymbol),
                                   title: context.viewState.enableBiometricsTitle, isOn: $context.enableBiometrics)
                        .onChange(of: context.enableBiometrics) {
                            context.send(viewAction: .enableBiometricsChanged)
                        }
                }
                WitlyBoardRow(icon: .compound(\.edit), title: UntranslatedL10n.screenWitlySettingsLockChange, leads: false) {
                    context.send(viewAction: .changePINCode)
                }
                .accessibilityIdentifier(A11yIdentifiers.appLockSetupSettingsScreen.changePIN)
                if !context.viewState.isMandatory {
                    WitlyBoardRow(icon: .compound(\.delete), title: L10n.screenAppLockSettingsRemovePin, isDanger: true, leads: false) {
                        context.send(viewAction: .disable)
                    }
                    .accessibilityIdentifier(A11yIdentifiers.appLockSetupSettingsScreen.removePIN)
                }
            }
        }
        .alert(item: $context.alertInfo)
    }
}

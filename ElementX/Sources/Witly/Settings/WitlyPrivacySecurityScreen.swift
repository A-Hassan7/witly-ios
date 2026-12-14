//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

enum WitlyPrivacySecurityA11yIdentifiers {
    static let settingsRow = "witly-settings-privacy_security"
}

struct WitlyPrivacySecurityScreen: View {
    @Bindable var context: WitlyPrivacySecurityScreenViewModel.Context
    
    var body: some View {
        Form {
            securitySection
            
            if context.viewState.showShareAnalytics {
                dataSharingSection
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlyPrivacySecurityTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private var securitySection: some View {
        Section {
            if context.viewState.showRecoveryCode {
                ListRow(label: .default(title: UntranslatedL10n.screenWitlyPrivacySecurityRecoveryCode,
                                        description: UntranslatedL10n.screenWitlyPrivacySecurityRecoveryCodeSubtitle,
                                        icon: \.key),
                        details: context.viewState.showRecoveryCodeBadge ? .icon(BadgeView(size: 10)) : nil,
                        kind: .navigationLink { context.send(viewAction: .recoveryCode) })
                    .accessibilityIdentifier(A11yIdentifiers.settingsScreen.secureBackup)
            }
            
            ListRow(label: .default(title: L10n.commonScreenLock,
                                    description: UntranslatedL10n.screenWitlyPrivacySecurityScreenLockSubtitle,
                                    icon: \.lock),
                    kind: .navigationLink { context.send(viewAction: .screenLock) })
                .accessibilityIdentifier(A11yIdentifiers.settingsScreen.screenLock)
        } header: {
            Text(UntranslatedL10n.screenWitlyPrivacySecuritySecuritySectionTitle)
                .compoundListSectionHeader()
        }
    }
    
    private var dataSharingSection: some View {
        Section {
            ListRow(label: .default(title: UntranslatedL10n.screenWitlyPrivacySecurityShareAnalytics,
                                    description: UntranslatedL10n.screenWitlyPrivacySecurityShareAnalyticsSubtitle,
                                    icon: \.chart),
                    kind: .navigationLink { context.send(viewAction: .shareAnalytics) })
                .accessibilityIdentifier(A11yIdentifiers.settingsScreen.analytics)
        } header: {
            Text(UntranslatedL10n.screenWitlyPrivacySecurityDataSharingSectionTitle)
                .compoundListSectionHeader()
        }
    }
}

// MARK: - Previews

struct WitlyPrivacySecurityScreen_Previews: PreviewProvider {
    static let viewModel = makeViewModel()
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyPrivacySecurityScreen(context: viewModel.context)
        }
    }
    
    static func makeViewModel() -> WitlyPrivacySecurityScreenViewModel {
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: "@alice:example.com"))))
        return WitlyPrivacySecurityScreenViewModel(userSession: userSession, appSettings: .volatile())
    }
}

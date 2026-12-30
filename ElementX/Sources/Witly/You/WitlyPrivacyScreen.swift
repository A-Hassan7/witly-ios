//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Privacy and lock. The switches are those of `WitlyPrivacySecurityScreen` and `AnalyticsSettingsScreen`, through the same
/// view models, and the rows lead to the same pages.
struct WitlyPrivacyScreen: View {
    @Environment(\.openURL) private var openURL
    let context: WitlyPrivacySecurityScreenViewModel.Context
    let analytics: AnalyticsSettingsScreenViewModel.Context
    let analyticsURL: URL?
    let model: WitlyBoardModel
    let holdsWorkingCode: () async -> Bool
    let onOpen: (WitlySetting) -> Void
    
    @State private var isTestingNotePresented = false
    @State private var isCodeWorking = false
    
    var body: some View {
        WitlyPage(title: WitlySetting.privacy.title) {
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyPrivacySecuritySecuritySectionTitle) {
                row(.lock, value: model.lockName)
                if context.viewState.showRecoveryCode {
                    row(.recovery, value: model.recoveryCodeText(holdsWorkingCode: isCodeWorking))
                }
                row(.blocked, value: model.blockedText)
            }
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyAskAreaSettingSection, foot: areaFoot) {
                WitlyToggleRow(icon: .compound(\.locationPin), title: UntranslatedL10n.screenWitlyAskAreaSettingTitle,
                               isOn: Binding { context.viewState.usesGeneralArea } set: { context.send(viewAction: .useGeneralArea($0)) })
            }
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyPrivacySecurityDataSharingSectionTitle) {
                if context.viewState.showShareAnalytics {
                    WitlyToggleRow(icon: .compound(\.chart), title: UntranslatedL10n.screenWitlyPrivacySecurityShareAnalytics,
                                   note: UntranslatedL10n.screenWitlyPrivacyAnalyticsNote,
                                   isOn: Binding { analytics.enableAnalytics } set: { _ in analytics.send(viewAction: .toggleAnalytics) })
                    if let analyticsURL {
                        WitlyBoardRow(icon: .compound(\.popOut), title: UntranslatedL10n.screenWitlyPrivacyAboutAnalytics, leads: false) {
                            openURL(analyticsURL)
                        }
                    }
                }
                WitlyBoardRow(icon: .compound(\.info), title: L10n.commonPrivacyPolicy, leads: false) { isTestingNotePresented = true }
            }
        }
        .onAppear { model.updateFromPhone() }
        // Again after every page behind this one, as the code may have been changed there.
        .task { isCodeWorking = await holdsWorkingCode() }
        .sheet(isPresented: $isTestingNotePresented) { WitlyTestingNote() }
    }
    
    private var areaFoot: String {
        [UntranslatedL10n.screenWitlyPrivacyAreaFoot, context.viewState.isLocationRefused ? UntranslatedL10n.screenWitlyAskAreaRefused : nil]
            .compactMap(\.self)
            .joined(separator: "\n\n")
    }
    
    private func row(_ setting: WitlySetting, value: String?) -> some View {
        WitlyBoardRow(icon: setting.icon, title: setting.title, value: value) { onOpen(setting) }
            .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(setting))
    }
}

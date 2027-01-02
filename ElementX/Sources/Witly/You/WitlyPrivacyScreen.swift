//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Privacy and lock. The switches are those of `WitlyPrivacySecurityScreen` and `AnalyticsSettingsScreen`, through the same
/// view models, and the rows lead to the same pages.
struct WitlyPrivacyScreen: View {
    let context: WitlyPrivacySecurityScreenViewModel.Context
    let analytics: AnalyticsSettingsScreenViewModel.Context
    let model: WitlyBoardModel
    let readMarks: WitlyReadMarksModel
    var hasPolicies = WitlyDevOnly.showsPolicies
    let onOpen: (WitlySetting) -> Void
    
    @State private var isTestingNotePresented = false
    
    var body: some View {
        WitlyPage(title: WitlySetting.privacy.title) {
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyPrivacySecuritySecuritySectionTitle) {
                row(.lock, value: model.lockName)
                if context.viewState.showRecoveryCode {
                    row(.recovery, value: model.recoveryCodeText)
                }
                row(.blocked, value: model.blockedText)
            }
            if readMarks.isShown(for: model.apps, hasNoApps: model.hasNoApps) {
                WitlyReadMarksGroup(readMarks: readMarks, apps: model.apps)
            }
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyAskAreaSettingSection, foot: areaFoot) {
                WitlyToggleRow(icon: .compound(\.locationPin), title: UntranslatedL10n.screenWitlyAskAreaSettingTitle,
                               isOn: Binding { context.viewState.usesGeneralArea } set: { context.send(viewAction: .useGeneralArea($0)) })
            }
            if context.viewState.showShareAnalytics || hasPolicies {
                WitlyBoardGroup(title: UntranslatedL10n.screenWitlyPrivacySecurityDataSharingSectionTitle) {
                    if context.viewState.showShareAnalytics {
                        WitlyToggleRow(icon: .compound(\.chart), title: UntranslatedL10n.screenWitlyPrivacySecurityShareAnalytics,
                                       note: UntranslatedL10n.screenWitlyPrivacyAnalyticsNote,
                                       isOn: Binding { analytics.enableAnalytics } set: { _ in analytics.send(viewAction: .toggleAnalytics) })
                    }
                    if hasPolicies {
                        WitlyBoardRow(icon: .compound(\.info), title: L10n.commonPrivacyPolicy, leads: false) { isTestingNotePresented = true }
                    }
                }
            }
        }
        .onAppear { model.updateFromPhone() }
        // Again after every page behind this one, as the code may have been changed there.
        .task { await model.refreshSavedCopy() }
        .task { await readMarks.keepCurrent() }
        // Also once the connection is back.
        .task(id: readMarks.isUnreachable) { await model.refreshApps() }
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Help and about.
struct WitlyHelpScreen: View {
    let appSettings: AppSettings
    let canReport: Bool
    /// Whether seven taps on the version show Developer options.
    var hasDeveloperOptions = WitlyDevOnly.showsDeveloperOptions
    var hasPolicies = WitlyDevOnly.showsPolicies
    var version = "\(InfoPlistReader.main.bundleShortVersionString) (\(InfoPlistReader.main.bundleVersion))"
    let onOpen: (WitlySetting) -> Void
    
    @State private var showsDeveloperOptions = false
    @State private var isTestingNotePresented = false
    
    var body: some View {
        WitlyPage(title: WitlySetting.help.title) {
            WitlyPageHero(title: "Witly") { logo }
            if canReport {
                WitlyBoardGroup { row(.report) }
            }
            if hasPolicies {
                WitlyBoardGroup(title: UntranslatedL10n.screenWitlySettingsAbout) {
                    WitlyBoardRow(icon: .compound(\.info), title: L10n.commonPrivacyPolicy, leads: false) { isTestingNotePresented = true }
                    WitlyBoardRow(icon: .compound(\.document), title: UntranslatedL10n.screenWitlySettingsTerms, leads: false) { isTestingNotePresented = true }
                }
            }
            WitlyBoardGroup {
                WitlyBoardRow(icon: .compound(\.info), title: UntranslatedL10n.screenWitlySettingsVersion, value: version)
                    .witlyDeveloperOptionsTaps(isOn: hasDeveloperOptions) { appSettings.developerOptionsEnabled.toggle() }
                if hasDeveloperOptions, showsDeveloperOptions {
                    row(.developerOptions)
                }
            }
        }
        .onReceive(appSettings.developerOptionsEnabledPublisher) { showsDeveloperOptions = $0 }
        .sheet(isPresented: $isTestingNotePresented) { WitlyTestingNote() }
    }
    
    /// The app's icon: Dub on cream, whichever mascot and colour the user chose.
    private var logo: some View {
        WitlyMascotView(.idea, size: 66)
            .environment(\.witlyMascot, .dub)
            .environment(\.witlyAccent, .coral)
            .frame(width: 84, height: 84)
            .background(WitlyTokens.OnAccent.mascotBody, in: .rect(cornerRadius: 19))
    }
    
    private func row(_ setting: WitlySetting) -> some View {
        WitlyBoardRow(icon: setting.icon, title: setting.title) { onOpen(setting) }
            .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(setting))
    }
}

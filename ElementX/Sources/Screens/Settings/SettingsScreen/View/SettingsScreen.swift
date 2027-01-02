//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SFSafeSymbols
import SwiftUI

struct SettingsScreen: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.witlyIsInTab) private var witlyIsInTab // WITLY SEAM (bar)
    @Bindable var context: SettingsScreenViewModel.Context
    
    var body: some View {
        Form {
            // WITLY SEAM (settings IA): Profile / Connected apps + Account / App / Help.
            profileSection
            
            accountManagementSection
            
            manageMyAppSection
            
            generalSection
        }
        .compoundList()
        .navigationTitle(L10n.commonSettings)
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .large)
        .toolbarVisibility(context.viewState.navigationBarVisibility, for: .navigationBar)
        .toolbar { toolbar }
        .onAppear { // WITLY SEAM (bar): the page is made long before it is seen.
            if witlyIsInTab {
                context.send(viewAction: .witlyAppeared)
            }
        }
        .sheet(isPresented: $context.isPresentingStatusPicker) {
            SettingsScreenUserStatusPickerView { action in
                context.send(viewAction: .userStatus(action))
            }
            .presentationDetents([.medium])
            .presentationBackground(.compound.bgCanvasDefault)
        }
    }
    
    private var profileRow: some View {
        ListRow(kind: .custom {
            Button {
                context.send(viewAction: .userDetails)
            } label: {
                // Stacked at accessibility text sizes, so the name isn't broken mid-word.
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    LoadableAvatarImage(url: context.viewState.userProfile.avatarURL,
                                        name: context.viewState.userProfile.displayName,
                                        contentID: context.viewState.userProfile.id,
                                        avatarSize: .user(on: .settings),
                                        mediaProvider: context.mediaProvider)
                        .accessibilityHidden(true)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(profileTitle)
                            
                            if let statusEmoji = context.viewState.userProfile.status.displayed?.emoji {
                                Text(String(statusEmoji))
                            }
                        }
                        .font(.compound.headingMD)
                        .foregroundColor(.compound.textPrimary)
                        
                        Text(context.viewState.showUserStatusInput
                            ? UntranslatedL10n.screenWitlySettingsProfileSubtitle : UntranslatedL10n.screenWitlyProfileTitle)
                            .font(.compound.bodyMD)
                            .foregroundColor(.compound.textSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    
                    if !dynamicTypeSize.isAccessibilitySize {
                        Spacer()
                        
                        ListRowAccessory.navigationLink
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, ListRowPadding.horizontal)
                .padding(.vertical, 8)
            }
            .accessibilityIdentifier(A11yIdentifiers.settingsScreen.profile) // WITLY SEAM (account tests)
        })
    }
    
    private var profileTitle: String {
        guard let displayName = context.viewState.userProfile.displayName, !displayName.isEmpty else {
            return UntranslatedL10n.screenWitlyProfileTitle
        }
        return displayName
    }
    
    private var profileSection: some View {
        Section {
            profileRow
            
            if context.viewState.showUserStatusInput {
                SettingsScreenUserStatusRow(mode: context.viewState.userStatusRowMode) { action in
                    context.send(viewAction: .userStatus(action))
                }
            }
        }
    }
    
    private var accountManagementSection: some View {
        Section {
            WitlyConnectedAppsRow {
                context.send(viewAction: .witlyPlatforms)
            }
            
            // WITLY SEAM (knows): see PATCHES.md.
            WitlyKnowsRow {
                context.send(viewAction: .witlyKnows)
            }
            .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.settingsRow)
            
            ListRow(label: .default(title: UntranslatedL10n.screenWitlyAccountTitle,
                                    icon: \.userProfile),
                    kind: .navigationLink {
                        context.send(viewAction: .witlyAccountManagement)
                    })
                    .accessibilityIdentifier(WitlyAccountManagementA11yIdentifiers.settingsRow)
        }
    }
    
    private var manageMyAppSection: some View {
        Section {
            // WITLY SEAM (appearance): see PATCHES.md.
            ListRow(label: .default(title: L10n.commonAppearance,
                                    icon: \.preferences),
                    kind: .navigationLink {
                        context.send(viewAction: .witlyAppearance)
                    })
                    .accessibilityIdentifier(WitlyAppearanceA11yIdentifiers.settingsRow)
            
            ListRow(label: .default(title: L10n.screenNotificationSettingsTitle,
                                    icon: \.notifications),
                    kind: .navigationLink {
                        context.send(viewAction: .notifications)
                    })
                    .accessibilityIdentifier(A11yIdentifiers.settingsScreen.notifications)
            
            // WITLY SEAM: replaces the Screen lock / Encryption rows, see PATCHES.md.
            ListRow(label: .default(title: UntranslatedL10n.screenWitlyPrivacySecurityTitle,
                                    icon: \.lock),
                    details: context.viewState.securitySectionMode == .secureBackup && context.viewState.showSecuritySectionBadge
                        ? .icon(securitySectionBadge) : nil,
                    kind: .navigationLink {
                        context.send(viewAction: .witlyPrivacySecurity)
                    })
                    .accessibilityIdentifier(WitlyPrivacySecurityA11yIdentifiers.settingsRow)
            
            // WITLY SEAM (devices): see PATCHES.md.
            ListRow(label: .default(title: UntranslatedL10n.screenWitlyDevicesTitle,
                                    icon: \.mobile),
                    kind: .navigationLink {
                        context.send(viewAction: .witlyDevices)
                    })
                    .accessibilityIdentifier(WitlyDevicesA11yIdentifiers.settingsRow)
            
            if context.viewState.showBlockedUsers {
                ListRow(label: .default(title: L10n.commonBlockedUsers,
                                        icon: \.block),
                        kind: .navigationLink {
                            context.send(viewAction: .blockedUsers)
                        })
                        .accessibilityIdentifier(WitlyPrivacySecurityA11yIdentifiers.blockedUsersRow)
            }
            
            if context.viewState.showLinkNewDeviceButton {
                ListRow(label: .default(title: L10n.commonLinkNewDevice,
                                        icon: \.devices),
                        kind: .navigationLink {
                            context.send(viewAction: .linkNewDevice)
                        })
            }
        } header: {
            Text(UntranslatedL10n.screenWitlySettingsSectionApp)
                .compoundListSectionHeader()
        }
    }
    
    private var generalSection: some View {
        Section {
            if context.viewState.isBugReportServiceEnabled {
                ListRow(label: .default(title: L10n.commonReportAProblem,
                                        icon: \.chatProblem),
                        kind: .navigationLink {
                            context.send(viewAction: .reportBug)
                        })
                        .accessibilityIdentifier(A11yIdentifiers.settingsScreen.reportBug)
            }
            
            ListRow(label: .default(title: UntranslatedL10n.screenWitlySettingsAbout,
                                    icon: \.info),
                    kind: .navigationLink {
                        context.send(viewAction: .about)
                    })
                    .accessibilityIdentifier(A11yIdentifiers.settingsScreen.about)
            
            // WITLY SEAM (developer): the only developer entry; Labs and the Advanced controls nest inside it.
            if context.viewState.witlyShowsDeveloperOptions() { // WITLY SEAM (dev only)
                ListRow(label: .default(title: L10n.commonDeveloperOptions,
                                        icon: \.code),
                        kind: .navigationLink {
                            context.send(viewAction: .developerOptions)
                        })
                        .accessibilityIdentifier(A11yIdentifiers.settingsScreen.developerOptions)
            }
        } header: {
            Text(UntranslatedL10n.screenWitlySettingsSectionHelp)
                .compoundListSectionHeader()
        } footer: {
            versionSection
        }
    }
    
    private var versionSection: some View {
        VStack(spacing: 0) {
            versionText
                .frame(maxWidth: .infinity)
        }
        .compoundListSectionFooter()
        .textSelection(.enabled)
        .padding(.top, 24)
        .witlyDeveloperOptionsTaps { // WITLY SEAM (dev only)
            context.send(viewAction: .enableDeveloperOptions)
        }
    }
    
    private var versionText: Text {
        // Let's not snapshot a changing version string.
        let shortVersion = ProcessInfo.isRunningTests ? "0.0.0" : InfoPlistReader.main.bundleShortVersionString
        let version = ProcessInfo.isRunningTests ? "1" : InfoPlistReader.main.bundleVersion
        return Text(L10n.settingsVersionNumber(shortVersion, version))
    }
    
    @ToolbarContentBuilder // WITLY SEAM (bar): for the `if`.
    private var toolbar: some ToolbarContent {
        if !witlyIsInTab { // WITLY SEAM (bar): a tab has nothing to close.
            ToolbarItem(placement: .primaryAction) {
                ToolbarButton(role: .close) { context.send(viewAction: .close) }
                    .accessibilityIdentifier(A11yIdentifiers.settingsScreen.done)
            }
        }
    }
    
    @ViewBuilder
    private var securitySectionBadge: some View {
        if context.viewState.showSecuritySectionBadge {
            BadgeView(size: 10)
        }
    }
}

// MARK: - Previews

@available(iOS 26.0, *)
struct SettingsScreen_Previews: PreviewProvider, TestablePreview {
    static let viewModel = makeViewModel()
    static let bugReportDisabledViewModel = makeViewModel(isBugReportServiceEnabled: false)
    
    static var previews: some View {
        ElementNavigationStack {
            SettingsScreen(context: viewModel.context)
        }
        .frame(height: 1100)
        .previewLayout(.sizeThatFits)
        .previewDisplayName("Default")
        
        ElementNavigationStack {
            SettingsScreen(context: bugReportDisabledViewModel.context)
        }
        .frame(height: 1050)
        .previewLayout(.sizeThatFits)
        .previewDisplayName("Bug report disabled")
    }
    
    static func makeViewModel(isBugReportServiceEnabled: Bool = true) -> SettingsScreenViewModel {
        let userSettings = UserSettings.mock()
        if !isBugReportServiceEnabled {
            userSettings.account.bugReportRageshakeConfiguration.applyRemoteValue(.disabled)
        }
        let userSession = UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: "@alice:example.com",
                                                                                   deviceID: "AAAAAAAAAAA",
                                                                                   displayName: "Alice Liddell",
                                                                                   status: .mockFocussing)),
                                                userSettings: userSettings))
        return SettingsScreenViewModel(userSession: userSession,
                                       availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                       isInSecondaryWindow: false,
                                       userIndicatorController: UserIndicatorControllerMock())
    }
}

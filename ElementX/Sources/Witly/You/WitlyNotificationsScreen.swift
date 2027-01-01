//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI
import UniformTypeIdentifiers

/// Whether this phone shows alerts, with which sound, and one rule for all chats. The switches and the sound are those of
/// `NotificationSettingsScreen`, through the same view model.
struct WitlyNotificationsScreen: View {
    @Environment(\.openURL) private var openURL
    @Bindable var context: NotificationSettingsScreenViewModel.Context
    let rules: WitlyNotificationRules
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (WitlySetting) -> Void
    let onOpenChat: (String) -> Void
    
    var body: some View {
        WitlyPage(title: WitlySetting.notifications.title) {
            if rules.usual == .different {
                WitlyDifferentRulesHero(rules: rules)
            } else {
                thisPhone
                if context.viewState.witlyShowsAlerts {
                    if context.viewState.customToneSelectionEnabled {
                        WitlyBoardGroup {
                            row(.sound, value: context.viewState.selectedAlertTone.witlyName)
                        }
                    }
                    allDevices
                    if !rules.chats.isEmpty {
                        chats
                    }
                    WitlyBoardFoot(text: UntranslatedL10n.screenWitlySettingsAlertsMuteHint)
                }
            }
        }
        .task { await rules.load() }
        .alert(item: $context.alertInfo)
        .track(screen: .SettingsNotifications)
    }
    
    private var thisPhone: some View {
        let isOn = context.viewState.witlyShowsAlerts
        let isBlocked = isOn && context.viewState.isSystemPermissionDenied
        let isPhone = UIDevice.current.isPhone
        let foot: String? = if !isOn {
            isPhone ? UntranslatedL10n.screenWitlySettingsAlertsOffIphone : UntranslatedL10n.screenWitlySettingsAlertsOffIpad
        } else if isBlocked {
            isPhone ? UntranslatedL10n.screenWitlySettingsAlertsBlockedIphone : UntranslatedL10n.screenWitlySettingsAlertsBlockedIpad
        } else {
            nil
        }
        return WitlyBoardGroup(foot: foot) {
            WitlyToggleRow(icon: isOn ? WitlySetting.notifications.icon : .compound(\.notificationsOff),
                           title: WitlySetting.notifications.title,
                           note: isPhone ? UntranslatedL10n.screenWitlyLookOnThisIphone : UntranslatedL10n.screenWitlyLookOnThisIpad,
                           isOn: Binding { isOn } set: { context.send(viewAction: .notificationsToggleChanged($0)) })
            if isBlocked {
                WitlyBoardRow(icon: .compound(\.popOut),
                              title: isPhone ? UntranslatedL10n.screenWitlySettingsAlertsOpenIphone : UntranslatedL10n.screenWitlySettingsAlertsOpenIpad,
                              leads: false) {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        openURL(url)
                    }
                }
            }
            if isOn {
                WitlyToggleRow(icon: .compound(\.visibilityOn), title: UntranslatedL10n.screenWitlySettingsAlertsText,
                               note: UntranslatedL10n.screenWitlySettingsAlertsTextNote,
                               isOn: binding(\.witlyShowsMessageText, sends: .witlyShowsMessageTextChanged))
            }
        }
    }
    
    private var allDevices: some View {
        WitlyBoardGroup(title: UntranslatedL10n.screenWitlySettingsAlertsAllDevices) {
            row(.allChats, value: rules.chosen?.witlyName)
            WitlyToggleRow(icon: .compound(\.plus), title: L10n.screenNotificationSettingsInviteForMeLabel,
                           isOn: binding(\.invitationsEnabled, sends: .invitationsChanged))
                .disabled(context.viewState.settings?.invitationsEnabled == nil)
            WitlyToggleRow(icon: .compound(\.chat), title: UntranslatedL10n.screenWitlySettingsAlertsEveryone,
                           note: UntranslatedL10n.screenWitlySettingsAlertsEveryoneNote,
                           isOn: binding(\.roomMentionsEnabled, sends: .roomMentionChanged))
                .disabled(context.viewState.settings?.roomMentionsEnabled == nil)
        }
        .allowsHitTesting(!context.viewState.applyingChange)
    }
    
    private var chats: some View {
        WitlyBoardGroup(title: UntranslatedL10n.screenWitlySettingsAlertsOwnRule, hasPictures: true) {
            ForEach(rules.chats) { chat in
                WitlyBoardRow(icon: .picture(AnyView(WitlyRowPicture(avatar: chat.avatar, size: 28, grows: true, mediaProvider: mediaProvider))),
                              title: chat.name, value: chat.mode.witlyName) { onOpenChat(chat.id) }
            }
        }
    }
    
    private func row(_ setting: WitlySetting, value: String?) -> some View {
        WitlyBoardRow(icon: setting.icon, title: setting.title, value: value) { onOpen(setting) }
            .accessibilityIdentifier(WitlyBoardA11yIdentifiers.setting(setting))
    }
    
    /// Sends the action only when the user moves the switch, not when a new value comes in.
    private func binding(_ value: WritableKeyPath<NotificationSettingsScreenViewStateBindings, Bool>,
                         sends action: NotificationSettingsScreenViewAction) -> Binding<Bool> {
        Binding { context.viewState.bindings[keyPath: value] } set: {
            context[dynamicMember: value] = $0
            context.send(viewAction: action)
        }
    }
}

/// Before anything else where the rules differ: what one rule for all chats does to them.
private struct WitlyDifferentRulesHero: View {
    let rules: WitlyNotificationRules
    
    @State private var hasFailed = false
    
    var body: some View {
        WitlyPageHero(title: UntranslatedL10n.screenWitlySettingsAlertsDifferentTitle,
                      message: UntranslatedL10n.screenWitlySettingsAlertsDifferentMessage) {
            WitlyPageHeroIcon(icon: \.notifications)
        } action: {
            WitlyMainButton(title: L10n.actionContinue, isBusy: rules.saving != nil) {
                Task { hasFailed = await !rules.use(.allMessages) }
            }
            .disabled(rules.saving != nil)
            .accessibilityIdentifier(A11yIdentifiers.notificationSettingsScreen.fixMismatchConfiguration)
        }
        .alert(L10n.commonError, isPresented: $hasFailed) { } message: {
            Text(L10n.screenNotificationSettingsFailedFixingConfiguration)
        }
    }
}

/// The usual rule for every chat without one of its own.
struct WitlyAllChatsRuleScreen: View {
    let rules: WitlyNotificationRules
    
    /// The one that couldn't be saved.
    @State private var failed: RoomNotificationModeProxy?
    
    var body: some View {
        WitlyPage(title: WitlySetting.allChats.title) {
            if rules.usual == .different {
                WitlyDifferentRulesHero(rules: rules)
            } else {
                WitlyBoardGroup(title: UntranslatedL10n.screenWitlySettingsAlertsTellMe,
                                foot: UntranslatedL10n.screenWitlySettingsAlertsAllChatsFoot, hasIcons: false) {
                    ForEach([RoomNotificationModeProxy.allMessages, .mentionsAndKeywordsOnly], id: \.self) { mode in
                        WitlyChoiceRow(title: mode.witlyName, isSelected: rules.chosen == mode) { choose(mode) }
                    }
                }
                .disabled(rules.usual == .loading)
                if !rules.canAlertForMentionsOnly {
                    WitlyBoardFoot(text: UntranslatedL10n.screenWitlySettingsAlertsEncryptedFoot)
                }
            }
        }
        .task { await rules.load() }
        .alert(L10n.commonError, isPresented: Binding { failed != nil } set: {
            if !$0 {
                failed = nil
            }
        }, presenting: failed) { mode in
            Button(L10n.actionCancel, role: .cancel) { }
            Button(L10n.actionRetry) { choose(mode) }
        } message: { _ in
            Text(L10n.screenNotificationSettingsEditFailedUpdatingDefaultMode)
        }
    }
    
    private func choose(_ mode: RoomNotificationModeProxy) {
        Task {
            if await !rules.use(mode) {
                failed = mode
            }
        }
    }
}

/// The sound of an alert on this phone.
struct WitlySoundScreen: View {
    @Bindable var context: NotificationSettingsScreenViewModel.Context
    
    var body: some View {
        WitlyPage(title: WitlySetting.sound.title) {
            WitlyBoardGroup(foot: UIDevice.current.isPhone ? UntranslatedL10n.screenWitlySettingsSoundFootIphone : UntranslatedL10n.screenWitlySettingsSoundFootIpad,
                            hasIcons: false) {
                WitlyBoardRow(icon: .compound(\.plus), title: UntranslatedL10n.screenWitlySettingsSoundOwn, leads: false) {
                    context.shouldShowCustomAlertTonePicker = true
                }
                ForEach(context.viewState.availableCustomTones, id: \.filename) { tone in
                    choice(tone)
                    WitlyBoardRow(icon: .compound(\.delete), title: UntranslatedL10n.screenWitlySettingsSoundDelete(tone.label), leads: false) {
                        context.send(viewAction: .deleteCustomAlertTones([tone]))
                    }
                }
            }
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlySettingsSounds, hasIcons: false) {
                ForEach(NotificationToneManager.allDefaultAlerts, id: \.filename) { choice($0) }
            }
        }
        .fileImporter(isPresented: $context.shouldShowCustomAlertTonePicker,
                      allowedContentTypes: [.mp3, .aiff, .wav, UTType("com.apple.m4a-audio"), UTType("com.apple.coreaudio-format")].compactMap(\.self)) {
            context.send(viewAction: .addedCustomAlertTone($0))
        }
    }
    
    private func choice(_ tone: NotificationTone) -> some View {
        WitlyChoiceRow(title: tone.witlyName, isSelected: context.viewState.selectedAlertTone == tone) {
            context.send(viewAction: .selectAlertTone(tone))
        }
    }
}

// MARK: - Words

extension RoomNotificationModeProxy {
    var witlyName: String {
        switch self {
        case .allMessages: L10n.screenNotificationSettingsEditModeAllMessages
        case .mentionsAndKeywordsOnly: UntranslatedL10n.screenWitlySettingsAlertsMentions
        case .mute: UntranslatedL10n.screenWitlySettingsAlertsMuted
        }
    }
}

extension NotificationSettingsScreenViewState {
    /// Off until the user was asked, as the Board says it too: turning it on is what asks. If the phone then says no, the switch
    /// stays on and the page says who blocks them.
    var witlyShowsAlerts: Bool {
        bindings.enableNotifications && systemPermission != .notDetermined
    }
}

extension NotificationTone {
    /// The two sounds that come with the app are named after Element.
    var witlyName: String {
        guard storageLocationRoot == .appBundle else { return label }
        return filename == NotificationTone.default.filename
            ? UntranslatedL10n.screenWitlySettingsSoundWitly : UntranslatedL10n.screenWitlySettingsSoundFade
    }
}

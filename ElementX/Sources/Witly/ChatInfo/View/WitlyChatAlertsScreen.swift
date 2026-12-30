//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The notifications of one chat. What a choice does is that of Element's `RoomNotificationSettingsScreenViewModel`.
struct WitlyChatAlertsScreen: View {
    @Bindable var context: RoomNotificationSettingsScreenViewModel.Context
    /// Kept from the first time, as the coordinator can be asked for its screen again.
    @State var alerts: WitlyChatAlerts
    let room: RoomDetails
    let mediaProvider: MediaProviderProtocol?
    
    private var state: RoomNotificationSettingsScreenViewState {
        context.viewState
    }
    
    private var isMuted: Bool {
        guard case .loaded(let settings) = state.notificationSettingsState else { return false }
        return settings.mode == .mute
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                WitlyChatPageHero(title: room.name ?? "", messages: [UntranslatedL10n.screenWitlyChatAlertsMessage]) {
                    RoomAvatarImage(avatar: room.avatar, avatarSize: .custom(72), mediaProvider: mediaProvider)
                }
                choices
                WitlyTextButton(title: UntranslatedL10n.screenWitlyChatAlertsSettings) {
                    context.send(viewAction: .customSettingFootnoteLinkTapped)
                }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, 24)
        }
        .witlyChatPage(title: L10n.screenRoomDetailsNotificationTitle)
        .witlyMutedNotice(alerts, hasProblem: context.alertInfo != nil)
        .onChange(of: isMuted) { _, isMuted in alerts.changed(isMuted: isMuted) }
        .alert(item: $context.alertInfo)
        .track(screen: .RoomNotifications)
        .task { await alerts.loadUsualMode() }
    }
    
    private var choices: some View {
        VStack(alignment: .leading, spacing: 8) {
            WitlyBoardHeading(title: UntranslatedL10n.screenWitlyChatAlertsHeading)
            VStack(spacing: 0) {
                ForEach(WitlyChatAlertChoice.all, id: \.self) { choice in
                    if choice != WitlyChatAlertChoice.all.first {
                        WitlyTokens.edge
                            .frame(height: 1)
                            .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
                    }
                    WitlyChatAlertRow(title: choice.title(usualMode: alerts.usualMode), note: note(for: choice),
                                      isSelected: state.witlyChoice == choice) { choose(choice) }
                }
            }
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
            .clipShape(.rect(cornerRadius: WitlyTokens.Radius.group))
            .disabled(!state.notificationSettingsState.isLoaded || state.pendingCustomMode != nil || state.isRestoringDefaultSetting)
        }
    }
    
    /// Element's warning that alerts for mentions don't work everywhere in an encrypted chat.
    private func note(for choice: WitlyChatAlertChoice) -> String? {
        guard case .own(let mode) = choice else { return nil }
        return state.description(mode: mode)
    }
    
    private func choose(_ choice: WitlyChatAlertChoice) {
        guard choice != state.witlyChoice else { return }
        switch choice {
        case .usual:
            context.allowCustomSetting = false
            context.send(viewAction: .changedAllowCustomSettings)
        case .own(let mode):
            if mode == .mute, case .loaded(let settings) = state.notificationSettingsState {
                alerts.willMute(from: settings)
            }
            context.send(viewAction: .setCustomMode(mode))
        }
    }
}

private struct WitlyChatAlertRow: View {
    @Environment(\.witlyAccent) private var accent
    
    let title: String
    let note: String?
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: WitlyBoardRow.iconSpacing) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(isSelected ? accent.text : WitlyTokens.ink)
                    if let note {
                        Text(note)
                            .font(WitlyTokens.Fonts.note)
                            .foregroundStyle(WitlyTokens.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    CompoundIcon(\.check)
                        .foregroundStyle(accent.text)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, WitlyTokens.Space.insideRowVertical)
            .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
            .frame(minHeight: WitlyTokens.rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

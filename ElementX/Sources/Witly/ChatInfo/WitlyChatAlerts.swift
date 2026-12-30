//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// How a chat notifies, besides what Element's view models do: the usual rule by name, and "Undo" after muting.
@Observable
final class WitlyChatAlerts {
    /// What applies to a chat without a rule of its own. Nil until it is known.
    private(set) var usualMode: RoomNotificationModeProxy?
    /// Whether the notice "Muted in Witly" shows.
    private(set) var showsMuted = false
    var isUndoFailed = false
    
    @ObservationIgnored private let roomProxy: JoinedRoomProxyProtocol
    @ObservationIgnored private let settings: NotificationSettingsProxyProtocol
    /// The rule before the user muted the chat here.
    @ObservationIgnored private var previous: (mode: RoomNotificationModeProxy, isUsual: Bool)?
    
    init(roomProxy: JoinedRoomProxyProtocol, settings: NotificationSettingsProxyProtocol) {
        self.roomProxy = roomProxy
        self.settings = settings
    }
    
    func loadUsualMode() async {
        let info = roomProxy.infoPublisher.value
        // As Element asks: a chat with exactly two active members, whether or not it is direct.
        usualMode = await settings.getDefaultRoomNotificationMode(isEncrypted: info.isEncrypted, isOneToOne: info.activeMembersCount == 2)
    }
    
    /// The user asked to mute the chat, which had these settings.
    func willMute(from settings: RoomNotificationSettingsProxyProtocol) {
        guard settings.mode != .mute else { return }
        previous = (settings.mode, settings.isDefault)
    }
    
    /// Says so only after the user muted it here, not when it happened on another device.
    func changed(isMuted: Bool) {
        if isMuted {
            showsMuted = previous != nil
        } else {
            dismissNotice()
        }
    }
    
    func dismissNotice() {
        showsMuted = false
        previous = nil
    }
    
    /// Brings back the very rule from before, which Element's own unmute doesn't.
    func undo() async {
        guard let previous else { return }
        dismissNotice()
        do {
            if previous.isUsual {
                try await settings.restoreDefaultNotificationMode(roomId: roomProxy.id)
            } else {
                try await settings.setNotificationMode(roomId: roomProxy.id, mode: previous.mode)
            }
        } catch {
            MXLog.error("Failed bringing back the rule of a chat with error: \(error)")
            isUndoFailed = true
        }
    }
}

enum WitlyChatAlertChoice: Hashable {
    /// The one for all chats of its kind.
    case usual
    case own(RoomNotificationModeProxy)
    
    static let all: [WitlyChatAlertChoice] = [.usual, .own(.allMessages), .own(.mentionsAndKeywordsOnly), .own(.mute)]
    
    func title(usualMode: RoomNotificationModeProxy?) -> String {
        switch self {
        case .usual: usualMode.map { UntranslatedL10n.screenWitlyChatAlertsUsualMode($0.witlyName) } ?? UntranslatedL10n.screenWitlyChatAlertsUsual
        case .own(.mute): UntranslatedL10n.screenWitlyChatAlertsMute
        case .own(let mode): mode.witlyName
        }
    }
}

extension RoomNotificationSettingsScreenViewState {
    /// What is ticked: at once what the user tapped, while it is being saved. Nil while the settings aren't known.
    var witlyChoice: WitlyChatAlertChoice? {
        if let pendingCustomMode { return .own(pendingCustomMode) }
        if isRestoringDefaultSetting { return .usual }
        guard case .loaded(let settings) = notificationSettingsState else { return nil }
        return settings.isDefault ? .usual : .own(settings.mode)
    }
}

extension RoomNotificationModeProxy {
    var witlyName: String {
        switch self {
        case .allMessages: UntranslatedL10n.screenWitlyChatAlertsAll
        case .mentionsAndKeywordsOnly: UntranslatedL10n.screenWitlyChatAlertsMentions
        case .mute: UntranslatedL10n.screenWitlyChatAlertsMuted
        }
    }
}

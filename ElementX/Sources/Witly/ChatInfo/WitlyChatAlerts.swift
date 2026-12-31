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
    @ObservationIgnored private let stay: Duration
    /// The rule before the user muted the chat here.
    @ObservationIgnored private var previous: (mode: RoomNotificationModeProxy, isUsual: Bool)?
    /// Not the view's, which would stop it when another page opens and start it again on the way back.
    @ObservationIgnored private var noticeEnd: Task<Void, Never>?
    
    init(roomProxy: JoinedRoomProxyProtocol, settings: NotificationSettingsProxyProtocol, stay: Duration = WitlyTokens.Stay.messageWithUndo) {
        self.roomProxy = roomProxy
        self.settings = settings
        self.stay = stay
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
    
    /// Something went wrong. If that was the muting, a mute from another device later isn't the user's here.
    func muteMayHaveFailed() {
        guard !showsMuted, !isUndoFailed else { return }
        previous = nil
    }
    
    /// Says so only after the user muted it here, not when it happened on another device.
    func changed(isMuted: Bool) {
        guard isMuted, previous != nil else { return dismissNotice() }
        showsMuted = true
        noticeEnd?.cancel()
        noticeEnd = Task { [weak self, stay] in
            try? await Task.sleep(for: stay)
            guard !Task.isCancelled else { return }
            self?.dismissNotice()
        }
    }
    
    func dismissNotice() {
        noticeEnd?.cancel()
        showsMuted = false
        previous = nil
    }
    
    /// Brings back the very rule from before, which Element's own unmute doesn't. After a failure it can be tried again.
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
            self.previous = previous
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
    
    /// Without "Mentions and replies" where it can't work, unless that is what the chat has.
    var witlyChoices: [WitlyChatAlertChoice] {
        WitlyChatAlertChoice.all.filter { !witlyIsUseless($0) || $0 == witlyChoice }
    }
    
    /// WAITING FOR THE OWNER'S APPROVAL: the text.
    func witlyNote(for choice: WitlyChatAlertChoice, usualMode: RoomNotificationModeProxy?) -> String? {
        witlyIsUseless(choice, usualMode: usualMode) ? UntranslatedL10n.screenWitlyChatAlertsMentionsUseless : nil
    }
    
    /// Some servers can't tell a mention from another message in an encrypted chat. Element says so once the settings are there.
    private func witlyIsUseless(_ choice: WitlyChatAlertChoice, usualMode: RoomNotificationModeProxy? = nil) -> Bool {
        let mode: RoomNotificationModeProxy? = switch choice {
        case .usual: usualMode
        case .own(let mode): mode
        }
        return mode == .mentionsAndKeywordsOnly && notificationSettingsState.isLoaded && shouldDisplayMentionsOnlyDisclaimer
    }
}

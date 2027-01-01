//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// What Witly says about blocking somebody. Element's says that they can't send messages any more, which isn't true for
/// somebody from another app: Witly's own block only hides them here.
enum WitlyBlockWords {
    /// The question before it.
    /// - Parameter roomID: a chat with them, which says what app they are from.
    static func message(userID: String, roomID: String, clientProxy: ClientProxyProtocol) -> String {
        message(platform: platform(userID: userID, roomID: roomID, clientProxy: clientProxy))
    }
    
    /// The app that somebody is from.
    static func platform(userID: String, roomID: String, clientProxy: ClientProxyProtocol) -> WitlyPlatformIdentity {
        let chat = clientProxy.roomSummaryForIdentifier(roomID)?.platform ?? .unknown
        return chat == .unknown ? WitlyBridgeIdentity.platform(ofGhost: userID) : chat
    }
    
    static func message(platform: WitlyPlatformIdentity) -> String {
        platform.displayName.map(UntranslatedL10n.screenWitlyBlockMessageApp) ?? UntranslatedL10n.screenWitlyBlockMessage
    }
    
    /// The same where it also blocks them in the other app.
    static func message(alsoIn appName: String) -> String {
        [UntranslatedL10n.screenWitlyBlockMessage, UntranslatedL10n.screenWitlyBlockAlso(appName)].joined(separator: " ")
    }
    
    /// The question before unblocking them.
    static func unblockMessage(alsoIn appName: String?) -> String {
        [UntranslatedL10n.screenWitlyUnblockMessage, appName.map { UntranslatedL10n.screenWitlyUnblockAlso($0) }].compactMap(\.self).joined(separator: " ")
    }
    
    /// Below the switch on the page that reports a message.
    static func reportHint(alsoIn appName: String?) -> String {
        [L10n.screenReportContentBlockUserHint, appName.map { UntranslatedL10n.screenWitlyBlockAlso($0) }].compactMap(\.self).joined(separator: " ")
    }
    
    /// The title of "Blocked people" without anybody. Nil if every app could be asked.
    static func unchecked(_ appNames: [String]) -> String? {
        switch appNames.count {
        case 0: nil
        case 1: UntranslatedL10n.screenWitlySettingsBlockedUnchecked(appNames[0])
        default: UntranslatedL10n.screenWitlySettingsBlockedUncheckedBoth(appNames[0], appNames[1])
        }
    }
    
    /// The same below the list, with the sentence that follows.
    static func uncheckedFoot(_ appNames: [String]) -> String? {
        let unchecked: String? = switch appNames.count {
        case 0: nil
        case 1: UntranslatedL10n.screenWitlySettingsBlockedUncheckedFoot(appNames[0])
        default: UntranslatedL10n.screenWitlySettingsBlockedUncheckedBothFoot(appNames[0], appNames[1])
        }
        return unchecked.map { [$0, UntranslatedL10n.screenWitlySettingsBlockedUncheckedNote].joined(separator: "\n") }
    }
    
    /// The notice after it, which has Undo.
    static func notice(_ change: WitlyBlocking.Change) -> String {
        change.chat.map { UntranslatedL10n.screenWitlyBlockDoneBoth($0.appName) } ?? UntranslatedL10n.screenWitlyBlockOnlyWitlyTitle
    }
    
    /// When the bridge hasn't confirmed it.
    static func onlyInWitly(isBlocked: Bool, appName: String) -> (title: String, message: String) {
        if isBlocked {
            (UntranslatedL10n.screenWitlyBlockOnlyWitlyTitle, UntranslatedL10n.screenWitlyBlockOnlyWitlyMessage(appName))
        } else {
            (UntranslatedL10n.screenWitlyUnblockOnlyWitlyTitle, UntranslatedL10n.screenWitlyUnblockOnlyWitlyMessage(appName))
        }
    }
}

extension WitlyQuestion {
    /// Before somebody is blocked or unblocked, in the new look. Only blocking is red.
    static func blocking(title: String, message: String, confirm: String, cancel: String, isBlock: Bool, action: @escaping () -> Void) -> Self {
        .init(id: title, title: title, message: message, answers: [.init(title: confirm, isDanger: isBlock, action: action)],
              wayOut: .init(title: cancel), startsAtTitle: true)
    }
    
    /// The same from the alert of Element's "Blocked users", whose button is red.
    static func unblocking(_ alert: AlertInfo<some Hashable>) -> Self {
        var question = WitlyQuestion(alert)
        question.answers = question.answers.map { .init(title: $0.title, action: $0.action) }
        question.startsAtTitle = true
        return question
    }
}

extension WitlyBlockPlace {
    /// In "Blocked people".
    var text: String {
        switch self {
        case .onlyInWitly: UntranslatedL10n.screenWitlySettingsUnblockNote
        case .alsoOnWhatsApp: UntranslatedL10n.screenWitlySettingsBlockedAlso(whatsApp)
        case .onlyInWhatsApp: UntranslatedL10n.screenWitlySettingsBlockedInApp(whatsApp)
        case .fromWitly(let date?): UntranslatedL10n.screenWitlySettingsBlockedSince(Self.whole(date))
        case .fromWitly(nil): UntranslatedL10n.screenWitlySettingsBlockedFromWitly
        case .unchecked(let appName): UntranslatedL10n.screenWitlySettingsBlockedUnchecked(appName)
        }
    }
    
    /// Below "Unblock" in a chat's info and on a person's page. Nil if there is nothing to say.
    var unblockNote: String? {
        switch self {
        case .alsoOnWhatsApp: UntranslatedL10n.screenWitlyBlockDoneApp(whatsApp)
        case .onlyInWitly, .fromWitly: text
        case .onlyInWhatsApp, .unchecked: nil
        }
    }
    
    /// A line never ends at a space inside it.
    private static func whole(_ date: Date) -> String {
        String(date.formatted(date: .abbreviated, time: .omitted).map { $0.isWhitespace ? "\u{00A0}" : $0 })
    }
    
    private var whatsApp: String {
        WitlyPlatformIdentity.whatsapp.displayName ?? ""
    }
}

/// What a page with "Block" and "Unblock" knows about the person.
struct WitlyBlockState: Equatable {
    /// Nil if it only concerns Witly.
    var chat: WitlyBlocking.Chat?
    /// Where they are blocked. Nil if they aren't, or if that isn't known yet.
    var place: WitlyBlockPlace?
    /// Of the app that the person is from. Nil for somebody from Witly itself or Matrix.
    var appName: String?
    var isOn = false
    
    var question: String? {
        chat.map { WitlyBlockWords.message(alsoIn: $0.appName) }
    }
    
    var unblockQuestion: String {
        WitlyBlockWords.unblockMessage(alsoIn: place?.isInOtherApp == true ? chat?.appName : nil)
    }
    
    /// Below the row. Nil while the switch is off, as today.
    func note(isBlocked: Bool) -> String? {
        guard isOn else { return nil }
        if isBlocked {
            return place?.unblockNote
        }
        if let chat {
            return UntranslatedL10n.screenWitlyBlockAlso(chat.appName)
        }
        return appName.map { UntranslatedL10n.screenWitlyBlockOnlyWitlyApp($0) } ?? UntranslatedL10n.screenWitlySettingsUnblockNote
    }
}

extension WitlyBlocking {
    /// Shows the notice where no page with "Unblock" is left to answer Undo.
    func showNotice(_ change: Change, bottomPadding: CGFloat, in userIndicatorController: UserIndicatorControllerProtocol) {
        userIndicatorController.showWitlyBlockNotice(change, bottomPadding: bottomPadding) {
            await showAfterClosing(undo(change), isBlocked: false, in: userIndicatorController)
        }
    }
    
    /// Says what became of a block or an unblock once its page is closed: in a notice, or in a toast in place of an alert.
    func showAfterClosing(_ result: Result<Answer, ClientProxyError>, isBlocked: Bool, in userIndicatorController: UserIndicatorControllerProtocol) {
        guard isOn else { return }
        switch result {
        case .success(.done):
            break
        case .success(.blocked(let change)):
            // Above the message field, as a chat may be what is left.
            showNotice(change, bottomPadding: 84, in: userIndicatorController)
        case .success(.onlyInWitly(let appName)):
            userIndicatorController.submitIndicator(.init(title: WitlyBlockWords.onlyInWitly(isBlocked: isBlocked, appName: appName).title))
        case .failure:
            userIndicatorController.submitIndicator(.init(title: UntranslatedL10n.screenWitlyInboxActionFailed, icon: \.close))
        }
    }
}

extension UserIndicatorControllerProtocol {
    /// Says where somebody was blocked, with Undo. It lies above every page, as the one that blocked them may close.
    func showWitlyBlockNotice(_ change: WitlyBlocking.Change, bottomPadding: CGFloat = 24, onUndo: @escaping () async -> Void) {
        let notice = WitlyUndoIndicator(text: WitlyBlockWords.notice(change), bottomPadding: bottomPadding) {
            self.retractWitlyBlockNotice()
            Task { await onUndo() }
        }
        submitIndicator(.init(id: witlyBlockNoticeID, title: notice.text, witlyStay: WitlyTokens.Stay.messageWithUndo, witlyUndo: notice))
    }
    
    /// Shows a notice above every page. A tap on its button takes it away, and what follows from that is a notice of its own.
    func showWitlyNotice(_ notice: WitlyUndoIndicator) {
        let id = "witly-notice-\(notice.id)"
        var shown = notice
        if let onUndo = notice.onUndo {
            shown.onUndo = {
                self.retractIndicatorWithId(id)
                onUndo()
            }
        }
        submitIndicator(.init(id: id, title: notice.text, witlyStay: notice.onUndo == nil ? WitlyTokens.Stay.shortMessage : WitlyTokens.Stay.messageWithUndo,
                              witlyUndo: shown))
    }
    
    func retractWitlyBlockNotice() {
        retractIndicatorWithId(witlyBlockNoticeID)
    }
    
    private var witlyBlockNoticeID: String {
        "witly-block-notice"
    }
}

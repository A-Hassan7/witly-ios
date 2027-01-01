//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Declines one invitation and blocks or reports with it: what happens in which order, and what Witly says about it.
@Observable
final class WitlyInvitationAnswer {
    typealias Maker = (_ userID: String, _ roomID: String) -> WitlyInvitationAnswer
    
    enum AlertID {
        case reportedButNotDeclined
    }
    
    let userID: String
    let roomID: String
    
    var reason = ""
    /// Whether a report also blocks the person.
    var blocks = false
    var alert: AlertInfo<AlertID>?
    private(set) var isWorking = false
    /// Nothing has happened, and it can be tried again.
    private(set) var hasFailed = false
    /// Its page can close.
    private(set) var isDone = false
    
    /// A bridge's bot can't be blocked, as its messages are needed.
    var canBlock: Bool {
        !WitlyBridgeIdentity.isBridgeBot(userID: userID)
    }
    
    @ObservationIgnored private var hasReported = false
    @ObservationIgnored private var isPageClosed = false
    private let userSession: UserSessionProtocol
    private let blocking: WitlyBlocking
    private let userIndicatorController: UserIndicatorControllerProtocol
    
    init(userID: String, roomID: String, userSession: UserSessionProtocol, blocking: WitlyBlocking, userIndicatorController: UserIndicatorControllerProtocol) {
        self.userID = userID
        self.roomID = roomID
        self.userSession = userSession
        self.blocking = blocking
        self.userIndicatorController = userIndicatorController
    }
    
    /// Nil while the switch is off, when Element's page answers instead.
    static func maker(userSession: UserSessionProtocol, userIndicatorController: UserIndicatorControllerProtocol) -> Maker? {
        guard WitlyRedesign.blocksInOtherApps else { return nil }
        return { userID, roomID in
            .init(userID: userID, roomID: roomID, userSession: userSession, blocking: .init(clientProxy: userSession.clientProxy),
                  userIndicatorController: userIndicatorController)
        }
    }
    
    // MARK: - Page
    
    func pageOpened() {
        isPageClosed = false
    }
    
    /// From now on a failure is said in a notice, also one whose alert went with the page.
    func pageClosed() {
        isPageClosed = true
        if alert != nil, !isDone {
            alert = nil
            showNotDeclined()
        }
    }
    
    // MARK: - Answers
    
    /// Without a page, so a failure is said in a notice.
    func declineOnly() async {
        await work {
            isDone = await decline()
            if !isDone {
                show(UntranslatedL10n.screenWitlyInboxActionFailed)
            }
        }
    }
    
    func declineAndBlock() async {
        await work {
            guard await decline() else {
                showFailure()
                return
            }
            await block()
            isDone = true
        }
    }
    
    /// Declines only what the server has taken the report of.
    func reportAndDecline() async {
        await work {
            if !hasReported {
                guard case .success = await userSession.clientProxy.reportRoomForIdentifier(roomID, reason: reason) else {
                    showFailure()
                    return
                }
                hasReported = true
            }
            guard await decline() else {
                showNotDeclined()
                return
            }
            if blocks {
                await block()
            } else {
                show(UntranslatedL10n.screenWitlyRequestsReported)
            }
            isDone = true
        }
    }
    
    /// One at a time, with nothing else to tap meanwhile.
    private func work(_ steps: () async -> Void) async {
        guard !isWorking, !isDone else { return }
        isWorking = true
        hasFailed = false
        let id = "witly-invitation-loading"
        userIndicatorController.submitIndicator(.init(id: id, type: .modal(progress: .indeterminate, interactiveDismissDisabled: true, allowsInteraction: false),
                                                      title: L10n.commonLoading, persistent: true))
        await steps()
        userIndicatorController.retractIndicatorWithId(id)
        isWorking = false
    }
    
    private func decline() async -> Bool {
        guard case .invited(let room) = await userSession.clientProxy.roomForIdentifier(roomID),
              case .success = await room.rejectInvitation() else { return false }
        // As Element does when the inbox declines.
        userSession.notificationService.removeDeliveredMessageNotifications(for: roomID)
        userSession.userSettings.account.seenInvites.remove(roomID)
        return true
    }
    
    private func showFailure() {
        if isPageClosed {
            show(UntranslatedL10n.screenWitlyInboxActionFailed)
        } else {
            hasFailed = true
        }
    }
    
    /// "Try again" is on this answer in both, so that nothing is reported twice.
    private func showNotDeclined() {
        guard !isPageClosed else {
            show(UntranslatedL10n.screenWitlyRequestsReportedNotDeclined, button: L10n.actionTryAgain) { await self.reportAndDecline() }
            return
        }
        alert = .init(id: .reportedButNotDeclined,
                      title: UntranslatedL10n.screenWitlyRequestsReportedNotDeclined,
                      primaryButton: .init(title: L10n.actionDismiss, role: .cancel) { [weak self] in self?.isDone = true },
                      secondaryButton: .init(title: L10n.actionTryAgain) { [weak self] in Task { await self?.reportAndDecline() } })
    }
    
    // MARK: - Block
    
    /// Only in Witly, as an invitation is no chat in another app yet.
    private func block() async {
        switch await blocking.block(userID, in: nil) {
        case .success(.blocked(let change)) where !hasReported:
            show(UntranslatedL10n.screenWitlyRequestsDeclinedAndBlocked, button: UntranslatedL10n.screenWitlyRequestsUndoBlock) { await self.undo(change) }
        case .success:
            show(hasReported ? UntranslatedL10n.screenWitlyRequestsReportedAndBlocked : UntranslatedL10n.screenWitlyRequestsDeclinedAndBlocked)
        case .failure:
            show(hasReported ? UntranslatedL10n.screenWitlyRequestsReportedNotBlocked : UntranslatedL10n.screenWitlyRequestsNotBlocked, button: L10n.actionTryAgain) { await self.block() }
        }
    }
    
    private func undo(_ change: WitlyBlocking.Change) async {
        switch await blocking.undo(change) {
        case .success: show(UntranslatedL10n.screenWitlyRequestsUnblocked)
        case .failure: show(UntranslatedL10n.screenWitlyInboxActionFailed)
        }
    }
    
    private func show(_ text: String) {
        userIndicatorController.showWitlyNotice(.init(text: text))
    }
    
    /// The button keeps this answer alive, as the page is closed by then.
    private func show(_ text: String, button: String, action: @escaping () async -> Void) {
        userIndicatorController.showWitlyNotice(.init(text: text, button: button) { Task { await action() } })
    }
}

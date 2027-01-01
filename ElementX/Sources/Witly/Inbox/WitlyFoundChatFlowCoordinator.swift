//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// The chat that was opened from Find a chat, on top of that page. Going back leads to the search, as it was left.
final class WitlyFoundChatFlowCoordinator {
    private let stack: NavigationStackCoordinator
    private let flowParameters: CommonFlowParameters
    private let verifyUser: (_ userID: String) -> Void
    private let openInChats: (AppRoute) -> Void
    private let closeInChats: (_ roomID: String) -> Void
    private let onClosed: () -> Void
    
    private var roomID: String?
    private var room: RoomFlowCoordinator?
    private var roomActions: AnyCancellable?
    
    init(stack: NavigationStackCoordinator, flowParameters: CommonFlowParameters,
         verifyUser: @escaping (_ userID: String) -> Void, openInChats: @escaping (AppRoute) -> Void,
         closeInChats: @escaping (_ roomID: String) -> Void, onClosed: @escaping () -> Void) {
        self.stack = stack
        self.flowParameters = flowParameters
        self.verifyUser = verifyUser
        self.openInChats = openInChats
        self.closeInChats = closeInChats
        self.onClosed = onClosed
    }
    
    /// From the tap on, so also while it is loading.
    var isOpen: Bool {
        room != nil
    }
    
    func isShowing(roomID: String) -> Bool {
        self.roomID == roomID
    }
    
    func open(roomID: String) {
        // Two chats can be tapped before the first is there.
        guard room == nil else { return }
        // Never the same chat twice: each has a message field of its own, and the last to close decides what is kept of it.
        closeInChats(roomID)
        let room = RoomFlowCoordinator(roomID: roomID, isChildFlow: true, navigationStackCoordinator: stack, flowParameters: flowParameters)
        room.witlyIsFoundChat = true
        self.room = room
        self.roomID = roomID
        roomActions = room.actions.sink { [weak self] action in
            switch action {
            case .verifyUser(let userID):
                self?.verifyUser(userID)
            case .continueWithSpaceFlow:
                self?.close(animated: false)
                self?.openInChats(.room(roomID: roomID, via: []))
            case .finished:
                self?.finish(animated: true)
            }
        }
        room.handleAppRoute(.room(roomID: roomID, via: []), animated: true)
        
        // The same as when it is opened from Chats.
        Task { [userSession = flowParameters.userSession] in
            _ = await userSession.clientProxy.trackRecentlyVisitedRoom(roomID)
            userSession.notificationService.removeDeliveredMessageNotifications(for: roomID)
        }
    }
    
    /// Accepts an invitation as Chats does. False if that fails, which a notice says.
    func join(roomID: String) async -> Bool {
        let userSession = flowParameters.userSession
        let indicators = flowParameters.userIndicatorController
        let id = "witly-join-\(roomID)"
        indicators.submitIndicator(.init(id: id, type: .modal, title: L10n.commonLoading, persistent: true))
        defer { indicators.retractIndicatorWithId(id) }
        
        guard case .invited(let invitation) = await userSession.clientProxy.roomForIdentifier(roomID) else {
            indicators.showWitlyNotice(.init(text: UntranslatedL10n.screenWitlyInboxActionFailed))
            return false
        }
        switch await userSession.clientProxy.joinRoom(roomID, via: []) {
        case .success:
            flowParameters.analytics.trackJoinedRoom(isDM: invitation.info.isDirect, isSpace: invitation.info.isSpace,
                                                     activeMemberCount: UInt(invitation.info.activeMembersCount))
            userSession.userSettings.account.seenInvites.remove(roomID)
            return true
        case .failure(.invalidInvite):
            indicators.showWitlyNotice(.init(text: L10n.errorInvalidInvite))
        case .failure:
            indicators.showWitlyNotice(.init(text: UntranslatedL10n.screenWitlyInboxActionFailed))
        }
        return false
    }
    
    /// Opens a link from inside the chat on top of it. False if no chat is open, or the route isn't such a link.
    func handleLink(_ route: AppRoute, animated: Bool) -> Bool {
        guard let room else { return false }
        switch route {
        case .childRoom, .childEvent, .roomMemberDetails:
            stack.setSheetCoordinator(nil, animated: animated)
            room.handleAppRoute(route, animated: animated)
        case .childRoomAlias(let alias):
            resolve(alias, in: room, animated: animated) { .childRoom(roomID: $0, via: $1) }
        case .childEventOnRoomAlias(let eventID, let alias):
            resolve(alias, in: room, animated: animated) { .childEvent(eventID: eventID, roomID: $0, via: $1) }
        default:
            return false
        }
        return true
    }
    
    /// Shows the open chat or a message in it, or puts a picture into its message field. Only for what was asked for inside the app. False
    /// if it is for another chat.
    func handleOwn(_ route: AppRoute, animated: Bool) -> Bool {
        guard let room, let roomID else { return false }
        switch route {
        case .room(roomID, _), .event(_, roomID, _):
            break
        case .share(let payload) where payload.roomID == roomID:
            break
        default:
            return false
        }
        room.handleAppRoute(route, animated: animated)
        return true
    }
    
    /// Closes the chat with everything over it, also while it is still loading.
    func close(animated: Bool) {
        guard let room else { return }
        roomActions = nil
        room.witlyIsCancelled = true
        stack.setSheetCoordinator(nil, animated: animated)
        stack.setFullScreenCoverCoordinator(nil, animated: animated)
        room.clearRoute(animated: animated)
        finish(animated: animated)
    }
    
    // MARK: - Private
    
    /// Also when the chat ended by itself, such as after leaving a group. The room leaves its pages on the stack then.
    private func finish(animated: Bool) {
        room = nil
        roomID = nil
        roomActions = nil
        stack.popToRoot(animated: animated)
        onClosed()
    }
    
    private func resolve(_ alias: String, in room: RoomFlowCoordinator, animated: Bool, route: @escaping (_ roomID: String, _ via: [String]) -> AppRoute) {
        Task { [weak self] in
            guard let self else { return }
            switch await flowParameters.userSession.clientProxy.resolveRoomAlias(alias) {
            case .success(let resolved):
                guard self.room === room else { return }
                _ = handleLink(route(resolved.roomId, resolved.servers), animated: animated)
            case .failure:
                flowParameters.userIndicatorController.submitIndicator(.init(title: L10n.errorUnknown, icon: \.close))
            }
        }
    }
}

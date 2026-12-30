//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import Observation

/// Where the page of a person leads. Each takes the ID of a chat.
struct WitlyPersonLinks {
    /// Whether What Witly knows has something about the chat that the user hasn't seen.
    let hasNews: (String) async -> Bool
    /// "Witly in this chat".
    let openInChat: (String) -> Void
    let openKnows: (String) -> Void
}

/// What the page of a person shows besides the state of Element's `RoomMemberDetailsScreenViewModel`.
@Observable
final class WitlyPersonModel {
    /// What there is to say about Witly.
    enum Witly: Equatable {
        /// The person was opened from the chat between the two.
        case thisChat(roomID: String)
        /// From a group, and there is a chat between the two.
        case privateChat(roomID: String)
        /// From a group, and there is none.
        case groupOnly(roomID: String)
        
        /// The chat between the two.
        var privateRoomID: String? {
            switch self {
            case .thisChat(let roomID), .privateChat(let roomID): roomID
            case .groupOnly: nil
            }
        }
    }
    
    let platform: WitlyPlatformIdentity
    let links: WitlyPersonLinks
    /// Opens a chat.
    let openChat: (String) -> Void
    /// Asks before it removes or bans, as Element's sheet does, and does it. Nil where the user can't.
    private(set) var manage: ManageRoomMemberSheetViewModel?
    
    @ObservationIgnored private let userID: String
    @ObservationIgnored private let roomProxy: JoinedRoomProxyProtocol
    @ObservationIgnored private let directory: WitlyKnowsDirectoryProtocol
    @ObservationIgnored private let makeManage: (RoomMemberDetails, ManageRoomMemberPermissions) -> ManageRoomMemberSheetViewModel
    @ObservationIgnored private let close: () -> Void
    @ObservationIgnored private var privateRoomID: String?
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    /// - Parameters:
    ///   - directory: which chat is with whom. That of the session if nil.
    ///   - openChat: opens a chat.
    ///   - close: closes the page, as the person isn't in the group any more.
    init(parameters: RoomMemberDetailsScreenCoordinatorParameters, links: WitlyPersonLinks, directory: WitlyKnowsDirectoryProtocol? = nil,
         openChat: @escaping (String) -> Void, close: @escaping () -> Void) {
        let clientProxy = parameters.userSession.clientProxy
        userID = parameters.userID
        roomProxy = parameters.roomProxy
        platform = clientProxy.roomSummaryForIdentifier(parameters.roomProxy.id)?.platform ?? .unknown
        self.links = links
        self.directory = directory ?? WitlyKnowsDirectory(clientProxy: clientProxy)
        self.openChat = openChat
        self.close = close
        makeManage = { member, permissions in
            .init(memberDetails: .memberDetails(roomMember: member),
                  permissions: permissions,
                  roomProxy: parameters.roomProxy,
                  userIndicatorController: parameters.userIndicatorController,
                  analyticsService: parameters.analytics,
                  mediaProvider: parameters.userSession.mediaProvider)
        }
    }
    
    /// - Parameter dmRoomID: the chat that Element would open. It counts only if there is no better one.
    func witly(dmRoomID: String?) -> Witly {
        if !isGroup {
            return .thisChat(roomID: roomProxy.id)
        }
        // Found once, so that every row leads to the same chat, also when a message moves another one up meanwhile.
        privateRoomID = privateRoomID ?? privateChat(dmRoomID: dmRoomID)
        return privateRoomID.map { .privateChat(roomID: $0) } ?? .groupOnly(roomID: roomProxy.id)
    }
    
    /// Finds out what the user may do with the person.
    func loadManage(_ member: RoomMemberDetails) async {
        guard manage == nil, isGroup, member.id != roomProxy.ownUserID, let powerLevels = roomProxy.infoPublisher.value.powerLevels,
              case .success(let me) = await roomProxy.getMember(userID: roomProxy.ownUserID) else { return }
        let manage = makeManage(member.namedForWitly, .init(canKick: powerLevels.canOwnUserKick(), canBan: powerLevels.canOwnUserBan(),
                                                            ownPowerLevel: me.powerLevel))
        manage.actions
            .sink { [weak self] _ in self?.close() }
            .store(in: &cancellables)
        self.manage = manage
    }
    
    private var isGroup: Bool {
        !roomProxy.infoPublisher.value.isDM && directory.chat(roomID: roomProxy.id)?.contactID != userID
    }
    
    /// With several, the most recent.
    private func privateChat(dmRoomID: String?) -> String? {
        directory.chats.first { !$0.isGroup && $0.contactID == userID }?.id
            ?? dmRoomID.flatMap { directory.chat(roomID: $0) }.flatMap { $0.isGroup ? nil : $0.id }
    }
}

// MARK: - What the user may do

extension ManageRoomMemberSheetViewState {
    var witlyCanRemove: Bool {
        permissions.canKick && !isMemberBanned && !isKickDisabled
    }
    
    var witlyCanBan: Bool {
        permissions.canBan && !isMemberBanned && !isBanUnbanDisabled
    }
    
    /// Element needs both permissions for this.
    var witlyCanUnban: Bool {
        permissions.canBan && permissions.canKick && isMemberBanned && !isBanUnbanDisabled
    }
}

private extension RoomMemberDetails {
    /// "Removing …" says the name, or else the ID.
    var namedForWitly: RoomMemberDetails {
        .init(id: id, name: witlyName, avatarURL: avatarURL, status: status, isInvited: isInvited, isIgnored: isIgnored,
              isBanned: isBanned, isActive: isActive, role: role, powerLevel: powerLevel)
    }
}

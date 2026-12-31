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
        /// From a group, and none is found.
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
    /// Of several private chats the most recent, which stays the same while the page is open, so that every row leads to the same one.
    private(set) var witly: Witly
    /// Opened from the chat between the two, so "Message" would only lead back there.
    var isBetweenTwo: Bool {
        witly == .thisChat(roomID: roomProxy.id)
    }
    
    /// Opens the app that the person is from. Nil if they are from none, and while the app isn't installed.
    var otherApp: WitlyOtherAppLink? {
        link.flatMap { $0.isInstalled ? $0 : nil }
    }
    
    /// Whether the page may say that there is no private chat when it finds none. Only then it also leads to Witly in the group.
    let canRuleOutPrivateChat: Bool
    /// The person as the chat has them now. A bridge may learn a name only later, and Element's state is from when the page opened.
    /// Nil if they aren't among the members.
    private(set) var newest: RoomMemberDetails?
    /// Asks before it removes or bans, as Element's sheet does, and does it. Nil where the user can't.
    private(set) var manage: ManageRoomMemberSheetViewModel?
    
    @ObservationIgnored private let link: WitlyOtherAppLink?
    @ObservationIgnored private let userID: String
    @ObservationIgnored private let roomProxy: JoinedRoomProxyProtocol
    @ObservationIgnored private let clientProxy: ClientProxyProtocol
    @ObservationIgnored private let directory: WitlyKnowsDirectoryProtocol
    @ObservationIgnored private let makeManage: (RoomMemberDetails, ManageRoomMemberPermissions) -> ManageRoomMemberSheetViewModel
    @ObservationIgnored private let close: () -> Void
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    /// - Parameters:
    ///   - directory: which chat is with whom. That of the session if nil.
    ///   - opener: opens the app that the person is from.
    ///   - openChat: opens a chat.
    ///   - close: closes the page, as the person isn't in the group any more.
    init(parameters: RoomMemberDetailsScreenCoordinatorParameters, links: WitlyPersonLinks, directory: WitlyKnowsDirectoryProtocol? = nil,
         opener: WitlyAppOpener = .current, openChat: @escaping (String) -> Void, close: @escaping () -> Void) {
        let clientProxy = parameters.userSession.clientProxy
        self.clientProxy = clientProxy
        userID = parameters.userID
        roomProxy = parameters.roomProxy
        let platform = clientProxy.roomSummaryForIdentifier(parameters.roomProxy.id)?.platform ?? .unknown
        self.platform = platform
        link = .init(platform: platform, opener: opener)
        self.links = links
        self.directory = directory ?? WitlyKnowsDirectory(clientProxy: clientProxy)
        self.openChat = openChat
        self.close = close
        witly = .groupOnly(roomID: parameters.roomProxy.id)
        // WhatsApp's bridge may know a person by their number in one chat and by a hidden ID in another. For Instagram nobody has checked it yet.
        // The ID gives them away while the app isn't known.
        canRuleOutPrivateChat = platform != .whatsapp && platform != .instagram
            && !parameters.userID.hasPrefix("@whatsapp_") && !parameters.userID.hasPrefix("@instagram_")
        makeManage = { member, permissions in
            .init(memberDetails: .memberDetails(roomMember: member),
                  permissions: permissions,
                  roomProxy: parameters.roomProxy,
                  userIndicatorController: parameters.userIndicatorController,
                  analyticsService: parameters.analytics,
                  mediaProvider: parameters.userSession.mediaProvider)
        }
        parameters.roomProxy.membersPublisher
            .map { [userID = parameters.userID] members in members.first { $0.userID == userID }.map { RoomMemberDetails(withProxy: $0) } }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newest in
                guard let self else { return }
                self.newest = newest.map { $0.keepingName(of: self.newest) }
            }
            .store(in: &cancellables)
        appeared()
    }
    
    /// The person with their newest name and picture. Everything else stays as Element's page has it, which the questions and rows go by.
    func shown(_ person: RoomMemberDetails) -> RoomMemberDetails {
        guard let newest = newest?.keepingName(of: person) else { return person }
        return person.named(newest.name, avatarURL: newest.avatarURL)
    }
    
    /// The page is in front, perhaps again: the user may have started the chat between the two meanwhile.
    func appeared() {
        if !isGroup {
            witly = .thisChat(roomID: roomProxy.id)
        } else if witly.privateRoomID == nil {
            witly = privateChat().map { .privateChat(roomID: $0) } ?? .groupOnly(roomID: roomProxy.id)
        }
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
    
    /// Element's own answer counts only if there is no better one, as it may be an older chat.
    private func privateChat() -> String? {
        if let chat = directory.chats.first(where: { !$0.isGroup && $0.contactID == userID }) {
            return chat.id
        }
        guard case .success(let roomID?) = clientProxy.directRoomForUserID(userID), let chat = directory.chat(roomID: roomID), !chat.isGroup else { return nil }
        return chat.id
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
        named(witlyName, avatarURL: avatarURL)
    }
    
    /// The entry of somebody who left or was banned may come without the name and picture that they had.
    func keepingName(of older: RoomMemberDetails?) -> RoomMemberDetails {
        guard !WitlyPersonName.isName(name, of: id), let older else { return self }
        return named(WitlyPersonName.isName(older.name, of: id) ? older.name : name ?? older.name, avatarURL: avatarURL ?? older.avatarURL)
    }
    
    func named(_ name: String?, avatarURL: URL?) -> RoomMemberDetails {
        .init(id: id, name: name, avatarURL: avatarURL, status: status, isInvited: isInvited, isIgnored: isIgnored,
              isBanned: isBanned, isActive: isActive, role: role, powerLevel: powerLevel)
    }
}

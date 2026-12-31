//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

extension WitlyRedesign {
    /// The pages about the people of a chat, in the new look. They come with chat info, whose switch this is. A space keeps Element's.
    static func showsGroups(in roomProxy: JoinedRoomProxyProtocol) -> Bool {
        showsChatInfo && !roomProxy.infoPublisher.value.isSpace
    }
}

enum WitlyGroupsA11yIdentifiers {
    static let search = "witly-people-search"
    static let invite = "witly-people-invite"
    static let person = "witly-people-person"
    static let witly = "witly-person-witly"
    static let knows = "witly-person-knows"
    static let message = "witly-person-message"
    static let openApp = "witly-person-open_app"
    static let remove = "witly-person-remove"
    static let ban = "witly-person-ban"
    static let unban = "witly-person-unban"
}

extension UserProfile {
    /// The name, else the phone number, else "Unknown person". Never an ID.
    var witlyName: String {
        WitlyPersonName.shown(displayName, of: id)
    }
}

extension TimelineItemSender {
    var witlyName: String {
        UserProfile(sender: self).witlyName
    }
}

extension UserProfile {
    /// Where somebody is invited or a chat with them is started. Nil for people on Matrix, who keep their ID there: anybody can take
    /// another person's name, so only the ID tells two of them apart.
    var witlyNameFromAnotherApp: String? {
        WitlyBridgeIdentity.isFromAnotherApp(userID: id) ? witlyName : nil
    }
    
    /// What their picture goes by there, as it can only be the sign for a person if it knows what stands beside it.
    func witlyPictureName(isNewLook: Bool = WitlyRedesign.showsLook) -> String? {
        isNewLook ? witlyNameFromAnotherApp ?? displayName : displayName
    }
    
    /// For a sentence about the person: with the ID in brackets on Matrix, and the ID alone without a name there.
    var witlyInvitedName: String {
        witlyNameFromAnotherApp ?? displayName.map { L10n.commonNameAndId($0, id) } ?? id
    }
}

extension RoomMemberDetailsScreenViewState {
    /// Element's rule, which leaves out the people from other apps, and not for a bridge's bot either.
    var witlyShowsVerify: Bool {
        showVerifyIdentitySection && !WitlyBridgeIdentity.isBridgeBot(userID: userID)
    }
}

extension KnockRequestProxyProtocol {
    var witlyName: String {
        UserProfile(userID: userID, displayName: displayName).witlyName
    }
    
    /// The name, else the phone number, else nil.
    var witlyKnownName: String? {
        WitlyPersonName.known(displayName, of: userID)
    }
}

/// The banner in a group for those who ask to join. In the new look it says what the page behind it says, and no ID.
extension KnockRequestInfo {
    func witlyShownName(isNewLook: Bool = WitlyRedesign.showsChatInfo) -> String {
        isNewLook ? WitlyPersonName.shown(displayName, of: userID) : displayName ?? userID
    }
    
    /// What the picture goes by, as for somebody who is invited.
    func witlyPictureName(isNewLook: Bool = WitlyRedesign.showsChatInfo && WitlyRedesign.showsLook) -> String? {
        isNewLook ? witlyShownName(isNewLook: true) : displayName
    }
    
    func witlyShownID(isNewLook: Bool = WitlyRedesign.showsChatInfo) -> String? {
        isNewLook || displayName == nil ? nil : userID
    }
}

extension RoomMemberDetails {
    var witlyName: String {
        // Not `UserProfile(member:)`, which has no name for somebody who is banned.
        UserProfile(userID: id, displayName: name).witlyName
    }
    
    /// Whether a search finds them by what a page shows, and so not by their ID, as `matches` does.
    func witlyMatches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // A number also without its spaces.
        return query.isEmpty || witlyName.localizedStandardContains(query) || witlyName.filter { !$0.isWhitespace }.localizedStandardContains(query)
    }
    
    /// What a member is besides a member. The bridges give the admins of a group in another app the level of Element's moderators.
    func witlyRole(isFromAnotherApp: Bool) -> String? {
        switch role {
        case .user: nil
        case .moderator: isFromAnotherApp ? UntranslatedL10n.screenWitlyPeopleGroupAdmin : L10n.screenRoomMemberListRoleModerator
        case .administrator: UntranslatedL10n.screenWitlyPeopleGroupAdmin
        case .owner, .creator: L10n.screenRoomMemberListRoleOwner
        }
    }
}

extension [RoomMemberProxyProtocol] {
    /// Without the bridge's bot, which is nobody.
    var withoutWitlyBots: Self {
        filter { !WitlyBridgeIdentity.isBridgeBot(userID: $0.userID) }
    }
    
    /// The bridge's own accounts that are in the chat now.
    var witlyBotCount: Int {
        count { $0.membership == .join && WitlyBridgeIdentity.isBridgeBot(userID: $0.userID) }
    }
    
    /// The app that a group comes from, by its bridge's bot.
    var witlyPlatform: WitlyPlatformIdentity {
        let localparts = filter { WitlyBridgeIdentity.isBridgeBot(userID: $0.userID) }.map { String($0.userID.dropFirst().prefix { $0 != ":" }) }
        return WitlyPlatformIdentity.selectable.first { localparts.contains(where: $0.isBotLocalpart) } ?? .unknown
    }
}

/// Who the page "People" lists, from the state of Element's view model.
struct WitlyPeopleList {
    let joined: [RoomMemberDetails]
    let invited: [RoomMemberDetails]
    let banned: [RoomMemberDetails]
    let isFromAnotherApp: Bool
    
    var isEmpty: Bool {
        joined.isEmpty && invited.isEmpty && banned.isEmpty
    }
    
    /// - Parameter query: is looked for in what the page shows, and so not in IDs, as Element does.
    init(state: RoomMembersListScreenViewState, query: String = "") {
        let shown = { (entries: [RoomMemberListScreenEntry]) in
            entries.map(\.member).filter { !WitlyBridgeIdentity.isBridgeBot(userID: $0.id) && $0.witlyMatches(query) }
        }
        joined = shown(state.visibleJoinedMembers)
        invited = shown(state.visibleInvitedMembers)
        banned = state.canBanUsers ? shown(state.visibleBannedMembers) : []
        isFromAnotherApp = state.visibleJoinedMembers.contains { WitlyBridgeIdentity.isBridgeIdentity(userID: $0.member.id) }
    }
}

/// Lets only the first of several quick taps open a page. Element's flows would push it twice, or stop the app.
final class WitlyOneTap {
    private var isOpening = false
    
    func open(_ page: () -> Void) {
        guard !isOpening else { return }
        isOpening = true
        page()
    }
    
    /// The page with the rows is in front again.
    func appeared() {
        isOpening = false
    }
}

extension SelectedItemsCarousel.Item {
    /// The ID under a name, with places where a line can end. iOS would add a hyphen there, which looks like a part of the ID.
    static func witlyLines(of userID: String) -> String {
        WitlyLineEnds.breakable(userID, isFileName: true, longestWhole: 8)
    }
}

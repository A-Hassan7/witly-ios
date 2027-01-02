//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Foundation
import UIKit

enum HomeScreenViewModelAction {
    case presentRoom(roomIdentifier: String)
    case detachRoom(roomIdentifier: String)
    case presentRoomDetails(roomIdentifier: String)
    case presentReportRoom(roomIdentifier: String)
    case presentDeclineAndBlock(userID: String, roomID: String)
    case presentSpace(SpaceRoomListProxyProtocol)
    case roomLeft(roomIdentifier: String)
    case transferOwnership(roomIdentifier: String)
    case presentRecoveryKeyScreen
    case witlyPresentRecovery // WITLY SEAM (lost-backup)
    case presentWitlyRecoveryCode // WITLY SEAM (kept-code)
    case presentEncryptionResetScreen
    case presentSettingsScreen
    case switchAccount(userID: String)
    case presentFeedbackScreen
    case presentStartChatScreen
    case addAccount
}

enum HomeScreenViewAction {
    case selectRoom(roomIdentifier: String)
    case detachRoom(roomIdentifier: String)
    case showRoomDetails(roomIdentifier: String)
    case leaveRoom(roomIdentifier: String)
    case confirmLeaveRoom(roomIdentifier: String, witlyRemoval: WitlyChatRemoval? = nil) // WITLY SEAM (remove-from-chats)
    case reportRoom(roomIdentifier: String)
    case avatarAction(AvatarSettingsButton.Action)
    case startChat
    case setupRecovery
    case confirmRecoveryKey
    case witlyShowRecovery // WITLY SEAM (lost-backup)
    case resetEncryption
    case skipRecoveryKeyConfirmation
    case witlyShowCode, witlyCloseCodeReminder // WITLY SEAM (kept-code)
    case dismissNewSoundBanner
    case dismissMultiAccountGestureBanner
    case screenAppeared
    case multiAccountAnnouncementAppeared
    case dismissMultiAccountAnnouncement
    case addAccount
    case updateVisibleItemRange(Range<Int>)
    case spaceFilters
    case markRoomAsUnread(roomIdentifier: String)
    case markRoomAsRead(roomIdentifier: String)
    case markRoomAsFavourite(roomIdentifier: String, isFavourite: Bool)
    
    case acceptInvite(roomIdentifier: String)
    case declineInvite(roomIdentifier: String)
    case witlyDeclineInviteAtOnce(roomIdentifier: String) // WITLY SEAM (requests)
}

enum HomeScreenRoomListMode: CustomStringConvertible {
    /// Shows nothing briefly on launch as the cached rooms usually publish in time to go straight to them.
    case awaitingCachedRooms
    case skeletons
    case empty
    case rooms
    
    var description: String {
        switch self {
        case .awaitingCachedRooms:
            return "Awaiting cached rooms"
        case .skeletons:
            return "Showing placeholders"
        case .empty:
            return "Showing empty state"
        case .rooms:
            return "Showing rooms"
        }
    }
}

enum HomeScreenSecurityBannerMode: Equatable {
    case none
    case dismissed
    case show(HomeScreenRecoveryKeyConfirmationBanner.State)
    
    var isDismissed: Bool {
        switch self {
        case .dismissed: true
        default: false
        }
    }
    
    var isShown: Bool {
        switch self {
        case .show: true
        default: false
        }
    }
}

struct HomeScreenViewState: BindableState {
    var userProfile: UserProfile
    var availableSessions: [UserSessionDetails] = []
    
    var securityBannerMode = HomeScreenSecurityBannerMode.none
    // WITLY SEAM (kept-code)
    var witlyShowsCodeReminder = false // Waits while another one stands there.
    var witlyHasUnseenCode = false // The one from before no longer works.
    var shouldShowNewSoundBanner = false
    var shouldShowMultiAccountGestureBanner = false
    
    var rooms: [HomeScreenRoom] = []
    var roomListMode: HomeScreenRoomListMode = .awaitingCachedRooms
    
    var hasPendingInvitations = false
    
    var selectedRoomID: String?
    
    var hideInviteAvatars = false
    
    var reportRoomEnabled = false
    
    var shouldShowSpaceFilters = false
    var selectedSpaceFilter: SpaceServiceFilter?
    
    /// Witly: how complete the platform index behind the platform filter currently is.
    var platformIndexStatus: WitlyPlatformIndexSnapshot.Status = .indexing
    
    /// Inline room list search is disabled when the dedicated global search tab is shown instead (see `UserSessionFlowCoordinator`).
    var isRoomListSearchEnabled = true
    
    var visibleRooms: [HomeScreenRoom] {
        if roomListMode == .skeletons || roomListMode == .awaitingCachedRooms {
            return placeholderRooms
        }
        
        return rooms
    }
    
    var bindings: HomeScreenViewStateBindings
    
    var placeholderRooms: [HomeScreenRoom] {
        (1...10).map { _ in
            HomeScreenRoom.placeholder()
        }
    }
    
    /// Used to hide all the rooms when the search field is focused and the query is empty
    var shouldHideRoomList: Bool {
        bindings.isSearchFieldFocused && bindings.searchQuery.isEmpty
    }
    
    var shouldShowEmptyFilterState: Bool {
        !bindings.isSearchFieldFocused &&
            (bindings.filtersState.isFiltering || selectedSpaceFilter != nil || !bindings.selectedPlatforms.isEmpty) &&
            visibleRooms.isEmpty
    }
    
    var shouldShowFilters: Bool {
        !bindings.isSearchFieldFocused && roomListMode == .rooms
    }
    
    var shouldShowBanner: Bool {
        securityBannerMode.isShown || shouldShowNewSoundBanner || shouldShowMultiAccountGestureBanner || witlyShowsCodeReminder
    }
}

struct HomeScreenViewStateBindings {
    var filtersState: RoomListFiltersState
    /// Witly: platforms selected in the inbox filter; any of them matches (OR), combined with the chips (AND).
    var selectedPlatforms: Set<WitlyPlatformIdentity> = []
    /// Witly: whether a search leaves `selectedPlatforms` aside. Only Witly's own inbox sets it.
    var witlySearchesAllPlatforms = false // WITLY SEAM (inbox-screen)
    var searchQuery = ""
    var isSearchFieldFocused = false
    
    var alertInfo: AlertInfo<UUID>?
    var leaveRoomAlertItem: LeaveRoomAlertItem?
    
    var spaceFiltersViewModel: ChatsSpaceFiltersScreenViewModel?
    var isPresentingMultiAccountAnnouncement = false
}

enum CallBadgeType {
    case voice, video, none
}

struct HomeScreenRoom: Identifiable, Equatable {
    enum RoomType: Equatable {
        case placeholder
        case room
        case invite(inviterDetails: RoomInviterDetails?)
        case knock
    }
    
    static let placeholderLastMessage = AttributedString("Hidden last message")
    
    /// The list item identifier is it's room identifier.
    let id: String
    
    /// The real room identifier this item points to
    let roomID: String?
    
    let type: RoomType
    
    var inviter: RoomInviterDetails? {
        if case .invite(let inviter) = type {
            return inviter
        }
        return nil
    }
    
    let badges: Badges
    struct Badges: Equatable {
        let isDotShown: Bool
        let notificationCount: UInt
        let isMentionShown: Bool
        let isMuteShown: Bool
        let callBadgeType: CallBadgeType
    }
    
    let name: String
    
    let isDirect: Bool
    
    let isHighlighted: Bool
    
    let isFavourite: Bool
    
    let timestamp: String?
    
    let lastMessage: AttributedString?
    
    enum LastMessageState { case sending, failed }
    let lastMessageState: LastMessageState?
    
    let avatar: RoomAvatar
    
    let statusEmoji: Character?
    
    let canonicalAlias: String?
    
    let isTombstoned: Bool
    
    /// Witly: locally proven bridge platform, `unknown` is never labelled.
    var platform: WitlyPlatformIdentity = .unknown
    
    /// WITLY SEAM (drafts): what was typed and not sent, set by `WitlyDrafts` for Witly's own lists.
    var witlyDraft: String?
    
    /// WITLY SEAM (no bot): the user's own bridge invited them, which isn't a person to name.
    var witlyIsInvitedByBot = false
    
    var displayedLastMessage: AttributedString? {
        if isTombstoned {
            AttributedString(UntranslatedL10n.screenWitlyChatReplacedListDescription)
        } else if lastMessageState == .failed {
            AttributedString(L10n.commonMessageFailedToSend)
        } else {
            lastMessage
        }
    }
    
    static func placeholder() -> HomeScreenRoom {
        HomeScreenRoom(id: UUID().uuidString,
                       roomID: nil,
                       type: .placeholder,
                       badges: .init(isDotShown: false, notificationCount: 0, isMentionShown: false, isMuteShown: false, callBadgeType: .none),
                       name: "Placeholder room name",
                       isDirect: false,
                       isHighlighted: false,
                       isFavourite: false,
                       timestamp: "Now",
                       lastMessage: placeholderLastMessage,
                       lastMessageState: nil,
                       avatar: .room(id: "", name: "", avatarURL: nil),
                       statusEmoji: nil,
                       canonicalAlias: nil,
                       isTombstoned: false)
    }
}

extension HomeScreenRoom {
    init(summary: RoomSummary,
         showAllActivity: Bool = true,
         seenInvites: Set<String> = []) {
        let roomID = summary.id
        
        let isUnseenInvite = summary.joinRequestType?.isInvite == true && !seenInvites.contains(roomID)
        
        let isDotShown = if showAllActivity {
            summary.hasUnreadMessages || summary.hasUnreadMentions || summary.hasUnreadNotifications || summary.isMarkedUnread || isUnseenInvite
        } else {
            (!summary.isMuted && (summary.hasUnreadNotifications || summary.hasUnreadMentions)) || summary.isMarkedUnread || isUnseenInvite
        }
        
        let isMentionShown = summary.hasUnreadMentions && !summary.isMuted
        let isMuteShown = summary.isMuted
        let isHighlighted = summary.isMarkedUnread || (!summary.isMuted && (summary.hasUnreadNotifications || summary.hasUnreadMentions)) || isUnseenInvite
        
        let callBadge = if summary.hasOngoingCall {
            summary.activeCallIntent == .audio ? CallBadgeType.voice : CallBadgeType.video
        } else {
            CallBadgeType.none
        }
        
        let type: HomeScreenRoom.RoomType = switch summary.joinRequestType {
        case .invite(let inviter): .invite(inviterDetails: inviter.map(RoomInviterDetails.init))
        case .knock: .knock
        case .none: .room
        }
        
        self.init(id: roomID,
                  roomID: summary.id,
                  type: type,
                  badges: .init(isDotShown: isDotShown,
                                notificationCount: summary.unreadNotificationsCount,
                                isMentionShown: isMentionShown,
                                isMuteShown: isMuteShown,
                                callBadgeType: callBadge),
                  name: summary.name,
                  isDirect: summary.isDirect,
                  isHighlighted: isHighlighted,
                  isFavourite: summary.isFavourite,
                  timestamp: summary.lastMessageDate?.formattedMinimal(),
                  lastMessage: summary.lastMessage,
                  lastMessageState: summary.homeScreenLastMessageState,
                  avatar: summary.avatar,
                  statusEmoji: summary.statusEmoji,
                  canonicalAlias: summary.canonicalAlias,
                  isTombstoned: summary.isTombstoned,
                  platform: summary.platform,
                  witlyIsInvitedByBot: summary.witlyIsInvitedByBot)
    }
}

private extension RoomSummary {
    var homeScreenLastMessageState: HomeScreenRoom.LastMessageState? {
        if isTombstoned {
            nil
        } else {
            switch lastMessageState {
            case .sending: .sending
            case .failed: .failed
            case .none: .none
            }
        }
    }
}

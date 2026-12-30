//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import Observation

extension WitlyRedesign {
    /// Chat info in the new look, with its pages. Off in every build. A debug build can be started with `WITLY_CHAT_INFO=1`.
    static let showsChatInfo = isOn("WITLY_CHAT_INFO")
}

enum WitlyChatInfoA11yIdentifiers {
    static let mute = "witly-chat_info-mute"
    static let favourite = "witly-chat_info-favourite"
    static let invite = "witly-chat_info-invite"
    static let media = "witly-chat_info-media"
    static let witly = "witly-chat_info-witly"
    static let notifications = "witly-chat_info-notifications"
    static let pins = "witly-chat_info-pins"
    static let security = "witly-chat_info-security"
    static let undo = "witly-chat_info-undo"
}

/// One of the pictures on the tile "Photos and files".
struct WitlyChatPhoto: Identifiable, Equatable {
    let id: String
    let source: MediaSourceProxy
    var blurhash: String?
    var size: CGSize?
    
    /// The newest three, the newest first.
    static func latest(in items: [RoomTimelineItemProtocol]) -> [WitlyChatPhoto] {
        Array(items.reversed().compactMap { $0 as? ImageRoomTimelineItem }.prefix(3)).map { item in
            let info = item.content.imageInfo
            return .init(id: item.id.uniqueID.value, source: info.thumbnailSource ?? item.content.source,
                         blurhash: info.blurhash, size: info.thumbnailInfo?.size ?? info.size)
        }
    }
}

/// What chat info shows besides the state of Element's `RoomDetailsScreenViewModel`.
@Observable
final class WitlyChatInfoModel {
    let platform: WitlyPlatformIdentity
    let alerts: WitlyChatAlerts
    let chatSwitch: WitlyChatSwitch?
    /// Whether What Witly knows has something that the user hasn't seen.
    let hasNews: (() async -> Bool)?
    /// Opens a page of ours over chat info.
    let push: (CoordinatorProtocol) -> Void
    
    /// The bridge's own accounts in the chat, which are nobody.
    private(set) var botCount = 0
    private(set) var photos = [WitlyChatPhoto]()
    
    @ObservationIgnored private let roomProxy: JoinedRoomProxyProtocol
    @ObservationIgnored private let userSession: UserSessionProtocol
    @ObservationIgnored private var photoTimeline: TimelineProxyProtocol?
    @ObservationIgnored private var isLoadingPhotos = false
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    /// The user may have pictures hidden, everywhere or in public chats. A picture that has yet to be scanned isn't shown either.
    private var canShowPhotos: Bool {
        guard userSession.contentScannerService == nil else { return false }
        return switch userSession.clientProxy.timelineMediaVisibilityPublisher.value {
        case .always: true
        case .privateOnly: roomProxy.infoPublisher.value.isPrivate ?? false
        case .never: false
        }
    }
    
    /// A bridge's bot gives it away while the app itself isn't known.
    private var isFromAnotherApp: Bool {
        platform != .unknown || botCount > 0
    }
    
    /// Whether a poll that is made here arrives. The same rule is for "New poll" in the + menu (step 21 of the redesign).
    var takesPolls: Bool {
        platform == .whatsapp || !isFromAnotherApp
    }
    
    /// Who can read the chat, for "Security and privacy". Never says less than Witly's help does.
    var readers: [String] {
        // WAITING FOR THE OWNER'S APPROVAL: both texts. Don't switch chat info on before.
        var readers = [UntranslatedL10n.screenWitlyChatSecurityServers]
        // The server reads nothing of a chat that Witly is off in. While the app doesn't know whether it is, this shows.
        if chatSwitch?.isOn != false {
            readers.append(UntranslatedL10n.screenWitlyChatSecurityAi)
        }
        return readers
    }
    
    init(parameters: RoomDetailsScreenCoordinatorParameters) {
        roomProxy = parameters.roomProxy
        userSession = parameters.userSession
        platform = parameters.userSession.clientProxy.roomSummaryForIdentifier(parameters.roomProxy.id)?.platform ?? .unknown
        alerts = .init(roomProxy: parameters.roomProxy, settings: parameters.notificationSettings)
        chatSwitch = parameters.witlyChatSwitch
        hasNews = parameters.witlyHasKnowsNews
        push = parameters.witlyPush ?? { _ in }
        
        roomProxy.membersPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] members in
                self?.botCount = members.count { $0.membership == .join && WitlyBridgeIdentity.isBridgeBot(userID: $0.userID) }
            }
            .store(in: &cancellables)
    }
    
    /// Who may join, and the chat's own stickers. In a chat from another app this would change only Witly's side of it.
    func canChangeAccess(_ state: RoomDetailsScreenViewState) -> Bool {
        state.witlyIsGroup && state.canSeeSecurityAndPrivacy && !isFromAnotherApp
    }
    
    /// Only looks at the messages that are on the phone, and loads no older ones for it.
    func loadPhotos() async {
        guard canShowPhotos, photoTimeline == nil, !isLoadingPhotos else { return }
        isLoadingPhotos = true
        defer { isLoadingPhotos = false }
        
        guard case .success(let timeline) = await roomProxy.messageFilteredTimeline(focus: .live, allowedMessageTypes: [.image],
                                                                                    presentation: .mediaFilesScreen) else { return }
        photoTimeline = timeline
        await timeline.subscribeForUpdates()
        
        let factory = RoomTimelineItemFactory(userID: roomProxy.ownUserID,
                                              attributedStringBuilder: AttributedStringBuilder(mentionBuilder: PlainMentionBuilder(),
                                                                                               permalinkBuilder: PermalinkBuilder(userSettings: userSession.userSettings)),
                                              stateEventStringBuilder: RoomStateEventStringBuilder(userID: roomProxy.ownUserID))
        let isDM = roomProxy.infoPublisher.value.isDM
        let show: ([TimelineItemProxy]) -> Void = { [weak self] proxies in
            self?.photos = WitlyChatPhoto.latest(in: proxies.compactMap { proxy in
                guard case .event(let event) = proxy else { return nil }
                return factory.buildTimelineItem(for: event, isDM: isDM)
            })
        }
        timeline.timelineItemProvider.updatePublisher
            .receive(on: DispatchQueue.main)
            .sink { items, _ in show(items) }
            .store(in: &cancellables)
        show(timeline.timelineItemProvider.itemProxies)
    }
    
    #if DEBUG
    /// For made-up data, which has no timeline of photos.
    func showPhotos(_ photos: [WitlyChatPhoto]) {
        self.photos = photos
    }
    #endif
}

// MARK: - What Element's state says

extension RoomDetailsScreenViewState {
    /// A chat between two is one from the start. Only once its members are known can it turn out to have more people.
    var witlyIsGroup: Bool {
        dmRecipientInfo == nil && (!isDirect || accountOwner != nil)
    }
    
    /// What the tile "Notifications" says.
    var witlyAlertsText: String {
        guard case .loaded(let settings) = notificationSettingsState else { return notificationSettingsState.label }
        return settings.mode.witlyName
    }
    
    var witlyPinsText: String {
        switch pinnedEventsActionState {
        case .loading: L10n.commonLoading
        case .loaded(let count): UntranslatedL10n.screenWitlyChatInfoPinsCount(count)
        }
    }
    
    /// Element offers to share the link to a chat, and that to the other person in a chat between two.
    var witlySharedLink: URL? {
        for case .share(let link) in shortcuts {
            return link
        }
        return nil
    }
}

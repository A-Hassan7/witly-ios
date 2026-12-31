//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import Observation

extension WitlyRedesign {
    /// Chat info in the new look, with its pages. Off in the normal app. A debug build can be started with `WITLY_CHAT_INFO=1`.
    static let showsChatInfo = isOn("WITLY_CHAT_INFO")
    
    /// "Who can read this chat?" at the top of "Security and privacy". Off until its texts are approved, also in Witly Dev,
    /// where a tester can switch it on. A debug build can be started with `WITLY_CHAT_READERS=1`.
    static let showsChatReaders = isOn("WITLY_CHAT_READERS")
}

enum WitlyChatInfoA11yIdentifiers {
    static let topic = "witly-chat_info-topic"
    static let mute = "witly-chat_info-mute"
    static let favourite = "witly-chat_info-favourite"
    static let invite = "witly-chat_info-invite"
    static let media = "witly-chat_info-media"
    static let witly = "witly-chat_info-witly"
    static let notifications = "witly-chat_info-notifications"
    static let pins = "witly-chat_info-pins"
    static let security = "witly-chat_info-security"
    static let undo = "witly-chat_info-undo"
    /// Also on the page of a person.
    static let openApp = "witly-chat_info-open_app"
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
    /// Opens the app that the chat is from. Nil if it's from none.
    let otherApp: WitlyOtherAppLink?
    let alerts: WitlyChatAlerts
    /// Only says whether Witly is on. It is turned on and off on the page "Witly in this chat".
    let chatSwitch: WitlyChatSwitch?
    /// Whether "Security and privacy" says who can read the chat.
    let showsReaders: Bool
    /// Whether What Witly knows has something that the user hasn't seen.
    let hasNews: (() async -> Bool)?
    
    /// The bridge's own accounts in the chat, which are nobody.
    private(set) var botCount = 0
    private(set) var photos = [WitlyChatPhoto]()
    /// Whether the server said, when "Security and privacy" last opened, if Witly is on.
    private var isSwitchConfirmed = false
    
    @ObservationIgnored private let roomProxy: JoinedRoomProxyProtocol
    @ObservationIgnored private let userSession: UserSessionProtocol
    @ObservationIgnored private let push: (CoordinatorProtocol) -> Void
    @ObservationIgnored private let openInChat: () -> Void
    @ObservationIgnored private var isOpeningPage = false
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
    /// Slack's bridge has no polls. Instagram's takes them only in groups, and only after its Android sign-in, which Witly doesn't use.
    var takesPolls: Bool {
        platform == .whatsapp || !isFromAnotherApp
    }
    
    /// Who can read the chat, for "Security and privacy".
    var readers: [String] {
        // PLACEHOLDERS, NOT APPROVED: all of these texts wait for the owner's review of what Witly tells its users. They say
        // less than Witly's help does. Don't switch `showsChatReaders` on before.
        let servers = platform.displayName.map { UntranslatedL10n.screenWitlyChatSecurityServers($0) } ?? UntranslatedL10n.screenWitlyChatSecurityServersNoApp
        // Left out only when the server has said that Witly is off: another device may have switched it on since.
        let isOff = isSwitchConfirmed && chatSwitch?.isOn == false
        return isOff ? [servers] : [servers, UntranslatedL10n.screenWitlyChatSecurityAi]
    }
    
    init(parameters: RoomDetailsScreenCoordinatorParameters, opener: WitlyAppOpener = .current, showsReaders: Bool = WitlyRedesign.showsChatReaders) {
        self.showsReaders = showsReaders
        roomProxy = parameters.roomProxy
        userSession = parameters.userSession
        platform = parameters.userSession.clientProxy.roomSummaryForIdentifier(parameters.roomProxy.id)?.platform ?? .unknown
        otherApp = .init(platform: platform, opener: opener)
        alerts = .init(roomProxy: parameters.roomProxy, settings: parameters.notificationSettings)
        chatSwitch = parameters.witlyChatSwitch
        hasNews = parameters.witlyHasKnowsNews
        push = parameters.witlyPush ?? { _ in }
        openInChat = parameters.witlyOpenInChat ?? { }
        
        roomProxy.membersPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] members in
                self?.botCount = members.count { $0.membership == .join && WitlyBridgeIdentity.isBridgeBot(userID: $0.userID) }
            }
            .store(in: &cancellables)
    }
    
    /// Whether "Security and privacy" has something that isn't on chat info itself, as "Witly in this chat" is. Else there is no row
    /// for it, as in a chat between two while the page doesn't say who can read it.
    func hasSecurity(_ state: RoomDetailsScreenViewState) -> Bool {
        showsReaders || state.witlySharedLink != nil
    }
    
    /// "Security and privacy", which Element doesn't have.
    func openSecurity(context: RoomDetailsScreenViewModel.Context) {
        openPage { push(WitlyChatSecurityCoordinator(context: context, model: self)) }
    }
    
    /// For `readers` and the row "Witly in this chat", each time "Security and privacy" shows.
    func confirmSwitch() async {
        isSwitchConfirmed = await chatSwitch?.refresh() ?? false
    }
    
    /// "Witly in this chat".
    func openWitlyInChat() {
        openPage(openInChat)
    }
    
    /// A page of Element's that its flow would open twice. Not for a sheet: chat info doesn't appear again after one.
    func open(_ action: RoomDetailsScreenViewAction, context: RoomDetailsScreenViewModel.Context) {
        openPage { context.send(viewAction: action) }
    }
    
    /// Chat info, or a page that leads on from it, is in front again.
    func pageAppeared() {
        isOpeningPage = false
    }
    
    /// Element's state machine stops a second quick tap for most of its own pages, but doesn't know ours.
    private func openPage(_ page: () -> Void) {
        guard !isOpeningPage else { return }
        isOpeningPage = true
        page()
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
}

/// Which chats from another app only go from Chats when the user leaves them here. Leaving isn't passed on, so the user stays in them
/// there, and the bridge brings them back with the next message or reaction. The words for it stay with what was tried with a real
/// account. All other chats keep "Leave chat" and Element's question.
enum WitlyChatRemoval {
    /// To add groups from Instagram or Slack, put the app here.
    private static let groups: Set<WitlyPlatformIdentity> = [.whatsapp]
    /// To add chats between two, put their app here. Only the page that reports a chat has words for them: the question in chat info
    /// speaks of a group.
    private static let chatsBetweenTwo: Set<WitlyPlatformIdentity> = [.whatsapp]
    
    static func isOnlyFromChats(_ platform: WitlyPlatformIdentity, isGroup: Bool) -> Bool {
        (isGroup ? groups : chatsBetweenTwo).contains(platform)
    }
    
    /// The app in which the user stays in the group. Nil for a group that keeps "Leave chat".
    static func appKeepingGroup(_ platform: WitlyPlatformIdentity) -> String? {
        isOnlyFromChats(platform, isGroup: true) ? platform.displayName : nil
    }
}

/// What is asked before the user leaves a chat, or removes a group from Chats (`WitlyChatRemoval`).
struct WitlyLeaveQuestion: AlertProtocol {
    let title: String
    let message: String
    let confirmTitle: String
    
    /// - Parameter appName: The app in which the user stays in the group. Nil for all other chats, which keep Element's words.
    init(_ item: LeaveRoomAlertItem, appName: String?) {
        if let appName {
            title = UntranslatedL10n.screenWitlyChatInfoRemoveTitle
            message = UntranslatedL10n.screenWitlyChatInfoRemoveMessage(appName)
            confirmTitle = L10n.actionRemove
        } else {
            title = item.title
            message = item.subtitle
            confirmTitle = item.confirmationTitle
        }
    }
}

// MARK: - What Element's state says

extension RoomDetailsScreenViewState {
    /// A chat between two is one from the start. Only once its members are known can it turn out to have more people.
    var witlyIsGroup: Bool {
        dmRecipientInfo == nil && (!isDirect || accountOwner != nil)
    }
    
    /// The app in which the user stays in the group after removing it here (`WitlyChatRemoval`). Nil for all other chats, also for one
    /// that began between two and has more people now.
    func witlyAppKeepingGroup(_ platform: WitlyPlatformIdentity) -> String? {
        witlyIsGroup && !isDirect ? WitlyChatRemoval.appKeepingGroup(platform) : nil
    }
    
    /// What the app says while the user leaves the chat. Today's chat info says "Leave chat" for every chat, and so this too.
    func witlyLeavingText(_ platform: WitlyPlatformIdentity, isNewChatInfo: Bool = WitlyRedesign.showsChatInfo) -> String {
        isNewChatInfo && witlyAppKeepingGroup(platform) != nil ? UntranslatedL10n.screenWitlyChatInfoRemovingIndicator : UntranslatedL10n.screenWitlyChatInfoLeavingIndicator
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
    
    /// Only that of a group: a bridge writes one of its own into a chat between two, such as "WhatsApp private chat".
    var witlyTopic: AttributedString? {
        guard witlyIsGroup, let topic, topic.characters.contains(where: { !$0.isWhitespace }) else { return nil }
        return topic
    }
    
    /// The link to a group. In a chat between two, Element's is one to the person, with their ID in it.
    var witlySharedLink: URL? {
        guard witlyIsGroup else { return nil }
        for case .share(let link) in shortcuts {
            return link
        }
        return nil
    }
}

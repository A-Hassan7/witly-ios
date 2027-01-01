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
    static let block = "witly-chat_info-block"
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
    /// Whether a poll is among the messages of the chat that are loaded. No older ones are loaded for it.
    private(set) var hasPoll = false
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
    var isFromAnotherApp: Bool {
        platform != .unknown || botCount > 0
    }
    
    /// Whether there is a row for the polls. In a chat from another app only once it has one.
    var showsPolls: Bool {
        !isFromAnotherApp || hasPoll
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
                self?.botCount = members.witlyBotCount
            }
            .store(in: &cancellables)
        lookForPolls()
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
    
    /// Whether "Group details" has something to change: what the user may change and the app has.
    func canChangeDetails(_ state: RoomDetailsScreenViewState) -> Bool {
        state.canEditBaseInfo && (state.canEditRoomName || state.canEditRoomTopic && platform.witlyHasTopics
            || state.canEditRoomAvatar && platform.witlyHasGroupPictures)
    }
    
    private func lookForPolls() {
        let messages = roomProxy.timeline.timelineItemProvider
        hasPoll = messages.itemProxies.contains(where: \.isWitlyPoll)
        guard !hasPoll else { return }
        messages.updatePublisher
            .receive(on: DispatchQueue.main)
            .first { items, _ in items.contains(where: \.isWitlyPoll) }
            .sink { [weak self] _ in self?.hasPoll = true }
            .store(in: &cancellables)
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

private extension TimelineItemProxy {
    nonisolated var isWitlyPoll: Bool {
        guard case .event(let event) = self, case .msgLike(let message) = event.content, case .poll = message.kind else { return false }
        return true
    }
}

/// What the redesign offers to somebody who wants to be rid of a chat.
///
/// Leaving isn't passed on to another app. The user stays in the chat there, and the bridge brings it back with the next message or
/// reaction. So "Leave chat" is only for a chat from no other app.
nonisolated enum WitlyLeaving: Hashable {
    /// "Leave chat", with Element's question.
    case leave
    /// "Remove from Chats".
    case remove(WitlyChatRemoval)
    /// Nothing, as nobody has tried yet what happens in that app.
    case hidden
    
    /// The apps in which this was tried with a real account, in a group and in a chat between two. To switch Instagram or Slack on,
    /// put it here.
    private static let triedApps: Set<WitlyPlatformIdentity> = [.whatsapp]
    
    /// - Parameter isFromAnotherApp: whether it is from one, if that is known while the app itself isn't.
    init(_ platform: WitlyPlatformIdentity, isGroup: Bool, isFromAnotherApp: Bool = false) {
        if let appName = platform.displayName {
            self = Self.triedApps.contains(platform) ? .remove(.init(appName: appName, isGroup: isGroup)) : .hidden
        } else {
            self = isFromAnotherApp ? .hidden : .leave
        }
    }
    
    var removal: WitlyChatRemoval? {
        if case .remove(let removal) = self {
            removal
        } else {
            nil
        }
    }
}

/// A chat from another app that only goes from Chats, and its words.
nonisolated struct WitlyChatRemoval: Hashable {
    let appName: String
    let isGroup: Bool
    
    var question: String {
        isGroup ? UntranslatedL10n.screenWitlyChatInfoRemoveTitle : UntranslatedL10n.screenWitlyChatInfoRemoveChatTitle
    }
    
    var message: String {
        isGroup ? UntranslatedL10n.screenWitlyChatInfoRemoveMessage(appName) : UntranslatedL10n.screenWitlyChatInfoRemoveChatMessage(appName)
    }
    
    /// What the app says meanwhile.
    var runningText: String {
        isGroup ? UntranslatedL10n.screenWitlyChatInfoRemovingIndicator : UntranslatedL10n.screenWitlyChatInfoRemovingChatIndicator
    }
}

/// What is asked before the user leaves a chat, or removes it from Chats.
struct WitlyLeaveQuestion: AlertProtocol {
    let roomID: String
    /// Nil for a chat that keeps Element's words.
    let removal: WitlyChatRemoval?
    let title: String
    let message: String
    let confirmTitle: String
    
    init(_ item: LeaveRoomAlertItem, removal: WitlyChatRemoval?) {
        roomID = item.roomID
        self.removal = removal
        title = removal?.question ?? item.title
        message = removal?.message ?? item.subtitle
        confirmTitle = removal == nil ? item.confirmationTitle : L10n.actionRemove
    }
}

// MARK: - What Element's state says

extension RoomDetailsScreenViewState {
    /// A chat between two is one from the start. Only once its members are known can it turn out to have more people.
    var witlyIsGroup: Bool {
        dmRecipientInfo == nil && (!isDirect || accountOwner != nil)
    }
    
    /// What chat info offers in its last row. A chat that began between two and has more people now is not called a group.
    func witlyLeaving(_ platform: WitlyPlatformIdentity, isFromAnotherApp: Bool = false) -> WitlyLeaving {
        .init(platform, isGroup: !isDirect, isFromAnotherApp: isFromAnotherApp)
    }
    
    /// What the app says while the user leaves the chat. Today's chat info says "Leave chat" for every chat, and so this too.
    func witlyLeavingText(_ platform: WitlyPlatformIdentity, isNewChatInfo: Bool = WitlyRedesign.showsChatInfo) -> String {
        guard isNewChatInfo, let removal = witlyLeaving(platform).removal else { return UntranslatedL10n.screenWitlyChatInfoLeavingIndicator }
        return removal.runningText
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

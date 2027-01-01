//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Chat info of a chat between two.
class WitlyMadeUpChatInfoScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chatInfo"
    }
    
    var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[0]
    }
    
    var info: WitlyMadeUpChatInfo {
        .init(chat: chat)
    }
    
    override var view: AnyView {
        Self.page(info.board)
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        WitlyMadeUp.scrollIfAsked()
        return super.start(in: context)
    }
    
    /// Made once, as a page brings its own view models.
    static func page(_ content: some View) -> AnyView {
        AnyView(ElementNavigationStack { content })
    }
}

/// Of a muted group that the user may change, with something new in What Witly knows.
class WitlyMadeUpChatInfoGroupScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatInfoGroup"
    }
    
    override var chat: WitlyMadeUp.Chat {
        WitlyMadeUp.chats[1]
    }
    
    override var info: WitlyMadeUpChatInfo {
        .init(chat: chat, isAdmin: true, hasNews: true)
    }
}

/// Without photos and pins, and with Witly off.
class WitlyMadeUpChatInfoOffScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatInfoOff"
    }
    
    override var info: WitlyMadeUpChatInfo {
        .init(chat: chat, isWitlyOff: true, isEmpty: true)
    }
}

/// Just muted. The notice goes after five seconds.
final class WitlyMadeUpChatInfoMutedScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatInfoMuted"
    }
    
    override var info: WitlyMadeUpChatInfo {
        let info = super.info
        info.model.alerts.willMute(from: RoomNotificationSettingsProxyMock(with: .init()))
        info.model.alerts.changed(isMuted: true)
        return info
    }
}

/// Scrolled to the end, for pictures with the largest text.
final class WitlyMadeUpChatInfoEndScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatInfoEnd"
    }
    
    override var view: AnyView {
        Self.page(info.board.defaultScrollAnchor(.bottom))
    }
}

final class WitlyMadeUpChatInfoGroupEndScreen: WitlyMadeUpChatInfoGroupScreen {
    override class var name: String {
        "chatInfoGroupEnd"
    }
    
    override var view: AnyView {
        Self.page(info.board.defaultScrollAnchor(.bottom))
    }
}

// MARK: - Its pages

final class WitlyMadeUpChatSecurityScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatSecurity"
    }
    
    override var view: AnyView {
        Self.page(info.security)
    }
}

final class WitlyMadeUpChatSecurityOffScreen: WitlyMadeUpChatInfoOffScreen {
    override class var name: String {
        "chatSecurityOff"
    }
    
    override var view: AnyView {
        Self.page(info.security)
    }
}

/// Of a group of Witly's own, from no other app.
final class WitlyMadeUpChatSecurityGroupScreen: WitlyMadeUpChatInfoGroupScreen {
    override class var name: String {
        "chatSecurityGroup"
    }
    
    override var info: WitlyMadeUpChatInfo {
        .init(chat: chat, platform: .unknown, isAdmin: true)
    }
    
    override var view: AnyView {
        Self.page(info.security)
    }
}

final class WitlyMadeUpChatAlertsScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatAlerts"
    }
    
    override var view: AnyView {
        Self.page(info.alerts)
    }
}

/// Set to mentions only where that can't work.
final class WitlyMadeUpChatAlertsUselessScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatAlertsUseless"
    }
    
    override var info: WitlyMadeUpChatInfo {
        .init(chat: chat, rule: .mentionsAndKeywordsOnly, canAlertForMentionsOnly: false)
    }
    
    override var view: AnyView {
        Self.page(info.alerts)
    }
}

/// The usual rule is mentions only, where that can't work.
final class WitlyMadeUpChatAlertsUsualUselessScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatAlertsUsualUseless"
    }
    
    override var info: WitlyMadeUpChatInfo {
        .init(chat: chat, rule: .mentionsAndKeywordsOnly, usualRule: .mentionsAndKeywordsOnly, canAlertForMentionsOnly: false)
    }
    
    override var view: AnyView {
        Self.page(info.alerts)
    }
}

class WitlyMadeUpChatMediaScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatMedia"
    }
    
    var mode: MediaEventsTimelineScreenMode {
        .media
    }
    
    override var view: AnyView {
        Self.page(info.media(mode: mode))
    }
}

class WitlyMadeUpChatFilesScreen: WitlyMadeUpChatMediaScreen {
    override class var name: String {
        "chatFiles"
    }
    
    override var mode: MediaEventsTimelineScreenMode {
        .files
    }
}

/// Element's own page, which the app has without `WITLY_CHAT_INFO`. Its bubbles are those of a chat.
final class WitlyMadeUpElementFilesScreen: WitlyMadeUpChatFilesScreen {
    override class var name: String {
        "chatFilesElement"
    }
    
    override var view: AnyView {
        Self.page(info.elementMedia(mode: mode))
    }
}

final class WitlyMadeUpChatMediaEmptyScreen: WitlyMadeUpChatMediaScreen {
    override class var name: String {
        "chatMediaEmpty"
    }
    
    override var info: WitlyMadeUpChatInfo {
        .init(chat: chat, isEmpty: true)
    }
}

class WitlyMadeUpChatPinsScreen: WitlyMadeUpChatInfoScreen {
    override class var name: String {
        "chatPins"
    }
    
    override var view: AnyView {
        Self.page(info.pins)
    }
}

final class WitlyMadeUpChatPinsEmptyScreen: WitlyMadeUpChatPinsScreen {
    override class var name: String {
        "chatPinsEmpty"
    }
    
    override var info: WitlyMadeUpChatInfo {
        .init(chat: chat, isEmpty: true)
    }
}

// MARK: - In the app

/// The whole app on a chat's info, to open every row of it. Needs `WITLY_CHAT_INFO=1`.
class WitlyMadeUpChatInfoAppScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "chatInfoApp"
    }
    
    override var route: AppRoute? {
        .roomDetails(roomID: WitlyMadeUp.chats[0].id)
    }
    
    override var checkDuration: Duration {
        .seconds(5)
    }
    
    /// For the notice after Block, with its Undo.
    override var showsIndicators: Bool {
        true
    }
}

/// The same for a chat that has a poll.
final class WitlyMadeUpChatInfoPollAppScreen: WitlyMadeUpChatInfoAppScreen {
    override class var name: String {
        "chatInfoPollApp"
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.roomForIdentifierClosure = { id in
            WitlyMadeUp.chats.first { $0.id == id }.map { .joined($0.infoRoomProxy(hasPoll: true)) }
        }
        return clientProxy
    }
}

/// The same for a group that the user may change.
class WitlyMadeUpChatInfoGroupAppScreen: WitlyMadeUpChatInfoAppScreen {
    override class var name: String {
        "chatInfoGroupApp"
    }
    
    override var route: AppRoute? {
        .roomDetails(roomID: WitlyMadeUp.chats[1].id)
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.roomForIdentifierClosure = { id in
            WitlyMadeUp.chats.first { $0.id == id }.map { .joined($0.infoRoomProxy(isAdmin: $0.isGroup, hasPins: true)) }
        }
        return clientProxy
    }
}

/// The same, where leaving the group never ends, so that what the app says meanwhile stays.
final class WitlyMadeUpChatInfoGroupLeavingScreen: WitlyMadeUpChatInfoGroupAppScreen {
    override class var name: String {
        "chatInfoGroupLeaving"
    }
    
    override var showsIndicators: Bool {
        true
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.roomForIdentifierClosure = { id in
            WitlyMadeUp.chats.first { $0.id == id }.map { .joined($0.neverLeftRoomProxy) }
        }
        return clientProxy
    }
}

/// The whole app on the inbox, where leaving a chat never ends either.
final class WitlyMadeUpAppLeavingScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "appLeaving"
    }
    
    override var showsIndicators: Bool {
        true
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.roomForIdentifierClosure = { id in
            WitlyMadeUp.chats.first { $0.id == id }.map { .joined($0.neverLeftRoomProxy) }
        }
        return clientProxy
    }
}

private extension WitlyMadeUp.Chat {
    var neverLeftRoomProxy: JoinedRoomProxyMock {
        let roomProxy = infoRoomProxy(hasPins: true)
        roomProxy.leaveRoomClosure = {
            try? await Task.sleep(for: .seconds(3600))
            return .success(())
        }
        return roomProxy
    }
    
    /// The app that the chat is from, or the one that `WITLY_FROM` names, such as `instagram`. `unknown` is none.
    var shownPlatform: WitlyPlatformIdentity {
        ProcessInfo.witlySetting("WITLY_FROM").flatMap(WitlyPlatformIdentity.init) ?? platform
    }
}

// MARK: - Reporting a chat

/// Element's page that reports a chat, here a group from WhatsApp. It stays after the report. With `WITLY_REPORT=notRemoved` the
/// report arrives and leaving fails.
final class WitlyMadeUpReportChatScreen: WitlyMadeUpScreen {
    private let chat = WitlyMadeUp.chats[1]
    private var viewModel: ReportRoomScreenViewModel?
    
    override class var name: String {
        "reportChat"
    }
    
    override var view: AnyView {
        AnyView(viewModel.map { WitlyMadeUpReportChatView(viewModel: $0, chat: chat) })
    }
    
    /// With Element's messages over the app, which say how it went.
    override func start(in context: Context) -> CoordinatorProtocol? {
        let roomProxy = chat.infoRoomProxy()
        roomProxy.reportRoomReasonReturnValue = .success(())
        roomProxy.leaveRoomReturnValue = ProcessInfo.witlySetting("WITLY_REPORT") == "notRemoved" ? .failure(.eventNotFound) : .success(())
        viewModel = ReportRoomScreenViewModel(roomProxy: roomProxy, userIndicatorController: context.userIndicatorController,
                                              witlyLeaving: { [chat] _ in chat.leaving })
        return super.start(in: context)
    }
}

private extension WitlyMadeUp.Chat {
    var leaving: WitlyLeaving {
        .init(shownPlatform, isGroup: isGroup)
    }
}

private struct WitlyMadeUpReportChatView: View {
    let viewModel: ReportRoomScreenViewModel
    let chat: WitlyMadeUp.Chat
    
    var body: some View {
        ElementNavigationStack {
            ReportRoomScreen(context: viewModel.context, witlyFoot: WitlyReportWords.foot(platform: chat.shownPlatform))
        }
    }
}

// MARK: - What they are made of

/// Element's view models and Witly's own, for one invented chat.
struct WitlyMadeUpChatInfo {
    let viewModel: RoomDetailsScreenViewModel
    let model: WitlyChatInfoModel
    
    private let chat: WitlyMadeUp.Chat
    private let roomProxy: JoinedRoomProxyMock
    private let notificationSettings: NotificationSettingsProxyMock
    private let isEmpty: Bool
    
    /// - Parameters:
    ///   - platform: the app it comes from, if not that of the chat.
    ///   - rule: how it notifies, if not as the chat does.
    ///   - usualRule: how chats without a rule of their own notify.
    ///   - opener: which other apps are installed. All of them, if not said otherwise.
    init(chat: WitlyMadeUp.Chat, platform: WitlyPlatformIdentity? = nil, isAdmin: Bool = false, isWitlyOff: Bool = false, hasNews: Bool = false, isEmpty: Bool = false,
         rule: RoomNotificationModeProxy? = nil, usualRule: RoomNotificationModeProxy = .allMessages, canAlertForMentionsOnly: Bool = true,
         opener: WitlyAppOpener = WitlyMadeUp.appOpener) {
        self.chat = chat
        self.isEmpty = isEmpty
        roomProxy = chat.infoRoomProxy(isAdmin: isAdmin, hasPins: !isEmpty, hasPhotos: !isEmpty)
        notificationSettings = NotificationSettingsProxyMock(with: .init(defaultRoomMode: usualRule, roomMode: rule ?? (chat.isMuted ? .mute : .allMessages),
                                                                         canPushEncryptedEvents: canAlertForMentionsOnly))
        
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.roomSummaryForIdentifierClosure = { _ in
            var summary = chat.summary
            summary.platform = platform ?? chat.shownPlatform
            return summary
        }
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        var service = WitlyPreviewContextService.samples
        service.off = isWitlyOff ? [chat.id] : []
        let loader = WitlyKnows.preview(service: service).loader
        loader.chatsOff.changed(chat.id, isOff: isWitlyOff)
        let parameters = RoomDetailsScreenCoordinatorParameters(roomProxy: roomProxy,
                                                                userSession: userSession,
                                                                analyticsService: AnalyticsServiceMock(.init()),
                                                                userIndicatorController: UserIndicatorControllerMock(),
                                                                notificationSettings: notificationSettings,
                                                                attributedStringBuilder: AttributedStringBuilder(mentionBuilder: PlainMentionBuilder(), permalinkBuilder: .mock),
                                                                witlyHasKnowsNews: { hasNews },
                                                                witlyChatSwitch: .init(roomID: chat.id, loader: loader))
        model = WitlyChatInfoModel(parameters: parameters, opener: opener)
        viewModel = RoomDetailsScreenViewModel(roomProxy: roomProxy,
                                               userSession: userSession,
                                               analyticsService: parameters.analyticsService,
                                               userIndicatorController: parameters.userIndicatorController,
                                               notificationSettingsProxy: notificationSettings,
                                               attributedStringBuilder: parameters.attributedStringBuilder)
    }
    
    var board: some View {
        WitlyChatInfoScreen(context: viewModel.context, model: model)
            .modifier(WitlyMadeUpKept(objects: [viewModel]))
    }
    
    var security: some View {
        WitlyChatSecurityScreen(context: viewModel.context, model: model)
            .modifier(WitlyMadeUpKept(objects: [viewModel]))
    }
    
    var alerts: some View {
        let settings = RoomNotificationSettingsScreenViewModel(notificationSettingsProxy: notificationSettings, roomProxy: roomProxy,
                                                               displayAsUserDefinedRoomSettings: false)
        return WitlyChatAlertsScreen(context: settings.context, alerts: model.alerts, room: roomProxy.details, mediaProvider: MediaProviderMock(.init()))
            .modifier(WitlyMadeUpKept(objects: [settings]))
    }
    
    var pins: some View {
        let pins = PinnedEventsTimelineScreenViewModel(roomProxy: roomProxy, userIndicatorController: UserIndicatorControllerMock(),
                                                       userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        let timeline = WitlyMadeUp.timelineViewModel(kind: .pinned, items: isEmpty ? [] : WitlyMadeUp.pinnedItems(in: chat), roomProxy: roomProxy)
        return WitlyChatPinsScreen(context: pins.context, timelineContext: timeline.context)
            .modifier(WitlyMadeUpKept(objects: [pins, timeline]))
    }
    
    func media(mode: MediaEventsTimelineScreenMode) -> some View {
        let media = mediaViewModel(mode: mode)
        return WitlyChatMediaScreen(context: media.context)
            .modifier(WitlyMadeUpKept(objects: [media]))
    }
    
    func elementMedia(mode: MediaEventsTimelineScreenMode) -> some View {
        let media = mediaViewModel(mode: mode)
        return MediaEventsTimelineScreen(context: media.context)
            .modifier(WitlyMadeUpKept(objects: [media]))
    }
    
    private func mediaViewModel(mode: MediaEventsTimelineScreenMode) -> MediaEventsTimelineScreenViewModel {
        let timeline = { (items: [RoomTimelineItemProtocol]) in
            WitlyMadeUp.timelineViewModel(kind: .media(.mediaFilesScreen), items: isEmpty ? [] : items, roomProxy: roomProxy)
        }
        return MediaEventsTimelineScreenViewModel(mediaTimelineViewModel: timeline(WitlyMadeUp.mediaItems),
                                                  filesTimelineViewModel: timeline(WitlyMadeUp.fileItems),
                                                  initialScreenMode: mode,
                                                  mediaProvider: MediaProviderMock(.init()),
                                                  userIndicatorController: UserIndicatorControllerMock(),
                                                  appMediator: AppMediatorMock())
    }
}

/// Keeps the view models alive, as a coordinator does in the app.
struct WitlyMadeUpKept: ViewModifier {
    let objects: [AnyObject]
    
    func body(content: Content) -> some View {
        content
    }
}

// MARK: - Previews

/// Without snapshots, as the made-up data is not for the release build's previews.
struct WitlyChatInfoScreen_Previews: PreviewProvider {
    static var previews: some View {
        WitlyMadeUpChatInfoScreen().view.previewDisplayName("Between two")
        WitlyMadeUpChatInfoGroupScreen().view.previewDisplayName("Group")
        WitlyMadeUpChatInfoOffScreen().view.previewDisplayName("Witly off")
        WitlyMadeUpChatInfoScreen().view.dynamicTypeSize(.accessibility5).previewDisplayName("Largest text")
        WitlyMadeUpChatSecurityScreen().view.previewDisplayName("Security and privacy")
        WitlyMadeUpChatAlertsScreen().view.previewDisplayName("Notifications")
        WitlyMadeUpChatMediaScreen().view.previewDisplayName("Photos")
        WitlyMadeUpChatFilesScreen().view.previewDisplayName("Files")
        WitlyMadeUpChatPinsScreen().view.previewDisplayName("Pins")
        WitlyMadeUpChatPinsEmptyScreen().view.previewDisplayName("No pins")
    }
}
#endif

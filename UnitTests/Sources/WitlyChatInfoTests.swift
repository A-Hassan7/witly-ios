//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import Foundation
import MatrixRustSDKMocks
import Testing

/// Every person, chat and message is invented.
struct WitlyChatInfoTests {
    private let priya = WitlyMadeUp.chats[0]
    private let flat = WitlyMadeUp.chats[1]
    
    // MARK: - Muting, and undoing it
    
    @Test
    func undoBringsBackTheUsualRule() async {
        let settings = NotificationSettingsProxyMock(with: .init())
        let alerts = WitlyChatAlerts(roomProxy: priya.roomProxy, settings: settings)
        alerts.willMute(from: rule(.allMessages, isUsual: true))
        #expect(!alerts.showsMuted)
        alerts.changed(isMuted: true)
        #expect(alerts.showsMuted)
        
        await alerts.undo()
        #expect(!alerts.showsMuted)
        #expect(settings.restoreDefaultNotificationModeRoomIdReceivedRoomId == priya.id)
        #expect(!settings.setNotificationModeRoomIdModeCalled)
        #expect(!alerts.isUndoFailed)
    }
    
    @Test
    func undoBringsBackAChatsOwnRule() async {
        let settings = NotificationSettingsProxyMock(with: .init())
        let alerts = WitlyChatAlerts(roomProxy: priya.roomProxy, settings: settings)
        alerts.willMute(from: rule(.mentionsAndKeywordsOnly, isUsual: false))
        alerts.changed(isMuted: true)
        await alerts.undo()
        
        #expect(settings.setNotificationModeRoomIdModeReceivedArguments?.mode == .mentionsAndKeywordsOnly)
        #expect(!settings.restoreDefaultNotificationModeRoomIdCalled)
        
        // Only once.
        await alerts.undo()
        #expect(settings.setNotificationModeRoomIdModeCallsCount == 1)
    }
    
    @Test
    func aFailedUndoCanBeTriedAgain() async {
        let settings = NotificationSettingsProxyMock(with: .init())
        settings.restoreDefaultNotificationModeRoomIdClosure = { _ in throw URLError(.notConnectedToInternet) }
        let alerts = WitlyChatAlerts(roomProxy: priya.roomProxy, settings: settings)
        alerts.willMute(from: rule(.allMessages, isUsual: true))
        alerts.changed(isMuted: true)
        await alerts.undo()
        #expect(alerts.isUndoFailed)
        
        settings.restoreDefaultNotificationModeRoomIdClosure = nil
        alerts.isUndoFailed = false
        await alerts.undo()
        #expect(settings.restoreDefaultNotificationModeRoomIdCallsCount == 2)
        #expect(!alerts.isUndoFailed)
    }
    
    @Test
    func theNoticeGoesByItself() async throws {
        let alerts = WitlyChatAlerts(roomProxy: priya.roomProxy, settings: NotificationSettingsProxyMock(with: .init()), stay: .milliseconds(20))
        alerts.willMute(from: rule(.allMessages, isUsual: true))
        alerts.changed(isMuted: true)
        #expect(alerts.showsMuted)
        try await deferFulfillment(alerts.observe(\.showsMuted)) { !$0 }.fulfill()
    }
    
    @Test
    func aMuteThatFailedIsForgotten() {
        let alerts = WitlyChatAlerts(roomProxy: priya.roomProxy, settings: NotificationSettingsProxyMock(with: .init()))
        alerts.willMute(from: rule(.allMessages, isUsual: true))
        alerts.muteMayHaveFailed()
        // Another device mutes it later.
        alerts.changed(isMuted: true)
        #expect(!alerts.showsMuted)
    }
    
    @Test
    func onlyMutingItHereShowsTheNotice() {
        let alerts = WitlyChatAlerts(roomProxy: priya.roomProxy, settings: NotificationSettingsProxyMock(with: .init()))
        // On another device, or from the start.
        alerts.changed(isMuted: true)
        #expect(!alerts.showsMuted)
        
        // It was muted already, so the tap unmutes it.
        alerts.willMute(from: rule(.mute, isUsual: false))
        alerts.changed(isMuted: true)
        #expect(!alerts.showsMuted)
        
        alerts.willMute(from: rule(.allMessages, isUsual: true))
        alerts.changed(isMuted: true)
        alerts.changed(isMuted: false)
        #expect(!alerts.showsMuted)
    }
    
    // MARK: - The page Notifications
    
    @Test
    func theUsualRuleIsNamedOnceItIsKnown() async {
        let settings = NotificationSettingsProxyMock(with: .init(defaultRoomMode: .mentionsAndKeywordsOnly))
        let alerts = WitlyChatAlerts(roomProxy: flat.roomProxy, settings: settings)
        #expect(WitlyChatAlertChoice.all.map { $0.title(usualMode: alerts.usualMode) }
            == ["Use the usual rule", "All messages", "Mentions and replies", "Mute in Witly"])
        
        await alerts.loadUsualMode()
        #expect(WitlyChatAlertChoice.usual.title(usualMode: alerts.usualMode) == "Use the usual rule · Mentions and replies")
        // Seven people are no chat between two.
        #expect(settings.getDefaultRoomNotificationModeIsEncryptedIsOneToOneReceivedArguments?.isOneToOne == false)
    }
    
    @Test
    func theTickFollowsTheTap() {
        var state = RoomNotificationSettingsScreenViewState(bindings: .init(), navigationTitle: "", customSettingsSectionHeader: "")
        #expect(state.witlyChoice == nil)
        
        state.notificationSettingsState = .loaded(settings: rule(.allMessages, isUsual: true))
        #expect(state.witlyChoice == .usual)
        state.pendingCustomMode = .mute
        #expect(state.witlyChoice == .own(.mute))
        
        state.pendingCustomMode = nil
        state.notificationSettingsState = .loaded(settings: rule(.allMessages, isUsual: false))
        #expect(state.witlyChoice == .own(.allMessages))
        state.isRestoringDefaultSetting = true
        #expect(state.witlyChoice == .usual)
    }
    
    @Test("Mentions and replies is left out where it can't work, but stays with a warning in a chat that has it")
    func mentionsThatDoNotWork() {
        let mentions = WitlyChatAlertChoice.own(.mentionsAndKeywordsOnly)
        var state = RoomNotificationSettingsScreenViewState(bindings: .init(), navigationTitle: "", customSettingsSectionHeader: "")
        #expect(state.witlyChoices == WitlyChatAlertChoice.all, "Nothing jumps while the settings load")
        
        state.notificationSettingsState = .loaded(settings: rule(.allMessages, isUsual: true))
        state.shouldDisplayMentionsOnlyDisclaimer = true
        #expect(state.witlyChoices == [.usual, .own(.allMessages), .own(.mute)])
        
        state.notificationSettingsState = .loaded(settings: rule(.mentionsAndKeywordsOnly, isUsual: false))
        #expect(state.witlyChoices == WitlyChatAlertChoice.all)
        #expect(state.witlyNote(for: mentions, usualMode: .allMessages) == "Doesn’t work in this chat. You won’t get alerts.")
        #expect(state.witlyNote(for: .own(.mute), usualMode: .allMessages) == nil)
        #expect(state.witlyNote(for: .usual, usualMode: .allMessages) == nil)
        #expect(state.witlyNote(for: .usual, usualMode: nil) == nil, "The usual rule isn't known yet")
        #expect(state.witlyNote(for: .usual, usualMode: .mentionsAndKeywordsOnly) == "Doesn’t work in this chat. You won’t get alerts.")
        
        state.shouldDisplayMentionsOnlyDisclaimer = false
        #expect(state.witlyNote(for: mentions, usualMode: .allMessages) == nil)
        #expect(state.witlyNote(for: .usual, usualMode: .mentionsAndKeywordsOnly) == nil)
    }
    
    // MARK: - What the Board says
    
    @Test
    func aChatBetweenTwoIsNoGroup() async throws {
        let info = WitlyMadeUpChatInfo(chat: priya)
        // From the start, before its members are known.
        #expect(!info.viewModel.context.viewState.witlyIsGroup)
        try await wait(for: info) { $0.dmRecipientInfo != nil && $0.notificationSettingsState.isLoaded && !$0.pinnedEventsActionState.isLoading }
        
        let state = info.viewModel.context.viewState
        #expect(!state.witlyIsGroup)
        // Element's link would have the person's ID in it.
        #expect(state.witlySharedLink == nil)
        #expect(state.witlyAlertsText == "All messages")
        #expect(state.witlyPinsText == "3 · Only you")
        #expect(state.bindings.isFavourite)
        #expect(info.model.platform == .whatsapp)
    }
    
    @Test
    func aGroupIsOne() async throws {
        let info = WitlyMadeUpChatInfo(chat: flat, isAdmin: true)
        try await wait(for: info) { $0.accountOwner != nil && $0.notificationSettingsState.isLoaded }
        
        let state = info.viewModel.context.viewState
        #expect(state.witlyIsGroup)
        #expect(state.witlyAlertsText == "Muted")
        #expect(state.canEditBaseInfo && state.canEditRolesOrPermissions && state.canSeeKnockingRequests)
    }
    
    @Test("A chat from WhatsApp is only removed from Chats")
    func removingAChatFromChats() throws {
        let group = WitlyMadeUpChatInfo(chat: flat).viewModel.context.viewState
        let groupRemoval = try #require(group.witlyLeaving(.whatsapp).removal)
        #expect(groupRemoval == .init(appName: "WhatsApp", isGroup: true))
        let groupQuestion = WitlyLeaveQuestion(.init(roomID: flat.id, isDM: false, state: .private), removal: groupRemoval)
        #expect(groupQuestion.title == "Remove this group from Chats?")
        #expect(groupQuestion.message == "You’ll still be in the group on WhatsApp. It comes back here when something new happens in it.")
        #expect(groupQuestion.confirmTitle == "Remove")
        #expect(group.witlyLeavingText(.whatsapp, isNewChatInfo: true) == "Removing group")
        
        let chat = WitlyMadeUpChatInfo(chat: priya).viewModel.context.viewState
        let chatRemoval = try #require(chat.witlyLeaving(.whatsapp).removal)
        #expect(chatRemoval == .init(appName: "WhatsApp", isGroup: false))
        let chatQuestion = WitlyLeaveQuestion(.init(roomID: priya.id, isDM: true, state: .private), removal: chatRemoval)
        #expect(chatQuestion.title == "Remove this chat?")
        #expect(chatQuestion.message == "It stays on WhatsApp. It comes back here when something new happens in it.")
        #expect(chatQuestion.confirmTitle == "Remove")
        #expect(chat.witlyLeavingText(.whatsapp, isNewChatInfo: true) == "Removing chat")
        
        #expect(UntranslatedL10n.screenWitlyChatInfoRemoveAction == "Remove from Chats")
        // Today's chat info keeps its words.
        for state in [group, chat] {
            #expect(state.witlyLeavingText(.whatsapp, isNewChatInfo: false) == "Leaving chat")
        }
    }
    
    @Test("Nobody has tried it in the other apps, so nothing is offered there", arguments: [WitlyPlatformIdentity.instagram, .slack], [true, false])
    func leavingIsHidden(platform: WitlyPlatformIdentity, isGroup: Bool) {
        #expect(WitlyLeaving(platform, isGroup: isGroup) == .hidden)
        #expect(WitlyMadeUpChatInfo(chat: isGroup ? flat : priya).viewModel.context.viewState.witlyLeaving(platform) == .hidden)
    }
    
    @Test("A chat from no other app keeps its words")
    func leavingAChatFromNoOtherApp() {
        for chat in [priya, flat] {
            let state = WitlyMadeUpChatInfo(chat: chat).viewModel.context.viewState
            #expect(state.witlyLeaving(.unknown) == .leave)
            #expect(state.witlyLeavingText(.unknown, isNewChatInfo: true) == "Leaving chat")
        }
        for isDM in [true, false] {
            let item = LeaveRoomAlertItem(roomID: flat.id, isDM: isDM, state: .private)
            let question = WitlyLeaveQuestion(item, removal: nil)
            #expect([question.title, question.message, question.confirmTitle] == [item.title, item.subtitle, L10n.actionLeave])
        }
        // Not one that a bridge's bot is in, while its app isn't known.
        #expect(WitlyLeaving(.unknown, isGroup: true, isFromAnotherApp: true) == .hidden)
    }
    
    @Test("The switch of the report page: WhatsApp has words of its own, and only the redesign leaves it out for the other apps",
          arguments: WitlyPlatformIdentity.allCases)
    func reportPageSwitch(platform: WitlyPlatformIdentity) {
        for chat in [priya, flat] {
            let clientProxy = ClientProxyMock(.init())
            clientProxy.roomSummaryForIdentifierClosure = { _ in
                var summary = chat.summary
                summary.platform = platform
                return summary
            }
            let expected: (redesign: WitlyLeaving, today: WitlyLeaving) = switch platform {
            case .whatsapp: (.remove(.init(appName: "WhatsApp", isGroup: chat.isGroup)), .remove(.init(appName: "WhatsApp", isGroup: chat.isGroup)))
            case .instagram, .slack: (.hidden, .leave)
            case .unknown: (.leave, .leave)
            }
            #expect(WitlyReportWords.leaving(roomID: chat.id, members: [], clientProxy: clientProxy, isRedesign: true) == expected.redesign)
            #expect(WitlyReportWords.leaving(roomID: chat.id, members: [], clientProxy: clientProxy, isRedesign: false) == expected.today)
        }
    }
    
    @Test
    func wordsOfTheReportPageSwitch() {
        #expect(WitlyReportWords.leave(isRemoval: true) == "Remove from Chats")
        #expect(UntranslatedL10n.screenWitlyChatReportRemoveNote == "It comes back when something new happens in it.")
        #expect(WitlyReportWords.leave(isRemoval: false) == "Leave chat")
        
        // A chat that the app doesn't know is not said to come back.
        let clientProxy = ClientProxyMock(.init())
        clientProxy.roomSummaryForIdentifierClosure = { _ in nil }
        #expect(WitlyReportWords.leaving(roomID: flat.id, members: [], clientProxy: clientProxy, isRedesign: true) == .leave)
    }
    
    @Test
    func onlyAGroupHasATopic() {
        let bridges = AttributedString("WhatsApp private chat")
        var state = WitlyMadeUpChatInfo(chat: priya).viewModel.context.viewState
        state.topic = bridges
        #expect(state.witlyTopic == nil)
        
        state = WitlyMadeUpChatInfo(chat: flat).viewModel.context.viewState
        #expect(state.witlyTopic != nil)
        state.topic = " \n"
        #expect(state.witlyTopic == nil)
    }
    
    @Test("Favourite has the British spelling on every phone in English", arguments: ["en", "en-US"])
    func favouriteWords(language: String) {
        Bundle.overrideLocalizations = [language]
        defer { Bundle.overrideLocalizations = nil }
        #expect(L10n.commonFavourite == "Favourite")
        #expect(UntranslatedL10n.screenWitlyChatInfoUnfavourite == "Unfavourite")
        #expect(UntranslatedL10n.screenWitlyChatInfoOnlyWitly == "Mute and favourite only change Witly.")
    }
    
    @Test
    func theBridgesBotIsNobody() async throws {
        let ids = ["@sam:example.com", "@whatsapp_1:example.com", "@whatsapp_2:example.com", "@whatsappbot-1a2b3c4d:example.com"]
        let members = ids.map { RoomMemberProxyMock(with: .init(userID: $0, membership: .join)) }
        let model = makeModel(roomProxy: JoinedRoomProxyMock(.init(id: flat.id, members: members, ownUserID: ids[0])))
        let deferred = deferFulfillment(model.observe(\.botCount)) { $0 == 1 }
        try await deferred.fulfill()
    }
    
    @Test("Security and privacy has a row only for what isn't on chat info itself")
    func securityWithoutReaders() async throws {
        #expect(!WitlyRedesign.showsChatReaders)
        let person = WitlyMadeUpChatInfo(chat: priya)
        try await wait(for: person) { $0.dmRecipientInfo != nil }
        #expect(!person.model.showsReaders)
        #expect(person.model.chatSwitch != nil)
        #expect(!person.model.hasSecurity(person.viewModel.context.viewState), "Witly in this chat is a tile already")
        
        let group = WitlyMadeUpChatInfo(chat: flat)
        try await wait(for: group) { $0.witlySharedLink != nil }
        #expect(group.model.hasSecurity(group.viewModel.context.viewState), "Share private link")
        
        // Once its texts are approved.
        #expect(makeModel(roomProxy: priya.roomProxy, showsReaders: true).hasSecurity(person.viewModel.context.viewState))
    }
    
    @Test("Who can read a chat names its app, and Witly's AI while Witly may be on")
    func readers() async {
        let ai = "Witly’s AI reads this chat to write your ideas and answers. Turn Witly off here and it stops."
        let servers = "You and the people in it. Witly connects to WhatsApp for you, so messages pass through Witly’s servers on the way here."
        let info = WitlyMadeUpChatInfo(chat: priya)
        await info.model.confirmSwitch()
        #expect(info.model.readers == [servers, ai])
        
        // Without a known app, and without a word on whether Witly is on.
        #expect(makeModel(roomProxy: priya.roomProxy).readers
            == ["You and the people in it. Messages pass through Witly’s servers on the way here.", ai])
    }
    
    @Test("The part about Witly's AI goes only while the server says that Witly is off")
    func readersWhileOff() async {
        let service = ForgetService()
        service.off = [priya.id]
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        loader.chatsOff.changed(priya.id, isOff: true)
        let model = makeModel(roomProxy: priya.roomProxy, chatSwitch: .init(roomID: priya.id, loader: loader))
        #expect(model.readers.count == 2, "The server hasn't answered yet")
        await model.confirmSwitch()
        #expect(model.readers.count == 1)
        
        // Without an answer it may be on again.
        service.isBroken = true
        await model.confirmSwitch()
        #expect(model.chatSwitch?.isOn == false)
        #expect(model.readers.count == 2)
        
        // Another device switched it on.
        service.isBroken = false
        service.off = []
        await model.confirmSwitch()
        #expect(model.chatSwitch?.isOn == true)
        #expect(model.readers.count == 2)
    }
    
    @Test
    func pollsAndAccessDependOnTheApp() async throws {
        var state = WitlyMadeUpChatInfo(chat: flat, isAdmin: true).viewModel.context.viewState
        state.canEditSecurityAndPrivacy = true
        for platform in WitlyPlatformIdentity.allCases {
            let model = makeModel(roomProxy: flat.roomProxy, platform: platform)
            #expect(model.showsPolls == (platform == .unknown), "The chat has none")
            #expect(makeModel(roomProxy: flat.infoRoomProxy(hasPoll: true), platform: platform).showsPolls)
            #expect(model.canChangeAccess(state) == (platform == .unknown))
        }
        
        state.canEditSecurityAndPrivacy = false
        #expect(!makeModel(roomProxy: flat.roomProxy).canChangeAccess(state))
        
        // A bridge's bot in a chat whose app isn't known.
        state.canEditSecurityAndPrivacy = true
        let members = ["@sam:example.com", "@whatsappbot-1a2b3c4d:example.com"].map { RoomMemberProxyMock(with: .init(userID: $0, membership: .join)) }
        let model = makeModel(roomProxy: JoinedRoomProxyMock(.init(id: flat.id, members: members, ownUserID: "@sam:example.com")))
        try await deferFulfillment(model.observe(\.botCount)) { $0 == 1 }.fulfill()
        #expect(!model.showsPolls && !model.canChangeAccess(state))
    }
    
    @Test("Group details have no row where the app has nothing of what the user may change")
    func detailsWithNothingToChange() {
        var state = WitlyMadeUpChatInfo(chat: flat).viewModel.context.viewState
        (state.canEditRoomName, state.canEditRoomTopic, state.canEditRoomAvatar) = (false, true, false)
        #expect(!makeModel(roomProxy: flat.roomProxy, platform: .instagram).canChangeDetails(state))
        #expect(makeModel(roomProxy: flat.roomProxy, platform: .whatsapp).canChangeDetails(state))
        
        (state.canEditRoomTopic, state.canEditRoomAvatar) = (false, true)
        #expect(!makeModel(roomProxy: flat.roomProxy, platform: .slack).canChangeDetails(state))
        
        state.canEditRoomName = true
        #expect(WitlyPlatformIdentity.allCases.allSatisfy { makeModel(roomProxy: flat.roomProxy, platform: $0).canChangeDetails(state) })
    }
    
    @Test("The row for polls comes with the first poll, while chat info is open")
    func aPollArrives() async throws {
        let messages = TimelineItemProviderMock()
        let updates = PassthroughSubject<([TimelineItemProxy], TimelinePaginationState), Never>()
        messages.updatePublisher = updates.eraseToAnyPublisher()
        let roomProxy = flat.roomProxy
        roomProxy.timeline = TimelineProxyMock(.init(timelineItemProvider: messages))
        let model = makeModel(roomProxy: roomProxy, platform: .whatsapp)
        #expect(!model.showsPolls)
        
        let deferred = deferFulfillment(model.observe(\.hasPoll)) { $0 }
        updates.send((WitlyMadeUp.photoMessages + [WitlyMadeUp.pollMessage], .init(backward: .idle, forward: .endReached)))
        try await deferred.fulfill()
        #expect(model.showsPolls)
    }
    
    @Test
    func aPageOpensOnceForTwoQuickTaps() {
        var opened = 0
        let model = makeModel(roomProxy: priya.roomProxy) { opened += 1 }
        model.openWitlyInChat()
        model.openWitlyInChat()
        #expect(opened == 1)
        
        // Back from it.
        model.pageAppeared()
        model.openWitlyInChat()
        #expect(opened == 2)
    }
    
    @Test("Two quick taps on People or Requests to join open one page, also if they are on both of the rows")
    func rowsTappedTwice() {
        let info = WitlyMadeUpChatInfo(chat: flat, isAdmin: true)
        var opened = 0
        let cancellable = info.viewModel.actions.sink { action in
            switch action {
            case .requestMemberDetailsPresentation, .displayKnockingRequests: opened += 1
            default: break
            }
        }
        defer { cancellable.cancel() }
        
        info.model.open(.processTapPeople, context: info.viewModel.context)
        info.model.open(.processTapPeople, context: info.viewModel.context)
        info.model.open(.processTapRequestsToJoin, context: info.viewModel.context)
        #expect(opened == 1)
        
        // Back from it.
        info.model.pageAppeared()
        info.model.open(.processTapRequestsToJoin, context: info.viewModel.context)
        #expect(opened == 2)
    }
    
    // MARK: - Photos
    
    @Test
    func theNewestThreePhotosShow() {
        // The last item is a video, and there are separators between them.
        #expect(WitlyChatPhoto.latest(in: WitlyMadeUp.mediaItems).map(\.id) == ["photo-10", "photo-9", "photo-8"])
        #expect(WitlyChatPhoto.latest(in: WitlyMadeUp.fileItems).isEmpty)
    }
    
    @Test("The photos of a chat show, the newest first, and none in a chat without any")
    func loadPhotos() async {
        let model = WitlyMadeUpChatInfo(chat: priya).model
        #expect(model.photos.isEmpty)
        await model.loadPhotos()
        #expect(model.photos.map(\.source.url) == [.mockMXCAvatar, .mockMXCVideo, .mockMXCImage])
        
        let empty = WitlyMadeUpChatInfo(chat: priya, isEmpty: true).model
        await empty.loadPhotos()
        #expect(empty.photos.isEmpty)
    }
    
    @Test
    func hiddenPhotosAreNotEvenLoaded() async {
        let cases: [(TimelineMediaVisibility, Bool)] = [(.never, false), (.privateOnly, true), (.always, true)]
        for (visibility, isLoaded) in cases {
            let roomProxy = priya.roomProxy
            await makeModel(roomProxy: roomProxy, visibility: visibility).loadPhotos()
            #expect(roomProxy.messageFilteredTimelineFocusAllowedMessageTypesPresentationCalled == isLoaded)
        }
    }
    
    // MARK: - Helpers
    
    private func rule(_ mode: RoomNotificationModeProxy, isUsual: Bool) -> RoomNotificationSettingsProxyMock {
        .init(with: .init(mode: mode, isDefault: isUsual))
    }
    
    private func wait(for info: WitlyMadeUpChatInfo, until condition: @escaping (RoomDetailsScreenViewState) -> Bool) async throws {
        try await deferFulfillment(info.viewModel.context.observe(\.viewState), until: condition).fulfill()
    }
    
    private func makeModel(roomProxy: JoinedRoomProxyMock, visibility: TimelineMediaVisibility = .always,
                           platform: WitlyPlatformIdentity = .unknown, chatSwitch: WitlyChatSwitch? = nil,
                           openInChat: (() -> Void)? = nil, showsReaders: Bool = false) -> WitlyChatInfoModel {
        let clientProxy = ClientProxyMock(.init(timelineMediaVisibility: visibility))
        clientProxy.roomSummaryForIdentifierClosure = { [flat] _ in
            var summary = flat.summary
            summary.platform = platform
            return summary
        }
        return .init(parameters: .init(roomProxy: roomProxy,
                                       userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                       analyticsService: AnalyticsServiceMock(.init()),
                                       userIndicatorController: UserIndicatorControllerMock(),
                                       notificationSettings: NotificationSettingsProxyMock(with: .init()),
                                       attributedStringBuilder: AttributedStringBuilder(mentionBuilder: PlainMentionBuilder(), permalinkBuilder: .mock),
                                       witlyOpenInChat: openInChat,
                                       witlyChatSwitch: chatSwitch),
                     showsReaders: showsReaders)
    }
}
#endif

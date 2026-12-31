//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDKMocks
import Testing

struct WitlyInboxScreenTests {
    @Test
    func theScreenIsOffUnlessADebugBuildAsksForIt() {
        #expect(!WitlyRedesign.showsInbox)
    }
    
    // MARK: - Filters
    
    @Test
    func filtersAddUpAndGoOffAgain() {
        var selection = WitlyInboxSelection()
        #expect(selection.isAll)
        
        selection.toggle(.unreads)
        selection.toggle(.rooms)
        selection.app = .slack
        #expect(selection == .init(filters: [.unreads, .rooms], app: .slack))
        #expect(!selection.isAll)
        
        selection.toggle(.unreads)
        selection.toggle(.rooms)
        #expect(!selection.isAll)
        selection.app = nil
        #expect(selection.isAll)
    }
    
    @Test
    func theSelectionIsWhatElementsViewModelFiltersBy() {
        var bindings = HomeScreenViewStateBindings(filtersState: .init(userSettings: .mock()))
        #expect(bindings.witlySelection.isAll)
        
        bindings.witlySelection = .init(filters: [.unreads, .rooms, .favourites], app: .instagram)
        #expect(bindings.filtersState.activeFilters.set == [.unreads, .rooms, .favourites])
        #expect(bindings.selectedPlatforms == [.instagram])
        #expect(bindings.witlySelection == .init(filters: [.unreads, .rooms, .favourites], app: .instagram))
        
        bindings.witlySelection.app = .slack
        #expect(bindings.selectedPlatforms == [.slack])
        #expect(bindings.filtersState.activeFilters.count == 3)
        
        bindings.witlySelection = .init()
        #expect(!bindings.filtersState.isFiltering)
        #expect(bindings.selectedPlatforms.isEmpty)
    }
    
    @Test
    func onlyTextStartsASearch() {
        var bindings = HomeScreenViewStateBindings(filtersState: .init(userSettings: .mock()))
        bindings.witlySearch = "  "
        #expect(!bindings.isSearchFieldFocused)
        bindings.witlySearch = "flat"
        #expect(bindings.isSearchFieldFocused)
        #expect(bindings.searchQuery == "flat")
        bindings.witlySearch = ""
        #expect(!bindings.isSearchFieldFocused)
    }
    
    @Test
    func itSaysAllReadOnlyWhenEveryChatWasLookedAt() {
        func reason(_ selection: WitlyInboxSelection, _ news: WitlyInboxNews) -> WitlyInboxNoMatch? {
            .reason(selection, isAnswered: true, indexStatus: .ready, news: news)
        }
        #expect(reason(.init(filters: [.unreads]), .none) == .allRead)
        #expect(reason(.init(filters: [.unreads]), .onlyQuiet) == .onlyQuiet)
        // The list is about to show that chat.
        #expect(reason(.init(filters: [.unreads]), .notifying) == nil)
        #expect(reason(.init(filters: [.unreads], app: .slack), .none) == .allReadHere)
        #expect(reason(.init(filters: [.unreads, .favourites]), .onlyQuiet) == .allReadHere)
        #expect(reason(.init(filters: [.unreads, .favourites]), .notifying) == .allReadHere)
        #expect(reason(.init(filters: [.favourites]), .none) == .noFavourites)
        // There may be some in another app, or that are no group.
        #expect(reason(.init(filters: [.favourites], app: .slack), .none) == .nothingHere)
        #expect(reason(.init(filters: [.favourites, .rooms]), .none) == .nothingHere)
        #expect(reason(.init(app: .slack), .onlyQuiet) == .nothingHere)
        
        #expect(WitlyInboxNoMatch.allRead.message == "Go outside 🌤️")
        #expect(WitlyInboxNoMatch.onlyQuiet.title == "All read")
        #expect(WitlyInboxNoMatch.onlyQuiet.message == "New messages are only in chats that don’t notify you.")
        #expect(WitlyInboxNoMatch.allReadHere.title == "All read")
        #expect(WitlyInboxNoMatch.allReadHere.message == "Try another filter.")
        #expect(WitlyInboxNoMatch.nothingHere.title == "No chats here")
        #expect(WitlyInboxNoMatch.noFavourites.title == "No favourites yet")
        #expect(WitlyInboxNoMatch.noFavourites.message == "Hold a chat, then tap Favourite.")
    }
    
    @Test
    func unreadLooksLikeLoadingUntilAllChatsAreThere() {
        for selection in [WitlyInboxSelection(filters: [.unreads]), .init(filters: [.unreads, .rooms])] {
            #expect(WitlyInboxNoMatch.isLoading(selection, news: .unknown))
            #expect(WitlyInboxNoMatch.reason(selection, isAnswered: true, indexStatus: .ready, news: .unknown) == nil)
            #expect(!WitlyInboxNoMatch.isLoading(selection, news: .none))
            #expect(!WitlyInboxNoMatch.isLoading(selection, news: .notifying))
        }
        #expect(!WitlyInboxNoMatch.isLoading(.init(filters: [.favourites]), news: .unknown))
    }
    
    @Test
    func aListWithNothingButRequestsSaysSo() {
        func reason(_ news: WitlyInboxNews, requests: Int = 3, isAnswered: Bool = true) -> WitlyInboxNoMatch? {
            .reason(.init(), isAnswered: isAnswered, indexStatus: .ready, news: news, requests: requests)
        }
        #expect(reason(.none) == .noChatsButRequests(3))
        #expect(reason(.none, requests: 0) == nil)
        #expect(reason(.none, isAnswered: false) == nil)
        // There is a chat, and the list is about to show it.
        #expect(reason(.notifying) == nil)
        #expect(reason(.onlyQuiet) == nil)
        // Not all chats are there yet.
        #expect(reason(.unknown) == nil)
        #expect(WitlyInboxNoMatch.isLoading(.init(), news: .unknown, requests: 3))
        #expect(!WitlyInboxNoMatch.isLoading(.init(), news: .unknown))
        #expect(!WitlyInboxNoMatch.isLoading(.init(), news: .none, requests: 3))
        // With a filter or an app it stays as it is.
        #expect(WitlyInboxNoMatch.reason(.init(filters: [.rooms]), isAnswered: true, indexStatus: .ready, news: .none, requests: 3) == .nothingHere)
        #expect(WitlyInboxNoMatch.reason(.init(filters: [.unreads]), isAnswered: true, indexStatus: .ready, news: .none, requests: 3) == .onlyRequests(3))
        
        #expect(WitlyInboxNoMatch.noChatsButRequests(1).title == "No chats yet")
        #expect(WitlyInboxNoMatch.noChatsButRequests(1).message == "1 request to answer")
        #expect(WitlyInboxNoMatch.noChatsButRequests(3).message == "3 requests to answer")
        #expect(WitlyInboxNoMatch.noChatsButRequests(3).mascot == .rest)
    }
    
    @Test
    func nothingIsSaidBeforeTheListHasAnswered() {
        let unread = WitlyInboxSelection(filters: [.unreads])
        #expect(WitlyInboxNoMatch.reason(unread, isAnswered: false, indexStatus: .ready, news: .none) == nil)
        #expect(WitlyInboxNoMatch.reason(unread, isAnswered: true, indexStatus: .indexing, news: .none) == .allRead)
        // Back to all chats, which are on their way.
        #expect(WitlyInboxNoMatch.reason(.init(), isAnswered: true, indexStatus: .ready, news: .none) == nil)
        // Until the index is done, an app may have chats that it doesn't know.
        #expect(WitlyInboxNoMatch.reason(.init(app: .slack), isAnswered: true, indexStatus: .indexing, news: .none) == nil)
        #expect(WitlyInboxNoMatch.reason(.init(app: .slack), isAnswered: true, indexStatus: .ready, news: .none) == .nothingHere)
    }
    
    /// From the state of the apps. Only when no other filter could be the reason.
    @Test
    func anAppWithoutChatsIsNotTheFiltersFault() {
        func reason(_ selection: WitlyInboxSelection, _ status: WitlyPlatformStatus?, index: WitlyPlatformIndexSnapshot.Status = .ready) -> WitlyInboxNoMatch? {
            .reason(selection, isAnswered: true, indexStatus: index, news: .none, appStatus: status)
        }
        let slack = WitlyInboxSelection(app: .slack)
        #expect(reason(slack, .connected) == .noChatsOfAppYet)
        #expect(reason(slack, .interrupted) == .noChatsOfAppYet)
        #expect(reason(slack, .connectedImportingHistory) == .bringingInChatsOfApp)
        #expect(reason(slack, .disconnected) == .nothingHere)
        #expect(reason(slack, nil) == .nothingHere)
        // Some of its chats may not have been recognised.
        #expect(reason(slack, .connected, index: .partial(unresolvedRooms: 1)) == .nothingHere)
        #expect(reason(.init(filters: [.rooms], app: .slack), .connected) == .nothingHere)
        #expect(reason(.init(filters: [.unreads], app: .slack), .connected) == .allReadHere)
    }
    
    @Test
    func anAnswerToOtherTextIsNone() {
        #expect(WitlyInboxRequest(search: "kar") != .init(search: "karoke"))
        #expect(WitlyInboxRequest(search: "kar") != .init())
    }
    
    /// An app that is chosen while the index still looks for its chats: the list is asked again once there are some.
    @Test
    func anAnswerFromBeforeTheIndexKnewTheAppIsNone() {
        let slack = WitlyInboxSelection(app: .slack)
        let early = WitlyInboxRequest(selection: slack, index: .init(status: .indexing))
        #expect(early != .init(selection: slack, index: .init(status: .ready, roomIDs: [.slack: ["!a:example.com"]])))
        // Nothing found, so the list isn't asked again.
        #expect(early == .init(selection: slack, index: .init(status: .ready, roomIDs: [.whatsapp: ["!b:example.com"]])))
        #expect(WitlyInboxRequest(index: .init(status: .ready, roomIDs: [.slack: ["!a:example.com"]])) == .init())
    }
    
    @Test
    func newMessagesAreLookedForInAllChats() {
        #expect(WitlyInboxNews([]) == .unknown)
        #expect(WitlyInboxNews([chat(.allMessages), chat(.mute)]) == .none)
        #expect(WitlyInboxNews([chat(.allMessages), chat(.mute, messages: true)]) == .onlyQuiet)
        #expect(WitlyInboxNews([chat(.mute, messages: true), chat(.mentionsAndKeywordsOnly, messages: true)]) == .onlyQuiet)
        // It was mentioned there, so the Unread filter shows it.
        #expect(WitlyInboxNews([chat(.mentionsAndKeywordsOnly, messages: true, notifications: true)]) == .notifying)
        #expect(WitlyInboxNews([chat(.allMessages, messages: true, notifications: true), chat(.mute, messages: true)]) == .notifying)
    }
    
    @Test
    func newMessagesAreUnknownUntilAllChatsAreThere() async throws {
        let provider = RoomSummaryProviderMock(.init(state: .loaded([chat(.allMessages)])))
        let chats = CurrentValueSubject<[RoomSummary], Never>([chat(.allMessages)])
        provider.roomListPublisher = chats.asCurrentValuePublisher()
        let index = CurrentValueSubject<WitlyPlatformIndexSnapshot, Never>(.init(status: .indexing))
        let news = CurrentValueSubject<WitlyInboxNews?, Never>(nil)
        let cancellable = provider.witlyNews(index: index).sink { news.send($0) }
        defer { cancellable.cancel() }
        
        let unknown = deferFulfillment(news) { $0 == .unknown }
        try await unknown.fulfill()
        
        let known = deferFulfillment(news) { $0 == WitlyInboxNews.none }
        index.send(.init(status: .ready))
        try await known.fulfill()
        
        // The index starts again with a new chat, and what is known stays.
        let quiet = deferFulfillment(news) { $0 == .onlyQuiet }
        let neverUnknown = deferFailure(news, timeout: .seconds(1)) { $0 == .unknown }
        index.send(.init(status: .indexing))
        chats.send([chat(.allMessages), chat(.mute, messages: true)])
        try await quiet.fulfill()
        try await neverUnknown.fulfill()
    }
    
    @Test
    func theRowScrollsToWhatWasTurnedOn() {
        let star = WitlyInboxSelection(filters: [.favourites])
        #expect(WitlyInboxChip.toShow(.init()) == .all)
        #expect(WitlyInboxChip.toShow(star) == .filter(.favourites))
        #expect(WitlyInboxChip.toShow(.init(), after: star) == .all)
        // Unread is on too, further left.
        #expect(WitlyInboxChip.toShow(.init(filters: [.unreads, .favourites]), after: .init(filters: [.unreads])) == .filter(.favourites))
        #expect(WitlyInboxChip.toShow(.init(filters: [.rooms], app: .slack), after: .init(filters: [.rooms])) == .apps)
        #expect(WitlyInboxChip.toShow(.init(app: .slack), after: .init(filters: [.rooms], app: .slack)) == .apps)
        // Requests is no filter.
        #expect(!WitlyInboxChip.chosen(.init(filters: [.unreads, .rooms, .favourites], app: .slack)).contains(.requests))
    }
    
    // MARK: - Apps
    
    @Test
    func theButtonShowsTheChosenApp() {
        let apps = WitlyInboxApp.list([.whatsapp, .instagram, .slack])
        #expect(WitlyInboxApp.onButton(apps, chosen: .instagram, newest: [.slack]).map(\.platform) == [.instagram])
        // Before the index knows the app.
        #expect(WitlyInboxApp.onButton([], chosen: .slack, newest: []).map(\.platform) == [.slack])
    }
    
    @Test
    func theButtonShowsTheThreeAppsWithTheNewestChats() {
        #expect(WitlyInboxApp.newest([.slack, .unknown, .slack, .whatsapp, .slack]) == [.slack, .whatsapp])
        
        let three = WitlyInboxApp.list([.whatsapp, .instagram, .slack])
        #expect(WitlyInboxApp.onButton(three, chosen: nil, newest: [.slack]) == three)
        
        // There is no fourth app yet, so the unknown one stands in for it.
        let four = three + [.init(platform: .unknown, name: "Fourth")]
        #expect(WitlyInboxApp.onButton(four, chosen: nil, newest: [.unknown, .slack, .whatsapp, .instagram]).map(\.name) == ["WhatsApp", "Slack", "Fourth"])
        // Apps without a chat in the list come last.
        #expect(WitlyInboxApp.onButton(four, chosen: nil, newest: [.unknown]).map(\.name) == ["WhatsApp", "Instagram", "Fourth"])
        #expect(WitlyInboxApp.onButton(four, chosen: nil, newest: []) == three)
    }
    
    @Test
    func theAppsAreThoseWithChatsInTheUsualOrder() {
        let index = WitlyPlatformIndexSnapshot(status: .ready, roomIDs: [.slack: ["!a:example.com"], .whatsapp: ["!b:example.com"], .instagram: []])
        let platforms = WitlyInboxApp.platforms(known: [], index: index, listed: [.unknown])
        #expect(WitlyInboxApp.list(platforms).map(\.name) == ["WhatsApp", "Slack"])
    }
    
    @Test
    func anAppGoesOnlyOnceTheIndexIsDone() {
        let known: Set<WitlyPlatformIdentity> = [.whatsapp, .slack]
        // A filter leaves only chats of one app in the list.
        #expect(WitlyInboxApp.platforms(known: known, index: .init(), listed: [.slack]) == known)
        #expect(WitlyInboxApp.platforms(known: known, index: .init(status: .partial(unresolvedRooms: 1)), listed: []) == known)
        #expect(WitlyInboxApp.platforms(known: known, index: .init(status: .ready, roomIDs: [.slack: ["!a:example.com"]]), listed: []) == [.slack])
        // The start, before the index knows anything.
        #expect(WitlyInboxApp.platforms(known: [], index: .init(), listed: [.whatsapp, .whatsapp, .unknown]) == [.whatsapp])
    }
    
    // MARK: - Visible rows
    
    @Test
    func theVisibleRowsFollowTheScrolling() {
        func range(_ offset: CGFloat, count: Int = 100) -> Range<Int> {
            WitlyInboxVisibleRows.range(offset: offset, viewport: 740, content: 120 + CGFloat(count) * 74, header: 120, count: count)
        }
        #expect(range(0) == 0..<9)
        #expect(range(120) == 0..<10)
        #expect(range(120 + 74 * 50) == 50..<60)
        #expect(range(120 + 74 * 95) == 95..<100)
        // Pulled down, and beyond the end.
        #expect(range(-200).lowerBound == 0)
        #expect(range(100_000) == 99..<100)
        #expect(range(0, count: 3) == 0..<3)
        #expect(range(0, count: 0).isEmpty)
        #expect(WitlyInboxVisibleRows.range(offset: 0, viewport: 0, content: 0, header: 120, count: 5).isEmpty)
    }
    
    private func chat(_ mode: RoomNotificationModeProxy, messages: Bool = false, notifications: Bool = false) -> RoomSummary {
        .init(room: RoomSDKMock(), id: "!\(mode)\(messages):example.com", settingsMode: mode,
              hasUnreadMessages: messages, hasUnreadMentions: false, hasUnreadNotifications: notifications)
    }
    
    #if DEBUG
    
    // MARK: - With Element's view model
    
    @Test
    func theListKeepsTheOrderAndShowsWhatFits() async throws {
        let viewModel = try await makeViewModel()
        let all = WitlyMadeUp.chats.map(\.name)
        #expect(names(viewModel.context.viewState) == all)
        
        try await expect(["Priya", "Kofi"], in: viewModel) { $0.witlySelection = .init(filters: [.unreads]) }
        try await expect(["Flat 4 (no drama)", "Sunday five-a-side", "Design team"], in: viewModel) { $0.witlySelection = .init(filters: [.rooms]) }
        try await expect(["Priya"], in: viewModel) { $0.witlySelection = .init(filters: [.favourites]) }
        try await expect([], in: viewModel) { $0.witlySelection = .init(filters: [.unreads, .rooms]) }
        try await expect(["Kofi", "Leila"], in: viewModel) { $0.witlySelection = .init(app: .instagram) }
        try await expect(["Flat 4 (no drama)", "Sunday five-a-side"], in: viewModel) { $0.witlySelection = .init(filters: [.rooms], app: .whatsapp) }
        try await expect(all, in: viewModel) { $0.witlySelection = .init() }
    }
    
    @Test
    func searchLooksThroughAllChatsAndComesBack() async throws {
        let viewModel = try await makeViewModel()
        try await expect(["Sunday five-a-side"], in: viewModel) { $0.witlySearch = "five" }
        try await expect(WitlyMadeUp.chats.map(\.name), in: viewModel) { $0.witlySearch = "" }
    }
    
    @Test
    func aSearchLeavesTheAppAndTheFiltersAsideAndKeepsThem() async throws {
        let viewModel = try await makeViewModel()
        let selection = WitlyInboxSelection(filters: [.rooms], app: .whatsapp)
        try await expect(["Flat 4 (no drama)", "Sunday five-a-side"], in: viewModel) { $0.witlySelection = selection }
        // On Instagram, and not a group.
        try await expect(["Kofi"], in: viewModel) { $0.witlySearch = "kofi" }
        #expect(viewModel.context.witlySelection == selection)
        try await expect(["Flat 4 (no drama)", "Sunday five-a-side"], in: viewModel) { $0.witlySearch = "" }
        #expect(viewModel.context.witlySelection == selection)
    }
    
    /// For the search of the inbox and for the page behind the bar's search button.
    @Test(.timeLimit(.minutes(1)))
    func nothingIsFoundOnlyOnceTheListHasAnswered() async {
        let updates = PassthroughSubject<Void, Never>()
        let answer = WitlyChatSearchAnswer(listUpdates: updates.eraseToAnyPublisher(), pause: .milliseconds(10), patience: .seconds(600))
        #expect(!answer.isNothing([], for: ""))
        
        answer.ask(for: "karoke")
        updates.send()
        #expect(!answer.isNothing([], for: "karoke"))
        await waitForAnswer(answer)
        #expect(answer.isNothing([], for: "karoke"))
        #expect(!answer.isNothing(WitlyMadeUp.chats.map { HomeScreenRoom(summary: $0.summary) }, for: "karoke"))
        // A space makes no difference to the list, so nothing new is on its way.
        answer.ask(for: "karoke ")
        #expect(answer.isNothing([], for: "karoke "))
        
        // Another word waits for its own answer.
        answer.ask(for: "kofi")
        #expect(!answer.isNothing([], for: "kofi"))
        updates.send()
        await waitForAnswer(answer)
        #expect(answer.isNothing([], for: "kofi"))
        
        answer.ask(for: "")
        updates.send()
        await waitForAnswer(answer)
        #expect(!answer.isNothing([], for: ""))
    }
    
    /// What the list still says about the chats from before must not count for the new word.
    @Test
    func anUpdateFromBeforeIsNotTheAnswerToANewWord() async throws {
        let answer = WitlyChatSearchAnswer(pause: .milliseconds(20), patience: .seconds(600))
        answer.ask(for: "karoke")
        answer.listUpdated()
        answer.ask(for: "kofi")
        try await Task.sleep(for: .milliseconds(200))
        #expect(answer.name == nil)
    }
    
    /// The list stays silent when a name makes no difference to it.
    @Test(.timeLimit(.minutes(1)))
    func aListThatDoesNotAnswerCountsAsOneAfterAWhile() async {
        let answer = WitlyChatSearchAnswer(patience: .milliseconds(10))
        answer.ask(for: "karoke")
        #expect(!answer.isNothing([], for: "karoke"))
        await waitForAnswer(answer)
        #expect(answer.isNothing([], for: "karoke"))
    }
    
    /// Chats that are still coming in may keep the list from ever being quiet.
    @Test(.timeLimit(.minutes(1)))
    func aSearchEndsAlsoIfTheListNeverRests() async throws {
        let answer = WitlyChatSearchAnswer(pause: .seconds(600), patience: .milliseconds(100))
        answer.ask(for: "karoke")
        while answer.name == nil {
            answer.listUpdated()
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(answer.isNothing([], for: "karoke"))
    }
    
    private func waitForAnswer(_ answer: WitlyChatSearchAnswer) async {
        while answer.name == nil {
            await Task.yield()
        }
    }
    
    @Test
    func askWitlyInsteadPutsTheWordsIntoItsFieldAndDoesNotSendThem() async throws {
        let assistant = WitlyAssistant.inert()
        assistant.conversation(for: .inbox).text = "A draft"
        let shown = deferFulfillment(assistant.actions) { action in
            if case .showConversation(.inbox) = action {
                true
            } else {
                false
            }
        }
        assistant.ask("karoke")
        try await shown.fulfill()
        #expect(assistant.conversation(for: .inbox).text == "karoke")
        #expect(assistant.conversation(for: .inbox).entries.isEmpty)
        #expect(assistant.conversation(for: .inbox).replacedDraft == "A draft")
    }
    
    /// Without Witly's own inbox, the search stays in the chosen app.
    @Test
    func todaysInboxSearchesInTheChosenApp() async throws {
        let viewModel = try await makeViewModel()
        try await expect(["Kofi", "Leila"], in: viewModel) { $0.selectedPlatforms = [.instagram] }
        try await expect(["Leila"], in: viewModel) {
            $0.searchQuery = "l"
            $0.isSearchFieldFocused = true
        }
    }
    
    @Test
    func theListAnswersAlsoWhenNoChatChanged() async throws {
        let list = WitlyMadeUp.roomList(WitlyMadeUp.chats.map(\.summary))
        list.setFilter(.excludeAll)
        // Not what was there before.
        let early = deferFailure(list.witlyListUpdates, timeout: .milliseconds(200)) { _ in true }
        try await early.fulfill()
        
        let answer = deferFulfillment(list.witlyListUpdates) { _ in true }
        list.setFilter(.excludeAll)
        try await answer.fulfill()
    }
    
    // MARK: - Private
    
    /// Once the index knows the apps.
    private func makeViewModel() async throws -> HomeScreenViewModel {
        let summaries = WitlyMadeUp.chats.map(\.summary)
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.roomSummaryProvider = WitlyMadeUp.roomList(summaries)
        clientProxy.platformIndex = WitlyMadeUp.platformIndex(summaries)
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        let viewModel = HomeScreenViewModel(userSession: userSession,
                                            availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                            selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                            analyticsService: AnalyticsServiceMock(.init()),
                                            bugReportService: BugReportServiceMock(.init()),
                                            userIndicatorController: UserIndicatorControllerMock())
        let ready = deferFulfillment(viewModel.context.$viewState) { $0.platformIndexStatus == .ready && !$0.rooms.isEmpty }
        try await ready.fulfill()
        return viewModel
    }
    
    private func expect(_ names: [String], in viewModel: HomeScreenViewModel, after change: (HomeScreenViewModel.Context) -> Void) async throws {
        let shown = deferFulfillment(viewModel.context.$viewState, message: "\(names)") { self.names($0) == names }
        change(viewModel.context)
        try await shown.fulfill()
    }
    
    private func names(_ state: HomeScreenViewState) -> [String] {
        state.rooms.map(\.name)
    }
    #endif
}

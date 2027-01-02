//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Observation
import SwiftUI

/// Something in Witly's own screens that the app has to do outside of them.
enum WitlyAssistantAction {
    /// Shows Ask Witly over whatever is on the screen.
    case showConversation(WitlyAskScope)
    /// Shows everything made, opened at one of them.
    case showCreation(WitlyCreation.ID)
    /// Shows the page Make, opened at one of them.
    case showMakePage(WitlyCreation.ID)
    case openMessage(roomID: String, eventID: String)
    /// Opens a chat for its reply ideas. Send it with `WitlyAssistant.showIdeas(in:)`.
    case showIdeas(roomID: String)
    /// Opens the media preview of a chat, or asks which chat first. Nothing is sent until the user presses send there.
    case send(file: URL, roomID: String?)
    /// Opens the chat, which sends it at once. Use `WitlySendAtOnce.send`.
    case sendAtOnce(file: URL, roomID: String)
    case showCredits
    /// Shows a screen of What Witly knows, covered until the lock is open.
    case showKnows(WitlyKnowsDestination)
    case showConnectedApps(opening: WitlyConnectedAppsStep? = nil)
    /// Opens the page "Recovery code".
    case showRecoveryCode
}

/// Everything behind Ask Witly and Create for the signed-in session: the conversations, what was made and the credits.
@Observable
final class WitlyAssistant {
    let credits: WitlyCredits
    let creations: WitlyCreationStore
    /// What the pill under the title of every page says about them.
    @ObservationIgnored let making: WitlyMakingStatus
    /// Popular memes and GIFs, one for all screens.
    @ObservationIgnored let popular: WitlyPopular
    @ObservationIgnored let knows: WitlyKnows
    /// How the replies sound, one for all chats, so that every page and an open chat agree.
    @ObservationIgnored let styleControls: WitlyStyleControlsStore
    /// Of the hint that a reply can be swiped, one for all chats.
    @ObservationIgnored let swipeHintMemory: WitlySwipeHintMemory
    /// Of the card with popular memes and GIFs, one for all chats.
    @ObservationIgnored let popularTab: WitlyPopularTabMemory
    @ObservationIgnored let area: WitlyAskArea
    @ObservationIgnored let answeredMessages: WitlyAnsweredMessages
    @ObservationIgnored let leftRounds = WitlyLeftRounds()
    @ObservationIgnored let keptRounds = WitlyKeptRounds()
    @ObservationIgnored let makeSheetLooks = WitlyMakeSheetLooks()
    @ObservationIgnored let thumbnails: WitlyAskThumbnailLoaderProtocol
    @ObservationIgnored let history: WitlyAskHistory
    @ObservationIgnored let sources: WitlyAskSourceLoaderProtocol
    @ObservationIgnored let photoLibrary: PhotoLibraryManagerProtocol
    @ObservationIgnored let actions = PassthroughSubject<WitlyAssistantAction, Never>()
    
    struct OpenedSource: Equatable {
        let scope: WitlyAskScope
        let roomID: String
        /// Whether the chat was open already and went to the message itself, so that no other screen of it follows.
        var isInOpenChat = false
    }
    
    /// The source that was opened last, for the way back from the chat it is in.
    private(set) var openedSource: OpenedSource?
    /// The conversations on the screen now.
    @ObservationIgnored var shownScopes: Set<WitlyAskScope> = []
    /// The chats to choose from for "Send to a chat". `WitlyAssistantNavigator` sets it.
    @ObservationIgnored var makeChatPicker: (() -> RoomSelectionScreenViewModel)?
    /// A chat shows one of Witly's sheets, which has to go before another can be shown.
    @ObservationIgnored var isPanelPresented = false
    @ObservationIgnored private var conversations: [WitlyAskScope: WitlyAskConversation] = [:]
    @ObservationIgnored private let askService: WitlyAskServiceProtocol
    /// The questions whose answers are still to come, also after the app was closed, and those that couldn't be sent.
    @ObservationIgnored private let kept: WitlyKeptQuestions
    @ObservationIgnored private let drafts: WitlyAskDrafts
    @ObservationIgnored private let reader: WitlyAskReader
    @ObservationIgnored private let reportChatOpened: (String) async throws -> Void
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    init(askService: WitlyAskServiceProtocol,
         creationService: WitlyCreationServiceProtocol,
         historyService: WitlyAskHistoryServiceProtocol,
         loadCredits: @escaping () async throws -> WitlyCreditsResponse,
         lowCreditsMemory: WitlyLowCreditsMemory = .init(),
         swipeHintMemory: WitlySwipeHintMemory = .init(),
         popularTab: WitlyPopularTabMemory = .init(),
         sources: WitlyAskSourceLoaderProtocol,
         knows: WitlyKnows = .inert(),
         styleControls: WitlyStyleControlsStore = .init(),
         photoLibrary: PhotoLibraryManagerProtocol = PhotoLibraryManager(),
         area: WitlyAskArea = .inert(),
         answeredMessages: WitlyAnsweredMessages = WitlyAnsweredMessages(),
         thumbnails: WitlyAskThumbnailLoaderProtocol = WitlyAskThumbnailLoader(),
         creationPollingInterval: @escaping (WitlyCreationKind) -> Duration = WitlyCreationStore.pollingInterval,
         creationMemory: WitlyCreationMemory = .init(),
         ideaCounts: WitlyIdeaCounts = .init(),
         popular: WitlyPopular = .init(),
         notificationCenter: NotificationCenter = .default,
         keptQuestions: WitlyKeptQuestions = .init(),
         askDrafts: WitlyAskDrafts = .init(),
         askPatience: WitlyAskPatience = .init(),
         reportChatOpened: @escaping (String) async throws -> Void = { _ in }) {
        self.askService = askService
        self.reportChatOpened = reportChatOpened
        self.swipeHintMemory = swipeHintMemory
        self.popularTab = popularTab
        self.area = area
        self.answeredMessages = answeredMessages
        self.thumbnails = thumbnails
        kept = keptQuestions
        drafts = askDrafts
        let history = WitlyAskHistory(service: historyService)
        self.history = history
        self.sources = sources
        self.knows = knows
        self.styleControls = styleControls
        self.photoLibrary = photoLibrary
        self.popular = popular
        let credits = WitlyCredits(lowMemory: lowCreditsMemory, load: loadCredits)
        self.credits = credits
        reader = WitlyAskReader(service: askService, history: history, kept: keptQuestions, patience: askPatience) {
            Task { await credits.refresh() }
        }
        creations = WitlyCreationStore(service: creationService, memory: creationMemory, counts: ideaCounts,
                                       pollingInterval: creationPollingInterval)
        making = WitlyMakingStatus(store: creations)
        knows.openMessage = { [actions] source in
            actions.send(.openMessage(roomID: source.roomID, eventID: source.eventID))
        }
        creations.readyPublisher
            .sink { [credits] _ in
                // Taken once it is done.
                Task { await credits.refresh() }
            }
            .store(in: &cancellables)
        // The credits may have been refilled meanwhile.
        notificationCenter.publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [credits] _ in Task { await credits.refresh() } }
            .store(in: &cancellables)
        // Also while the chat isn't open. What was made before isn't offered when Witly is on again.
        knows.loader.chatsOff.onChange = { [weak self, keptRounds] roomIDs in
            roomIDs.forEach(keptRounds.forget)
            self?.forgetDrafts(in: roomIDs)
        }
        knows.loader.forgottenRooms
            .sink { [keptRounds, leftRounds] in
                keptRounds.forget($0)
                leftRounds.forget(in: $0)
            }
            .store(in: &cancellables)
        knows.loader.onDrafted = { [credits] in await credits.refresh() }
        knows.loader.onForgotten = { [weak self] in await self?.witlyForgot() }
        knows.loader.chatsOff.onSwitchedOff = { [weak self] in self?.chatWasSwitchedOff() }
        kept.onClosed = { [weak self] in self?.forget(id: nil) }
        reader.onUnsent = { [weak self] in self?.bringBack($0) }
        kept.remove { $0.roomID.map(knows.loader.chatsOff.isOff) ?? false }
        forgetDrafts(in: knows.loader.chatsOff.roomIDs)
        // The latest first, as a field has room for one.
        kept.questions.reversed().filter { $0.isUnsent == true }.forEach(bringBack)
        if !kept.questions.isEmpty {
            Task { [weak self] in
                // Before any answer is read: a chat may have been switched off on another device since.
                await knows.loader.chatsOff.load()
                guard let self else { return }
                kept.questions.forEach(readUnlessShown)
            }
        }
    }
    
    convenience init(userSession: UserSessionProtocol, appLockService: AppLockServiceProtocol) {
        let clientProxy = userSession.clientProxy
        let apiClient = AGChatAPIClient(session: WitlySession())
        self.init(askService: WitlyAskService(apiClient: apiClient),
                  creationService: WitlyCreationService(apiClient: apiClient),
                  historyService: WitlyAskHistoryService(apiClient: apiClient),
                  loadCredits: { try await apiClient.getCredits() },
                  lowCreditsMemory: WitlyLowCreditsMemory(userID: clientProxy.userID, defaults: .standard),
                  swipeHintMemory: WitlySwipeHintMemory(userID: clientProxy.userID, defaults: .standard),
                  popularTab: WitlyPopularTabMemory(userID: clientProxy.userID, defaults: .standard),
                  sources: WitlyAskSourceLoader(clientProxy: clientProxy, userSettings: userSession.userSettings),
                  knows: WitlyKnows(userSession: userSession, appLockService: appLockService),
                  styleControls: WitlyStyleControlsStore(clientProxy: clientProxy,
                                                         showsFlirting: userSession.userSettings.app.witlyFlirtingEnabledPublisher),
                  area: WitlyAskArea(userID: clientProxy.userID, locator: WitlyCoreLocator()),
                  answeredMessages: WitlyAnsweredMessages(userID: clientProxy.userID, defaults: .standard),
                  creationMemory: WitlyRedesign.showsCreations ? .init(userID: clientProxy.userID, defaults: .standard) : .init(),
                  ideaCounts: WitlyRedesign.showsCreations ? .init(apiClient: apiClient) : .init(),
                  popular: WitlyRedesign.showsPopular ? .init(client: WitlyKlipyClient()) : .init(),
                  keptQuestions: WitlyKeptQuestions(userID: clientProxy.userID, keychain: WitlyKeptQuestions.keychain),
                  askDrafts: WitlyAskDrafts(userID: clientProxy.userID, directory: WitlyAskDrafts.directory),
                  reportChatOpened: { try await WitlyContextService(apiClient: apiClient).chatOpened(roomID: $0) })
    }
    
    /// Loads what the entry points depend on, such as whether anything can be made.
    func refresh() async {
        async let credits: Void = credits.loadIfNeeded()
        async let creations: Void = creations.refresh()
        async let popular: Void = popular.refresh()
        _ = await (credits, creations, popular)
    }
    
    /// Tells the server that the user opened a chat. Nothing waits for it and a failure is dropped.
    @discardableResult
    func chatOpened(roomID: String) -> Task<Void, Never> {
        Task { try? await reportChatOpened(roomID) }
    }
    
    func conversation(for scope: WitlyAskScope) -> WitlyAskConversation {
        if let conversation = conversations[scope] {
            return conversation
        }
        let conversation = WitlyAskConversation(scope: scope, service: askService, credits: credits, creations: creations, history: history,
                                                area: area, kept: kept, drafts: drafts)
        conversation.onLeft = { [weak self] in self?.readUnlessShown($0) }
        conversation.onLeftWhileAsking = { [weak self] in self?.reader.finish($1, in: $0) }
        conversations[scope] = conversation
        return conversation
    }
    
    /// For "Ask Witly instead" in a search: opens Ask Witly about all chats with this in its field, not sent. It takes the place of a
    /// draft, but nothing doesn't.
    func ask(_ question: String, now: Date = .now) {
        let conversation = conversation(for: .inbox)
        if !question.isEmpty {
            conversation.replaceText(with: question)
        }
        conversation.openedFromSearch(now: now)
        searchRequest = now
        actions.send(.showConversation(.inbox))
    }
    
    /// When a search last asked for the page.
    @ObservationIgnored private var searchRequest: Date?
    
    /// Whether the page opens from a search, and Back leads there. Only once, as others open it too.
    func takeSearchRequest(now: Date = .now) -> Bool {
        defer { searchRequest = nil }
        // It only waits for a sheet to close.
        return searchRequest.map { now.timeIntervalSince($0) < 5 } ?? false
    }
    
    // MARK: - Reply ideas
    
    /// Long enough to open a chat. After that the user has given up on it, and wouldn't expect it to spend credits.
    private static let ideasRequestLifetime: TimeInterval = 30
    /// The chat that is being opened for its reply ideas.
    @ObservationIgnored private var ideasRequest: (roomID: String, date: Date)?
    
    /// Opens the chat and asks for replies there, unless it has some.
    func showIdeas(in roomID: String, now: Date = .now) {
        ideasRequest = (roomID, now)
        actions.send(.showIdeas(roomID: roomID))
    }
    
    /// Whether this chat was opened for its reply ideas. Only once, and another chat ends it too: replies cost credits.
    func takeIdeasRequest(for roomID: String, now: Date = .now) -> Bool {
        defer { ideasRequest = nil }
        guard let request = ideasRequest, request.roomID == roomID else { return false }
        return now.timeIntervalSince(request.date) < Self.ideasRequestLifetime
    }
    
    // MARK: - History
    
    /// Shows a past conversation in place of this one. Throws a `CancellationError` if the user asked something or left it meanwhile:
    /// what they did last counts, and that question would go from the page.
    func open(_ past: WitlyAskPastConversation, in conversation: WitlyAskConversation) async throws {
        guard conversation.id != past.id else { return }
        let id = conversation.id
        let questions = Set(conversation.entries.filter(\.isQuestion).map(\.id))
        func checkIsWanted() throws {
            guard conversation.id == id, questions.isSuperset(of: conversation.entries.filter(\.isQuestion).map(\.id)) else { throw CancellationError() }
        }
        // From here on this conversation waits for its answer, if one is still to come. Also when the server hasn't taken the question yet:
        // sending the same one again is safe.
        reader.stop(past.id)
        if kept.question(in: past.id) != nil {
            await knows.loader.chatsOff.load()
        }
        await history.waitForSaves()
        let saved: WitlyAskSavedConversation
        do {
            saved = try await history.service.conversation(id: past.id)
            try checkIsWanted()
        } catch {
            kept.question(in: past.id).map(readUnlessShown)
            throw error
        }
        // In two places at once, the older version could be saved over the newer one.
        conversations.values.filter { $0.id == past.id }.forEach { $0.leave() }
        reader.stop(past.id)
        conversation.open(id: past.id, roomID: past.roomID, saved: saved)
    }
    
    func deleteConversation(id: String) async throws {
        try await history.delete(id: id)
        forget(id: id)
    }
    
    func deleteAllConversations() async throws {
        try await history.deleteAll()
        forget(id: nil)
    }
    
    /// After the user made Witly forget something. The next question of an open conversation would send the old answers
    /// along, so they all close. The saved ones are in the history, which the backend has cleared of them.
    private func witlyForgot() async {
        forget(id: nil)
        _ = try? await history.service.conversations(roomID: nil, before: nil)
    }
    
    /// A page that waits for the answer reads it itself. If both did, each would save the conversation.
    private func readUnlessShown(_ question: WitlyKeptQuestion) {
        guard question.isUnsent != true, !conversations.values.contains(where: { $0.id == question.conversationID }) else { return }
        reader.read(question)
    }
    
    /// Puts a question that never got to the server into the field it belongs to. Only the user sends it again.
    private func bringBack(_ question: WitlyKeptQuestion) {
        conversation(for: question.roomID.map { .room(id: $0) } ?? .inbox).bringBack(question)
    }
    
    /// Also the answers that are still to come. Nil for all conversations, with what is typed in any of them, open or not.
    private func forget(id: String?) {
        if let id {
            reader.stop(id)
        } else {
            reader.stopAll()
            drafts.removeAll()
        }
        kept.remove { id == nil || $0.conversationID == id }
        conversations.values.filter { id == nil || $0.id == id }.forEach { $0.forget() }
        if let id {
            conversations.values.forEach { $0.dropUnsentQuestion(of: id) }
        }
    }
    
    /// On any device. Witly looks in all chats for any question, so an answer that is still to come can say something from that
    /// chat wherever it was asked. All open conversations close, as after a Forget. What is typed on an empty page stays, except in that
    /// chat itself (`forgetDrafts`), and except for a question about that chat that couldn't be sent.
    private func chatWasSwitchedOff() {
        leftRounds.forget(where: knows.loader.chatsOff.isOff)
        reader.stopAll()
        kept.remove { _ in true }
        let isOff = knows.loader.chatsOff.isOff
        conversations.values
            .filter { !$0.isEmpty || $0.unsentQuestionInField?.roomID.map(isOff) == true }
            .forEach { $0.forget() }
    }
    
    /// What was typed in chats where Witly is off, whether their page was opened since the app started or not.
    private func forgetDrafts(in roomIDs: [String]) {
        for roomID in roomIDs {
            conversations[.room(id: roomID)]?.text = ""
            drafts.remove(roomID: roomID)
        }
    }
    
    // MARK: - Creations and sources
    
    /// Where the user can see something that was made: its conversation, if it is still there.
    func scope(showing id: WitlyCreation.ID) -> WitlyAskScope? {
        conversations.values.first { $0.contains(creationID: id) }?.scope
    }
    
    /// Where a creation can be sent. Without a chat the user picks one.
    struct Destination: Equatable {
        var roomID: String?
        var name: String?
    }
    
    /// The chat it was made for, wherever it is shown. The user picks one if they have left that chat.
    func destination(of creation: WitlyCreation, shownIn place: Destination) -> Destination {
        guard let roomID = creations.roomID(of: creation), place.name == nil || roomID != place.roomID else { return place }
        return sources.roomName(for: roomID).map { .init(roomID: roomID, name: $0) } ?? .init()
    }
    
    /// What was made for a chat goes there first, and the user can pick another one instead.
    func offersAnotherChat(for creation: WitlyCreation, shownIn place: Destination) -> Bool {
        guard let roomID = creations.roomID(of: creation) else { return false }
        return destination(of: creation, shownIn: place).roomID == roomID
    }
    
    func open(_ source: WitlyAskSource, from scope: WitlyAskScope) {
        openedSource = .init(scope: scope, roomID: source.roomID)
        actions.send(.openMessage(roomID: source.roomID, eventID: source.eventID))
    }
    
    /// Opens a screen of What Witly knows over whatever is on the screen, once the user has proved it's them.
    /// The one way there for everything that has no navigation stack of its own, such as the Witly panel.
    func openKnows(_ destination: WitlyKnowsDestination) {
        Task {
            // Asked before the panel closes, so that the user is still there when they cancel. A PIN is asked for after it.
            if await knows.lock.check() != .refused {
                actions.send(.showKnows(destination))
            }
        }
    }
    
    /// The chat was open already, and the same screen of it shows the message.
    func openedSourceInOpenChat(_ roomID: String) {
        guard openedSource?.roomID == roomID else { return }
        openedSource?.isInOpenChat = true
    }
    
    /// The user went back to the answer, or left the chat the source is in.
    func forgetOpenedSource(in roomID: String) {
        guard openedSource?.roomID == roomID else { return }
        openedSource = nil
    }
}

extension WitlyAssistant {
    /// One that never answers, for tests and previews of the screens around it.
    static func inert(knows: WitlyKnows = .inert(), styleControls: WitlyStyleControlsStore = .init(), popular: WitlyPopular = .init(),
                      loadCredits: @escaping () async throws -> WitlyCreditsResponse = { throw CancellationError() }) -> WitlyAssistant {
        WitlyAssistant(askService: InertService(), creationService: InertService(), historyService: InertService(),
                       loadCredits: loadCredits, sources: InertSourceLoader(), knows: knows,
                       styleControls: styleControls, popular: popular, notificationCenter: .init())
    }
    
    private struct InertSourceLoader: WitlyAskSourceLoaderProtocol {
        func preview(for source: WitlyAskSource) async -> WitlyAskSourcePreview? {
            nil
        }
        
        func roomName(for roomID: String) -> String? {
            nil
        }
    }
    
    private nonisolated struct InertService: WitlyAskServiceProtocol, WitlyAskHistoryServiceProtocol, WitlyCreationServiceProtocol {
        func ask(_ question: String, ids: WitlyAskIDs, roomID: String?, history: [WitlyAskTurn], area: WitlyArea?) -> AsyncThrowingStream<WitlyAskEvent, Error> {
            AsyncThrowingStream { $0.finish(throwing: WitlyAskError.unavailable) }
        }
        
        func conversations(roomID: String?, before: String?) async throws -> WitlyAskHistoryPage {
            throw WitlyAskError.unavailable
        }
        
        func conversation(id: String) async throws -> WitlyAskSavedConversation {
            throw WitlyAskError.unavailable
        }
        
        func save(id: String, roomID: String?, entries: [WitlyAskSavedEntry]) async throws -> Bool {
            throw WitlyAskError.unavailable
        }
        
        func deleteAll() async throws {
            throw WitlyAskError.unavailable
        }
        
        func creations() async throws -> WitlyCreationList {
            throw WitlyCreationProblem.unavailable
        }
        
        func creation(id: String) async throws -> WitlyCreation {
            throw WitlyCreationProblem.unavailable
        }
        
        func upload(_ photo: Data) async throws -> WitlyCreationUpload {
            throw WitlyCreationProblem.unavailable
        }
        
        func make(_ order: WitlyCreationOrder) async throws -> WitlyCreation {
            throw WitlyCreationProblem.unavailable
        }
        
        func make(ideaID: WitlyIdea.ID, agreedCredits: Int?) async throws -> WitlyCreation {
            throw WitlyCreationProblem.unavailable
        }
        
        func cancel(id: String) async throws -> WitlyCreation {
            throw WitlyCreationProblem.unavailable
        }
        
        func delete(id: String) async throws {
            throw WitlyCreationProblem.unavailable
        }
        
        func file(id: String) async throws -> Data {
            throw WitlyCreationProblem.unavailable
        }
    }
}

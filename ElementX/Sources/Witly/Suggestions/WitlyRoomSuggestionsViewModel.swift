//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import UIKit

/// Per-room state/orchestration for the in-room Witly suggestion bar. One instance per
/// `RoomScreenCoordinator` (i.e. per open room), constructed and torn down alongside it, so leaving
/// or switching rooms can never leak a previous room's suggestions or generation into a new one.
///
/// Owns three separate concerns (kept in their own types on purpose — see
/// `ElementX/Sources/Witly/AGENTS.md`):
///  - **room/timeline observation** → `WitlyRoomTimelineWatcher`
///  - **generation + streaming** → `WitlySuggestionsService` (→ `WitlyAIStreamClient`)
///  - **per-room UI state** → `self`, published for the SwiftUI bar to render
///
/// **Hard requirement (this task's spec): a Witly failure must never become a chat failure.** Every
/// public entry point here is non-throwing; every internal failure funnels into `.failed` or
/// `.outOfCredits` and is logged (without message contents) rather than propagated.
@MainActor
final class WitlyRoomSuggestionsViewModel: ObservableObject {
    /// What to show now: suggestions for a message only while the user replies to that message, and suggestions
    /// about the chat only while they don't.
    var state: WitlyRoomSuggestionsState {
        var state = latestRound.replyTo == replyTarget ? latestRound : .init(replyTo: replyTarget)
        // As the credits are now, whether the round was refused or not: they may be used up elsewhere, or be back.
        if state.phase == .idle || state.phase == .outOfCredits {
            state.phase = assistant.credits.isUsedUp ? .outOfCredits : .idle
        }
        return state
    }
    
    @Published private var latestRound: WitlyRoomSuggestionsState = .idle
    /// The message the composer replies to.
    @Published private var replyTarget: WitlyReplyTarget?
    /// The message the user replies to, also one that has no `replyTarget`, such as their own.
    private var replyID: String?
    /// What `replyID` was when the round was asked for.
    private var roundReplyID: String?
    /// Drives the Witly bottom sheet's presentation — see `WitlySuggestionsBarContainer`.
    @Published var isPanelPresented = false {
        didSet { sheetsChanged() }
    }
    
    /// A sheet of `WitlyDeliveryContainer`.
    var isCreationPresented = false {
        didSet { sheetsChanged() }
    }
    
    @Published var panelTab = WitlyPanelTab.suggestions
    /// A photo in the chat that the user wants to make something from.
    @Published var photoToMakeFrom: WitlyPhotoInChat? {
        didSet { sheetsChanged() }
    }
    
    /// The app the chat is from, for its top bar.
    @Published var platform = WitlyPlatformIdentity.unknown
    
    /// The idea in the Make sheet.
    @Published var ideaToMake: WitlyIdea? {
        didSet {
            sheetsChanged()
            if let ideaToMake { ideaInSheet = ideaToMake }
        }
    }
    
    /// The sticker that came to the front after the other one's sheet was closed. Nil for the round's best.
    @Published private(set) var ideaInFront: WitlyIdea.ID?
    /// For a moment after the Make sheet closed because its idea has gone.
    @Published private(set) var saysIdeaIsGone = false
    /// Stays until the sheet is off the screen, which is later than `ideaToMake`.
    private var ideaInSheet: WitlyIdea?
    private var hasIdeaInSheetGone = false
    private var ideaIsGoneTask: Task<Void, Never>?
    
    /// The chat has moved up for the ideas. Set by `WitlyIdeaStickersContainer`.
    @Published var ideasHaveRoom = false
    
    /// The card of the new look. Nil with today's bar. `RoomScreenCoordinator` gives it to `init`, as the chat may have been opened
    /// for its reply ideas, and the round for them starts there.
    var ideaCard: WitlyIdeaCard?
    
    /// What was in the composer before a suggestion replaced it, for as long as it can be brought back.
    @Published private(set) var replacedDraft: String?
    /// The response-style controls (Boldness/Flirt/…) the active "Me + Wittier" prompt supports,
    /// fetched from `GET /ai/catalog` metadata — entirely backend-owned, never hardcoded here.
    @Published private(set) var styleControls: [WitlyStyleControl] = []
    
    let roomID: String
    let styleControlsStore: WitlyStyleControlsStore
    let assistant: WitlyAssistant
    let mediaProvider: MediaProviderProtocol?
    private let roomInfo: (() -> WitlyAskRoom)?
    private let watcher: WitlyRoomTimelineWatcher
    private let service: WitlySuggestionsService
    private let ideasService: WitlyIdeasService
    private let apiClient: AGChatAPIClient
    private let now: () -> Date
    /// Since when the chat is in front of the user.
    private var openedAt: Date
    /// The newest message came in before the user's eyes. It goes by when the phone got it, as the message's own time is from
    /// another clock.
    private var hasNews = false
    /// What the phone gets right after the opening was sent before that.
    private static let catchingUp: TimeInterval = 3
    private let sendsOnlySwitches: Bool
    private var generationTask: Task<Void, Never>?
    private var ideasTask: Task<Void, Never>?
    private var endOfCardsTask: Task<Void, Never>?
    /// The latest round had cards that this build can't show.
    private var hasSkippedCards = false
    private var styleControlsLoadTask: Task<Void, Never>?
    private var replacedDraftTask: Task<Void, Never>?
    /// The suggestion that is in the composer now.
    private var insertedText: String?
    /// Opening a message replaces the chat's screen, also when it is in the same chat. The new one shows the way back.
    private var isMakingWayForSource = false
    private var cancellables = Set<AnyCancellable>()
    
    /// Inserts `text` into the room's composer as an editable draft (never sends). Wired by
    /// `RoomScreenCoordinator` to its existing `shareText(_:)` (replace-draft + focus) — see
    /// `PATCHES.md` for why this reuses that method rather than adding a new composer core seam.
    var onInsertSuggestion: ((String) -> Void)?
    /// Does what the user chose under ⋯. Wired by `RoomScreenCoordinator`.
    var onMenuItem: ((WitlyChatMenuItem) -> Void)?
    /// Reads the composer's current plain text, so every generation request — automatic, manual
    /// regenerate, or the panel's custom-intent field — can send whatever the user already has
    /// typed as `draft_text` (matching the web client's behaviour: `draft_text` always mirrors the
    /// live composer draft, not just an explicit panel submission). Wired by `RoomScreenCoordinator`.
    var composerDraftTextProvider: (() -> String)?
    
    var isOff: Bool {
        assistant.knows.loader.chatsOff.isOff(roomID)
    }
    
    /// "Witly in this chat", in the panel's Settings.
    lazy var chatSwitch = WitlyChatSwitch(roomID: roomID, loader: assistant.knows.loader)
    
    /// The chat as the panel names it. Read when needed, as a chat can be renamed.
    var room: WitlyAskRoom {
        roomInfo?() ?? .init(id: roomID, name: "", isDirect: false)
    }
    
    init(roomID: String, timelineController: TimelineControllerProtocol, apiClient: AGChatAPIClient,
         streamClient: WitlyAIStreamClient = .init(), styleControlsStore: WitlyStyleControlsStore, assistant: WitlyAssistant = .inert(),
         mediaProvider: MediaProviderProtocol? = nil, ideaCard: WitlyIdeaCard? = nil, roomInfo: (() -> WitlyAskRoom)? = nil,
         now: @escaping () -> Date = { .now }, sendsOnlySwitches: Bool = WitlyRedesign.showsWitlyInChat,
         debounce: Duration = WitlyRoomTimelineWatcher.debounceInterval) {
        self.assistant = assistant
        self.now = now
        openedAt = now()
        self.sendsOnlySwitches = sendsOnlySwitches
        self.mediaProvider = mediaProvider
        self.ideaCard = ideaCard
        self.roomInfo = roomInfo
        self.roomID = roomID
        self.apiClient = apiClient
        self.styleControlsStore = styleControlsStore
        WitlyLog.info("suggestions: watching room \(roomID)")
        watcher = WitlyRoomTimelineWatcher(roomID: roomID, timelineController: timelineController, answered: assistant.answeredMessages, debounce: debounce)
        service = WitlySuggestionsService(apiClient: apiClient, streamClient: streamClient)
        ideasService = WitlyIdeasService(apiClient: apiClient, streamClient: streamClient)
        
        // The Settings tab only observes `self`, not `styleControlsStore` directly — forward its
        // changes here so a control edit (global, per-room, or override enable/reset) is reflected
        // immediately without leaving and reopening the tab (a separate ObservableObject's @Published
        // changes don't otherwise propagate to views observing this one).
        styleControlsStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        
        watcher.onNewInboundMessage = { [weak self] in
            guard let self else { return }
            hasNews = self.now().timeIntervalSince(openedAt) >= Self.catchingUp
            // Invalidate immediately — don't wait for the debounce to also clear stale cards.
            invalidateForNewMessage()
        }
        watcher.onNewOwnMessage = { [weak self] in
            self?.ideaCard?.userAnswered()
        }
        watcher.onShouldGenerate = { [weak self] in
            // The user is busy with one message, and these would be about the whole chat.
            guard let self, replyTarget == nil else { return }
            generate(isAutomatic: true)
        }
        
        NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [weak self] _ in
                guard let self else { return }
                openedAt = self.now()
                hasNews = false
                hideEndedCards()
            }
            .store(in: &cancellables)
        
        // The server drops the ideas that rest on what was forgotten, without saying which.
        assistant.knows.loader.forgottenRooms
            .filter { $0 == roomID }
            .sink { [weak self] _ in
                self?.ideasTask?.cancel()
                self?.latestRound.ideas = []
            }
            .store(in: &cancellables)
        
        // Going somewhere from one of Witly's sheets starts with closing it.
        assistant.actions
            .sink { [weak self] action in
                guard let self else { return }
                isPanelPresented = false
                photoToMakeFrom = nil
                ideaToMake = nil
                if case .openMessage(roomID, _) = action {
                    isMakingWayForSource = true
                }
                if case .showIdeas(roomID) = action, assistant.takeIdeasRequest(for: roomID) {
                    showIdeas()
                }
            }
            .store(in: &cancellables)
        
        if assistant.takeIdeasRequest(for: roomID) {
            showIdeas()
        }
    }
    
    func stop() {
        isPanelPresented = false
        photoToMakeFrom = nil
        ideaToMake = nil
        ideaIsGoneTask?.cancel()
        replacedDraftTask?.cancel()
        if !isMakingWayForSource {
            assistant.forgetOpenedSource(in: roomID)
        }
        cancelRound()
        endOfCardsTask?.cancel()
        styleControlsLoadTask?.cancel()
        watcher.stop()
    }
    
    /// User-initiated regenerate or retry, for the same request if there was one. Always allowed, regardless of
    /// the Smart-timing debounce/cooldown state — those guardrails only gate *automatic* firing.
    func regenerate() {
        WitlyLog.info("suggestions: regenerate requested for room \(roomID)")
        generate(customIntent: state.request)
    }
    
    /// The composer started, changed or ended a reply.
    func composerReplyChanged(eventID: String?) {
        if eventID != replyID {
            replyID = eventID
            ideaCard?.close()
        }
        let target = eventID.flatMap(watcher.replyTarget)
        guard target != replyTarget else { return }
        if latestRound.replyTo != nil {
            cancelRound()
            latestRound = .idle
        }
        replyTarget = target
    }
    
    /// "Suggest a reply" in the menu of a message.
    func suggestReply(toEventID eventID: String) {
        composerReplyChanged(eventID: eventID)
        guard replyTarget != nil else { return }
        generate()
    }
    
    /// "Show reply ideas" on the chat's Witly page. Those that are there already are enough, as new ones cost credits.
    func showIdeas() {
        watcher.whenLoaded { [weak self] in
            guard let self, ideaCard?.canTakeIdea != false else { return }
            // A message may have just come in, and its own round be about to start.
            watcher.answeredNewestMessage()
            if let ideaCard {
                show(on: ideaCard)
            } else if [.idle, .failed].contains(state.phase) {
                generate()
            }
        }
    }
    
    /// Without a message field no round starts, whoever asks: it would cost credits, and an idea has nowhere to go.
    var canStartRound: Bool {
        ideaCard?.hasField != false
    }
    
    /// `showIdeas()`, or nil while an idea couldn't go anywhere. It would cost credits, and the user would see nothing.
    var ideasAction: (() -> Void)? {
        guard ideaCard?.canTakeIdea != false else { return nil }
        return { [weak self] in self?.showIdeas() }
    }
    
    /// Goes back from suggestions for a request to suggestions about the chat.
    func clearRequest() {
        generate()
    }
    
    /// Witly panel Suggestions tab: generate using conversation context plus a free-form description
    /// of what the user wants to say (sent as `draft_text` — see `WitlySuggestionsService.generate`).
    /// Also the entry point for the Smart-timing auto-trigger and manual regenerate (both omit
    /// `customIntent`, in which case whatever's currently typed in the composer is sent instead —
    /// see `composerDraftTextProvider`).
    /// - Parameter isAutomatic: nobody asked for these. Witly then looks for ideas only now and then.
    func generate(customIntent: String? = nil, isAutomatic: Bool = false) {
        guard !isOff, canStartRound else { return }
        cancelRound()
        let replyTo = replyTarget
        roundReplyID = replyID
        if replyTo == nil {
            watcher.answeredNewestMessage()
        }
        hasSkippedCards = false
        latestRound = WitlyRoomSuggestionsState(phase: .generating, request: customIntent, replyTo: replyTo)
        ideaCard?.roundStarted(isAsked: !isAutomatic, isForNews: hasNews)
        
        let context = watcher.recentContext()
        let draftText = customIntent ?? composerDraftTextProvider?()
        WitlyLog.info("suggestions: generating for room \(roomID) (context: \(context.count) messages)")
        generationTask = Task { [weak self] in
            // First, so that the first round of a chat already follows what the user set for it. This is on the device, so
            // it takes no time, and a round doesn't depend on it.
            await self?.styleControlsStore.load(within: .seconds(1))
            guard let self, !Task.isCancelled else { return }
            // It may have been switched off meanwhile.
            guard !isOff else {
                turnedOff()
                return
            }
            do {
                let round = try await service.generate(context: context, roomID: roomID, customIntent: draftText, replyTo: replyTo,
                                                       styleControls: styleValues)
                guard !Task.isCancelled else { return }
                lookForIdeas(besideReplies: round.requestID, isRefresh: !isAutomatic)
                for try await event in round.events {
                    guard !Task.isCancelled else { return }
                    received(event)
                }
            } catch {
                guard !Task.isCancelled else { return }
                if (error as? AGChatAPIError)?.code == "witly_off" {
                    turnedOutToBeOff()
                    return
                }
                WitlyLog.warning("suggestions: generation failed: \(type(of: error))")
                failed(isOutOfCredits: (error as? AGChatAPIError)?.status == 402)
            }
        }
    }
    
    /// Witly was switched off in this chat. Nothing made before is offered when it is on again.
    func turnedOff() {
        cancelRound()
        latestRound = .idle
        ideaCard?.close()
        offerUndo(nil)
    }
    
    func insertSuggestion(_ suggestion: WitlySuggestion) {
        if let ideaCard {
            let isUsed = ideaCard.use(suggestion.text)
            WitlyLog.info("suggestions: \(isUsed ? "inserted" : "can't insert") suggestion \(suggestion.id)")
            return
        }
        WitlyLog.info("suggestions: inserted suggestion \(suggestion.id) into composer")
        let draft = composerDraftTextProvider?() ?? ""
        // Trying one suggestion after another keeps the user's own words.
        let ownDraft = draft == insertedText ? replacedDraft : draft
        insertedText = suggestion.text
        onInsertSuggestion?(suggestion.text)
        offerUndo(ownDraft.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 })
    }
    
    func undoInsertion() {
        guard let replacedDraft else { return }
        offerUndo(nil)
        insertedText = nil
        onInsertSuggestion?(replacedDraft)
    }
    
    /// The composer's text changed. After an edit, or once it was sent, there is nothing left to undo.
    func composerTextChanged(_ text: String) {
        guard insertedText != nil, text != insertedText else { return }
        insertedText = nil
        offerUndo(nil)
    }
    
    func openWitly() {
        WitlyLog.verbose("suggestions: ✨ button tapped")
        isPanelPresented = true
    }
    
    func openCredits() {
        assistant.actions.send(.showCredits)
    }
    
    /// Press and hold on a photo in the timeline.
    func makeSomething(from item: ImageRoomTimelineItem) {
        photoToMakeFrom = .init(id: item.id.uniqueID.value) { [mediaProvider] in
            try? await mediaProvider?.loadImageDataFromSource(item.content.source).get()
        }
    }
    
    /// It is being made, or it has gone.
    func removeIdea(_ id: WitlyIdea.ID) {
        latestRound.ideas.removeAll { $0.id == id }
    }
    
    /// The sheet found that its idea has gone, and closes. The chat then says why.
    func ideaInSheetHasGone(_ id: WitlyIdea.ID) {
        removeIdea(id)
        hasIdeaInSheetGone = true
    }
    
    /// The Make sheet is off the screen, and only now can the user see what changes in the chat. If its idea is still there, the
    /// other one comes to the front.
    func ideaSheetClosed() {
        guard let closed = ideaInSheet else { return }
        ideaInSheet = nil
        if hasIdeaInSheetGone {
            hasIdeaInSheetGone = false
            sayIdeaIsGone()
        } else if state.ideas.contains(closed) {
            ideaInFront = state.ideas.first { $0.id != closed.id }?.id
        }
    }
    
    /// Goes back from a message in this chat to the answer it belongs to.
    func backToAnswer() {
        guard let source = assistant.openedSource else { return }
        assistant.forgetOpenedSource(in: roomID)
        if source.scope == .room(id: roomID) {
            panelTab = .askWitly
            isPanelPresented = true
        } else {
            assistant.actions.send(.showConversation(source.scope))
        }
    }
    
    // MARK: - Style controls
    
    /// Fetches the style-control roster once (repeat calls are a no-op) and hydrates persisted
    /// global/per-room selections. Safe to call every time the panel's Settings tab appears.
    func loadStyleControlsIfNeeded() {
        guard styleControlsLoadTask == nil else { return }
        styleControlsLoadTask = Task { [weak self] in
            guard let self else { return }
            await styleControlsStore.load()
            do {
                styleControls = try await apiClient.getCatalog().replies?.styleControls ?? []
            } catch {
                WitlyLog.warning("suggestions: failed loading style controls: \(type(of: error))")
            }
        }
    }
    
    /// The room's effective value for `controlID` — its per-room override if set, else the global
    /// default, else the control's own backend-defined default. Also that one if the control lost the saved option.
    func effectiveStyleValue(for control: WitlyStyleControl) -> String {
        control.value(saved: styleControlsStore.effectiveValues(forRoom: roomID)[control.id])
    }
    
    /// What goes with a request. The redesign has no way to see or change anything but the switches, so nothing else counts there.
    private var styleValues: [String: String] {
        sendsOnlySwitches ? styleControlsStore.switchValues(inRoom: roomID) : styleControlsStore.effectiveValues(forRoom: roomID)
    }
    
    var hasRoomStyleOverride: Bool {
        styleControlsStore.hasOverride(forRoom: roomID)
    }
    
    /// "Custom for this chat" toggled on — enables per-room customization without changing any
    /// values yet (they still inherit the global default until individually edited).
    func enableRoomStyleOverride() {
        Task { await styleControlsStore.enableOverride(forRoom: roomID) }
    }
    
    func setGlobalStyleValue(controlID: String, optionID: String) {
        Task { await styleControlsStore.setGlobal(controlID: controlID, optionID: optionID) }
    }
    
    func setRoomStyleValue(controlID: String, optionID: String) {
        Task {
            await styleControlsStore.setRoomOverride(roomID: roomID, controlID: controlID, optionID: optionID)
        }
    }
    
    /// "Use global default" — clears every per-room override for this room in one step.
    func resetRoomStyleOverrides() {
        Task { await styleControlsStore.resetRoom(roomID) }
    }
    
    // MARK: - Private
    
    /// Always something, where an idea can go: the idea, that one is being made, or why there is none.
    private func show(on card: WitlyIdeaCard) {
        if idea != nil {
            card.open()
        } else if state.phase == .generating {
            // Asked for during the reply, so it is for the reply too.
            roundReplyID = replyID
            card.expectIdea()
        } else if state.phase == .outOfCredits {
            card.expectIdea()
            card.roundEnded(with: .outOfCredits)
        } else {
            generate()
        }
    }
    
    private func cancelRound() {
        generationTask?.cancel()
        ideasTask?.cancel()
    }
    
    /// Beside the replies, which never wait for this. When it fails there are simply no ideas.
    private func lookForIdeas(besideReplies repliesID: String, isRefresh: Bool) {
        ideasTask = Task { [weak self, ideasService] in
            do {
                for try await idea in ideasService.ideas(besideReplies: repliesID, isRefresh: isRefresh) {
                    guard !Task.isCancelled, let self else { return }
                    WitlyLog.info("ideas: received a \(idea.format)")
                    latestRound.add(idea)
                    hideEndedCards()
                }
            } catch {
                guard !Task.isCancelled else { return }
                WitlyLog.warning("ideas: failed: \(type(of: error))")
            }
        }
    }
    
    private func received(_ event: WitlyAIStreamEvent) {
        switch event {
        case .suggestion(let suggestion):
            WitlyLog.verbose("suggestions: received suggestion \(suggestion.id) (tone: \(suggestion.tone ?? "none"))")
            let isFirst = latestRound.suggestions.isEmpty
            latestRound.add(suggestion)
            if isFirst {
                ideaCard?.ideaArrived(isForField: latestRound.replyTo == replyTarget && roundReplyID == replyID)
            }
        case .skippedSuggestion(let format):
            WitlyLog.info("suggestions: skipped a card with the unknown format \(format)")
            hasSkippedCards = true
        case .done:
            WitlyLog.info("suggestions: generation done for room \(roomID) (\(latestRound.suggestions.count) suggestions)")
            if latestRound.suggestions.isEmpty, hasSkippedCards {
                // Nothing went wrong, and trying again would only cost credits.
                latestRound = .init(replyTo: latestRound.replyTo)
                ideaCard?.roundEnded(with: .nothing)
            } else if latestRound.suggestions.isEmpty {
                failed(isOutOfCredits: false)
                ideaCard?.roundEnded(with: .nothing)
            } else {
                latestRound.phase = .ready
                hideEndedCards()
            }
        case .serverError("witly_off", _):
            turnedOutToBeOff()
        case .serverError(let code, _):
            WitlyLog.warning("suggestions: backend reported error (code: \(code))")
            failed(isOutOfCredits: code == "credit_exceeded")
        }
    }
    
    /// Quiet, and without asking for new ones, as that costs credits. Runs again when the next card ends.
    private func hideEndedCards() {
        endOfCardsTask?.cancel()
        guard latestRound.phase == .ready else { return }
        let now = now()
        let first = latestRound.suggestions.first?.id
        latestRound.suggestions.removeAll { $0.hasEnded(at: now) }
        latestRound.ideas.removeAll { $0.hasEnded(at: now) }
        if latestRound.suggestions.first?.id != first {
            // Another idea must not take its place while the user reads it.
            ideaCard?.close()
        }
        guard !latestRound.suggestions.isEmpty else {
            latestRound = .init(replyTo: latestRound.replyTo)
            return
        }
        guard let nextEnd = (latestRound.suggestions.map(\.expiresAt) + latestRound.ideas.map(\.expiresAt)).compactMap(\.self).min() else { return }
        endOfCardsTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(nextEnd.timeIntervalSince(now)))
            guard !Task.isCancelled else { return }
            self?.hideEndedCards()
        }
    }
    
    /// The backend refused because Witly is off here, which this device didn't know yet. Not a failure.
    private func turnedOutToBeOff() {
        latestRound = .idle
        assistant.knows.loader.chatsOff.changed(roomID, isOff: true)
        Task { await assistant.knows.loader.chatsOff.load() }
    }
    
    private func failed(isOutOfCredits: Bool) {
        latestRound = WitlyRoomSuggestionsState(phase: isOutOfCredits ? .outOfCredits : .failed,
                                                request: latestRound.request, replyTo: latestRound.replyTo)
        ideaCard?.roundEnded(with: isOutOfCredits ? .outOfCredits : .failed)
        if isOutOfCredits {
            assistant.credits.requestWasRefused()
        }
    }
    
    private func sheetsChanged() {
        assistant.isPanelPresented = isPanelPresented || photoToMakeFrom != nil || ideaToMake != nil || isCreationPresented
        guard assistant.isPanelPresented else { return }
        // Something can be made for this chat from here.
        assistant.creations.newestEventID = { [weak self] roomID in
            self?.roomID == roomID ? self?.watcher.newestEventID : nil
        }
    }
    
    private func sayIdeaIsGone() {
        ideaIsGoneTask?.cancel()
        saysIdeaIsGone = true
        ideaIsGoneTask = Task { [weak self] in
            try? await Task.sleep(for: WitlyTokens.Stay.shortMessage)
            guard !Task.isCancelled else { return }
            self?.saysIdeaIsGone = false
        }
    }
    
    private func offerUndo(_ draft: String?) {
        replacedDraftTask?.cancel()
        replacedDraft = draft
        guard draft != nil else { return }
        replacedDraftTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.replacedDraft = nil
        }
    }
    
    private func invalidateForNewMessage() {
        // A new message doesn't change which one the user is answering.
        guard latestRound.replyTo == nil else { return }
        cancelRound()
        latestRound = .idle
        ideaCard?.close()
    }
}

/// A photo in the timeline, loaded only once the user asks to make something from it. With the redesign's menu any message.
struct WitlyPhotoInChat: Identifiable {
    let id: String
    let load: () async -> Data?
    /// What stands above the empty description in the Make sheet. Nil opens today's page.
    var quote: String?
    /// Whether there is a photo to load, not only words.
    var isPhoto = true
}

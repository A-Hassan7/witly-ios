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
    
    @Published private var latestRound: WitlyRoomSuggestionsState = .idle {
        didSet {
            keepRound()
        }
    }
    
    /// `WitlyKeptRounds.Kept.ideaUsedAfter`, for the round that is there now.
    private var ideaUsedAfter: Date?
    /// The user has sent one of its ideas. Today's bar goes on showing the others until the chat is left.
    private var isRoundOver = false
    /// The credits were counted as low after a reply, without room to say so. Published, as the card then has to watch for that room.
    @Published private var waitsToSayLowCredits = false
    /// It was brought back from `WitlyKeptRounds`. One that was still being made when the user left takes its place, as it is newer or has more ideas.
    private var isRoundFromBefore = false
    
    /// The message the composer replies to.
    @Published private var replyTarget: WitlyReplyTarget?
    /// The message the user replies to, also one that has no `replyTarget`, as it isn't loaded.
    private var replyID: String?
    /// What `replyID` was when the round was asked for.
    private var roundReplyID: String?
    
    /// Ideas about a message whose card was put away, when the field then went back to an earlier reply. They have been paid for.
    private struct PutAway {
        let eventID: String
        /// What the field replies to since then.
        let returnedTo: String
        /// Nil if it was still being made. `WitlyLeftRounds` has it then.
        let round: WitlyRoomSuggestionsState?
    }
    
    private var putAway: PutAway?
    /// Rounds that were done when the field stopped replying to their message, by its event ID. They have been paid for, so they are there again
    /// with the same quote, until the user sends something.
    private var quotedRounds: [String: WitlyRoomSuggestionsState] = [:]
    /// Drives the Witly bottom sheet's presentation — see `WitlySuggestionsBarContainer`.
    @Published var isPanelPresented = false {
        didSet { sheetsChanged() }
    }
    
    /// A sheet of `WitlyMakingPillContainer`.
    var isCreationPresented = false {
        didSet { sheetsChanged() }
    }
    
    /// The menu of the mascot in the message field.
    @Published var isMascotMenuPresented = false {
        didSet { sheetsChanged() }
    }
    
    /// The page for popular memes and GIFs, from the menu of the mascot or from their card. Opened by `openPopularPage(_:isTyping:)`.
    @Published var isPopularPresented = false {
        didSet { sheetsChanged() }
    }
    
    /// How that page opens.
    var popularPage = (kind: WitlyKlipyKind.meme, isTyping: false)
    /// What the card with popular memes and GIFs shows. It opens on the tab of `WitlyPopularTabMemory`.
    private(set) lazy var popularSearch = WitlyPopularSearch(popular: assistant.popular, kind: .gif)
    
    /// The held message that the card or the page was opened for.
    @Published var popularReply: WitlyPopularReply?
    
    /// Making something for this chat, from the menu of the mascot.
    @Published var isMakePresented = false {
        didSet { sheetsChanged() }
    }
    
    /// The menu of ⋯, see `WitlyChatMenu`.
    @Published var isChatMenuShown = false
    let chatMenuSlide = WitlyMenuSlide()
    /// The middle of ⋯ on the screen.
    @Published var chatMenuX: CGFloat?
    /// The picture of the chat, from its top bar.
    var avatar: RoomAvatar?
    
    /// Done once the menu is off the screen.
    var mascotMenuChoice: WitlyMascotMenuChoice?
    /// The idea that was there when the menu came up, which its words and "Refresh this idea" are for.
    var mascotMenuIdea: WitlySuggestion?
    
    @Published var panelTab = WitlyPanelTab.suggestions
    /// A photo in the chat that the user wants to make something from.
    @Published var photoToMakeFrom: WitlyPhotoInChat? {
        didSet { sheetsChanged() }
    }
    
    /// The app the chat is from, for its top bar.
    @Published var platform = WitlyPlatformIdentity.unknown
    /// For its top bar too.
    let connection = WitlyChatConnection()
    
    /// The idea in the Make sheet.
    @Published var ideaToMake: WitlyIdea? {
        didSet {
            sheetsChanged()
            if let ideaToMake { ideaInSheet = ideaToMake }
        }
    }
    
    /// What the Make sheet opens with, from the row under the idea card.
    @Published var draftToMake: WitlyCreationDraft? {
        didSet { sheetsChanged() }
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
    var ideaCard: WitlyIdeaCard? {
        didSet { watchCard() }
    }
    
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
    /// The mood that one more idea is being made in.
    @Published private(set) var moodInProgress: WitlyMood.ID?
    private var oneMoreTask: Task<Void, Never>?
    /// Those of the round before, or from the catalog, to show while the first idea is still being made.
    @Published private var knownMoods: [WitlyMood] = []
    private var moodsTask: Task<Void, Never>?
    /// Looks whether there are credits again.
    private var creditsTask: Task<Void, Never>?
    /// What "Try again" is for, when it isn't the round.
    private var failedMood: WitlyMood?
    /// What the server made for credits, or is making, until all of it is here. When the connection breaks it can be read again.
    private struct PaidAnswer {
        let streamKey: String
        let askedAt: Date
        
        func isKept(at date: Date) -> Bool {
            WitlyAskedRound.isKept(askedAt: askedAt, at: date)
        }
    }
    
    private var paidRound: PaidAnswer?
    /// The round that is still to come, also before the server has given its key. Leaving the chat hands it to `WitlyLeftRounds`.
    private var askedRound: WitlyAskedRound?
    /// One more idea in each of these moods, also before the server has given its key.
    private var paidIdeas: [WitlyMood.ID: WitlyAskedRound] = [:]
    /// Since when the idea on the card is there.
    private var topCardSince = Date.distantPast
    /// A tap this soon after a mood was chosen is the second of two quick ones, and must not cost credits.
    private static let quickTap: TimeInterval = 0.6
    /// Since when a card is gone that went by itself.
    private var cardWentAt = Date.distantPast
    private var ideasTask: Task<Void, Never>?
    /// Witly looks for ideas beside the round that is there now, and more can come.
    @Published private var isLookingForIdeas = false
    /// What `ideasTask` reads. Nil once Witly has said all of its ideas, or that it has none. Unlike `isLookingForIdeas`
    /// it stays when the connection broke, so that coming back to the chat asks again.
    private var ideaLook: WitlyIdeaLook?
    /// The Make sheet was opened without an idea, and shows that Witly looks for one.
    @Published private(set) var isLookingForMakeSheet = false
    private var makeSheetLookTask: Task<Void, Never>?
    private var makeSheetLookLimitTask: Task<Void, Never>?
    /// How long the sheet shows it, from the tap that opened it. Then it says that there is no idea.
    var makeSheetLookLimit = Duration.seconds(10)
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
    
    /// Says once in a while that a reply can be swiped.
    private(set) lazy var swipeHint = WitlySwipeHint(memory: assistant.swipeHintMemory)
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
        
        watcher.onUpdate = { [weak self] in self?.updatePopularReply(from: $0) }
        watcher.onNewInboundMessage = { [weak self] in
            guard let self else { return }
            hasNews = self.now().timeIntervalSince(openedAt) >= Self.catchingUp
            assistant.keptRounds.forget(roomID)
            // Invalidate immediately — don't wait for the debounce to also clear stale cards.
            invalidateForNewMessage()
            if hasNews {
                self.ideaCard?.lively.messageArrived()
            }
        }
        watcher.onNewOwnMessage = { [weak self] in
            guard let self else { return }
            // Reading again would bring ideas from before the user's answer. In a chat that was just opened that answer can be an older one.
            let isOver = { [watcher] (asked: WitlyAskedRound) in watcher.hasNewMessages(since: asked.chat) }
            paidIdeas = paidIdeas.filter { !isOver($0.value) }
            if askedRound.map(isOver) != false {
                forgetPaidRound()
            }
            self.assistant.leftRounds.forget(in: self.roomID, where: isOver)
            quotedRounds = [:]
            // An automatic round that waits for the credits would be too late.
            creditsTask?.cancel()
            userAnswered()
            // The chat's last message is also new to the phone when it was just opened.
            if self.now().timeIntervalSince(openedAt) >= Self.catchingUp || self.ideaCard?.hasJustSent == true {
                self.ideaCard?.lively.messageSent()
            }
        }
        watcher.onMissedMessage = { [weak self] in
            guard let self else { return }
            assistant.keptRounds.forget(roomID)
            invalidateForNewMessage()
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
        
        // Any of them can rest on what was forgotten.
        assistant.knows.loader.forgottenRooms
            .filter { $0 == roomID }
            .sink { [weak self] _ in
                self?.turnedOff()
            }
            .store(in: &cancellables)
        
        // Going somewhere from one of Witly's sheets starts with closing it.
        assistant.actions
            .sink { [weak self] action in
                guard let self else { return }
                isPanelPresented = false
                isMascotMenuPresented = false
                mascotMenuChoice = nil
                photoToMakeFrom = nil
                ideaToMake = nil
                draftToMake = nil
                isPopularPresented = false
                isMakePresented = false
                closeMenus()
                if case .openMessage(roomID, _) = action {
                    isMakingWayForSource = true
                }
                if case .showIdeas(roomID) = action, assistant.takeIdeasRequest(for: roomID) {
                    showIdeas()
                }
            }
            .store(in: &cancellables)
        
        watchCard()
        watcher.whenLoaded { [weak self] in
            self?.bringBackKept()
            self?.lookAgain()
        }
        if assistant.takeIdeasRequest(for: roomID) {
            showIdeas()
        }
    }
    
    func stop() {
        isPanelPresented = false
        isMascotMenuPresented = false
        // The sheet can go away after this, and an idea would cost credits.
        mascotMenuChoice = nil
        photoToMakeFrom = nil
        ideaToMake = nil
        draftToMake = nil
        isPopularPresented = false
        moodsTask?.cancel()
        isMakePresented = false
        closeMenus()
        ideaIsGoneTask?.cancel()
        replacedDraftTask?.cancel()
        if !isMakingWayForSource || assistant.openedSource?.isInOpenChat == true {
            assistant.forgetOpenedSource(in: roomID)
        }
        leaveRound()
        endOfCardsTask?.cancel()
        styleControlsLoadTask?.cancel()
        watcher.stop()
    }
    
    /// Those over the chat, which are no sheets.
    func closeMenus() {
        closeChatMenu()
        ideaCard?.closeMenu()
        if let ideaCard, ideaCard.isPopularShown {
            ideaCard.closePopular()
            ideaCard.close()
        }
    }
    
    /// User-initiated regenerate or retry, for the same request if there was one. Always allowed, regardless of
    /// the Smart-timing debounce/cooldown state — those guardrails only gate *automatic* firing.
    func regenerate() {
        WitlyLog.info("suggestions: regenerate requested for room \(roomID)")
        generate(customIntent: state.request)
    }
    
    func loadedMessage(eventID: String) -> EventBasedTimelineItemProtocol? {
        watcher.message(eventID: eventID)
    }
    
    /// The quote goes when its message is deleted, and shows the new words of one that was edited.
    private func updatePopularReply(from items: [RoomTimelineItemProtocol]) {
        guard let popularReply, let item = items.last(where: { $0.id.eventID == popularReply.eventID }) as? EventBasedTimelineItemProtocol else { return }
        let reply = WitlyPopularReply(to: item, in: roomID)
        if reply != popularReply {
            self.popularReply = reply
        }
    }
    
    /// The composer started, changed or ended a reply.
    func composerReplyChanged(eventID: String?) {
        if eventID != replyID {
            if let replyID, let eventID, ideaCard?.isPuttingAway == true {
                let isDone = latestRound.phase == .ready && latestRound.replyTo?.eventID == replyID
                putAway = .init(eventID: replyID, returnedTo: eventID, round: isDone ? latestRound : nil)
            }
            replyID = eventID
            ideaCard?.close()
        }
        // The one that a round was left with counts for as long as the message itself isn't loaded.
        let target = eventID.flatMap { loadedTarget(eventID: $0) ?? (replyTarget?.eventID == $0 ? replyTarget : nil) }
        if target != replyTarget {
            if let left = latestRound.replyTo {
                if latestRound.phase == .ready, !isRoundOver, ideaCard?.isDone == false {
                    quotedRounds[left.eventID] = latestRound
                }
                leaveRound()
                latestRound = .idle
            }
            replyTarget = target
        }
        if latestRound.phase == .idle || isRoundFromBefore, watcher.hasMessages {
            _ = readLeftRound(isAsked: false)
        }
        restoreDoneRound()
    }
    
    /// Today's bar has nothing for the user's own messages.
    private func loadedTarget(eventID: String) -> WitlyReplyTarget? {
        guard let target = watcher.replyTarget(eventID: eventID), ideaCard != nil || !target.isOwn else { return nil }
        return target
    }
    
    /// What was paid for already for the message that the field replies to.
    private func takeDoneRound() -> WitlyRoomSuggestionsState? {
        guard let replyID else { return nil }
        // The kept one first, as it can have one more idea since it was put away.
        let rounds = [quotedRounds.removeValue(forKey: replyID), putAway?.eventID == replyID ? putAway?.round : nil]
        // Not once the text of the message has changed, which can't be told while it isn't loaded.
        return rounds.compactMap(\.self).first { replyTarget == nil || $0.replyTo == replyTarget }
    }
    
    /// The field replies to their message again. They wait behind the mascot.
    private func restoreDoneRound() {
        // What was still being made for it comes first, and is read at the next tap.
        guard let ideaCard, !isOff, latestRound.phase == .idle || latestRound.replyTo?.eventID != replyID,
              !assistant.leftRounds.hasAny(in: roomID, replyTo: replyID), let round = takeDoneRound() else { return }
        if latestRound.phase != .idle {
            // The one about the chat, which is there again after the reply.
            leaveRound()
        }
        if replyTarget == nil {
            replyTarget = round.replyTo
        }
        ideaUsedAfter = nil
        roundReplyID = replyID
        isRoundOver = false
        isRoundFromBefore = false
        latestRound = round
        latestRound.replyTo = replyTarget
        ideaCard.roundStarted(isAsked: false, isForNews: false)
        hideEndedCards()
    }
    
    /// The field replies to their message again too, or an idea would answer another one. It doesn't once its text has changed. They are
    /// then kept for "Suggest a reply".
    private func bringBackPutAway() {
        guard let ideaCard, let putAway, putAway.returnedTo == replyID, idea == nil, state.phase != .generating else { return }
        ideaCard.onBringBack?()
        if replyID == putAway.eventID {
            self.putAway = nil
        }
    }
    
    /// The message field can have its quote back before the chat has its messages.
    private func lookAgain() {
        guard ideaCard != nil else { return }
        composerReplyChanged(eventID: replyID)
    }
    
    /// "Suggest" in the menu of a message. For one of the user's own these are their next words after it, which today's bar doesn't have.
    func suggestReply(toEventID eventID: String) {
        composerReplyChanged(eventID: eventID)
        guard replyTarget != nil else { return }
        let wasPutAway = putAway?.eventID == eventID
        putAway = nil
        // Behind the card with popular memes and GIFs they don't show. Asked before that goes, or this would make new ones, for credits.
        let isShowing = isDubShowing
        ideaCard?.closePopular()
        // Those that are there have been paid for. Only chosen again while they show, it is for new ones.
        if wasPutAway || !isShowing, idea != nil, let ideaCard {
            show(on: ideaCard)
            // Chosen again while they are being made, the same ones are enough.
        } else if !showRunning(), ideaCard == nil || !readRoundAgain(), !readLeftRound(isAsked: true) {
            generate()
        }
        ideaCard?.show(.moods)
    }
    
    /// "Show reply ideas" on the chat's Witly page. Those that are there already are enough, as new ones cost credits.
    func showIdeas() {
        watcher.whenLoaded { [weak self] in
            guard let self, ideaCard?.canTakeIdea != false else { return }
            bringBackPutAway()
            // Else new ones would be made, for credits.
            bringBackKept()
            lookAgain()
            // A message may have just come in, and its own round be about to start.
            watcher.answeredNewestMessage()
            if let ideaCard {
                ideaCard.closePopular()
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
        guard !assistant.credits.isUsedUp else { return creditsAreUsedUp(isAutomatic: isAutomatic) }
        if !isAutomatic {
            putAway = nil
        }
        let replyTo = replyTarget
        if latestRound.replyTo?.eventID == replyTo?.eventID {
            cancelRound(keepsSheetLooking: true)
        } else {
            leaveRound()
        }
        roundReplyID = replyID
        // With a newer message in the chat Witly can look again, and what it found before that is out of date.
        let isSameRound = latestRound.replyTo?.eventID == replyTo?.eventID && !isRoundOver && ideaCard?.isDone != true && !canLookForMakeSheet
        let ideas = isSameRound ? latestRound.ideas : []
        if replyTo == nil {
            // First, as it counts as answered then. If this round fails, those from before it must not come back.
            forgetKeptIfOutdated()
            watcher.answeredNewestMessage()
        }
        ideaUsedAfter = nil
        isRoundOver = false
        isRoundFromBefore = false
        hasSkippedCards = false
        waitsToSayLowCredits = false
        failedMood = nil
        if !latestRound.moods.isEmpty {
            knownMoods = latestRound.moods
        }
        var newRound = WitlyRoomSuggestionsState(phase: .generating, request: customIntent, replyTo: replyTo)
        newRound.keepAsked(ideas)
        latestRound = newRound
        ideaCard?.roundStarted(isAsked: !isAutomatic, isForNews: hasNews)
        if !isAutomatic {
            ideaCard?.openToThink()
        }
        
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
            let styleValues = styleValues
            let asked = WitlyAskedRound(answer: Task { [service, roomID] in
                try await service.generate(context: context, roomID: roomID, customIntent: draftText, replyTo: replyTo, styleControls: styleValues)
            }, askedAt: now(), request: customIntent, replyTo: replyTo, chat: watcher.moment, isAutomatic: isAutomatic)
            askedRound = asked
            do {
                let round = try await asked.answer.value
                guard !Task.isCancelled else { return }
                paidRound = .init(streamKey: round.streamKey, askedAt: now())
                lookForIdeas(.init(repliesID: round.requestID, isRefresh: !isAutomatic, askedAt: asked.askedAt))
                try await read(round.events)
            } catch {
                roundFailed(with: error)
            }
        }
    }
    
    /// The server makes what it was asked for all the same, so this keeps it for when the user is back.
    private func leaveRound() {
        let look = latestRound.phase == .ready ? ideaLook : nil
        if let look, latestRound.replyTo == nil, !isOff {
            assistant.keptRounds.keep(look, in: roomID)
        }
        guard ideaCard != nil, !isOff else { return cancelRound() }
        var round = askedRound
        round?.ideaUsedAfter = ideaUsedAfter
        round?.ideas = latestRound.ideas
        var ideas = Array(paidIdeas.values)
        if round == nil {
            // They need the round that they are for.
            ideas = latestRound.phase == .ready ? ideas : []
            for index in ideas.indices {
                ideas[index].round = latestRound
                ideas[index].look = look
                ideas[index].ideaUsedAfter = ideaUsedAfter
            }
        }
        askedRound = nil
        paidIdeas = [:]
        cancelRound()
        for asked in ideas + [round].compactMap(\.self) {
            assistant.leftRounds.keep(asked, in: roomID, read: service.events)
        }
    }
    
    /// The round that was being made when the user left the chat, or the reply to a message. It has been paid for. The same for one more idea,
    /// which comes back with its round.
    /// - Parameter isAsked: The user asks for ideas now. Else what comes of it waits behind the mascot, as nothing shows by itself in a chat that was
    ///   just opened.
    /// - Returns: false if there is none.
    private func readLeftRound(isAsked: Bool) -> Bool {
        guard let ideaCard, !isOff, canStartRound, !isRoundInProgress else { return false }
        let eventID = leftEventID
        let left = assistant.leftRounds.take(in: roomID, replyTo: eventID, at: now())
        guard let asked = left.round ?? left.ideas.first(where: { $0.round != nil }) else { return false }
        WitlyLog.info("suggestions: taking over the round for room \(roomID) (whole: \(asked.events != nil))")
        if latestRound.replyTo?.eventID == eventID {
            cancelRound()
        } else {
            leaveRound()
        }
        if replyTarget == nil {
            replyTarget = asked.replyTo
        }
        paidIdeas = .init(left.ideas.compactMap { idea in idea.mood.map { ($0.id, idea) } }) { newest, _ in newest }
        hasSkippedCards = false
        failedMood = nil
        roundReplyID = replyID
        isRoundOver = false
        isRoundFromBefore = false
        // Before the card starts anew, which says of the round that is there that none of its ideas was used.
        latestRound = .init(replyTo: replyTarget)
        ideaCard.roundStarted(isAsked: isAsked && asked.mood == nil, isForNews: false)
        ideaUsedAfter = asked.ideaUsedAfter
        if let mood = asked.mood, let round = asked.round {
            return bringBack(round, for: mood, look: asked.look, isAsked: isAsked, card: ideaCard)
        }
        askedRound = asked
        var round = WitlyRoomSuggestionsState(phase: .generating, request: asked.request, replyTo: replyTarget)
        round.keepAsked(asked.ideas)
        latestRound = round
        if isAsked {
            ideaCard.openToThink()
        }
        generationTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            do {
                let round = try await asked.answer.value
                guard !Task.isCancelled else { return }
                paidRound = .init(streamKey: round.streamKey, askedAt: asked.askedAt)
                lookForIdeas(.init(repliesID: round.requestID, isRefresh: !asked.isAutomatic, askedAt: asked.askedAt))
                try await read(events(of: asked, streamKey: round.streamKey))
            } catch {
                roundFailed(with: error)
            }
        }
        return true
    }
    
    /// The message that a round was left for. It doesn't have to be loaded, as the round knows it.
    private var leftEventID: String? {
        if let replyTarget {
            return replyTarget.eventID
        }
        return replyID.flatMap { assistant.leftRounds.hasAny(in: roomID, replyTo: $0) ? $0 : nil }
    }
    
    /// A round that was done, with one more idea that wasn't.
    /// - Returns: false if all its ideas have ended meanwhile.
    private func bringBack(_ round: WitlyRoomSuggestionsState, for mood: WitlyMood, look: WitlyIdeaLook?, isAsked: Bool, card: WitlyIdeaCard) -> Bool {
        latestRound = round
        latestRound.replyTo = replyTarget
        hideEndedCards()
        guard latestRound.phase == .ready else { return false }
        if let look {
            lookForIdeas(look)
        }
        makeOneMore(in: mood, isAsked: false)
        if isAsked {
            card.openWithRoom()
        }
        return true
    }
    
    /// From the first, without paying again.
    private func events(of asked: WitlyAskedRound, streamKey: String) -> AsyncThrowingStream<WitlyAIStreamEvent, Error> {
        guard let events = asked.events else { return service.events(streamKey: streamKey) }
        return .init { continuation in
            events.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }
    
    private func roundFailed(with error: Error) {
        guard !Task.isCancelled else { return }
        if paidRound == nil {
            askedRound = nil
        }
        if (error as? AGChatAPIError)?.code == "witly_off" {
            turnedOutToBeOff()
            return
        }
        WitlyLog.warning("suggestions: generation failed: \(type(of: error))")
        failed(isOutOfCredits: (error as? AGChatAPIError)?.status == 402)
    }
    
    /// The ideas from before the chat was left. They wait for a tap on the mascot, as nothing comes up just because a chat is
    /// opened; today's bar shows them.
    private func bringBackKept() {
        forgetKeptIfOutdated()
        // An older part of the chat can't tell whether there is a newer message.
        guard latestRound.phase == .idle, !isOff, canStartRound, watcher.isLive,
              let kept = assistant.keptRounds.kept(in: roomID) else { return }
        WitlyLog.info("suggestions: \(kept.round.suggestions.count) from before for room \(roomID)")
        ideaUsedAfter = kept.ideaUsedAfter
        isRoundOver = false
        // A newer round that came to nothing can still have its look, and those ideas aren't for this one.
        ideasTask?.cancel()
        ideaLook = nil
        isLookingForIdeas = false
        latestRound = kept.round
        hideEndedCards()
        isRoundFromBefore = latestRound.phase == .ready
        if isRoundFromBefore, let look = kept.look {
            lookForIdeas(look)
        }
    }
    
    /// Someone wrote since, whoever has the last word now, or the user sent one of the ideas after they had left with it as a draft.
    private func forgetKeptIfOutdated() {
        guard let kept = assistant.keptRounds.kept(in: roomID) else { return }
        if watcher.hasUnansweredMessage || kept.ideaUsedAfter.map({ watcher.newestOwnDate > $0 }) == true {
            assistant.keptRounds.forget(roomID)
        }
    }
    
    private func keepRound() {
        // Not once the user has answered with one of them.
        guard !isRoundOver, ideaCard?.isDone != true, !isOff else { return }
        assistant.keptRounds.keep(latestRound, ideaUsedAfter: ideaUsedAfter, in: roomID)
    }
    
    private func ideaWasUsed(_ isUsed: Bool) {
        guard latestRound.replyTo == nil else { return }
        ideaUsedAfter = isUsed ? watcher.newestOwnDate : nil
        keepRound()
    }
    
    private func userAnswered() {
        ideaCard?.userAnswered()
        // By date, as this also runs for a message that was there before.
        if let ideaUsedAfter, watcher.newestOwnDate > ideaUsedAfter {
            isRoundOver = true
            ideaCard?.endRound()
        }
        if isRoundOver || ideaCard?.isDone == true {
            assistant.keptRounds.forget(roomID)
        }
    }
    
    /// Witly was switched off in this chat, or forgot something of it. Nothing made before is offered when it is on again.
    func turnedOff() {
        assistant.keptRounds.forget(roomID)
        putAway = nil
        quotedRounds = [:]
        cancelRound()
        latestRound = .idle
        ideaCard?.close()
        ideaCard?.closeMenu()
        ideaCard?.closePopular()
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
        ideaWasUsed(true)
        offerUndo(ownDraft.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 })
    }
    
    func undoInsertion() {
        guard let replacedDraft else { return }
        offerUndo(nil)
        insertedText = nil
        onInsertSuggestion?(replacedDraft)
        ideaWasUsed(false)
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
        ideaCard?.putLowCreditsAway()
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
    /// - Parameter isOnAskPage: whether the chat's own answers are on the new page. Today they are in the panel.
    func backToAnswer(isOnAskPage: Bool = WitlyRedesign.showsAskPage) {
        guard let source = assistant.openedSource else { return }
        assistant.forgetOpenedSource(in: roomID)
        if !isOnAskPage, source.scope == .room(id: roomID) {
            panelTab = .askWitly
            isPanelPresented = true
        } else {
            assistant.actions.send(.showConversation(source.scope))
        }
    }
    
    // MARK: - Moods
    
    /// The next idea of the round, or the one before with -1. Free.
    func stepIdea(by direction: Int) {
        latestRound.step(by: direction)
        topCardChanged()
    }
    
    /// Goes to the idea in a mood, which is free. In the mood that is chosen already it asks for one more, for credits.
    func moodTapped(_ mood: WitlyMood) {
        if idea?.mood?.id != mood.id {
            latestRound.show(mood.id)
            topCardChanged()
        } else if now().timeIntervalSince(topCardSince) >= Self.quickTap {
            makeOneMore(in: mood)
        }
    }
    
    // MARK: - The row under the card
    
    /// Those of the round, or while it is being made, those that it will most likely have.
    var rowMoods: [WitlyMood] {
        let moods = state.moods
        return moods.isEmpty && state.phase == .generating ? knownMoods : moods
    }
    
    /// Whether "All" and the moods have to wait. One more idea in a mood leaves the other moods free to look at.
    var isRoundInProgress: Bool {
        [.generating, .streaming].contains(state.phase)
    }
    
    /// "Suggestions". Free. The tap can be the first of two quick ones, and "All" comes to where it was.
    func openMoods() {
        ideaCard?.show(.moods)
        topCardSince = now()
        guard rowMoods.isEmpty, state.phase == .generating, moodsTask == nil else { return }
        moodsTask = Task { [weak self, apiClient] in
            let moods = try? await apiClient.getCatalog().replies?.moods
            guard !Task.isCancelled, let self else { return }
            moodsTask = nil
            if let moods, knownMoods.isEmpty {
                knownMoods = moods
            }
        }
    }
    
    /// "All": a new round, without the hint that the last one was for. It uses AI credits.
    func refreshAllMoods() {
        guard !isRoundInProgress, moodInProgress == nil, now().timeIntervalSince(topCardSince) >= Self.quickTap else { return }
        generate()
    }
    
    /// Not while something is being made, which would be thrown away though it uses credits.
    var canGiveHint: Bool {
        !isRoundInProgress && moodInProgress == nil
    }
    
    /// A new round that says this. Nobody in the chat sees it. While it can't be given, it waits in the field for hints.
    func giveHint(_ hint: String) {
        let written = hint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !written.isEmpty else { return }
        guard canGiveHint else {
            // The second of two quick taps on Send comes once the row has the moods, and must not bring it back.
            guard !isRoundInProgress || state.request != written else { return }
            // From the menu of the mascot, also while no card is up.
            ideaCard?.hint = hint
            if ideaCard?.isOpen != true {
                _ = showRunning()
            }
            ideaCard?.show(.hint)
            return
        }
        generate(customIntent: written)
        if isRoundInProgress {
            ideaCard?.hint = ""
        }
        ideaCard?.show(.moods)
    }
    
    /// In the order of the row. All of them until the server has said what it makes, as the Make sheet says when one can't be made.
    var kindsToMake: [WitlyCreationKind] {
        let kinds: [WitlyCreationKind] = [.meme, .image, .video]
        guard let known = assistant.creations.makeKinds else { return kinds }
        return kinds.filter { kind in known.contains { $0.id == kind } }
    }
    
    /// Witly's ideas for the Make sheet, the best first. Unlike `peekingIdeas` they are there without the card too, as the sheet is also opened
    /// from a menu. They stay and go with the replies of their round.
    var ideasToMake: [WitlyIdea] {
        hasPlaceForIdeasToMake ? state.ideas.filter { canBeMade($0) } : []
    }
    
    private var hasPlaceForIdeasToMake: Bool {
        guard let ideaCard else { return false }
        return ideaCard.offersMaking && !ideaCard.hasWarning && !ideaCard.isDone && !isRoundOver && !isOff
    }
    
    /// What the Make sheet is filled in with for this kind: the best idea of that kind. Without one a picture or a video takes the best of any
    /// kind, as a tap on its picture there does. A meme doesn't, as it needs the words too. Nil if Witly has none that fits.
    func ideaToFillIn(for kind: WitlyCreationKind) -> WitlyIdea? {
        let ideas = ideasToMake
        return ideas.first { $0.format.kind == kind } ?? (kind == .meme ? nil : ideas.first)
    }
    
    /// The same for a sheet that was opened without one and is still untouched. One of another kind waits until Witly has said all of them, as
    /// they come one after the other and the next can be of this kind.
    func lateIdeaToFillIn(for kind: WitlyCreationKind) -> WitlyIdea? {
        guard let idea = ideaToFillIn(for: kind), idea.format.kind == kind || !(isLookingForIdeas || isLookingForMakeSheet) else { return nil }
        return idea
    }
    
    func canBeMade(_ idea: WitlyIdea) -> Bool {
        // Without one it is for a popular meme or GIF, and those show nowhere.
        guard let kind = idea.format.kind else { return false }
        // Not one of a kind that the server is known not to make now.
        return assistant.creations.makeKinds?.contains { $0.id == kind } ?? true
    }
    
    /// Opens the Make sheet, filled in with an idea for that kind if there is one. Without one Witly looks for it. Nothing is made or charged
    /// before Make there.
    func make(_ kind: WitlyCreationKind) {
        guard draftToMake == nil else { return }
        // First, so that the sheet comes up with it.
        lookForMakeSheet(kind)
        draftToMake = .init(scope: .room(id: roomID), kind: kind)
    }
    
    /// "Get an idea" in the menu of the mascot, or a tap on it. Free when there is one by now, or one is being made.
    func getIdea() {
        guard let ideaCard, ideaCard.canTakeIdea else { return }
        guard watcher.hasMessages else {
            // Waiting for the first message would show nothing now, and cost credits at any time later.
            ideaCard.expectIdea()
            return ideaCard.roundEnded(with: .nothing)
        }
        showIdeas()
    }
    
    /// "Refresh this idea" in the menu of the mascot. For an idea without a mood, or in one that is gone, the new one is in another mood of the
    /// round. Only a round without any is made anew, as that takes away the ideas that are there.
    func refreshIdea() {
        guard let idea else { return getIdea() }
        if let mood = idea.mood, state.canMakeMore(in: mood.id) {
            makeOneMore(in: mood)
        } else if let mood = state.moods.first(where: { state.canMakeMore(in: $0.id) }) {
            latestRound.show(mood.id)
            topCardChanged()
            makeOneMore(in: mood)
        } else {
            regenerate()
        }
    }
    
    /// After a round, or one more idea, that failed. What was paid for already isn't paid for again.
    func tryAgain() {
        if let failedMood {
            latestRound.show(failedMood.id)
            makeOneMore(in: failedMood)
        } else if !readRoundAgain() {
            regenerate()
        }
    }
    
    /// - Returns: false if there is nothing to read.
    private func readRoundAgain() -> Bool {
        guard let paidRound, paidRound.isKept(at: now()), state.phase == .failed, latestRound.replyTo == replyTarget, !isOff, canStartRound else { return false }
        WitlyLog.info("suggestions: reading the round for room \(roomID) again")
        generationTask?.cancel()
        hasSkippedCards = false
        roundReplyID = replyID
        var round = WitlyRoomSuggestionsState(phase: .generating, request: latestRound.request, replyTo: latestRound.replyTo)
        round.keepAsked(latestRound.ideas)
        latestRound = round
        ideaCard?.roundStarted(isAsked: true, isForNews: false)
        ideaCard?.openToThink()
        generationTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            do {
                try await read(service.events(streamKey: paidRound.streamKey))
                guard !Task.isCancelled, latestRound.phase == .failed else { return }
                // It closed without a word again.
                forgetPaidRound()
            } catch {
                guard !Task.isCancelled else { return }
                WitlyLog.warning("suggestions: reading again failed: \(type(of: error))")
                if Self.isSilence(error) {
                    forgetPaidRound()
                }
                failed(isOutOfCredits: false)
            }
        }
        return true
    }
    
    /// The server said nothing for a minute. When that happens again on the second read it is most likely not going to: what was
    /// asked for is no longer being made, and the next try has to ask anew. A connection that breaks says nothing about the server. A very weak
    /// network can look like silence too, which this can't tell apart.
    private static func isSilence(_ error: Error) -> Bool {
        (error as? URLError)?.code == .timedOut
    }
    
    private func forgetPaidRound() {
        paidRound = nil
        askedRound = nil
    }
    
    /// A card that just came up can be under a finger that was meant for the chat, or for the mascot.
    private func watchCard() {
        ideaCard?.onOpen = { [weak self] in
            guard let self else { return }
            topCardSince = now()
        }
        ideaCard?.onUse = { [weak self] in self?.ideaWasUsed($0) }
        // Every view of the card follows this one too.
        ideaCard?.onChange = { [weak self] in self?.objectWillChange.send() }
    }
    
    /// Also when it comes back once the keyboard is gone.
    func cardIsThere() {
        topCardSince = now()
        ideaCard?.forgetWaiting()
        // For an idea that waited, there was no card to say it above.
        sayIfCreditsAreLow()
    }
    
    private func topCardChanged() {
        topCardSince = now()
        // An idea of the same round is free, but there still are no credits for a new one.
        guard ideaCard?.note != .outOfCredits || !assistant.credits.isUsedUp else { return }
        ideaCard?.clearNote()
    }
    
    /// Only one at a time, as each costs credits.
    /// - Parameter isAsked: The user asks for it now. Else it was asked for before the chat was left.
    private func makeOneMore(in mood: WitlyMood, isAsked: Bool = true) {
        guard !isOff, canStartRound, state.canMakeMore(in: mood.id) else { return }
        if isAsked {
            ideaCard?.expectIdea()
        }
        guard moodInProgress == nil else { return }
        let paid = paidIdeas[mood.id].flatMap { $0.isKept(at: now()) ? $0 : nil }
        // One that comes back by itself is only read. Its time can end just now, and a new one would cost credits that nobody asked for.
        guard isAsked || paid != nil else { return }
        guard paid != nil || !assistant.credits.isUsedUp else { return creditsAreUsedUp(isAutomatic: false) }
        moodInProgress = mood.id
        failedMood = nil
        WitlyLog.info("suggestions: one more for room \(roomID) (paid already: \(paid != nil))")
        // The same request as for the round, but with the newest messages.
        let round = latestRound
        let draftText = round.request ?? composerDraftTextProvider?()
        oneMoreTask = Task { [weak self] in
            await self?.styleControlsStore.load(within: .seconds(1))
            guard let self, !Task.isCancelled else { return }
            guard !isOff else { return turnedOff() }
            var isAnswered = false
            do {
                let asked = paid ?? askForOneMore(in: mood, of: round, draftText: draftText)
                paidIdeas[mood.id] = asked
                let more = try await answer(to: asked, in: mood)
                guard !Task.isCancelled else { return }
                let events = paid == nil ? more.events : events(of: asked, streamKey: more.streamKey)
                for try await event in events where !isAnswered {
                    guard !Task.isCancelled else { return }
                    isAnswered = true
                    // Goes on until the stream ends, as the server takes the credits only after the idea.
                    oneMoreTask = nil
                    receivedOneMore(event, in: mood)
                    if case .serverError = event { return }
                }
                guard !isAnswered else { return loadCredits() }
                guard !Task.isCancelled else { return }
                // The connection closed without a word.
                if paid != nil {
                    paidIdeas[mood.id] = nil
                }
                oneMoreFailed(in: mood, code: nil)
            } catch {
                guard !isAnswered else { return loadCredits() }
                guard !Task.isCancelled else { return }
                if paid != nil, Self.isSilence(error) {
                    paidIdeas[mood.id] = nil
                }
                let refusal = error as? AGChatAPIError
                oneMoreFailed(in: mood, code: refusal?.status == 402 ? "credit_exceeded" : refusal?.code)
            }
        }
    }
    
    private func answer(to asked: WitlyAskedRound, in mood: WitlyMood) async throws -> WitlySuggestionsService.Round {
        do {
            return try await asked.answer.value
        } catch {
            // There is nothing to read, also if nobody waits any more.
            if paidIdeas[mood.id]?.answer == asked.answer {
                paidIdeas[mood.id] = nil
            }
            throw error
        }
    }
    
    private func askForOneMore(in mood: WitlyMood, of round: WitlyRoomSuggestionsState, draftText: String?) -> WitlyAskedRound {
        let context = watcher.recentContext()
        let styleValues = styleValues
        let answer = Task { [service, roomID] in
            try await service.generate(context: context, roomID: roomID, customIntent: draftText, replyTo: round.replyTo, styleControls: styleValues,
                                       oneMore: .init(mood: mood.id, shown: round.seenTexts(in: mood.id)))
        }
        return .init(answer: answer, askedAt: now(), request: round.request, replyTo: round.replyTo, chat: watcher.moment, mood: mood)
    }
    
    /// The first event says it all: the idea, or why there is none.
    private func receivedOneMore(_ event: WitlyAIStreamEvent, in mood: WitlyMood) {
        paidIdeas[mood.id] = nil
        switch event {
        case .suggestion(var suggestion):
            suggestion.mood = mood
            // The user may look at another mood by now.
            let comesUp = !isIdeaShowing || idea?.mood?.id == mood.id
            guard latestRound.addOneMore(suggestion, comesUp: comesUp) else { return oneMoreEnded(in: mood, with: .nothing) }
            endOneMore()
            if comesUp {
                topCardSince = now()
            }
            ideaCard?.oneMoreArrived(isForField: latestRound.replyTo == replyTarget)
            hideEndedCards()
        case .skippedSuggestion, .done:
            oneMoreEnded(in: mood, with: .nothing)
        case .serverError(let code, _):
            oneMoreFailed(in: mood, code: code)
        }
    }
    
    private func oneMoreFailed(in mood: WitlyMood, code: String?) {
        WitlyLog.warning("suggestions: one more failed (code: \(code ?? "none"))")
        switch code {
        case "witly_off":
            turnedOutToBeOff()
        case "credit_exceeded":
            ideaCard?.putLowCreditsAway()
            oneMoreEnded(in: mood, with: .outOfCredits)
            assistant.credits.requestWasRefused()
        case "mood_gone":
            // What there is in this mood stays.
            latestRound.endMood(mood.id)
            oneMoreEnded(in: mood, with: .moodGone)
            endMoodsThatAreGone()
        default:
            oneMoreEnded(in: mood, with: .failed)
        }
    }
    
    /// Without an idea. Those that are there stay.
    private func oneMoreEnded(in mood: WitlyMood, with note: WitlyIdeaCard.Note) {
        endOneMore()
        failedMood = note == .failed ? mood : nil
        ideaCard?.roundEnded(with: note)
    }
    
    private func endOneMore() {
        oneMoreTask?.cancel()
        oneMoreTask = nil
        if moodInProgress != nil {
            moodInProgress = nil
        }
    }
    
    /// Where one is gone others can be too.
    private func endMoodsThatAreGone() {
        Task { [weak self, apiClient] in
            guard let replies = try? await apiClient.getCatalog().replies else { return }
            self?.latestRound.endMoods(except: replies.moods)
        }
    }
}

// MARK: - Style controls

extension WitlyRoomSuggestionsViewModel {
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
            card.openWithRoom()
        } else if state.phase == .generating {
            // Asked for during the reply, so it is for the reply too.
            roundReplyID = replyID
            card.expectIdea()
            card.openToThink()
        } else if state.phase == .outOfCredits {
            creditsAreUsedUp(isAutomatic: false)
        } else if !readRoundAgain(), !readLeftRound(isAsked: true) {
            generate()
        }
    }
    
    /// Shows the card for what is being made now. It costs nothing.
    /// - Returns: false if nothing is, or there would be nothing to see.
    private func showRunning() -> Bool {
        guard let ideaCard, isRoundInProgress || moodInProgress != nil, idea != nil || state.phase == .generating else { return false }
        show(on: ideaCard)
        return true
    }
    
    /// The server would refuse, so it isn't asked, and the ideas that are there stay. It says whether there are credits again, for the next tap.
    /// A round that nobody asked for goes on then.
    private func creditsAreUsedUp(isAutomatic: Bool) {
        if !isAutomatic {
            if let ideaCard {
                ideaCard.putLowCreditsAway()
                ideaCard.expectIdea()
                ideaCard.roundEnded(with: .outOfCredits)
            } else {
                cancelRound()
                latestRound = .init(phase: .outOfCredits, request: latestRound.request, replyTo: replyTarget)
            }
        }
        creditsTask?.cancel()
        creditsTask = Task { [weak self, credits = assistant.credits] in
            await credits.lookForMore()
            guard let self, !Task.isCancelled, !credits.isUsedUp else { return }
            if !isAutomatic {
                if ideaCard?.note == .outOfCredits {
                    ideaCard?.clearNote()
                }
            } else if replyTarget == nil {
                generate(isAutomatic: true)
            }
        }
    }
    
    /// After something that was paid for.
    private func loadCredits() {
        Task { [weak self, credits = assistant.credits] in
            await credits.refresh()
            self?.replyCreditsWereCounted()
        }
    }
    
    private func replyCreditsWereCounted() {
        guard let ideaCard else { return }
        let hadPlace = isIdeaShowing && ideaCard.hasRoomForLowCredits
        sayIfCreditsAreLow()
        waitsToSayLowCredits = assistant.credits.isNearlyUsedUp && !hadPlace
        guard assistant.credits.isNearlyUsedUp || assistant.credits.remaining == nil else { return }
        WitlyLog.info("suggestions: credits are \(assistant.credits.remaining == nil ? "unknown" : "low"), said: \(ideaCard.saysCreditsAreLow), "
            + "reply shows: \(isIdeaShowing), covered: \(assistant.isPanelPresented || ideaCard.isChatCovered), \(ideaCard.lowCreditsMeasures)")
    }
    
    /// Whether there is room by now for what couldn't be said when the credits of a reply were counted, as when a keyboard goes. Never for a
    /// balance that fell for another reason: the chat can be covered then.
    var hasPlaceForLowCredits: Bool {
        waitsToSayLowCredits && isIdeaShowing && ideaCard?.hasRoomForLowCredits == true
    }
    
    /// It stands above the card, and is said once a day at most. So not while nobody would see it, as under a sheet or another page.
    func sayIfCreditsAreLow() {
        guard let ideaCard, isIdeaShowing, ideaCard.hasRoomForLowCredits, !assistant.isPanelPresented, !ideaCard.isChatCovered,
              assistant.credits.takeLowNotice(now: now()) else { return }
        waitsToSayLowCredits = false
        ideaCard.sayCreditsAreLow()
    }
    
    /// - Parameter keepsSheetLooking: an open Make sheet goes on saying "Looking…" until its time is over, as the look beside the next replies
    ///   can still bring an idea. Else it would say after a moment that there is none.
    private func cancelRound(keepsSheetLooking: Bool = false) {
        askedRound?.answer.cancel()
        forgetPaidRound()
        paidIdeas.values.forEach { $0.answer.cancel() }
        paidIdeas = [:]
        assistant.leftRounds.forget(in: roomID, replyTo: replyTarget?.eventID)
        creditsTask?.cancel()
        generationTask?.cancel()
        ideasTask?.cancel()
        isLookingForIdeas = false
        ideaLook = nil
        makeSheetLookTask?.cancel()
        makeSheetLookTask = nil
        if !keepsSheetLooking || draftToMake == nil {
            endMakeSheetLook()
        }
        endOneMore()
    }
    
    /// Beside the replies, which never wait for this. When it fails there are simply no ideas. Also when the user is back in the chat that they
    /// left meanwhile.
    private func lookForIdeas(_ look: WitlyIdeaLook) {
        // Without the Make sheet the new look has no place for them, and beside a warning they show nowhere.
        // One look is enough while Witly looks for the Make sheet, or when that has found something for the same state of the chat.
        guard ideaCard?.offersMaking != false, ideaCard?.hasWarning != true, makeSheetLookTask == nil,
              !latestRound.ideas.contains(where: \.isAsked), look.canBeAsked(at: now()) else { return }
        ideaLook = look
        isLookingForIdeas = true
        ideasTask = Task { [weak self, ideasService] in
            do {
                for try await idea in ideasService.ideas(besideReplies: look.repliesID, isRefresh: look.isRefresh) {
                    guard !Task.isCancelled, let self else { return }
                    WitlyLog.info("ideas: received a \(idea.format)")
                    guard canShow(idea) else { continue }
                    latestRound.add(idea)
                    hideEndedCards()
                }
                guard !Task.isCancelled else { return }
                self?.ideaLook = nil
            } catch {
                guard !Task.isCancelled else { return }
                WitlyLog.warning("ideas: failed: \(type(of: error))")
            }
            guard !Task.isCancelled else { return }
            self?.isLookingForIdeas = false
        }
    }
    
    /// At once, also while the replies are still being made or Witly looks beside them: that can take half a minute. One look until there is a
    /// new message, and never a second one of these at the same time.
    private func lookForMakeSheet(_ kind: WitlyCreationKind) {
        if makeSheetLookTask == nil {
            // What an earlier sheet still said.
            endMakeSheetLook()
        }
        // Without credits the server doesn't look, and that must not count as having looked.
        guard hasPlaceForIdeasToMake, !assistant.credits.isUsedUp, state.phase == .generating || hasRoundForIdeas, ideaToFillIn(for: kind) == nil,
              ideasToMake.count < WitlyMakeIdea.count, makeSheetLookTask != nil || isLookingForIdeas || canLookForMakeSheet else { return }
        isLookingForMakeSheet = true
        limitMakeSheetLook()
        // It goes on when the sheet is closed, and the sheet can be open again by now.
        guard makeSheetLookTask == nil else { return }
        makeSheetLookTask = Task { [weak self, asksItself = canLookForMakeSheet] in
            if asksItself {
                await self?.askForMakeSheet(kind)
            }
            guard !Task.isCancelled else { return }
            if self?.ideaToFillIn(for: self?.draftToMake?.kind ?? kind) == nil {
                // The one beside the replies can still find something.
                await self?.ideasTask?.value
            }
            guard !Task.isCancelled, let self else { return }
            makeSheetLookTask = nil
            endMakeSheetLook()
        }
    }
    
    private func endMakeSheetLook() {
        makeSheetLookLimitTask?.cancel()
        isLookingForMakeSheet = false
    }
    
    private func limitMakeSheetLook() {
        makeSheetLookLimitTask?.cancel()
        makeSheetLookLimitTask = Task { [weak self, makeSheetLookLimit] in
            try? await Task.sleep(for: makeSheetLookLimit)
            guard !Task.isCancelled else { return }
            self?.isLookingForMakeSheet = false
        }
    }
    
    /// Ideas are kept with the replies, so without any there is no place for them.
    private var hasRoundForIdeas: Bool {
        state.phase == .ready || state.phase == .streaming
    }
    
    private var canLookForMakeSheet: Bool {
        assistant.makeSheetLooks.moment(in: roomID).map { watcher.hasNewMessages(since: $0) } ?? true
    }
    
    private func askForMakeSheet(_ kind: WitlyCreationKind) async {
        // It may have been switched off since the tap.
        guard hasPlaceForIdeasToMake else { return }
        var isLost = false
        let moment = watcher.moment
        do {
            for try await idea in ideasService.ideas(for: kind, in: roomID) {
                guard !Task.isCancelled else { return }
                WitlyLog.info("ideas: received a \(idea.format) for the Make sheet")
                guard canShow(idea) else { continue }
                var idea = idea
                idea.isAsked = true
                latestRound.add(idea)
                isLost = !latestRound.ideas.contains { $0.id == idea.id }
                hideEndedCards()
            }
            // The server still has one that found no place, and gives it again.
            guard !Task.isCancelled, !isLost else { return }
            assistant.makeSheetLooks.looked(in: roomID, at: moment)
        } catch {
            // Without a connection, or when it failed, Witly hasn't looked, so the next sheet can ask again.
            guard !Task.isCancelled else { return }
            WitlyLog.warning("ideas: failed for the Make sheet: \(type(of: error))")
        }
    }
    
    /// One that is never shown would take the place of another. Witly's ideas for popular memes and GIFs show nowhere for now, so that no
    /// word chosen by Witly goes to KLIPY.
    private func canShow(_ idea: WitlyIdea) -> Bool {
        idea.format.popularKind == nil
    }
    
    private func read(_ events: AsyncThrowingStream<WitlyAIStreamEvent, Error>) async throws {
        for try await event in events {
            guard !Task.isCancelled else { return }
            received(event)
        }
        // The connection can close without a last word. Today's bar goes on waiting then.
        guard !Task.isCancelled, ideaCard != nil, [.generating, .streaming].contains(latestRound.phase) else { return }
        if latestRound.suggestions.isEmpty {
            failed(isOutOfCredits: false)
        } else {
            latestRound.phase = .ready
            hideEndedCards()
            loadCredits()
        }
    }
    
    private func received(_ event: WitlyAIStreamEvent) {
        switch event {
        case .done, .serverError: forgetPaidRound()
        case .suggestion, .skippedSuggestion: break
        }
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
            loadCredits()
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
        let top = latestRound.topCard?.id
        let isShowing = isDubShowing
        latestRound.suggestions.removeAll { $0.hasEnded(at: now) }
        latestRound.ideas.removeAll { $0.hasEnded(at: now) }
        if latestRound.topCard?.id != top {
            // Another idea must not take its place while the user reads it.
            if isShowing {
                cardWentAt = now
            }
            ideaCard?.close()
        }
        guard !latestRound.suggestions.isEmpty else {
            if latestRound.replyTo == nil {
                assistant.keptRounds.forget(roomID)
            }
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
        endOneMore()
        putAway = nil
        quotedRounds = [:]
        latestRound = .idle
        ideaCard?.close()
        assistant.knows.loader.chatsOff.changed(roomID, isOff: true)
        Task { await assistant.knows.loader.chatsOff.load() }
    }
    
    private func failed(isOutOfCredits: Bool) {
        // Its idea would have no round to go into, and "Try again" is for the round now.
        endOneMore()
        failedMood = nil
        var round = WitlyRoomSuggestionsState(phase: isOutOfCredits ? .outOfCredits : .failed,
                                              request: latestRound.request, replyTo: latestRound.replyTo)
        round.keepAsked(latestRound.ideas)
        latestRound = round
        ideaCard?.roundEnded(with: isOutOfCredits ? .outOfCredits : .failed)
        if isOutOfCredits {
            ideaCard?.putLowCreditsAway()
            assistant.credits.requestWasRefused()
        }
    }
    
    private func sheetsChanged() {
        assistant.isPanelPresented = isPanelPresented || isMascotMenuPresented || photoToMakeFrom != nil || ideaToMake != nil || draftToMake != nil || isPopularPresented
            || isMakePresented || isCreationPresented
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
        assistant.leftRounds.forget(in: roomID, replyTo: nil)
        // A new message doesn't change which one the user is answering.
        guard latestRound.replyTo == nil else { return }
        if isDubShowing {
            cardWentAt = now()
        }
        cancelRound(keepsSheetLooking: true)
        latestRound = .idle
        ideaCard?.close()
    }
    
    /// A tap this soon was meant to put the card away, and must not cost credits for the next.
    var hasCardJustGone: Bool {
        now().timeIntervalSince(cardWentAt) < Self.quickTap
    }
}

/// A photo in the timeline, loaded only once the user asks to make something from it. With the redesign's menu any message.
struct WitlyPhotoInChat: Identifiable {
    let id: String
    let load: () async -> Data?
    /// What stands above the empty description in the Make sheet. Nil opens today's page.
    var quote: String?
    /// Beside the quote.
    var author: WitlyMakeAuthor?
    /// Whether there is a photo to load, not only words.
    var isPhoto = true
}

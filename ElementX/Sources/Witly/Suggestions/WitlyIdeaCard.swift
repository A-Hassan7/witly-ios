//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI
import WysiwygComposer

/// When the card with a reply idea shows above the message field, and what a tap on it does to the user's own words.
///
/// Which idea is on it, and when ideas are made, is up to `WitlyRoomSuggestionsViewModel`. That has a card only with the
/// new look, see `WitlyRedesign.showsIdeaCard`.
@Observable
final class WitlyIdeaCard {
    /// Said once in place of a card, and only to somebody who asked.
    enum Note: Equatable {
        case nothing
        case failed
        case outOfCredits
    }
    
    /// What the user had written, with its mentions and formatting.
    private enum Draft {
        case plain(NSAttributedString)
        case formatted(html: String)
    }
    
    private struct Field: Equatable {
        var plainText = ""
        var formattedText = ""
        var isFormatted = false
        /// Not recording, not changing a message that was sent already, and allowed to send.
        var isFree = true
        
        var text: String {
            isFormatted ? formattedText : plainText
        }
        
        var isEmpty: Bool {
            text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
    
    private(set) var isOpen = false
    private(set) var note: Note?
    private(set) var isFieldFree = true
    private(set) var isFieldFocused = false
    /// Whether ideas for pictures peek out beside the card. Only with the Make sheet: today's tool has no field for the words of a meme.
    var offersMaking = WitlyRedesign.showsMakeSheet
    /// A warning about someone's identity shows above the message field. A joke next to it would make it look like one. Set by
    /// `WitlyIdeaStickersContainer`.
    var hasWarning = false
    /// Not in a chat that is only for reading or was replaced. No round starts there, as it costs credits and an idea has nowhere
    /// to go. Set by `witlyMessageField(_:hasField:isShown:)` too, as it can change.
    var hasField = true
    /// Not while messages are selected. Set by `witlyMessageField(_:hasField:isShown:)`.
    var isFieldShown = true
    /// Other rows between the chat and the message field.
    enum Row {
        /// About somebody's identity.
        case warning
        /// What `WitlyMessageFieldArea` has above the card, such as "Not encrypted".
        case notices
    }
    
    /// Of the chat with all that is below it. Set by `WitlyIdeaStickersContainer`. It doesn't change with the card.
    var roomHeight: CGFloat?
    /// Of the message field. Set by `witlyMessageField(_:hasField:isShown:)`. On an iPhone on its side with large text the field
    /// takes what the card leaves, two lines or one. That can't go back and forth: a lower field only allows a higher card, which
    /// leaves the field no more. But the field may stay at one line until the card closes.
    var fieldHeight: CGFloat = 0
    /// Set by `witlyRowAboveCard(_:_:)`.
    var rowHeights: [Row: CGFloat] = [:]
    /// A long idea gets at most 60% of the room above the field, so that some of the chat stays in sight. On an iPhone on its
    /// side that is too little for a few words of large text, so there it may go up to the top bar.
    func maxHeight(isOnSide: Bool) -> CGFloat? {
        roomHeight.map { roomHeight in
            let room = roomHeight - fieldHeight - rowHeights.values.reduce(0, +)
            return max(48, isOnSide ? room - Self.spaceAbove - Self.spaceBelow : room * 0.6)
        }
    }
    
    /// Around the card.
    static let spaceAbove: CGFloat = 8
    static let spaceBelow: CGFloat = 13
    
    /// Whether an idea could go into the field now. Without that there is no card, and nothing to say in its place either.
    var canTakeIdea: Bool {
        isFieldFree && isFieldShown && hasField
    }
    
    /// Whether to show the hint. Element's formatting editor has one of its own.
    private(set) var needsHint = true
    var hasReplacedDraft: Bool {
        replacedDraft != nil
    }
    
    /// The user hasn't seen the idea yet. The card stays away until they tap the mascot, which has the face for it meanwhile.
    private(set) var isWaiting = false
    /// Whether the mascot may move for the idea. It must not wink at somebody who is writing.
    private(set) var movesForIdea = true
    
    /// The user has sent something after using an idea of this round, so the card has no more to offer. The panel still has them.
    private(set) var isDone = false
    
    /// The card moves the chat up, which must not happen while the user reads further up. Set by `WitlyIdeaStickersContainer`.
    @ObservationIgnored var isChatAtBottom = true
    
    /// For as long as it can be brought back.
    private var replacedDraft: Draft?
    @ObservationIgnored private var replacedDraftTask: Task<Void, Never>?
    /// The idea that is in the field now, as the field has it.
    @ObservationIgnored private var insertedText: String?
    /// The user asked for the round, and has done nothing else since.
    @ObservationIgnored private var isExpected = false
    /// The round is for a message that came in while the user had the chat open.
    @ObservationIgnored private var isForNews = false
    @ObservationIgnored private var isAnswered = false
    @ObservationIgnored private var hasUsedIdea = false
    @ObservationIgnored private var field = Field()
    @ObservationIgnored private var isInserting = false
    @ObservationIgnored private let composer: ComposerToolbarViewModelType.Context
    @ObservationIgnored private let undoStay: Duration
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    /// - Parameters:
    ///   - composer: Of the chat.
    ///   - hasField: Until the screen is there and knows it, as a round can be asked for before that.
    ///   - undoStay: How long Undo is offered.
    init(composer: ComposerToolbarViewModelType.Context, hasField: Bool = true, undoStay: Duration = WitlyTokens.Stay.messageWithUndo) {
        self.composer = composer
        self.hasField = hasField
        self.undoStay = undoStay
        
        composer.$viewState
            .sink { [weak self] state in
                guard let self else { return }
                var field = field
                field.plainText = state.bindings.plainComposerText.string
                field.isFormatted = state.bindings.composerFormattingEnabled
                field.isFree = state.composerMode.isComposingNewMessage && state.canSend
                fieldChanged(to: field)
                if isFieldFocused != state.bindings.composerFocused {
                    isFieldFocused = state.bindings.composerFocused
                }
            }
            .store(in: &cancellables)
        composer.viewState.wysiwygViewModel.$attributedContent
            .sink { [weak self] content in
                guard let self else { return }
                var field = field
                field.formattedText = content.text.string
                fieldChanged(to: field)
            }
            .store(in: &cancellables)
    }
    
    /// Whether a chat that isn't open has a message field for an idea, as `RoomScreen` decides it. Always true without the
    /// new look, whose bar shows ideas in every chat.
    static func canTakeIdea(in room: RoomInfoProxyProtocol, showsIdeaCard: Bool = WitlyRedesign.showsIdeaCard) -> Bool {
        guard showsIdeaCard else { return true }
        return room.successor == nil && room.powerLevels?.canOwnUserSendMessage(isEncrypted: room.isEncrypted) != false
    }
    
    /// Finds that out for the chat with an ID, which may have to be built for it. Nil without the new look, where there is nothing to find out.
    static func findField(clientProxy: ClientProxyProtocol, showsIdeaCard: Bool = WitlyRedesign.showsIdeaCard) -> ((String) async -> Bool)? {
        guard showsIdeaCard else { return nil }
        return { roomID in
            guard case .joined(let room) = await clientProxy.roomForIdentifier(roomID) else { return true }
            return canTakeIdea(in: room.infoPublisher.value, showsIdeaCard: showsIdeaCard)
        }
    }
    
    // MARK: - The round
    
    func roundStarted(isAsked: Bool, isForNews: Bool) {
        close()
        forgetWaiting()
        isExpected = isAsked
        self.isForNews = isForNews
        isAnswered = false
        hasUsedIdea = false
        isDone = false
    }
    
    /// The user asks for an idea while the round that brings it is under way.
    func expectIdea() {
        note = nil
        isExpected = true
        isAnswered = false
    }
    
    /// The user wrote back, or sent a photo or anything else. An idea they haven't seen comes too late, though a tap on the
    /// mascot still shows it.
    func userAnswered() {
        close()
        forgetWaiting()
        isAnswered = true
        isDone = hasUsedIdea
    }
    
    /// The first idea of a round is there. The card comes up by itself only for somebody who asked, or for a message that came
    /// in before their eyes, at the end of the chat and without a draft.
    /// - Parameter isForField: false when the user has begun or ended a reply since the round started.
    func ideaArrived(isForField: Bool = true) {
        guard !isAnswered else { return }
        movesForIdea = field.isEmpty
        if isForField, canTakeIdea, isExpected || (isForNews && isChatAtBottom && field.isEmpty) {
            open()
        } else {
            isWaiting = true
        }
    }
    
    func roundEnded(with note: Note) {
        guard isExpected else { return }
        self.note = note
    }
    
    /// The idea is seen, or no longer worth it.
    func forgetWaiting() {
        if isWaiting {
            isWaiting = false
        }
    }
    
    /// Without a movement, as when the user types. An idea that nobody has seen goes on waiting.
    func close() {
        isExpected = false
        if isOpen {
            isOpen = false
        }
        if note != nil {
            note = nil
        }
    }
    
    // MARK: - The user
    
    func open() {
        note = nil
        forgetWaiting()
        movesForIdea = field.isEmpty
        withElementAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .easeOut(duration: 0.25)) { isOpen = true }
    }
    
    func putAway() {
        withElementAnimation(UIAccessibility.isReduceMotionEnabled ? nil : WitlyTokens.Motion.putAway) { close() }
    }
    
    /// Whether a drag on the card was a swipe down. One to the side is not.
    nonisolated static func isSwipeDown(_ translation: CGSize, predicted: CGSize) -> Bool {
        translation.height > abs(translation.width) && (translation.height >= 40 || predicted.height >= 120)
    }
    
    /// Puts the idea into the field, to change or send. A reply stays a reply. While a sent message is changed nothing happens,
    /// as the idea would take the place of the edit.
    /// - Returns: whether it is in the field now.
    @discardableResult
    func use(_ text: String) -> Bool {
        guard field.isFree else { return false }
        // Trying one idea after another keeps the user's own words.
        let draft = field.text == insertedText ? replacedDraft : currentDraft
        if field.isFormatted {
            insert(.formatted(html: Self.html(text)))
        } else {
            insert(.plain(.init(string: text)))
        }
        insertedText = field.text
        hasUsedIdea = true
        offerUndo(draft)
        return true
    }
    
    func undo() {
        guard let replacedDraft else { return }
        offerUndo(nil)
        insertedText = nil
        hasUsedIdea = false
        insert(replacedDraft)
    }
    
    // MARK: - Private
    
    private var currentDraft: Draft? {
        guard !field.isEmpty else { return nil }
        return field.isFormatted ? .formatted(html: composer.viewState.wysiwygViewModel.content.html) : .plain(composer.plainComposerText)
    }
    
    private func insert(_ draft: Draft) {
        close()
        forgetWaiting()
        isInserting = true
        switch draft {
        case .plain(let text):
            composer.plainComposerText = text
        case .formatted(let html):
            let editor = composer.viewState.wysiwygViewModel
            editor.textView.flushPills()
            editor.setHtmlContent(html)
        }
        isInserting = false
        composer.composerFocused = true
    }
    
    private func fieldChanged(to new: Field) {
        let old = field
        guard new != old else { return }
        field = new
        if isFieldFree != new.isFree {
            isFieldFree = new.isFree
        }
        let needsHint = !new.isFormatted && new.plainText.isEmpty
        if self.needsHint != needsHint {
            self.needsHint = needsHint
        }
        
        guard !isInserting else { return }
        if new.text != old.text || new.isFormatted != old.isFormatted {
            close()
            // After an edit, or once it was sent, there is nothing left to undo.
            insertedText = nil
            offerUndo(nil)
        } else if new.isFree != old.isFree {
            close()
        }
    }
    
    private func offerUndo(_ draft: Draft?) {
        replacedDraftTask?.cancel()
        if replacedDraft != nil || draft != nil {
            replacedDraft = draft
        }
        guard draft != nil else { return }
        replacedDraftTask = Task { [weak self, undoStay] in
            try? await Task.sleep(for: undoStay)
            guard !Task.isCancelled else { return }
            self?.replacedDraft = nil
        }
    }
    
    /// An idea is plain text. Its signs must not be read as formatting.
    private static func html(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\n", with: "<br />")
    }
}

extension WitlyRoomSuggestionsViewModel {
    /// The idea for the card. The others of the round wait for the moods.
    var idea: WitlySuggestion? {
        isOff || ideaCard?.isDone == true ? nil : state.suggestions.first
    }
    
    var isIdeaShowing: Bool {
        guard let ideaCard else { return false }
        return ideaCard.isOpen && ideaCard.canTakeIdea && idea != nil
    }
    
    var hasWaitingIdea: Bool {
        ideaCard?.isWaiting == true && !isIdeaShowing && idea != nil
    }
    
    /// Not while a sent message is changed, where an idea would take its place, or while nothing can be sent.
    var hasFieldMascot: Bool {
        !isOff && ideaCard?.isFieldFree == true
    }
    
    /// The mascot in the message field. It has three states there.
    var fieldMascot: WitlyMascotState {
        if isIdeaShowing || hasWaitingIdea {
            .idea
        } else {
            state.phase == .generating ? .think : .rest
        }
    }
    
    /// Shows the card or puts it away. Without an idea it opens the panel, and never spends credits.
    func fieldMascotTapped() {
        guard let ideaCard else { return }
        if isIdeaShowing {
            ideaCard.putAway()
        } else if idea != nil {
            ideaCard.open()
        } else {
            panelTab = .suggestions
            openWitly()
        }
    }
    
    /// Until the mascot has its menu, this is the way to today's panel while there is an idea.
    func fieldMascotHeld() {
        openWitly()
    }
}

extension WitlyRedesign {
    /// The idea card and the message field with the mascot, in place of the bar with suggestions. Off in every build. A debug
    /// build can be started with `WITLY_IDEA_CARD=1`.
    nonisolated static let showsIdeaCard = isOn("WITLY_IDEA_CARD")
}

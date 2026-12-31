//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import struct MatrixRustSDK.SuccessorRoom
import os
import SwiftUI
import Testing

struct WitlyIdeaCardTests {
    private let composer: ComposerToolbarViewModel
    private let card: WitlyIdeaCard
    private let reply = ComposerMode.reply(eventID: "$1", replyDetails: .loading(eventID: "$1"), isThread: false)
    private let edit = ComposerMode.edit(originalEventOrTransactionID: .eventID("$2"), type: .default)
    
    init() {
        composer = .mock()
        card = .init(composer: composer.context, undoStay: .seconds(3600))
    }
    
    // MARK: - When it shows
    
    @Test("An idea for a message that just came in shows by itself")
    func automaticIdea() {
        card.roundStarted(isAsked: false, isForNews: true)
        #expect(!card.isOpen)
        card.ideaArrived()
        #expect(card.isOpen)
        #expect(!card.isWaiting)
    }
    
    @Test("An idea for a message from before the chat was opened waits until the mascot is tapped")
    func automaticIdeaAfterOpening() {
        card.roundStarted(isAsked: false, isForNews: false)
        card.ideaArrived()
        #expect(!card.isOpen)
        #expect(card.isWaiting)
        
        card.open()
        #expect(card.isOpen)
        #expect(!card.isWaiting)
        
        card.putAway()
        #expect(!card.isWaiting)
    }
    
    @Test("An idea nobody asked for waits beside a draft, and the mascot doesn't hop")
    func automaticIdeaWithDraft() {
        composer.context.plainComposerText = .init(string: "My own words")
        card.roundStarted(isAsked: false, isForNews: true)
        card.ideaArrived()
        #expect(!card.isOpen)
        #expect(card.isWaiting)
        
        composer.context.plainComposerText = .init(string: "My own words, longer")
        #expect(card.isWaiting)
        #expect(!card.isOpen)
    }
    
    @Test("An idea the user asked for shows over a draft")
    func requestedIdeaWithDraft() {
        composer.context.plainComposerText = .init(string: "My own words")
        card.roundStarted(isAsked: true, isForNews: true)
        card.ideaArrived()
        #expect(card.isOpen)
    }
    
    @Test("Typing while Witly thinks keeps the idea away")
    func typingDuringRound() {
        card.roundStarted(isAsked: true, isForNews: true)
        composer.context.plainComposerText = .init(string: "Never mind")
        card.ideaArrived()
        #expect(!card.isOpen)
        #expect(card.isWaiting)
    }
    
    @Test("Typing puts the card away")
    func typing() {
        card.open()
        composer.context.plainComposerText = .init(string: "M")
        #expect(!card.isOpen)
    }
    
    @Test("Typing with formatting puts the card away")
    func typingWithFormatting() {
        composer.context.composerFormattingEnabled = true
        card.open()
        composer.context.viewState.wysiwygViewModel.setHtmlContent("M")
        #expect(!card.isOpen)
    }
    
    @Test("Sending puts the card away")
    func sending() {
        composer.context.plainComposerText = .init(string: "My own words")
        card.open()
        composer.process(timelineAction: .clear)
        #expect(!card.isOpen)
    }
    
    @Test("Recording puts the card away, and none comes up during it or right after")
    func recording() {
        card.open()
        composer.process(timelineAction: .setMode(mode: .recordVoiceMessage(state: AudioRecorderState())))
        #expect(!card.isOpen)
        #expect(!card.isFieldFree)
        
        card.roundStarted(isAsked: false, isForNews: true)
        card.ideaArrived()
        #expect(!card.isOpen)
        
        composer.process(timelineAction: .setMode(mode: .default))
        #expect(card.isFieldFree)
        #expect(!card.isOpen)
    }
    
    @Test("The card shows while replying")
    func ideaDuringReply() {
        composer.process(timelineAction: .setMode(mode: reply))
        #expect(card.isFieldFree)
        card.roundStarted(isAsked: true, isForNews: true)
        card.ideaArrived()
        #expect(card.isOpen)
    }
    
    @Test("An idea waits while the user reads further up, also once they are back down")
    func ideaWhileScrolledUp() {
        card.isChatAtBottom = false
        card.roundStarted(isAsked: false, isForNews: true)
        card.ideaArrived()
        #expect(card.isWaiting)
        
        card.isChatAtBottom = true
        #expect(!card.isOpen)
        #expect(card.isWaiting)
    }
    
    @Test("An idea the user hasn't seen goes once they have answered, also one that comes after that")
    func answerBeforeSeeingTheIdea() {
        card.roundStarted(isAsked: false, isForNews: false)
        card.ideaArrived()
        #expect(card.isWaiting)
        card.userAnswered()
        #expect(!card.isWaiting)
        
        card.roundStarted(isAsked: false, isForNews: true)
        card.userAnswered()
        card.ideaArrived()
        #expect(!card.isOpen)
        #expect(!card.isWaiting)
    }
    
    @Test("The card goes once the user has sent something else, such as a photo")
    func answerWithoutText() {
        card.open()
        card.userAnswered()
        #expect(!card.isOpen)
        #expect(!card.isDone)
    }
    
    @Test("An idea that was used is over once the message is sent, until the next round")
    func answerWithTheIdea() {
        card.roundStarted(isAsked: true, isForNews: true)
        card.ideaArrived()
        card.use("An idea")
        #expect(!card.isDone)
        card.userAnswered()
        #expect(card.isDone)
        
        card.roundStarted(isAsked: false, isForNews: true)
        #expect(!card.isDone)
    }
    
    @Test("An idea that was taken back with Undo can still be used after an answer")
    func answerAfterUndo() {
        composer.context.plainComposerText = .init(string: "My own words")
        card.use("An idea")
        card.undo()
        card.userAnswered()
        #expect(!card.isDone)
    }
    
    @Test("An idea waits while the message field isn't there")
    func ideaWithoutField() {
        card.hasField = false
        #expect(!card.canTakeIdea)
        card.hasField = true
        card.isFieldShown = false
        #expect(!card.canTakeIdea)
        card.roundStarted(isAsked: true, isForNews: true)
        card.ideaArrived()
        #expect(!card.isOpen)
        #expect(card.isWaiting)
    }
    
    @Test("There is no card while nothing can be sent")
    func ideaWhileSendingIsBlocked() async throws {
        let composer = ComposerToolbarViewModel.mock(canSend: false)
        let card = WitlyIdeaCard(composer: composer.context)
        try await waitUntil { !composer.state.canSend }
        #expect(!card.canTakeIdea)
        card.roundStarted(isAsked: true, isForNews: true)
        card.ideaArrived()
        #expect(!card.isOpen)
    }
    
    @Test("A new round takes the place of an idea that waits")
    func newRoundWhileWaiting() {
        card.roundStarted(isAsked: false, isForNews: false)
        card.ideaArrived()
        #expect(card.isWaiting)
        card.roundStarted(isAsked: false, isForNews: true)
        #expect(!card.isWaiting)
    }
    
    @Test("An idea about the chat waits while the user replies to one message, also one they asked for")
    func ideaForSomethingElse() {
        card.roundStarted(isAsked: true, isForNews: true)
        card.ideaArrived(isForField: false)
        #expect(!card.isOpen)
        #expect(card.isWaiting)
    }
    
    @Test("Asking during a round that nobody asked for brings its idea up")
    func askDuringRound() {
        card.roundStarted(isAsked: false, isForNews: false)
        card.expectIdea()
        card.ideaArrived()
        #expect(card.isOpen)
    }
    
    @Test("Asking after an answer brings the idea up, though it would come too late by itself")
    func askAfterAnswer() {
        card.roundStarted(isAsked: false, isForNews: true)
        card.userAnswered()
        card.expectIdea()
        card.ideaArrived()
        #expect(card.isOpen)
    }
    
    @Test("Only a swipe down puts the card away", arguments: [(CGSize(width: 0, height: 60), true),
                                                              (CGSize(width: 30, height: 60), true),
                                                              (CGSize(width: 0, height: 15), false),
                                                              (CGSize(width: 0, height: -60), false),
                                                              (CGSize(width: 80, height: 60), false),
                                                              (CGSize(width: -80, height: 20), false)])
    func swipeDirection(translation: CGSize, isSwipeDown: Bool) {
        #expect(WitlyIdeaCard.isSwipeDown(translation, predicted: translation) == isSwipeDown)
    }
    
    @Test("A quick flick down counts as a swipe")
    func quickFlick() {
        #expect(WitlyIdeaCard.isSwipeDown(.init(width: 2, height: 20), predicted: .init(width: 10, height: 200)))
    }
    
    // MARK: - Without an idea
    
    @Test("Only somebody who asked is told that there is nothing")
    func roundWithoutIdea() {
        card.roundStarted(isAsked: false, isForNews: true)
        card.roundEnded(with: .nothing)
        #expect(card.note == nil)
        
        card.roundStarted(isAsked: true, isForNews: true)
        card.roundEnded(with: .nothing)
        #expect(card.note == .nothing)
    }
    
    @Test("The note goes when the user types")
    func typingBelowNote() {
        card.roundStarted(isAsked: true, isForNews: true)
        card.roundEnded(with: .failed)
        composer.context.plainComposerText = .init(string: "M")
        #expect(card.note == nil)
    }
    
    // MARK: - Using it
    
    @Test("An idea goes into the field, and nothing is sent")
    func useIdea() {
        var sent = 0
        let cancellable = composer.actions.sink { action in
            if case .sendMessage = action {
                sent += 1
            }
        }
        card.open()
        card.use("An idea")
        
        #expect(text == "An idea")
        #expect(composer.context.composerFocused)
        #expect(!card.isOpen)
        #expect(!card.hasReplacedDraft)
        #expect(sent == 0)
        cancellable.cancel()
    }
    
    @Test("Undo brings a draft back with its mention")
    func undoWithMention() {
        let draft = NSMutableAttributedString(string: "Ask @bob")
        draft.addAttributes([.MatrixUserID: "@bob:example.com", .link: "https://matrix.to/#/@bob:example.com"], range: .init(location: 4, length: 4))
        composer.context.plainComposerText = draft
        
        card.use("An idea")
        #expect(text == "An idea")
        #expect(card.hasReplacedDraft)
        
        card.undo()
        #expect(composer.context.plainComposerText == draft)
        #expect(!card.hasReplacedDraft)
        
        var mentions: Set<String>?
        let cancellable = composer.actions.sink { action in
            if case .sendMessage(_, _, _, let intentionalMentions) = action {
                mentions = intentionalMentions.userIDs
            }
        }
        composer.process(viewAction: .sendMessage)
        #expect(mentions == ["@bob:example.com"])
        cancellable.cancel()
    }
    
    @Test("Undo brings a formatted draft back, and an idea's own signs aren't formatting")
    func undoWithFormatting() {
        composer.context.composerFormattingEnabled = true
        let editor = composer.context.viewState.wysiwygViewModel
        editor.setHtmlContent("My <strong>own</strong> words")
        let draft = editor.content.html
        
        card.use("1 < 2 & <b>that</b>")
        #expect(editor.attributedContent.text.string == "1 < 2 & <b>that</b>")
        #expect(card.hasReplacedDraft)
        
        card.undo()
        #expect(editor.content.html == draft)
    }
    
    @Test("Trying another idea keeps the user's own words")
    func secondIdea() {
        composer.context.plainComposerText = .init(string: "My own words")
        card.use("First")
        card.use("Second")
        #expect(text == "Second")
        
        card.undo()
        #expect(text == "My own words")
    }
    
    @Test("Undo stays until the idea is changed")
    func editIdea() {
        composer.context.plainComposerText = .init(string: "My own words")
        card.use("An idea")
        #expect(card.hasReplacedDraft)
        
        composer.context.plainComposerText = .init(string: "An idea!")
        #expect(!card.hasReplacedDraft)
        card.undo()
        #expect(text == "An idea!")
    }
    
    @Test("Undo goes after a while")
    func undoTimeout() async throws {
        let card = WitlyIdeaCard(composer: composer.context, undoStay: .milliseconds(10))
        composer.context.plainComposerText = .init(string: "My own words")
        card.use("An idea")
        #expect(card.hasReplacedDraft)
        try await waitUntil { !card.hasReplacedDraft }
        #expect(text == "An idea")
    }
    
    @Test("A reply stays a reply with the idea in it and after Undo")
    func useIdeaDuringReply() {
        composer.process(timelineAction: .setMode(mode: reply))
        composer.context.plainComposerText = .init(string: "My own words")
        card.use("An idea")
        #expect(composer.state.composerMode == reply)
        card.undo()
        #expect(composer.state.composerMode == reply)
        #expect(text == "My own words")
    }
    
    // MARK: - Editing a sent message
    
    @Test("There is no card while a sent message is edited")
    func startEdit() {
        composer.context.plainComposerText = .init(string: "My own words")
        card.open()
        composer.process(timelineAction: .setMode(mode: edit))
        composer.process(timelineAction: .setText(plainText: "Already sent", htmlText: nil))
        #expect(!card.isFieldFree)
        #expect(!card.isOpen)
        #expect(!card.hasReplacedDraft)
    }
    
    @Test("An idea takes the place of neither the edit of a sent message nor the draft behind it")
    func useIdeaDuringEdit() {
        composer.process(timelineAction: .setMode(mode: edit))
        composer.process(timelineAction: .setText(plainText: "Already sent", htmlText: nil))
        #expect(!card.use("An idea"))
        #expect(composer.state.composerMode == edit)
        #expect(text == "Already sent")
        #expect(!card.hasReplacedDraft)
    }
    
    // MARK: - Helpers
    
    private var text: String {
        composer.context.plainComposerText.string
    }
}

/// Where the card and the notice are, and how high.
struct WitlyIdeaCardLayoutTests {
    @Test("A long idea gets 60% of the room above the field, and a low room still shows a line")
    func maxHeight() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        #expect(card.maxHeight(isOnSide: false) == nil)
        card.roomHeight = 700
        card.fieldHeight = 60
        #expect(card.maxHeight(isOnSide: false) == 384)
        card.roomHeight = 100
        #expect(card.maxHeight(isOnSide: false) == 48)
    }
    
    @Test("Upright a long idea gets no more than about a sixth of the screen, or a fifth of a small one, except with the largest text")
    func maxHeightOfScreen() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        card.roomHeight = 700
        card.fieldHeight = 60
        card.phoneHeight = 800
        #expect(card.maxHeight(isOnSide: false).map { abs($0 - 136) < 0.01 } == true)
        #expect(card.maxHeightAboveMoods(isOnSide: false).map { abs($0 - 136) < 0.01 } == true)
        card.phoneHeight = 600
        #expect(card.maxHeight(isOnSide: false).map { abs($0 - 120) < 0.01 } == true)
        #expect(card.maxHeight(isOnSide: true) == 622)
        card.hasLargestText = true
        #expect(card.maxHeight(isOnSide: false) == 384)
    }
    
    @Test("On an iPhone on its side an idea may go up to the top bar, with the space around the card")
    func maxHeightOnSide() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        #expect(card.maxHeight(isOnSide: true) == nil)
        card.roomHeight = 304
        card.fieldHeight = 105
        // 10 above the card and 8 below it. A sum in the expectation would be compared as an integer, and never be equal.
        #expect(card.maxHeight(isOnSide: true) == 181)
        
        // A warning and "Not encrypted" take their part of the room.
        card.rowHeights = [.warning: 40, .notices: 24]
        #expect(card.maxHeight(isOnSide: true) == 117)
        card.rowHeights[.warning] = 0
        #expect(card.maxHeight(isOnSide: true) == 157)
        
        card.roomHeight = 101
        #expect(card.maxHeight(isOnSide: true) == 48)
    }
    
    @Test("The rows above the card say how high they are, also when there is none")
    func rowsAboveCard() async throws {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: VStack(spacing: 0) {
            Color.red.frame(height: 40).witlyRowAboveCard(.warning, card)
            EmptyView().witlyRowAboveCard(.notices, card)
        })
        window.isHidden = false
        defer { window.isHidden = true }
        
        try await waitUntil { card.rowHeights[.warning] == 40 }
        #expect(card.rowHeights[.notices, default: 0] == 0)
    }
    
    @Test("The line under the card says how high it is, so that the card gives way to it")
    func noteUnderCard() async throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                      timelineController: TimelineControllerMock(.init()),
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: assistant.styleControls,
                                                      assistant: assistant)
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        viewModel.ideaCard = card
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: WitlyIdeaCardArea(viewModel: viewModel, card: card))
        window.isHidden = false
        defer { window.isHidden = true }
        card.roomHeight = 600
        card.fieldHeight = 60
        
        card.expectIdea()
        card.roundEnded(with: .outOfCredits)
        try await waitUntil { card.rowHeights[.note, default: 0] > 40 }
        let maxHeight = try #require(card.maxHeight(isOnSide: true))
        let noteHeight = try #require(card.rowHeights[.note])
        // 10 above the card and 8 below it.
        let whole = maxHeight + noteHeight + 18
        #expect(abs(whole - 540) < 1, "the two together have the room above the field")
        
        card.clearNote()
        try await waitUntil { card.rowHeights[.note] == 0 }
    }
    
    @Test("With the moods under it a card takes no more room than by itself, upright and on its side")
    func maxHeightAboveMoods() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        #expect(card.maxHeightAboveMoods(isOnSide: false) == nil)
        #expect(card.hasRoomForMoods(isOnSide: false))
        card.roomHeight = 700
        card.fieldHeight = 60
        #expect(card.maxHeightAboveMoods(isOnSide: false) == 328)
        #expect(card.hasRoomForMoods(isOnSide: false))
        card.roomHeight = 304
        #expect(card.maxHeightAboveMoods(isOnSide: true) == 170)
        #expect(card.hasRoomForMoods(isOnSide: true))
    }
    
    @Test("The moods go where one whole line and the row don't both fit, and the line stays whole")
    func noRoomForMoods() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        // A small iPhone with the keyboard open.
        card.roomHeight = 257
        card.fieldHeight = 80
        card.leastHeight = 48
        #expect(card.hasRoomForMoods(isOnSide: false), "48 and 56 are less than 60% of 177")
        // With the largest text.
        card.leastHeight = 83
        #expect(!card.hasRoomForMoods(isOnSide: false))
        let share: CGFloat = 177 * 0.6
        #expect(card.maxHeight(isOnSide: false) == share)
        card.leastHeight = 120
        #expect(card.maxHeight(isOnSide: false) == 120)
    }
    
    @Test("The card needs room for a whole line and what is around it, and only an open keyboard can still make some")
    func room() {
        let composer = ComposerToolbarViewModel.mock()
        let card = WitlyIdeaCard(composer: composer.context)
        #expect(card.hasRoom)
        card.roomHeight = 115
        card.fieldHeight = 60
        #expect(!card.hasRoom)
        #expect(!card.canGetRoom)
        composer.context.composerFocused = true
        #expect(!card.hasRoom)
        #expect(card.canGetRoom)
        // 60, 48 and 18.
        card.roomHeight = 126
        #expect(card.hasRoom)
        card.rowHeights[.notices] = 24
        #expect(!card.hasRoom)
    }
    
    @Test("What there is to say comes before the card, and only the message field before that")
    func note() {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        #expect(card.maxNoteHeight == nil)
        card.roomHeight = 400
        card.fieldHeight = 100
        card.rowHeights = [.note: 100]
        #expect(card.maxHeight(isOnSide: false) == 180, "without a note its last height doesn't count")
        card.expectIdea()
        card.roundEnded(with: .outOfCredits)
        #expect(card.maxHeight(isOnSide: false) == 120)
        #expect(card.maxNoteHeight == 300)
        #expect(card.hasRoom)
        
        card.rowHeights = [.note: 240]
        #expect(card.maxNoteHeight == 300)
        #expect(!card.hasRoom)
        #expect(card.canGetRoom, "a tap takes the note away")
        
        // An iPhone on its side with the keyboard open.
        card.roomHeight = 171
        #expect(!card.hasRoomForNote)
        card.roomHeight = 172
        #expect(card.hasRoomForNote)
    }
    
    @Test("The least height of a note has a line and its button, and on an iPhone on its side its text stops growing")
    func leastNoteHeight() {
        for note in [WitlyIdeaCard.Note.nothing, .failed, .outOfCredits, .moodGone] {
            let upright = WitlyIdeaNote.leastHeight(for: note, dynamicTypeSize: .accessibility5, isOnSide: false)
            let onSide = WitlyIdeaNote.leastHeight(for: note, dynamicTypeSize: .accessibility5, isOnSide: true)
            #expect(onSide < upright)
            #expect(onSide == WitlyIdeaNote.leastHeight(for: note, dynamicTypeSize: .accessibility3, isOnSide: true))
            let usual = WitlyIdeaNote.leastHeight(for: note, dynamicTypeSize: .large, isOnSide: true)
            #expect(usual > (note == .failed || note == .outOfCredits ? 60 : 30))
        }
    }
    
    @Test("The buttons of a note can be tapped on 44 at every text size", arguments: [DynamicTypeSize.xSmall, .large, .accessibility3, .accessibility5])
    func noteButton(textSize: DynamicTypeSize) {
        for title in ["See credits", "Try again"] {
            let controller = UIHostingController(rootView: WitlyTextButton(title: title, isSmall: true) { }.dynamicTypeSize(textSize))
            #expect(controller.sizeThatFits(in: .init(width: 340, height: 1000)).height >= 44)
        }
    }
    
    @Test("The room doesn't grow with a chat that doesn't fit, and its lower end stays in sight",
          arguments: [(50, 315), (400, 315), (50, 110), (300, 110)] as [(CGFloat, CGFloat)])
    func roomOfAChatThatDoesNotFit(content: CGFloat, room: CGFloat) async throws {
        let card = WitlyIdeaCard(composer: ComposerToolbarViewModel.mock().context)
        let field = OSAllocatedUnfairLock<CGRect?>(initialState: nil)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Color.red
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Color.green.frame(height: content)
                    Color.blue.frame(height: 60)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("room")) } action: { frame in field.withLock { $0 = frame } }
                }
            }
            .witlyRoomForCard(card)
            .frame(width: 300, height: room)
            .coordinateSpace(.named("room")))
        window.isHidden = false
        defer { window.isHidden = true }
        
        try await waitUntil { card.roomHeight != nil && field.withLock { $0 } != nil }
        #expect(card.roomHeight == room)
        let end = try #require(field.withLock { $0?.maxY })
        // Places are rounded to pixels.
        #expect(abs(end - room) < 0.5)
    }
    
    @Test("The least height has room for one whole line, whatever the idea is made of", arguments: ["six minutes", "💀"])
    func leastHeight(text: String) {
        #expect(WitlyIdeaCardView.leastHeight(for: text, dynamicTypeSize: .large, emojiSize: 38) >= 48)
        let line = text == "💀" ? UIFont.systemFont(ofSize: 110).lineHeight
            : UIFont.preferredFont(forTextStyle: .body, compatibleWith: .init(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)).lineHeight
        #expect(WitlyIdeaCardView.leastHeight(for: text, dynamicTypeSize: .accessibility5, emojiSize: 110) >= line + 8)
    }
    
    @Test("A note is as high as it needs, and no higher than its room", arguments: [(40, 40), (500, 150)] as [(CGFloat, CGFloat)])
    func noteHeight(needed: CGFloat, shown: CGFloat) {
        let measured = OSAllocatedUnfairLock<CGSize?>(initialState: nil)
        render(WitlyAtMostHigh(maxHeight: 150) {
            ScrollingText(neededHeight: needed, measured: measured) { Color.red }
        }
        .frame(width: 400, height: 600))
        #expect(measured.withLock { $0 } == CGSize(width: 400, height: shown))
    }
    
    @Test("An idea is whole, and a longer one is limited only once", arguments: [(68, 68), (156, 156), (600, 384)] as [(CGFloat, CGFloat)])
    func height(needed: CGFloat, shown: CGFloat) {
        let measured = OSAllocatedUnfairLock<CGSize?>(initialState: nil)
        // As above the message field: a stack that is placed with the height it asked for.
        render(VStack(spacing: 0) {
            VStack(spacing: 0) {
                WitlyIdeaCardLayout(maxHeight: 384) {
                    ScrollingText(neededHeight: needed, measured: measured) { Color.red }
                }
                .padding(.top, 10)
                .padding(.bottom, 8)
            }
            Color.blue.frame(height: 60)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 400))
        let size = measured.withLock { $0 }
        #expect(size == CGSize(width: 344, height: shown))
    }
    
    @Test("\"Draft replaced\" stands above the message field, and takes no room")
    func notice() throws {
        let composer = ComposerToolbarViewModel.mock()
        let assistant = WitlyAssistant.inert()
        let viewModel = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                      timelineController: TimelineControllerMock(.init()),
                                                      apiClient: AGChatAPIClient(session: WitlySession()),
                                                      styleControlsStore: assistant.styleControls,
                                                      assistant: assistant)
        let card = WitlyIdeaCard(composer: composer.context, undoStay: .seconds(3600))
        viewModel.ideaCard = card
        let screen = VStack(spacing: 0) {
            Color.white.frame(height: 200)
            WitlyIdeaCardArea(viewModel: viewModel, card: card)
            Color.white.frame(height: 60)
        }
        .frame(width: 400)
        let before = try #require(render(screen))
        
        composer.context.plainComposerText = .init(string: "My own words")
        card.use("An idea")
        #expect(card.hasReplacedDraft && card.canTakeIdea)
        let after = try #require(render(screen))
        #expect(after.size == before.size)
        #expect(after.size.height == 260)
        #expect(try isWhite(before, rows: 0..<260))
        #expect(try !isWhite(after, rows: 140..<192))
        #expect(try isWhite(after, rows: 200..<260))
    }
    
    // MARK: - Helpers
    
    /// As high as it needs to be, or as high as it may be.
    private struct ScrollingText: Layout {
        let neededHeight: CGFloat
        let measured: OSAllocatedUnfairLock<CGSize?>
        
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            .init(width: proposal.width ?? 1000, height: min(neededHeight, proposal.height ?? neededHeight))
        }
        
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            let size = sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
            measured.withLock { $0 = size }
            subviews.first?.place(at: bounds.origin, proposal: .init(bounds.size))
        }
    }
    
    @discardableResult
    private func render(_ view: some View) -> UIImage? {
        ImageRenderer(content: view).uiImage
    }
    
    /// Looks down the middle.
    private func isWhite(_ image: UIImage, rows: Range<Int>) throws -> Bool {
        let picture = try #require(image.cgImage)
        let column = try #require(picture.cropping(to: CGRect(x: picture.width / 2 - 60, y: rows.lowerBound, width: 120, height: rows.count)))
        var pixels = [UInt8](repeating: 0, count: 120 * rows.count * 4)
        let context = try #require(CGContext(data: &pixels, width: 120, height: rows.count, bitsPerComponent: 8, bytesPerRow: 120 * 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(column, in: CGRect(x: 0, y: 0, width: 120, height: rows.count))
        return pixels.allSatisfy { $0 > 250 }
    }
}

/// The card with the rounds of `WitlyRoomSuggestionsViewModel`.
struct WitlyIdeaCardRoundTests {
    private let composer = ComposerToolbarViewModel.mock()
    private let assistant = WitlyAssistant.inert()
    private let viewModel: WitlyRoomSuggestionsViewModel
    
    init() {
        viewModel = .init(roomID: "!a:b",
                          timelineController: TimelineControllerMock(.init()),
                          apiClient: AGChatAPIClient(session: WitlySession()),
                          styleControlsStore: assistant.styleControls,
                          assistant: assistant)
        viewModel.ideaCard = .init(composer: composer.context)
    }
    
    @Test("Opening a chat shows nothing")
    func openChat() {
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascot == .rest)
        #expect(viewModel.ideaCard?.note == nil)
    }
    
    @Test("The mascot thinks while ideas are made")
    func mascotDuringRound() {
        viewModel.generate(isAutomatic: true)
        #expect(viewModel.fieldMascot == .think)
        #expect(!viewModel.isIdeaShowing)
    }
    
    @Test("Tapping the mascot without an idea asks for one, and shows at once that it is being made")
    func tapMascotWithoutIdea() {
        viewModel.fieldMascotTapped()
        #expect(viewModel.state.phase == .generating)
        #expect(viewModel.isThinkingShowing)
        #expect(!viewModel.isMascotMenuPresented)
        #expect(!viewModel.isPanelPresented)
        viewModel.stop()
    }
    
    @Test("Holding the mascot opens its menu and asks for nothing")
    func holdMascot() {
        viewModel.fieldMascotHeld()
        #expect(viewModel.ideaCard?.isMenuShown == true)
        #expect(!viewModel.isMascotMenuPresented, "only a tap opens that, where the card can't get room")
        #expect(viewModel.fieldMascot == .read)
        #expect(viewModel.fieldMascotLabel(.dub) == "Put Dub away")
        #expect(viewModel.state.phase == .idle)
        
        viewModel.fieldMascotTapped()
        #expect(viewModel.ideaCard?.isMenuShown == false, "a tap closes it, and opens nothing")
        #expect(!viewModel.isMascotMenuPresented)
    }
    
    @Test("Asking for ideas without credits says so, and asks the server for nothing")
    func askWithoutCredits() {
        assistant.credits.requestWasRefused()
        viewModel.showIdeas()
        #expect(viewModel.state.phase == .outOfCredits)
        #expect(viewModel.ideaCard?.note == .outOfCredits)
    }
    
    @Test("The row is off as well when the chat isn't open yet and is only for reading, or was replaced")
    func askWithoutChat() {
        func canTakeIdea(canSend: Bool = true, isReplaced: Bool = false, showsIdeaCard: Bool = true) -> Bool {
            var configuration = JoinedRoomProxyMockConfiguration()
            configuration.powerLevelsConfiguration = .init(canUserSendMessage: canSend)
            configuration.successor = isReplaced ? SuccessorRoom(roomId: "!new:example.com", reason: nil) : nil
            return WitlyIdeaCard.canTakeIdea(in: RoomInfoProxyMock(configuration), showsIdeaCard: showsIdeaCard)
        }
        #expect(canTakeIdea())
        #expect(!canTakeIdea(canSend: false))
        #expect(!canTakeIdea(isReplaced: true))
        #expect(canTakeIdea(canSend: false, showsIdeaCard: false))
    }
    
    /// "Show reply ideas" on the Flirting page opens the chat, and its round starts while the view model is made.
    @Test("A chat that was opened for its reply ideas shows them on the card, or says why there are none")
    func openForIdeas() {
        // The other one's chat is open already and would take the request.
        let assistant = WitlyAssistant.inert()
        assistant.credits.requestWasRefused()
        assistant.showIdeas(in: "!a:b")
        let opened = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                   timelineController: TimelineControllerMock(.init()),
                                                   apiClient: AGChatAPIClient(session: WitlySession()),
                                                   styleControlsStore: assistant.styleControls,
                                                   assistant: assistant,
                                                   ideaCard: .init(composer: composer.context))
        #expect(opened.ideaCard?.note == .outOfCredits)
    }
    
    /// Its messages can be there before its screen, which else says that there is no message field.
    @Test("A chat only for reading that was opened for its reply ideas starts no round", arguments: [true, false])
    func openForIdeasWithoutField(hasField: Bool) {
        let assistant = WitlyAssistant.inert()
        assistant.showIdeas(in: "!a:b")
        let opened = WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                                   timelineController: TimelineControllerMock(.init()),
                                                   apiClient: AGChatAPIClient(session: WitlySession()),
                                                   styleControlsStore: assistant.styleControls,
                                                   assistant: assistant,
                                                   ideaCard: .init(composer: composer.context, hasField: hasField))
        #expect(opened.state.phase == (hasField ? .generating : .idle))
        opened.stop()
    }
    
    @Test("Nothing is asked for where an idea can't go, and the row on the chat's page is off")
    func askWithoutField() {
        #expect(viewModel.ideasAction != nil)
        viewModel.ideaCard?.isFieldShown = false
        #expect(viewModel.ideasAction == nil)
        viewModel.showIdeas()
        #expect(viewModel.state.phase == .idle)
        
        viewModel.ideaCard?.isFieldShown = true
        composer.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID("$own"), type: .default)))
        #expect(viewModel.ideasAction == nil)
        viewModel.showIdeas()
        #expect(viewModel.state.phase == .idle)
        #expect(viewModel.ideaCard?.isOpen == false)
    }
    
    @Test("An idea from the panel offers the same Undo")
    func useIdeaFromPanel() {
        composer.context.plainComposerText = .init(string: "My own words")
        viewModel.insertSuggestion(.init(id: "0", text: "An idea", tone: nil))
        #expect(composer.context.plainComposerText.string == "An idea")
        #expect(viewModel.ideaCard?.hasReplacedDraft == true)
        #expect(viewModel.replacedDraft == nil)
    }
}

// MARK: - How it comes and goes

struct WitlyIdeaCardMovementTests {
    private let composer = ComposerToolbarViewModel.mock()
    /// Its own, as another test may open a real keyboard meanwhile.
    private let notificationCenter = NotificationCenter()
    
    @Test("The card comes a moment after the mascot has its idea")
    func comesAfterWink() async throws {
        let card = makeCard(cardDelay: .seconds(0.3))
        card.open(isNew: true)
        #expect(card.isOpen, "the mascot hops now")
        #expect(!card.isUp)
        try await Task.sleep(for: .seconds(0.1))
        #expect(!card.isUp)
        try await waitUntil { card.isUp }
    }
    
    @Test("The delay is that of the design")
    func delay() {
        #expect(WitlyTokens.Motion.cardDelay == 0.29)
        #expect(WitlyTokens.Motion.cardDelayAfterTap == 0.14)
    }
    
    @Test("After a tap on the mascot it has a wait of its own, also beside a draft and for an idea that waited", arguments: [false, true], [false, true])
    func comesAfterTap(hasDraft: Bool, isWaiting: Bool) async throws {
        let card = makeCard(cardDelay: .seconds(3600), cardDelayAfterTap: .seconds(0.3))
        if hasDraft {
            composer.context.plainComposerText = .init(string: "My own words")
        }
        if isWaiting {
            card.roundStarted(isAsked: false, isForNews: false)
            card.ideaArrived()
        }
        card.mascotTapped { card.openWithRoom() }
        #expect(card.isOpen)
        try await Task.sleep(for: .seconds(0.1))
        #expect(!card.isUp)
        try await waitUntil { card.isUp }
    }
    
    @Test("With Reduce Motion it waits for nothing", arguments: [false, true])
    func reduceMotion(isTapped: Bool) async throws {
        let card = makeCard(cardDelay: .seconds(3600), cardDelayAfterTap: .seconds(3600), reducesMotion: true)
        if isTapped {
            card.mascotTapped { card.openWithRoom() }
        } else {
            card.open(isNew: true)
        }
        try await waitUntil { card.isUp }
    }
    
    @Test("One more idea moves the mascot only if the user asked for it")
    func oneMore() {
        let card = makeCard()
        card.lively.appeared(.dub, in: .init())
        let before = card.lively.show
        card.oneMoreArrived(isForField: true)
        #expect(card.isWaiting)
        #expect(card.lively.show == before)
        
        card.expectIdea()
        card.oneMoreArrived(isForField: true)
        guard case .moving(.ready, _, _) = card.lively.show else {
            Issue.record("the mascot doesn't hop")
            return
        }
    }
    
    @Test("An idea that waited comes at once without a tap on the mascot, as that has hopped already")
    func waitingIdea() async throws {
        let card = makeCard(cardDelay: .seconds(3600))
        card.roundStarted(isAsked: false, isForNews: false)
        card.ideaArrived()
        #expect(card.isWaiting)
        card.open()
        try await waitUntil { card.isUp }
    }
    
    @Test("Beside a draft the mascot doesn't hop, so nothing waits for it")
    func besideDraft() async throws {
        let card = makeCard(cardDelay: .seconds(3600))
        composer.context.plainComposerText = .init(string: "My own words")
        card.open()
        try await waitUntil { card.isUp }
    }
    
    @Test("A card that is closed before it came doesn't come any more")
    func closedBeforeItCame() async throws {
        let card = makeCard(cardDelay: .seconds(0.1))
        card.open()
        card.putAway()
        try await Task.sleep(for: .seconds(0.4))
        #expect(!card.isUp)
    }
    
    @Test("Only a card that the user closes says that it was put away, not one whose idea was chosen")
    func saysPutAway() {
        let card = makeCard()
        var count = 0
        card.onPutAway = { count += 1 }
        card.open()
        card.use("An idea")
        #expect(count == 0)
        card.open()
        card.putAway()
        #expect(count == 1)
    }
    
    @Test("Put away it shrinks, and keeps no room")
    func putAway() async throws {
        let card = try await cardThatIsUp()
        card.putAway()
        #expect(!card.isUp)
        #expect(!card.goesAtOnce)
        #expect(card.keptRoom == nil)
    }
    
    @Test("An idea that is chosen goes at once, and the messages stay until the keyboard is there")
    func chosen() async throws {
        let card = try await cardThatIsUp()
        card.roomHeight = 700
        card.use("An idea")
        #expect(composer.context.plainComposerText.string == "An idea")
        #expect(!card.isUp)
        #expect(card.goesAtOnce)
        #expect(card.keptRoom == .init(height: 180, roomHeight: 700))
        
        // Without the card, and then with the keyboard on its way: what is kept doesn't change, as the layout takes the keyboard from it.
        card.heightBelowChat = 60
        notificationCenter.post(name: UIResponder.keyboardWillShowNotification, object: nil)
        card.roomHeight = 400
        try await Task.sleep(for: .seconds(0.1))
        #expect(card.keptRoom == .init(height: 180, roomHeight: 700))
        notificationCenter.post(name: UIResponder.keyboardDidShowNotification, object: nil)
        try await waitUntil { card.keptRoom == nil }
        
        card.open()
        #expect(!card.goesAtOnce, "the next one shrinks again when it is put away")
    }
    
    /// 170 is less than what is kept, as with a high card or on an iPhone on its side.
    @Test("Nothing is kept any more once the keyboard makes the room lower, however low that is",
          arguments: [(700, 180), (800, 180), (699, 0), (400, 0), (170, 0)] as [(CGFloat, CGFloat)])
    func keyboardTakesRoom(room: CGFloat, height: CGFloat) {
        let kept = WitlyIdeaCard.KeptRoom(height: 180, roomHeight: 700)
        #expect(kept.height(in: room) == height)
        #expect(kept.height(in: 180) == 180, "SwiftUI places it with what it answered")
        #expect(kept.height(in: nil) == 180)
        #expect(kept.height(in: .infinity) == 180)
        #expect(WitlyIdeaCard.KeptRoom(height: 180, roomHeight: nil).height(in: room) == 180)
    }
    
    @Test("Without a keyboard on the screen the messages move by themselves")
    func chosenWithoutKeyboard() async throws {
        let card = try await cardThatIsUp(keyboardWait: .seconds(0.05))
        card.use("An idea")
        #expect(card.keptRoom?.height == 180)
        try await waitUntil { card.keptRoom == nil }
    }
    
    @Test("With the keyboard there already nothing waits for it")
    func chosenWithKeyboardOpen() async throws {
        let card = try await cardThatIsUp()
        composer.context.composerFocused = true
        #expect(card.isFieldFocused)
        card.use("An idea")
        #expect(card.goesAtOnce)
        try await waitUntil { card.keptRoom == nil }
    }
    
    @Test("Words that don't come from the card keep no room")
    func chosenElsewhere() {
        let card = makeCard()
        card.heightBelowChat = 60
        card.use("An idea")
        #expect(card.keptRoom == nil)
        card.undo()
        #expect(card.keptRoom == nil)
    }
    
    /// The chat ends at 320 with the card, and once there is a keyboard, above the field.
    @Test("The messages go straight to their place above the keyboard, and the field stays at the end",
          arguments: [(500, 320), (440, 380), (300, 240), (170, 110)] as [(CGFloat, CGFloat)])
    func keptRoom(room: CGFloat, endOfChat: CGFloat) async throws {
        let card = makeCard(keyboardWait: .seconds(3600))
        let phone = Phone()
        let frames = OSAllocatedUnfairLock<[String: CGRect]>(initialState: [:])
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: PhoneStandIn(phone: phone, card: card, frames: frames))
        window.isHidden = false
        defer { window.isHidden = true }
        
        card.open()
        try await waitUntil { card.heightBelowChat == 180 && card.roomHeight == 500 }
        card.use("An idea")
        try await waitUntil { card.heightBelowChat == 60 }
        phone.room = room
        try await waitUntil { card.roomHeight == room }
        try await Task.sleep(for: .seconds(0.1))
        
        #expect(card.keptRoom != nil)
        let field = try #require(frames.withLock { $0["field"] })
        #expect(abs(field.maxY - room) < 0.5)
        #expect(abs(field.height - 60) < 0.5)
        #expect(try abs(#require(frames.withLock { $0["below"] }).minY - endOfChat) < 0.5)
    }
    
    // MARK: - Helpers
    
    @Observable
    final class Phone {
        /// What the keyboard leaves.
        var room: CGFloat = 500
    }
    
    /// As `RoomScreen` stacks them.
    private struct PhoneStandIn: View {
        let phone: Phone
        let card: WitlyIdeaCard
        let frames: OSAllocatedUnfairLock<[String: CGRect]>
        
        var body: some View {
            Color.red
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 0) {
                        if card.isUp {
                            Color.green.frame(height: 120)
                        }
                        measured("field", Color.blue.frame(height: 60))
                    }
                    .witlyKeepsRoom(card)
                    .background { measured("below", Color.clear) }
                }
                .witlyRoomForCard(card)
                .frame(width: 300, height: phone.room)
                .coordinateSpace(.named("room"))
        }
        
        private func measured(_ name: String, _ view: some View) -> some View {
            view.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("room")) } action: { frame in frames.withLock { $0[name] = frame } }
        }
    }
    
    private func makeCard(cardDelay: Duration = .zero, cardDelayAfterTap: Duration = .zero, reducesMotion: Bool = false,
                          keyboardWait: Duration = .seconds(3600)) -> WitlyIdeaCard {
        .init(composer: composer.context, undoStay: .seconds(3600), cardDelay: cardDelay, cardDelayAfterTap: cardDelayAfterTap,
              reducesMotion: { reducesMotion }, keyboardWait: keyboardWait,
              notificationCenter: notificationCenter)
    }
    
    private func cardThatIsUp(keyboardWait: Duration = .seconds(3600)) async throws -> WitlyIdeaCard {
        let card = makeCard(keyboardWait: keyboardWait)
        card.open()
        try await waitUntil { card.isUp }
        card.heightBelowChat = 180
        return card
    }
}

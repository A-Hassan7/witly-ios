//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
import SwiftUI
import Testing

/// The ideas of a round by mood, without the server. Everything here is invented.
struct WitlyIdeaDeckTests {
    private static let names = ["Dry", "Kind", "Daft", "Punchline", "Gently encouraging", "Straight to the point", "Curious", "A little nervous"]
    
    @Test("A round of any length goes through all its moods and comes back to the first", arguments: [1, 3, 5, 8])
    func anyNumberOfMoods(count: Int) {
        var state = round(count)
        #expect(state.moods.map(\.name) == Array(Self.names.prefix(count)))
        #expect(state.topCard?.id == "0")
        
        var seen: [String?] = []
        for _ in 0..<count {
            seen.append(state.topCard?.id)
            state.step(by: 1)
        }
        #expect(seen == (0..<count).map(String.init))
        #expect(state.topCard?.id == "0")
        
        // There is nothing before the first.
        state.step(by: -1)
        #expect(state.topCard?.id == "0")
        state.step(by: 1)
        state.step(by: -1)
        #expect(state.topCard?.id == "0")
    }
    
    @Test("An older server sends no moods, and its ideas can still be swiped")
    func noMoods() {
        var state = WitlyRoomSuggestionsState(phase: .ready)
        #expect(state.topCard == nil)
        state.step(by: 1)
        #expect(state.topCard == nil)
        
        state.suggestions = ["a", "b"].map { .init(id: $0, text: $0, tone: nil) }
        #expect(state.moods.isEmpty)
        state.step(by: 1)
        #expect(state.topCard?.id == "b")
    }
    
    @Test("The reply that refers back is a second one in the first mood, or shows without one")
    func extraReply() {
        var state = round(3)
        state.suggestions.append(.init(id: "extra", text: "extra", tone: nil, mood: state.moods[0]))
        state.suggestions.append(.init(id: "none", text: "none", tone: nil))
        #expect(state.moods.count == 3)
        #expect(state.cards.map(\.id) == ["0", "extra", "1", "2", "none"])
        
        for _ in 0..<4 {
            state.step(by: 1)
        }
        #expect(state.topCard?.id == "none")
        #expect(state.topCard?.mood == nil)
    }
    
    @Test("A tap on a mood jumps to it, and comes back to the idea the user left there")
    func jump() {
        var state = round(3)
        state.suggestions.append(.init(id: "extra", text: "extra", tone: nil, mood: state.moods[0]))
        state.step(by: 1)
        #expect(state.topCard?.id == "extra")
        
        state.show("m2")
        #expect(state.topCard?.id == "2")
        #expect(state.deck.movesForward)
        state.show("m0")
        #expect(state.topCard?.id == "extra")
        #expect(!state.deck.movesForward)
        
        state.show("nobody has this")
        #expect(state.topCard?.id == "extra")
    }
    
    @Test("The server hears only of ideas in that mood that the user has seen, the oldest first")
    func seenTexts() {
        var state = round(2)
        state.suggestions.append(.init(id: "extra", text: "extra", tone: nil, mood: state.moods[0]))
        state.suggestions.append(.init(id: "none", text: "none", tone: nil))
        #expect(state.seenTexts(in: "m0") == ["Idea 0"])
        #expect(state.seenTexts(in: "m1").isEmpty)
        
        for _ in 0..<4 {
            state.step(by: 1)
        }
        #expect(state.seenTexts(in: "m0") == ["Idea 0", "extra"])
        #expect(state.seenTexts(in: "m1") == ["Idea 1"])
    }
    
    @Test("One more joins its mood and replaces nothing")
    func addOneMore() {
        var state = round(3)
        let more = WitlySuggestion(id: "more", text: "more", tone: nil, mood: state.moods[1])
        let isNew = state.addOneMore(more, comesUp: true)
        #expect(isNew)
        #expect(state.cards.map(\.id) == ["0", "1", "more", "2"])
        #expect(state.topCard?.id == "more")
        let isNewAgain = state.addOneMore(more, comesUp: true)
        #expect(!isNewAgain)
        #expect(state.suggestions.count == 4)
    }
    
    @Test("One more in a mood the user has left waits there")
    func addOneMoreElsewhere() {
        var state = round(3)
        let more = WitlySuggestion(id: "more", text: "more", tone: nil, mood: state.moods[1])
        let isNew = state.addOneMore(more, comesUp: false)
        #expect(isNew)
        #expect(state.topCard?.id == "0")
        state.show("m1")
        #expect(state.topCard?.id == "more")
    }
    
    @Test("A mood that was switched off keeps its idea, and has no more")
    func endedMoods() {
        var state = round(3)
        state.endMoods(except: [state.moods[0]])
        #expect(state.canMakeMore(in: "m0"))
        #expect(!state.canMakeMore(in: "m1"))
        #expect(!state.canMakeMore(in: "m2"))
        #expect(state.moods.count == 3)
    }
    
    @Test("A swipe to the side goes through the ideas, the other way round from right to left",
          arguments: [(CGSize(width: -60, height: 10), false, WitlyIdeaCard.Swipe.next),
                      (CGSize(width: 60, height: 10), false, .previous),
                      (CGSize(width: -60, height: 10), true, .previous),
                      (CGSize(width: 60, height: 10), true, .next),
                      (CGSize(width: 10, height: 60), false, .putAway),
                      (CGSize(width: 20, height: 5), false, nil),
                      (CGSize(width: 60, height: -80), false, nil)] as [(CGSize, Bool, WitlyIdeaCard.Swipe?)])
    func swipe(translation: CGSize, isRightToLeft: Bool, expected: WitlyIdeaCard.Swipe?) {
        #expect(WitlyIdeaCard.swipe(translation, predicted: translation, isRightToLeft: isRightToLeft) == expected)
    }
    
    @Test("A quick flick is enough, but not one that turned back")
    func flick() {
        #expect(WitlyIdeaCard.swipe(.init(width: -20, height: 2), predicted: .init(width: -200, height: 4), isRightToLeft: false) == .next)
        #expect(WitlyIdeaCard.swipe(.init(width: -20, height: 2), predicted: .init(width: 200, height: 4), isRightToLeft: false) == nil)
    }
    
    @Test("The card goes along with the finger, and only gives a little where there is no idea",
          arguments: [(CGSize(width: -100, height: 10), false, true, CGSize(width: -100, height: 0)),
                      (CGSize(width: 100, height: 10), false, true, CGSize(width: 100, height: 0)),
                      (CGSize(width: 90, height: 10), false, false, CGSize(width: 18, height: 0)),
                      (CGSize(width: -90, height: 10), true, false, CGSize(width: -18, height: 0)),
                      (CGSize(width: 90, height: 10), true, false, CGSize(width: 90, height: 0)),
                      (CGSize(width: 10, height: 80), false, false, CGSize(width: 0, height: 80)),
                      (CGSize(width: 10, height: -80), false, true, CGSize.zero)])
    func dragCard(translation: CGSize, isRightToLeft: Bool, hasPrevious: Bool, offset: CGSize) {
        #expect(WitlyIdeaCard.cardOffset(translation, hasNext: true, hasPrevious: hasPrevious, isRightToLeft: isRightToLeft) == offset)
    }
    
    @Test("However far the finger goes, a card with nothing beside it stays close")
    func dragOnlyIdea() {
        for width in [-2000.0, 2000] {
            let offset = WitlyIdeaCard.cardOffset(.init(width: width, height: 0), hasNext: false, hasPrevious: false, isRightToLeft: false)
            #expect(abs(offset.width) > 20 && abs(offset.width) < 30)
        }
    }
    
    // MARK: - The row
    
    @Test("A long name wraps where the row ends, and a short one stays as it is", arguments: [(80, 80), (500, 268)] as [(CGFloat, CGFloat)])
    func longName(needed: CGFloat, shown: CGFloat) {
        let measured = OSAllocatedUnfairLock<CGSize?>(initialState: nil)
        render(WitlyAtMostWide(maxWidth: 268) {
            Stretchy(needed: needed, measured: measured) { Color.red }
        }
        .fixedSize())
        #expect(measured.withLock { $0 }?.width == shown)
    }
    
    // MARK: - Helpers
    
    private func round(_ count: Int) -> WitlyRoomSuggestionsState {
        var state = WitlyRoomSuggestionsState(phase: .ready)
        state.suggestions = Self.names.prefix(count).enumerated().map { index, name in
            .init(id: "\(index)", text: "Idea \(index)", tone: nil, mood: .init(id: "m\(index)", name: name, emoji: "🙂"))
        }
        return state
    }
    
    /// Takes the width it is offered, as something that scrolls does.
    private struct Stretchy: Layout {
        let needed: CGFloat
        let measured: OSAllocatedUnfairLock<CGSize?>
        
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            .init(width: proposal.width ?? needed, height: 20)
        }
        
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            measured.withLock { $0 = bounds.size }
            subviews.first?.place(at: bounds.origin, proposal: .init(bounds.size))
        }
    }
    
    private func render(_ view: some View) {
        _ = ImageRenderer(content: view).uiImage
    }
}

/// A swipe on the card or the moods against Back. That the system asks for all this can only be tried by hand.
struct WitlySwipeBeforeBackTests {
    private let recognizer = Pan()
    private let content = UIViewController()
    private let navigationController: UINavigationController
    
    init() {
        navigationController = UINavigationController(rootViewController: UIViewController())
        navigationController.loadViewIfNeeded()
        // As the navigation controller has them once the page is open.
        navigationController.addChild(content)
        navigationController.view.addSubview(content.view)
        content.view.addGestureRecognizer(recognizer)
    }
    
    @available(iOS 26, *)
    @Test("Back from anywhere waits for the swipe on the card or the moods, and the one from the edge doesn't", arguments: [true, false])
    func back(isExclusive: Bool) throws {
        let coordinator = WitlySwipeBeforeBack.Coordinator(isExclusive: isExclusive)
        let fromAnywhere = try #require(navigationController.interactiveContentPopGestureRecognizer)
        let fromEdge = try #require(navigationController.interactivePopGestureRecognizer)
        #expect(coordinator.gestureRecognizer(recognizer, shouldBeRequiredToFailBy: fromAnywhere))
        #expect(!coordinator.gestureRecognizer(recognizer, shouldRecognizeSimultaneouslyWith: fromAnywhere))
        #expect(!coordinator.gestureRecognizer(recognizer, shouldBeRequiredToFailBy: fromEdge))
    }
    
    @Test("The moods scroll during the swipe, and nothing else happens during one on the card")
    func others() {
        let scrollView = UIScrollView()
        #expect(WitlySwipeBeforeBack.Coordinator(isExclusive: false)
            .gestureRecognizer(recognizer, shouldRecognizeSimultaneouslyWith: scrollView.panGestureRecognizer))
        #expect(!WitlySwipeBeforeBack.Coordinator(isExclusive: true)
            .gestureRecognizer(recognizer, shouldRecognizeSimultaneouslyWith: scrollView.panGestureRecognizer))
    }
    
    @Test("After a swipe over the moods the one under the finger isn't tapped, wherever the finger comes up")
    func swipeIsNoTap() {
        let touch = WitlyMoodTouch()
        let start = Date.now
        #expect(touch.isTap(at: start, isHoldToRead: false), "no finger was here yet")
        touch.began(at: start)
        #expect(touch.isTap(at: start, isHoldToRead: false), "the finger hasn't moved")
        
        touch.swiped(.began)
        touch.swiped(.changed)
        #expect(touch.isSwipe)
        let end = start.addingTimeInterval(60)
        #expect(!touch.isTap(at: end, isHoldToRead: false), "the finger rests, and is still down")
        touch.swiped(.ended)
        touch.ended(at: end)
        #expect(!touch.isTap(at: end, isHoldToRead: false))
        #expect(!touch.isTap(at: end.addingTimeInterval(0.2), isHoldToRead: false))
        #expect(touch.isTap(at: end.addingTimeInterval(1), isHoldToRead: false), "that can't be the finger")
        
        touch.began(at: end)
        #expect(!touch.isSwipe)
        #expect(touch.isTap(at: end, isHoldToRead: false))
    }
    
    @Test("A swipe that something else takes over is no tap while the finger is there, and blocks nothing after it")
    func cancelledSwipeIsNoTap() {
        let touch = WitlyMoodTouch()
        let start = Date.now
        touch.began(at: start)
        touch.swiped(.began)
        touch.swiped(.cancelled)
        let end = start.addingTimeInterval(60)
        #expect(!touch.isTap(at: end, isHoldToRead: false))
        touch.ended(at: end)
        #expect(touch.isTap(at: end.addingTimeInterval(1), isHoldToRead: false))
    }
    
    @Test("Where holding a mood shows it large, a hold is no tap. Elsewhere a slow tap counts",
          arguments: [(0.2, true, true), (0.6, true, false), (0.6, false, true)] as [(TimeInterval, Bool, Bool)])
    func hold(seconds: TimeInterval, isHoldToRead: Bool, isTap: Bool) {
        let touch = WitlyMoodTouch()
        let start = Date.now
        let end = start.addingTimeInterval(seconds)
        touch.began(at: start)
        #expect(touch.isTap(at: end, isHoldToRead: isHoldToRead) == isTap, "the button comes before the end of the touch")
        touch.ended(at: end)
        #expect(touch.isTap(at: end.addingTimeInterval(0.1), isHoldToRead: isHoldToRead) == isTap, "or after it")
        #expect(touch.isTap(at: end.addingTimeInterval(1), isHoldToRead: isHoldToRead))
    }
    
    @Test("The row hears when the last finger is gone")
    func touchEnds() {
        var count = 0
        let recognizer = WitlyPanGestureRecognizer()
        recognizer.onTouchEnd = { count += 1 }
        recognizer.checkTouches([UITouch()])
        #expect(count == 0, "this one has only begun")
        recognizer.checkTouches([])
        #expect(count == 1)
    }
    
    @Test("A finger that comes down begins a new touch")
    func touchBegins() {
        var count = 0
        let coordinator = WitlySwipeBeforeBack.Coordinator(isExclusive: false) { count += 1 }
        #expect(coordinator.gestureRecognizer(recognizer, shouldReceive: UITouch()))
        #expect(count == 1)
    }
    
    @Test("A long idea scrolls up and down, and the card takes a swipe to the side or down from its start",
          arguments: [(CGPoint(x: 200, y: 20), 50, true), (CGPoint(x: -200, y: 20), 0, true), (CGPoint(x: 0, y: 200), 0, true),
                      (CGPoint(x: 0, y: 200), 50, false), (CGPoint(x: 0, y: -200), 0, false)] as [(CGPoint, CGFloat, Bool)])
    func longIdea(velocity: CGPoint, scrolled: CGFloat, isSwipe: Bool) {
        let coordinator = WitlySwipeBeforeBack.Coordinator(isExclusive: true)
        let scrollView = UIScrollView(frame: .init(x: 0, y: 0, width: 100, height: 100))
        scrollView.contentSize = .init(width: 100, height: 500)
        scrollView.contentOffset.y = scrolled
        recognizer.madeUpVelocity = velocity
        #expect(coordinator.gestureRecognizerShouldBegin(recognizer), "nothing scrolls in a short idea")
        
        coordinator.scrollView = scrollView
        #expect(coordinator.gestureRecognizerShouldBegin(recognizer) == isSwipe)
        #expect(coordinator.gestureRecognizer(recognizer, shouldBeRequiredToFailBy: scrollView.panGestureRecognizer))
    }
    
    private final class Pan: UIPanGestureRecognizer {
        var madeUpVelocity = CGPoint.zero
        
        override func velocity(in view: UIView?) -> CGPoint {
            madeUpVelocity
        }
    }
}

/// One more idea in a mood, which costs credits, and the menu of the mascot.
@MainActor @Suite(.serialized)
struct WitlyMoodTests {
    private let composer = ComposerToolbarViewModel.mock()
    private let clock = Clock()
    
    init() {
        MoodURLProtocol.server = .init()
    }
    
    // MARK: - The round
    
    @Test("The ideas of a round come with their moods, and one of a new kind is a line of text")
    func readRound() async throws {
        MoodURLProtocol.server.replies = [Self.card("r1:0", "First", mood: "dry"),
                                          #"{"index":1,"id":"r1:1","format":"text","shape":"hologram","text":"Second","mood":{"id":"brand_new","name":"Brand new","emoji":"🪩"}}"#,
                                          #"{"index":2,"id":"r1:2","format":"text","text":"Third"}"#]
        let viewModel = try await finishedRound()
        #expect(viewModel.state.moods.map(\.id) == ["dry", "brand_new"])
        #expect(viewModel.state.cards.map(\.text) == ["First", "Second", "Third"])
        #expect(viewModel.state.cards.map(\.shape) == [.line, .line, .line])
        #expect(viewModel.isIdeaShowing)
        
        viewModel.stepIdea(by: 1)
        #expect(viewModel.idea?.text == "Second")
    }
    
    @Test("Swiping and going to another mood are free")
    func freeMoves() async throws {
        let viewModel = try await finishedRound()
        viewModel.stepIdea(by: 1)
        viewModel.stepIdea(by: 1)
        viewModel.moodTapped(Self.mood("kind"))
        #expect(viewModel.idea?.mood?.id == "kind")
        try await Task.sleep(for: .milliseconds(100))
        #expect(MoodURLProtocol.server.asked.count == 1)
        #expect(viewModel.moodInProgress == nil)
    }
    
    // MARK: - One more
    
    @Test("A tap on a mood right after the card came up costs nothing, as it was meant for what was there before")
    func cardJustOpened() async throws {
        let viewModel = makeViewModel()
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.moodInProgress == nil)
        
        // Also when the mascot has brought it back.
        clock.now += 1
        viewModel.fieldMascotTapped()
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.moodInProgress == nil)
        
        clock.now += 1
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.moodInProgress == "dry")
        viewModel.stop()
    }
    
    @Test("Where the keyboard leaves no room for a line, the idea waits, and a tap on the mascot puts the keyboard away")
    func noRoomBesideTheKeyboard() async throws {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        composer.context.composerFocused = true
        // An iPhone on its side.
        card.roomHeight = 115
        card.fieldHeight = 60
        viewModel.generate()
        // Asking put the keyboard away, and the user opened it again.
        composer.context.composerFocused = true
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.hasWaitingIdea)
        #expect(viewModel.fieldMascot == .idea)
        
        viewModel.fieldMascotTapped()
        #expect(!composer.context.composerFocused)
        card.roomHeight = 300
        #expect(viewModel.isIdeaShowing)
        #expect(!viewModel.hasWaitingIdea)
        
        // The user goes back to the field with the card open.
        composer.context.composerFocused = true
        card.roomHeight = 115
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascot == .idea)
        composer.context.composerFocused = false
        card.roomHeight = 300
        #expect(viewModel.isIdeaShowing)
        clock.now += 1
        viewModel.cardIsThere()
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.moodInProgress == nil, "the tap was meant for what was there before")
        viewModel.fieldMascotTapped()
        #expect(viewModel.fieldMascot == .rest)
    }
    
    @Test("An idea that had no room goes on waiting when the user types")
    func typingWithoutRoom() async throws {
        let viewModel = makeViewModel()
        composer.context.composerFocused = true
        viewModel.ideaCard?.roomHeight = 115
        viewModel.ideaCard?.fieldHeight = 60
        viewModel.generate()
        // Asking put the keyboard away, and the user opened it again.
        composer.context.composerFocused = true
        try await waitUntil { viewModel.state.phase == .ready }
        
        composer.context.plainComposerText = .init(string: "My own words")
        #expect(viewModel.hasWaitingIdea)
        viewModel.fieldMascotTapped()
        viewModel.ideaCard?.roomHeight = 300
        #expect(viewModel.isIdeaShowing)
        #expect(composer.context.plainComposerText.string == "My own words")
    }
    
    @Test("Where a note leaves no room for the card, the mascot has the idea, and a tap brings it in the note's place")
    func noRoomBesideTheNote() async throws {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        card.roomHeight = 300
        card.fieldHeight = 100
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        
        card.expectIdea()
        card.roundEnded(with: .outOfCredits)
        card.rowHeights[.note] = 170
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascot == .idea)
        #expect(viewModel.fieldMascotLabel(.dub) == "Dub, show reply ideas")
        
        viewModel.fieldMascotTapped()
        #expect(card.note == nil)
        #expect(viewModel.isIdeaShowing)
        #expect(!viewModel.isMascotMenuPresented)
    }
    
    /// A phone of this size, with the keyboard open or not. The room is what the real chat screen measures.
    nonisolated struct Phone: CustomTestStringConvertible {
        let testDescription: String
        let size: CGSize
        /// The height of its clock: 62 on an iPhone 17, 20 on an iPhone SE.
        var clock: CGFloat = 62
        /// Its height, with the bar at the end of the screen.
        let keyboard: CGFloat
        let isOnSide: Bool
        let textSize: UIContentSizeCategory
        /// Whether a card fits by itself, and beside the text about the credits.
        let hasRoom: Bool
        let hasRoomBesideNote: Bool
        
        static let side = CGSize(width: 874, height: 402)
        static let smallest = CGSize(width: 375, height: 667)
        static let all = [Phone(testDescription: "side, keyboard", size: side, keyboard: 230, isOnSide: true, textSize: .large, hasRoom: false, hasRoomBesideNote: false),
                          Phone(testDescription: "side, keyboard, largest text", size: side, keyboard: 230, isOnSide: true,
                                textSize: .accessibilityExtraExtraExtraLarge, hasRoom: false, hasRoomBesideNote: false),
                          Phone(testDescription: "side, largest text", size: side, keyboard: 20, isOnSide: true,
                                textSize: .accessibilityExtraExtraExtraLarge, hasRoom: true, hasRoomBesideNote: false),
                          Phone(testDescription: "smallest, keyboard, largest text", size: smallest, clock: 20, keyboard: 260, isOnSide: false,
                                textSize: .accessibilityExtraExtraExtraLarge, hasRoom: true, hasRoomBesideNote: false),
                          Phone(testDescription: "smallest, keyboard", size: smallest, clock: 20, keyboard: 260, isOnSide: false,
                                textSize: .large, hasRoom: true, hasRoomBesideNote: true)]
    }
    
    @Test("In the real chat the message field stays whole above the keyboard, and the card gives way to it and to a note", arguments: Phone.all)
    func realRoom(phone: Phone) async throws {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        let chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], composer: composer, suggestions: viewModel)
        let screen = try PhoneScreen(chat.screen, size: phone.size, isOnSide: phone.isOnSide, textSize: phone.textSize)
        let window = screen.window
        defer { window.isHidden = true }
        try await screen.setSafeArea(.init(top: phone.clock, left: 0, bottom: phone.keyboard, right: 0))
        
        try await waitUntil { card.roomHeight != nil && card.fieldHeight > 0 && textView(in: window) != nil }
        try await Task.sleep(for: .seconds(1))
        let room = try #require(card.roomHeight)
        #expect(room < phone.size.height - phone.clock - phone.keyboard)
        try checkField(in: window, phone)
        
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        try await Task.sleep(for: .seconds(0.5))
        #expect(card.roomHeight == room, "the room is the same with the card")
        #expect(viewModel.isIdeaShowing == phone.hasRoom, "room \(room), field \(card.fieldHeight), rows \(card.rowHeights), card \(card.leastHeight)")
        #expect(viewModel.fieldMascot == .idea)
        try checkField(in: window, phone)
        
        card.expectIdea()
        card.roundEnded(with: .outOfCredits)
        try await Task.sleep(for: .seconds(0.5))
        #expect(card.roomHeight == room, "the room is the same with a note")
        #expect(viewModel.isIdeaShowing == phone.hasRoomBesideNote, "room \(room), field \(card.fieldHeight), rows \(card.rowHeights)")
        #expect(viewModel.fieldMascot == .idea)
        let rows = card.rowHeights.values.reduce(0, +)
        #expect(rows == 0 || rows + card.fieldHeight <= room + 1, "nothing is higher than the room")
        try checkField(in: window, phone)
        
        guard phone.isOnSide, phone.hasRoom else { return }
        // The keyboard comes and goes, with the note as high as the view makes it.
        let noteHeight = try #require(card.rowHeights[.note])
        try await screen.setSafeArea(.init(top: phone.clock, left: 0, bottom: 230, right: 0))
        try await waitUntil { card.rowHeights[.note] == 0 }
        #expect(!viewModel.isIdeaShowing)
        try await screen.setSafeArea(.init(top: phone.clock, left: 0, bottom: phone.keyboard, right: 0))
        try await waitUntil { card.rowHeights[.note] == noteHeight }
        #expect(viewModel.isIdeaShowing == phone.hasRoomBesideNote)
        #expect(viewModel.fieldMascot == .idea)
        try checkField(in: window, phone)
    }
    
    private func checkField(in window: UIWindow, _ phone: Phone) throws {
        let text = try #require(textView(in: window))
        let frame = text.convert(text.bounds, to: window)
        #expect(frame.maxY <= PhoneScreen.top + phone.size.height - phone.keyboard, "above the keyboard")
        let line = try #require(text.font).lineHeight
        #expect(frame.height >= line - 1, "a whole line")
    }
    
    private func textView(in view: UIView) -> UITextView? {
        // A message is one as well.
        if let text = view as? UITextView, text.isEditable {
            return text
        }
        return view.subviews.lazy.compactMap { textView(in: $0) }.first
    }
    
    @Test("The card comes back when the note beside it goes, and with a draft it waits")
    func theNoteGoes() async throws {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        composer.context.plainComposerText = .init(string: "My draft")
        card.roomHeight = 300
        card.fieldHeight = 100
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        for isTyping in [false, true] {
            card.expectIdea()
            card.roundEnded(with: .failed)
            card.rowHeights[.note] = 170
            #expect(!viewModel.isIdeaShowing)
            #expect(viewModel.fieldMascot == .idea)
            if isTyping {
                composer.context.plainComposerText = .init(string: "My draft and more")
            } else {
                card.clearNote()
            }
            #expect(card.note == nil)
            #expect(viewModel.isIdeaShowing == !isTyping)
            #expect(viewModel.fieldMascot == .idea)
        }
    }
    
    // MARK: - Asking on an iPhone on its side
    
    /// The keyboard is open, and leaves room for the field alone.
    private func onSide(_ viewModel: WitlyRoomSuggestionsViewModel) throws -> WitlyIdeaCard {
        let card = try #require(viewModel.ideaCard)
        card.isOnSide = true
        card.fieldHeight = 60
        openKeyboard(card)
        return card
    }
    
    private func openKeyboard(_ card: WitlyIdeaCard) {
        composer.context.composerFocused = true
        card.roomHeight = 110
    }
    
    /// Every way to ask for an idea.
    enum Ask: CaseIterable {
        case get, refresh, oneMore, hint
    }
    
    @Test("On an iPhone on its side asking for an idea puts the keyboard away, and what was typed stays", arguments: Ask.allCases)
    func askingPutsTheKeyboardAway(ask: Ask) async throws {
        let viewModel = makeViewModel(timelineController: .init(.init(timelineItems: [message("$1", at: .now)])))
        if ask != .get {
            viewModel.generate()
            try await waitUntil { viewModel.state.phase == .ready }
        }
        clock.now += 1
        composer.context.plainComposerText = .init(string: "Give me teh")
        let card = try onSide(viewModel)
        switch ask {
        case .get: viewModel.getIdea()
        case .refresh: viewModel.refreshIdea()
        case .oneMore: viewModel.moodTapped(Self.mood("dry"))
        case .hint: viewModel.generate(customIntent: "that I can't come")
        }
        try await waitUntil { !composer.context.composerFocused }
        card.roomHeight = 315
        // The keyboard corrects the last word as it goes.
        composer.context.plainComposerText = .init(string: "Give me the")
        
        let text = ask == .refresh || ask == .oneMore ? "One more" : "First"
        try await waitUntil { viewModel.isIdeaShowing && viewModel.idea?.text == text }
        #expect(composer.context.plainComposerText.string == "Give me the")
    }
    
    @Test("Upright the keyboard stays when there is room for the idea beside it")
    func askingUprightKeepsTheKeyboard() throws {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        composer.context.composerFocused = true
        card.roomHeight = 400
        card.fieldHeight = 60
        viewModel.generate()
        #expect(composer.context.composerFocused)
    }
    
    @Test("A round that starts by itself leaves the keyboard alone")
    func automaticRoundKeepsTheKeyboard() throws {
        let viewModel = makeViewModel()
        _ = try onSide(viewModel)
        viewModel.generate(isAutomatic: true)
        #expect(composer.context.composerFocused)
    }
    
    @Test("When the user opens the keyboard again before the answer, it stays, and the answer waits for a tap on the mascot", arguments: [false, true])
    func keyboardOpenedAgain(isTyping: Bool) throws {
        let viewModel = makeViewModel()
        let card = try onSide(viewModel)
        card.expectIdea()
        #expect(!composer.context.composerFocused)
        openKeyboard(card)
        if isTyping {
            composer.context.plainComposerText = .init(string: "My own words")
        }
        card.roundEnded(with: .outOfCredits)
        #expect(composer.context.composerFocused)
        #expect(card.hasWaitingNote)
        #expect(card.noteToSay == .outOfCredits)
        #expect(viewModel.fieldMascotLabel(.dub) == "Dub, show reply ideas")
        
        if isTyping {
            composer.context.plainComposerText = .init(string: "My own words, and more")
            #expect(card.hasWaitingNote, "typing doesn't end what the user hasn't seen")
        }
        let draft = composer.context.plainComposerText.string
        viewModel.fieldMascotTapped()
        #expect(!composer.context.composerFocused)
        card.roomHeight = 315
        #expect(card.note == .outOfCredits)
        #expect(card.hasRoomForNote)
        #expect(!card.hasWaitingNote)
        #expect(!viewModel.isMascotMenuPresented)
        #expect(composer.context.plainComposerText.string == draft)
    }
    
    @Test("A tap on the mascot that puts the keyboard away brings the note that was there, with the card where both fit and else before it",
          arguments: [(88, false, true), (88, true, true), (170, false, false), (170, true, false)] as [(CGFloat, Bool, Bool)])
    func noteBeforeCard(noteHeight: CGFloat, isTyping: Bool, fitsBoth: Bool) async throws {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        card.isOnSide = true
        card.fieldHeight = 60
        card.roomHeight = 280
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        card.expectIdea()
        card.roundEnded(with: .outOfCredits)
        card.rowHeights[.note] = noteHeight
        #expect(viewModel.isIdeaShowing == fitsBoth)
        
        openKeyboard(card)
        // The note isn't there, and so has no height.
        card.rowHeights[.note] = 0
        if isTyping {
            composer.context.plainComposerText = .init(string: "My own words")
        }
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascot == .idea)
        
        viewModel.fieldMascotTapped()
        #expect(!composer.context.composerFocused)
        card.roomHeight = 280
        #expect(card.note == .outOfCredits)
        #expect(card.hasRoomForNote)
        #expect(viewModel.isIdeaShowing == fitsBoth, "also before the note is measured again, so that the card doesn't flash up")
        card.rowHeights[.note] = noteHeight
        #expect(viewModel.isIdeaShowing == fitsBoth)
        guard !fitsBoth else { return }
        
        #expect(viewModel.fieldMascot == .idea)
        viewModel.fieldMascotTapped()
        #expect(card.note == nil)
        #expect(viewModel.isIdeaShowing)
        #expect(!viewModel.isMascotMenuPresented)
    }
    
    @Test("Asking that brings no idea follows the same rule: the note, with the idea that waited where both fit",
          arguments: [(88, true), (170, false)] as [(CGFloat, Bool)])
    func noteBeforeCardAfterAsking(noteHeight: CGFloat, fitsBoth: Bool) async throws {
        MoodURLProtocol.server.moreStatus = 402
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        card.isOnSide = true
        card.fieldHeight = 60
        card.roomHeight = 280
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        openKeyboard(card)
        composer.context.plainComposerText = .init(string: "My own words")
        
        viewModel.refreshIdea()
        #expect(!composer.context.composerFocused)
        card.roomHeight = 280
        card.rowHeights[.note] = noteHeight
        try await waitUntil { card.note == .outOfCredits }
        #expect(viewModel.isIdeaShowing == fitsBoth)
        #expect(viewModel.fieldMascot == .idea)
        #expect(composer.context.plainComposerText.string == "My own words")
    }
    
    @Test("An idea waits in the same way when the keyboard is open again")
    func ideaWhileTheKeyboardIsOpenAgain() async throws {
        let viewModel = makeViewModel()
        let card = try onSide(viewModel)
        viewModel.generate()
        #expect(!composer.context.composerFocused)
        openKeyboard(card)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(composer.context.composerFocused)
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascot == .idea)
        viewModel.fieldMascotTapped()
        card.roomHeight = 315
        #expect(viewModel.isIdeaShowing)
    }
    
    @Test("A note that waits goes once the user has sent something, and one that comes later is not shown")
    func answeredWhileTheNoteWaits() throws {
        let card = try onSide(makeViewModel())
        card.expectIdea()
        openKeyboard(card)
        card.roundEnded(with: .failed)
        #expect(card.hasWaitingNote)
        card.userAnswered()
        #expect(card.note == nil)
        #expect(card.noteToSay == nil)
        
        card.expectIdea()
        card.userAnswered()
        card.roundEnded(with: .failed)
        #expect(card.note == nil)
    }
    
    @Test("Where nothing can make room for the card, a tap on the mascot opens the menu")
    func noRoomAtAll() async throws {
        let viewModel = makeViewModel()
        viewModel.ideaCard?.roomHeight = 115
        viewModel.ideaCard?.fieldHeight = 60
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.fieldMascot == .idea)
        #expect(viewModel.fieldMascotLabel(.dub) == "Reply ideas")
        viewModel.fieldMascotTapped()
        #expect(viewModel.isMascotMenuPresented)
    }
    
    @Test("When the keyboard goes, the card comes back by itself only to an empty field. With text in it the mascot has the idea",
          arguments: [("", false, true), ("", true, false), ("My draft", false, false), ("My draft", true, false)] as [(String, Bool, Bool)])
    func keyboardGoes(draft: String, isTyping: Bool, comesBack: Bool) async throws {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        composer.context.plainComposerText = .init(string: draft)
        card.roomHeight = 300
        card.fieldHeight = 60
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing, "the user asked for it, and sees it")
        
        composer.context.composerFocused = true
        card.roomHeight = 115
        #expect(!viewModel.isIdeaShowing)
        if isTyping {
            composer.context.plainComposerText = .init(string: draft + " and more")
        }
        #expect(viewModel.fieldMascot == .idea)
        
        composer.context.composerFocused = false
        card.roomHeight = 300
        #expect(viewModel.isIdeaShowing == comesBack)
        #expect(viewModel.fieldMascot == .idea)
        guard !comesBack else { return }
        
        #expect(viewModel.fieldMascotLabel(.dub) == "Dub, show reply ideas")
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(composer.context.plainComposerText.string == (isTyping ? draft + " and more" : draft))
        // Seen and put away, so it no longer waits.
        viewModel.fieldMascotTapped()
        #expect(viewModel.fieldMascot == .rest)
    }
    
    @Test("Turned upright with the keyboard open, the card doesn't come up by itself over a draft either")
    func turnedUpright() async throws {
        let viewModel = makeViewModel()
        composer.context.plainComposerText = .init(string: "My draft")
        composer.context.composerFocused = true
        viewModel.ideaCard?.roomHeight = 115
        viewModel.ideaCard?.fieldHeight = 60
        viewModel.generate()
        // Asking put the keyboard away, and the user opened it again.
        composer.context.composerFocused = true
        try await waitUntil { viewModel.state.phase == .ready }
        viewModel.ideaCard?.roomHeight = 500
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.hasWaitingIdea)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(composer.context.composerFocused, "there is room for both")
    }
    
    @Test("What was typed stays when the mascot puts the keyboard away, and VoiceOver says that it shows the idea")
    func draftBesideTheKeyboard() async throws {
        let viewModel = makeViewModel()
        composer.context.composerFocused = true
        viewModel.ideaCard?.roomHeight = 115
        viewModel.ideaCard?.fieldHeight = 60
        viewModel.generate()
        // Asking put the keyboard away, and the user opened it again.
        composer.context.composerFocused = true
        try await waitUntil { viewModel.state.phase == .ready }
        let draft = NSAttributedString(string: "Give me teh", attributes: [.link: URL(filePath: "/a")])
        composer.context.plainComposerText = draft
        #expect(viewModel.fieldMascotLabel(.dub) == "Dub, show reply ideas")
        
        viewModel.fieldMascotTapped()
        viewModel.ideaCard?.roomHeight = 300
        viewModel.cardIsThere()
        #expect(composer.context.plainComposerText == draft)
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascotLabel(.dub) == "Put Dub away")
        
        // The keyboard corrects the last word as it goes.
        composer.context.plainComposerText = .init(string: "Give me the")
        #expect(viewModel.isIdeaShowing)
        #expect(composer.context.plainComposerText.string == "Give me the")
        
        // The user types again, with the keyboard of an iPhone held upright.
        viewModel.ideaCard?.roomHeight = 500
        composer.context.composerFocused = true
        composer.context.plainComposerText = .init(string: "Give me the cape")
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascotLabel(.dub) == "Dub, show reply ideas")
    }
    
    @Test("Nothing is asked for in a chat that is only for reading by now, or where Witly was switched off", arguments: [true, false])
    func noOneMore(isOnlyForReading: Bool) async throws {
        let viewModel = try await finishedRound()
        if isOnlyForReading {
            viewModel.ideaCard?.hasField = false
        } else {
            viewModel.assistant.knows.loader.chatsOff.changed(viewModel.roomID, isOff: true)
        }
        viewModel.moodTapped(Self.mood("dry"))
        viewModel.refreshIdea()
        #expect(viewModel.moodInProgress == nil)
        #expect(viewModel.state.phase == .ready)
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("A tap on the chosen mood asks for one more, says what was seen, and adds it to the round")
    func oneMore() async throws {
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.moodInProgress == "dry")
        #expect(viewModel.fieldMascot == .think)
        #expect(viewModel.isIdeaShowing, "the idea stays while the next one is made")
        
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.idea?.text == "One more")
        #expect(viewModel.idea?.mood?.id == "dry")
        #expect(viewModel.state.cards.map(\.text) == ["First", "One more", "Second", "Third"])
        
        let requests = try requests()
        #expect(requests.count == 2)
        #expect(requests[0]["mood"] == nil && requests[0]["shown"] == nil)
        #expect(requests[1]["mood"] as? String == "dry")
        #expect(requests[1]["shown"] as? [String] == ["First"])
        #expect(requests[1]["feature"] as? String == requests[0]["feature"] as? String)
    }
    
    @Test("Two quick taps cost one idea")
    func doubleTap() async throws {
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.moodInProgress == nil }
        // The second of them after a very quick answer.
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.moodInProgress == nil)
        #expect(MoodURLProtocol.server.asked.count == 2)
        
        clock.now += 1
        MoodURLProtocol.server.more = Self.card("r3:0", "Yet another", mood: "dry")
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.idea?.text == "Yet another" }
        #expect(MoodURLProtocol.server.asked.count == 3)
    }
    
    @Test("A double tap on another mood only goes there")
    func doubleTapOnAnotherMood() async throws {
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("kind"))
        viewModel.moodTapped(Self.mood("kind"))
        #expect(viewModel.moodInProgress == nil)
        
        clock.now += 1
        viewModel.moodTapped(Self.mood("kind"))
        #expect(viewModel.moodInProgress == "kind")
        viewModel.stop()
    }
    
    @Test("One more doesn't take the place of the idea in another mood that the user looks at by now")
    func lookElsewhereMeanwhile() async throws {
        MoodURLProtocol.server.moreDelay = 0.3
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        viewModel.moodTapped(Self.mood("daft"))
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.idea?.text == "Third")
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.idea?.text == "One more")
    }
    
    @Test("One more waits when the card was put away meanwhile")
    func putAwayMeanwhile() async throws {
        MoodURLProtocol.server.moreDelay = 0.3
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        viewModel.ideaCard?.putAway()
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.fieldMascot == .idea)
        viewModel.fieldMascotTapped()
        #expect(viewModel.idea?.text == "One more")
    }
    
    @Test("A new round ends the one more that is being made")
    func newRoundMeanwhile() async throws {
        MoodURLProtocol.server.moreDelay = 0.3
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { MoodURLProtocol.server.asked.count == 2 }
        viewModel.generate()
        #expect(viewModel.moodInProgress == nil)
        try await waitUntil { viewModel.state.phase == .ready }
        try await Task.sleep(for: .milliseconds(500))
        #expect(viewModel.state.cards.map(\.text) == ["First", "Second", "Third"])
    }
    
    @Test("A new message ends the one more that is being made, with the round")
    func newMessageMeanwhile() async throws {
        MoodURLProtocol.server.moreDelay = 0.3
        let old = message("old", at: clock.now)
        let timeline = TimelineControllerMock(.init(timelineItems: [old]))
        let viewModel = try await finishedRound(timelineController: timeline)
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { MoodURLProtocol.server.asked.count == 2 }
        
        update(timeline, [old, message("new", at: clock.now.addingTimeInterval(60))])
        #expect(viewModel.moodInProgress == nil)
        #expect(viewModel.state.phase == .idle)
        try await Task.sleep(for: .milliseconds(500))
        #expect(viewModel.state.cards.isEmpty)
        viewModel.stop()
    }
    
    @Test("Leaving the chat ends the one more that is being made")
    func leftMeanwhile() async throws {
        MoodURLProtocol.server.moreDelay = 0.3
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { MoodURLProtocol.server.asked.count == 2 }
        viewModel.stop()
        #expect(viewModel.moodInProgress == nil)
        try await Task.sleep(for: .milliseconds(500))
        #expect(viewModel.state.cards.count == 3)
    }
    
    @Test("One more that was paid for is still offered when the round has ended meanwhile")
    func roundEndedMeanwhile() async throws {
        let end = Date(timeIntervalSince1970: 1_800_000_000)
        clock.now = end.addingTimeInterval(-60)
        MoodURLProtocol.server.replies = [Self.card("r1:0", "First", mood: "dry", expiresAt: end)]
        MoodURLProtocol.server.moreDelay = 0.3
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { MoodURLProtocol.server.asked.count == 2 }
        
        clock.now = end
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        #expect(viewModel.state.cards.isEmpty)
        #expect(!viewModel.isIdeaShowing)
        
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.state.cards.map(\.text) == ["One more"])
        #expect(viewModel.fieldMascot == .idea)
    }
    
    // MARK: - Without one more
    
    @Test("When the mood is gone its idea stays, nothing more can be asked for in it, and the others that are gone are known too")
    func moodGone() async throws {
        MoodURLProtocol.server.moreStatus = 409
        MoodURLProtocol.server.moodsLeft = ["kind"]
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.ideaCard?.note == .moodGone)
        #expect(viewModel.idea?.text == "First")
        #expect(viewModel.isIdeaShowing)
        try await waitUntil { !viewModel.state.canMakeMore(in: "daft") }
        #expect(viewModel.state.canMakeMore(in: "kind"))
        
        clock.now += 1
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.moodInProgress == nil)
        #expect(MoodURLProtocol.server.asked.count == 2)
        
        viewModel.moodTapped(Self.mood("kind"))
        #expect(viewModel.ideaCard?.note == nil)
    }
    
    @Test("The mood can also turn out to be gone while the idea is made")
    func moodGoneInStream() async throws {
        MoodURLProtocol.server.moreEvents = "event: error\ndata: {\"code\":\"mood_gone\",\"message\":\"Gone\"}\n\n"
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.ideaCard?.note == .moodGone)
        #expect(!viewModel.state.canMakeMore(in: "dry"))
    }
    
    @Test("Without credits the ideas stay")
    func outOfCredits() async throws {
        MoodURLProtocol.server.moreStatus = 402
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.ideaCard?.note == .outOfCredits)
        #expect(viewModel.assistant.credits.isUsedUp)
        #expect(viewModel.state.phase == .ready)
        #expect(viewModel.state.cards.count == 3)
    }
    
    @Test("\"Try again\" after one more has failed asks for one more, and not for a round")
    func tryAgain() async throws {
        MoodURLProtocol.server.moreStatus = 500
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.ideaCard?.note == .failed)
        #expect(viewModel.state.cards.count == 3)
        
        MoodURLProtocol.server.moreStatus = 202
        viewModel.tryAgain()
        #expect(viewModel.ideaCard?.note == nil)
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.idea?.text == "One more")
        #expect(viewModel.state.cards.count == 4)
        #expect(MoodURLProtocol.server.asked.count == 3)
    }
    
    // MARK: - A lost connection
    
    @Test("One more that was paid for is read again after a lost connection, and paid again only when the server no longer has it",
          arguments: [(1, 2), (300, 3)] as [(TimeInterval, Int)])
    func lostOneMore(later: TimeInterval, asked: Int) async throws {
        MoodURLProtocol.server.moreLosses = 1
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.ideaCard?.note == .failed)
        #expect(viewModel.state.cards.count == 3)
        #expect(MoodURLProtocol.server.asked.count == 2)
        
        clock.now += later
        viewModel.tryAgain()
        #expect(viewModel.moodInProgress == "dry")
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.idea?.text == "One more")
        #expect(MoodURLProtocol.server.asked.count == asked)
        #expect(MoodURLProtocol.server.read.count { $0 == "more" } == 2)
        
        // The next one is another.
        clock.now += 1
        MoodURLProtocol.server.more = Self.card("r3:0", "Yet another", mood: "dry")
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.idea?.text == "Yet another" }
        #expect(MoodURLProtocol.server.asked.count == asked + 1)
    }
    
    @Test("A round that was paid for is read again after a lost connection, and paid again only when the server no longer has it",
          arguments: [(1, 1), (300, 2)] as [(TimeInterval, Int)])
    func lostRound(later: TimeInterval, asked: Int) async throws {
        MoodURLProtocol.server.repliesLosses = 1
        let viewModel = makeViewModel()
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .failed }
        #expect(viewModel.ideaCard?.note == .failed)
        
        clock.now += later
        viewModel.tryAgain()
        #expect(viewModel.state.phase == .generating)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.cards.map(\.text) == ["First", "Second", "Third"])
        #expect(MoodURLProtocol.server.asked.count == asked)
        #expect(MoodURLProtocol.server.read == ["replies", "replies"])
    }
    
    @Test("When one more fails and then the round it was for, \"Try again\" brings back the whole round")
    func lostRoundAfterOneMore() async throws {
        // The first idea comes, then nothing until the connection breaks.
        MoodURLProtocol.server.repliesLosses = 1
        MoodURLProtocol.server.isLossHeld = true
        MoodURLProtocol.server.moreLosses = 1
        let viewModel = makeViewModel()
        viewModel.generate()
        try await waitUntil { viewModel.idea?.text == "First" }
        clock.now += 1
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.moodInProgress == "dry")
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.ideaCard?.note == .failed)
        #expect(viewModel.state.phase == .generating || viewModel.state.phase == .streaming)
        MoodURLProtocol.server.isLossHeld = false
        try await waitUntil { viewModel.state.phase == .failed }
        
        viewModel.tryAgain()
        #expect(viewModel.state.phase == .generating)
        #expect(viewModel.moodInProgress == nil)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.state.cards.map(\.text) == ["First", "Second", "Third"])
        #expect(MoodURLProtocol.server.asked.count == 2)
    }
    
    @Test("After the user has written themselves a lost round isn't read again, as it is from before that")
    func lostRoundThenOwnMessage() async throws {
        MoodURLProtocol.server.repliesLosses = 1
        let theirs = message("theirs", at: clock.now)
        let timeline = TimelineControllerMock(.init(timelineItems: [theirs]))
        let viewModel = makeViewModel(timelineController: timeline)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .failed }
        
        update(timeline, [theirs, message("mine", at: clock.now.addingTimeInterval(1), isOutgoing: true)])
        viewModel.getIdea()
        #expect(viewModel.state.phase == .generating)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(MoodURLProtocol.server.asked.count == 2)
        viewModel.stop()
    }
    
    @Test("When the server stays silent on the second read too, the next try asks anew. A broken connection never leads to that",
          arguments: [(.timedOut, 2), (.networkConnectionLost, 1)] as [(URLError.Code, Int)])
    func silentRound(loss: URLError.Code, asked: Int) async throws {
        MoodURLProtocol.server.loss = loss
        MoodURLProtocol.server.repliesLosses = 2
        let viewModel = makeViewModel()
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .failed }
        viewModel.tryAgain()
        #expect(viewModel.state.phase == .generating)
        try await waitUntil { viewModel.state.phase == .failed }
        #expect(MoodURLProtocol.server.asked.count == 1)
        
        viewModel.tryAgain()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(MoodURLProtocol.server.asked.count == asked)
    }
    
    @Test("The same for one more", arguments: [(.timedOut, 3), (.networkConnectionLost, 2)] as [(URLError.Code, Int)])
    func silentOneMore(loss: URLError.Code, asked: Int) async throws {
        MoodURLProtocol.server.loss = loss
        MoodURLProtocol.server.moreLosses = 2
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.moodInProgress == nil }
        viewModel.tryAgain()
        #expect(viewModel.moodInProgress == "dry")
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.ideaCard?.note == .failed)
        #expect(MoodURLProtocol.server.asked.count == 2)
        
        viewModel.tryAgain()
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.idea?.text == "One more")
        #expect(MoodURLProtocol.server.asked.count == asked)
    }
    
    @Test("A round whose connection closes without a last word has failed, or is done with the ideas that came", arguments: [false, true])
    func closedWithoutAWord(hasIdea: Bool) async throws {
        MoodURLProtocol.server.repliesEvents = hasIdea ? "event: suggestion\ndata: \(Self.card("r1:0", "First", mood: "dry"))\n\n" : ""
        let viewModel = makeViewModel()
        viewModel.generate()
        try await waitUntil { ![.generating, .streaming].contains(viewModel.state.phase) }
        #expect(viewModel.state.phase == (hasIdea ? .ready : .failed))
        #expect(viewModel.isIdeaShowing == hasIdea)
        #expect(viewModel.ideaCard?.note == (hasIdea ? nil : .failed))
    }
    
    // MARK: - The menu
    
    @Test("The menu refreshes the idea in its mood, and only once")
    func menuRefresh() async throws {
        let viewModel = try await finishedRound()
        viewModel.openMascotMenu()
        #expect(viewModel.isMascotMenuPresented)
        viewModel.choose(.row(.idea))
        viewModel.choose(.hint("Second tap"))
        #expect(!viewModel.isMascotMenuPresented)
        #expect(viewModel.moodInProgress == nil, "nothing happens before the menu is gone")
        
        viewModel.mascotMenuClosed()
        #expect(viewModel.moodInProgress == "dry")
        viewModel.mascotMenuClosed()
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(MoodURLProtocol.server.asked.count == 2)
        #expect(viewModel.idea?.text == "One more")
    }
    
    @Test("An idea that came while the menu was up is the one to show, and costs nothing more", arguments: [false, true])
    func menuNewIdeaMeanwhile(hadIdea: Bool) async throws {
        let viewModel = hadIdea ? try await finishedRound() : makeViewModel()
        MoodURLProtocol.server.replies = [Self.card("r2:0", "Newer", mood: "dry")]
        viewModel.openMascotMenu()
        viewModel.choose(.row(.idea))
        viewModel.generate(isAutomatic: true)
        try await waitUntil { viewModel.state.phase == .ready }
        let asked = MoodURLProtocol.server.asked.count
        
        viewModel.mascotMenuClosed()
        #expect(viewModel.moodInProgress == nil)
        #expect(viewModel.state.phase == .ready)
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.idea?.text == "Newer")
        #expect(MoodURLProtocol.server.asked.count == asked)
    }
    
    @Test("A choice is dropped when the chat is left, or something else is opened, before the menu is gone", arguments: [true, false])
    func menuLeft(isStopped: Bool) {
        let viewModel = makeViewModel()
        viewModel.openMascotMenu()
        viewModel.choose(.row(.idea))
        if isStopped {
            viewModel.stop()
        } else {
            viewModel.assistant.actions.send(.showCredits)
        }
        viewModel.mascotMenuClosed()
        #expect(viewModel.state.phase == .idle)
    }
    
    @Test("\"Get an idea\" says that there is nothing to go by in a chat without messages, and doesn't wait for one")
    func menuNoMessages() {
        let viewModel = makeViewModel(timelineController: TimelineControllerMock(.init(timelineItems: [])))
        viewModel.openMascotMenu()
        viewModel.choose(.row(.idea))
        viewModel.mascotMenuClosed()
        #expect(viewModel.ideaCard?.note == .nothing)
        #expect(viewModel.state.phase == .idle)
    }
    
    @Test("Refreshing an idea without a mood, or in one that is gone, gets one in another mood and keeps the ideas", arguments: [false, true])
    func menuRefreshElsewhere(isGone: Bool) async throws {
        if isGone {
            MoodURLProtocol.server.moreStatus = 409
            MoodURLProtocol.server.moodsLeft = ["kind"]
        } else {
            MoodURLProtocol.server.replies = [#"{"index":0,"id":"r1:0","format":"text","text":"First"}"#, Self.card("r1:1", "Second", mood: "kind")]
        }
        let viewModel = try await finishedRound()
        if isGone {
            viewModel.moodTapped(Self.mood("dry"))
            try await waitUntil { !viewModel.state.canMakeMore(in: "daft") }
            MoodURLProtocol.server.moreStatus = 202
        } else {
            viewModel.stepIdea(by: 1)
        }
        #expect(viewModel.idea?.text == "First")
        let count = viewModel.state.cards.count
        
        viewModel.openMascotMenu()
        viewModel.choose(.row(.idea))
        viewModel.mascotMenuClosed()
        #expect(viewModel.moodInProgress == "kind")
        #expect(viewModel.idea?.text == "Second", "in sight while the new one is made")
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.idea?.text == "One more")
        #expect(viewModel.idea?.mood?.id == "kind")
        #expect(viewModel.state.cards.count == count + 1)
        #expect(try requests().last?["mood"] as? String == "kind")
    }
    
    @Test("Closing the menu without a choice asks for nothing")
    func menuClosed() {
        let viewModel = makeViewModel()
        viewModel.openMascotMenu()
        viewModel.isMascotMenuPresented = false
        viewModel.mascotMenuClosed()
        #expect(viewModel.state.phase == .idle)
    }
    
    @Test("Without an idea the menu gets a round, and so does an idea in a round without moods")
    func menuGet() async throws {
        MoodURLProtocol.server.replies = [#"{"index":0,"id":"r1:0","format":"text","text":"Only one"}"#]
        let viewModel = makeViewModel()
        for round in 1...2 {
            viewModel.openMascotMenu()
            viewModel.choose(.row(.idea))
            viewModel.mascotMenuClosed()
            #expect(viewModel.state.phase == .generating)
            #expect(viewModel.moodInProgress == nil)
            try await waitUntil { viewModel.state.phase == .ready }
            #expect(MoodURLProtocol.server.asked.count == round)
        }
    }
    
    @Test("A hint makes a new round that says it, and so does one more after that")
    func menuHint() async throws {
        let viewModel = try await finishedRound()
        viewModel.openMascotMenu()
        viewModel.choose(.hint("Tell him yes"))
        viewModel.mascotMenuClosed()
        #expect(viewModel.state.phase == .generating)
        try await waitUntil { viewModel.state.phase == .ready }
        
        let request = try #require(requests().last)
        #expect((request["variables"] as? [String: Any])?["draft_text"] as? String == "Tell him yes")
        #expect(request["mood"] == nil)
        
        clock.now += 1
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.moodInProgress == nil }
        let oneMore = try #require(requests().last)
        #expect((oneMore["variables"] as? [String: Any])?["draft_text"] as? String == "Tell him yes")
        #expect(oneMore["mood"] as? String == "dry")
    }
    
    @Test("The other rows of the menu open their pages and cost nothing")
    func menuPages() {
        let viewModel = makeViewModel()
        var opened: [WitlyChatMenuItem] = []
        viewModel.onMenuItem = { opened.append($0) }
        for row in [WitlyMascotMenuRow.chat, .ask] {
            viewModel.openMascotMenu()
            viewModel.choose(.row(row))
            viewModel.mascotMenuClosed()
        }
        #expect(opened == [.witly, .ask])
        #expect(viewModel.state.phase == .idle)
    }
    
    // MARK: - Helpers
    
    private final class Clock {
        var now = Date.now
        /// Once this is true, the server no longer has what it was asked for before.
        var isTooLate: (() -> Bool)?
        
        func read() -> Date {
            if isTooLate?() == true {
                isTooLate = nil
                now += 300
            }
            return now
        }
    }
    
    private static func mood(_ id: String) -> WitlyMood {
        .init(id: id, name: id.capitalized, emoji: "🙂")
    }
    
    private static func card(_ id: String, _ text: String, mood: String, expiresAt: Date? = nil) -> String {
        let end = expiresAt.map { #""expires_at":"\#($0.formatted(.iso8601))","# } ?? ""
        return #"{"index":0,"id":"\#(id)","format":"text","shape":"line",\#(end)"text":"\#(text)","#
            + #""mood":{"id":"\#(mood)","name":"\#(mood.capitalized)","emoji":"🙂"}}"#
    }
    
    private func message(_ id: String, at date: Date, isOutgoing: Bool = false) -> TextRoomTimelineItem {
        .init(id: .event(uniqueID: .init(id), eventOrTransactionID: .eventID(id)), timestamp: date, isOutgoing: isOutgoing,
              isEditable: false, canBeRepliedTo: true, sender: .init(id: isOutgoing ? "@me:b" : "@sam:b"), content: .init(body: id))
    }
    
    private func update(_ timeline: TimelineControllerMock, _ items: [RoomTimelineItemProtocol]) {
        timeline.timelineItems = items
        timeline.callbacks.send(.updatedTimelineItems(timelineItems: items, isSwitchingTimelines: false))
    }
    
    /// What `POST /suggestions` was sent.
    private func requests() throws -> [[String: Any]] {
        try MoodURLProtocol.server.asked.compactMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }
    
    /// The card has been there for a second, so a tap on a mood counts.
    private func finishedRound(timelineController: TimelineControllerMock = .init(.init()), assistant: WitlyAssistant? = nil,
                               lowCreditsStay: Duration = WitlyTokens.Stay.messageWithUndo) async throws -> WitlyRoomSuggestionsViewModel {
        let viewModel = makeViewModel(timelineController: timelineController, assistant: assistant, lowCreditsStay: lowCreditsStay)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        clock.now += 1
        return viewModel
    }
    
    private func makeViewModel(timelineController: TimelineControllerMock = .init(.init()), assistant: WitlyAssistant? = nil,
                               lowCreditsStay: Duration = WitlyTokens.Stay.messageWithUndo,
                               keyboardWait: Duration = .seconds(0.7)) -> WitlyRoomSuggestionsViewModel {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MoodURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        return WitlyRoomSuggestionsViewModel(roomID: "!a:b",
                                             timelineController: timelineController,
                                             apiClient: AGChatAPIClient(session: session, urlSession: urlSession),
                                             streamClient: .init(urlSession: urlSession),
                                             styleControlsStore: WitlyStyleControlsStore(),
                                             assistant: assistant ?? .inert(),
                                             ideaCard: .init(composer: composer.context, lowCreditsStay: lowCreditsStay, keyboardWait: keyboardWait),
                                             now: { [clock] in clock.read() })
    }
}

// MARK: - AI credits

extension WitlyMoodTests {
    /// What the server says is left.
    private final class Balance {
        /// Nil if it can't be counted.
        var remaining: Int?
        private(set) var loads = 0
        
        init(_ remaining: Int?) {
            self.remaining = remaining
        }
        
        var assistant: WitlyAssistant {
            .inert { [self] in
                loads += 1
                return .init(tokensRemaining: remaining, tokensAllocated: remaining == nil ? nil : 2_000_000, lastResetAt: nil, resetPeriod: "month")
            }
        }
    }
    
    /// The card's place on the screen, at the usual text size.
    private func showArea(of viewModel: WitlyRoomSuggestionsViewModel, _ card: WitlyIdeaCard) throws -> UIWindow {
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.rootViewController = UIHostingController(rootView: WitlyIdeaCardArea(viewModel: viewModel, card: card)
            .environment(\.dynamicTypeSize, .large))
        window.isHidden = false
        return window
    }
    
    /// One more idea, until its credits are counted.
    private func oneMore(_ number: Int, in viewModel: WitlyRoomSuggestionsViewModel, _ balance: Balance) async throws {
        clock.now += 1
        MoodURLProtocol.server.more = Self.card("more:\(number)", "More \(number)", mood: "dry")
        let loads = balance.loads
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.idea?.text == "More \(number)" && balance.loads == loads + 1 }
        try await Task.sleep(for: .milliseconds(50))
    }
    
    @Test("With plenty of credits, or a balance that nobody knows, no idea says anything about them", arguments: [nil, 20000, 1_900_000] as [Int?])
    func plentyOfCredits(remaining: Int?) async throws {
        let balance = Balance(remaining)
        let viewModel = try await finishedRound(assistant: balance.assistant)
        try await waitUntil { balance.loads == 1 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false)
        
        try await oneMore(1, in: viewModel, balance)
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false)
        #expect(balance.loads == 2, "once for each thing that used some")
    }
    
    @Test("It says once that they run low, then once a day at most, and again when they run low after a refill")
    func creditsRunLow() async throws {
        let balance = Balance(25000)
        let viewModel = try await finishedRound(assistant: balance.assistant)
        try await waitUntil { balance.loads == 1 }
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false)
        
        balance.remaining = 19999
        try await oneMore(1, in: viewModel, balance)
        #expect(viewModel.ideaCard?.saysCreditsAreLow == true)
        viewModel.openCredits()
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false, "the user went to see them")
        
        balance.remaining = 15000
        try await oneMore(2, in: viewModel, balance)
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false, "not on every idea")
        clock.now += 23 * 60 * 60
        try await oneMore(3, in: viewModel, balance)
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false)
        clock.now += 60 * 60
        try await oneMore(4, in: viewModel, balance)
        #expect(viewModel.ideaCard?.saysCreditsAreLow == true, "the next day")
        viewModel.ideaCard?.putLowCreditsAway()
        
        balance.remaining = 2_000_000
        try await oneMore(5, in: viewModel, balance)
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false)
        balance.remaining = 10000
        try await oneMore(6, in: viewModel, balance)
        #expect(viewModel.ideaCard?.saysCreditsAreLow == true)
    }
    
    @Test("A round of the first ideas says it as well, for a moment")
    func roundRunsLow() async throws {
        let viewModel = try await finishedRound(assistant: Balance(12000).assistant, lowCreditsStay: .milliseconds(300))
        try await waitUntil { viewModel.ideaCard?.saysCreditsAreLow == true }
        try await waitUntil { viewModel.ideaCard?.saysCreditsAreLow == false }
    }
    
    @Test("Under a sheet it isn't said, and the next idea can still say it")
    func lowUnderASheet() async throws {
        let balance = Balance(12000)
        let assistant = balance.assistant
        assistant.isPanelPresented = true
        let viewModel = try await finishedRound(assistant: assistant)
        try await waitUntil { balance.loads == 1 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false)
        
        assistant.isPanelPresented = false
        try await oneMore(1, in: viewModel, balance)
        #expect(viewModel.ideaCard?.saysCreditsAreLow == true)
    }
    
    @Test("While no card is up it isn't said, and once a tap brings the card it is")
    func lowWithoutACard() async throws {
        let balance = Balance(12000)
        let viewModel = makeViewModel(assistant: balance.assistant)
        let card = try #require(viewModel.ideaCard)
        card.isChatAtBottom = false
        viewModel.generate(isAutomatic: true)
        try await waitUntil { viewModel.state.phase == .ready && balance.loads == 1 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(!viewModel.isIdeaShowing)
        #expect(!card.saysCreditsAreLow)
        
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        viewModel.cardIsThere()
        #expect(card.saysCreditsAreLow)
    }
    
    @Test("Without room for it when the credits are counted it isn't lost: it comes once there is room")
    func lowOnceThereIsRoom() async throws {
        let balance = Balance(12000)
        let viewModel = makeViewModel(assistant: balance.assistant)
        let card = try #require(viewModel.ideaCard)
        // Enough for the card, which needs about 66, but not for the line above it too.
        card.fieldHeight = 60
        card.roomHeight = 160
        let window = try showArea(of: viewModel, card)
        defer { window.isHidden = true }
        
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && balance.loads == 1 && viewModel.isCardUp }
        try await Task.sleep(for: .milliseconds(300))
        #expect(viewModel.isIdeaShowing)
        #expect(!card.saysCreditsAreLow)
        
        card.roomHeight = 700
        try await waitUntil { card.saysCreditsAreLow }
        #expect(card.isLowCreditsLineThere)
        #expect(balance.loads == 1)
        
        // Still once a day at most.
        card.putLowCreditsAway()
        card.roomHeight = 160
        try await Task.sleep(for: .milliseconds(100))
        card.roomHeight = 700
        try await Task.sleep(for: .milliseconds(100))
        #expect(!card.saysCreditsAreLow)
    }
    
    @Test("A balance that falls without a reply says nothing, whatever the room does, and the next reply still can")
    func lowWithoutAReply() async throws {
        let balance = Balance(2_000_000)
        let viewModel = makeViewModel(assistant: balance.assistant)
        let card = try #require(viewModel.ideaCard)
        card.fieldHeight = 60
        // Not enough for the card, so the idea waits.
        card.roomHeight = 100
        let window = try showArea(of: viewModel, card)
        defer { window.isHidden = true }
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && balance.loads == 1 && card.isUp && card.isWaiting }
        #expect(!viewModel.isCardUp)
        
        // A card that comes says it for any low balance. It no longer waits once it has had its turn, and only then may the balance fall.
        card.roomHeight = 700
        try await waitUntil { viewModel.isCardUp && !card.isWaiting }
        #expect(!card.saysCreditsAreLow)
        
        // As after a question to Ask Witly, or when a picture is ready.
        balance.remaining = 12000
        await viewModel.assistant.credits.refresh()
        #expect(viewModel.assistant.credits.isNearlyUsedUp)
        for height in [CGFloat(700), 160, 700] {
            card.roomHeight = height
            try await Task.sleep(for: .milliseconds(100))
            #expect(!card.saysCreditsAreLow)
        }
        
        try await oneMore(1, in: viewModel, balance)
        #expect(card.saysCreditsAreLow)
    }
    
    @Test("Room that comes while the chat is covered doesn't use it up, and the next reply can still say it", arguments: [true, false])
    func lowWhileCovered(isBySheet: Bool) async throws {
        let balance = Balance(12000)
        let viewModel = makeViewModel(assistant: balance.assistant)
        let card = try #require(viewModel.ideaCard)
        card.fieldHeight = 60
        card.roomHeight = 160
        let window = try showArea(of: viewModel, card)
        defer { window.isHidden = true }
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && balance.loads == 1 && viewModel.isCardUp }
        try await Task.sleep(for: .milliseconds(100))
        
        if isBySheet {
            card.lively.isCovered = { true }
        } else {
            card.appeared(area: "another")
            card.disappeared(area: "another")
        }
        card.roomHeight = 700
        try await Task.sleep(for: .milliseconds(100))
        #expect(!card.saysCreditsAreLow)
        
        card.lively.isCovered = { false }
        card.appeared(area: "another")
        try await oneMore(1, in: viewModel, balance)
        #expect(card.saysCreditsAreLow)
    }
    
    @Test("Room that comes under another page is used on the way back")
    func lowAfterAnotherPage() async throws {
        let balance = Balance(12000)
        let viewModel = makeViewModel(assistant: balance.assistant)
        let card = try #require(viewModel.ideaCard)
        card.fieldHeight = 60
        card.roomHeight = 160
        let window = try showArea(of: viewModel, card)
        defer { window.isHidden = true }
        let chat = try #require(window.rootViewController)
        window.rootViewController = nil
        let pages = UINavigationController(rootViewController: chat)
        window.rootViewController = pages
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && balance.loads == 1 && viewModel.isCardUp && !card.isPageGone }
        try await Task.sleep(for: .milliseconds(100))
        
        pages.pushViewController(UIViewController(), animated: false)
        try await waitUntil { card.isPageGone }
        card.roomHeight = 700
        try await Task.sleep(for: .milliseconds(100))
        #expect(!card.saysCreditsAreLow)
        
        pages.popViewController(animated: false)
        try await waitUntil { card.saysCreditsAreLow }
    }
    
    @Test("A chat that is built anew is there, also when its new view appears before the old one has gone")
    func newViewBeforeTheOldOneHasGone() {
        let card = WitlyIdeaCard(composer: composer.context)
        #expect(!card.isChatCovered)
        card.appeared(area: "narrow")
        card.appeared(area: "wide")
        card.disappeared(area: "narrow")
        #expect(!card.isChatCovered)
        card.disappeared(area: "wide")
        #expect(card.isChatCovered)
        
        // The other order.
        card.appeared(area: "narrow")
        card.disappeared(area: "narrow")
        card.appeared(area: "wide")
        #expect(!card.isChatCovered)
    }
    
    @Test("The line about low credits takes its height from the card's room, and stays away where the card or the row would have to go")
    func roomForLowCredits() async throws {
        let viewModel = try await finishedRound()
        let card = try #require(viewModel.ideaCard)
        card.leastHeight = 48
        card.fieldHeight = 60
        card.lowCreditsHeight = 66
        card.roomHeight = 460
        #expect(card.maxHeight(isOnSide: false) == 240)
        card.sayCreditsAreLow()
        #expect(card.isLowCreditsLineThere)
        #expect(try abs(#require(card.maxHeight(isOnSide: false)) - 200.4) < 0.01)
        
        // The card and its row need 104, which is 60% of 173.4.
        card.roomHeight = 60 + 66 + 174
        #expect(card.isLowCreditsLineThere)
        #expect(card.hasRoomForMoods(isOnSide: false))
        card.roomHeight = 60 + 66 + 173
        #expect(!card.isLowCreditsLineThere)
        #expect(card.hasRoomForMoods(isOnSide: false))
        // The row isn't there anyway, so only the card counts.
        card.roomHeight = 60 + 66 + 66
        #expect(!card.hasRoomForMoods(isOnSide: false))
        #expect(card.isLowCreditsLineThere)
        card.roomHeight = 60 + 66 + 65
        #expect(!card.isLowCreditsLineThere)
        #expect(viewModel.isIdeaShowing)
        
        card.roomHeight = 460
        card.expectIdea()
        card.roundEnded(with: .failed)
        #expect(!card.isLowCreditsLineThere, "what there is to say to a tap comes first")
    }
    
    @Test("VoiceOver says the name of the chosen mascot", arguments: [(.dub, "Dub"), (.bloom, "Bloom"), (.kit, "Kit"), (.mochi, "Mochi")] as [(WitlyMascot, String)])
    func nameOfTheMascot(mascot: WitlyMascot, name: String) async throws {
        let viewModel = try await finishedRound()
        #expect(viewModel.fieldMascotLabel(mascot) == "Put \(name) away")
        viewModel.fieldMascotTapped()
        #expect(viewModel.fieldMascotLabel(mascot) == "\(name), show reply ideas")
    }
    
    @Test("The balance is asked for only once the round has ended, as the server takes the credits just before that")
    func balanceAfterTheRound() async throws {
        MoodURLProtocol.server.repliesLosses = 1
        MoodURLProtocol.server.isLossHeld = true
        let balance = Balance(12000)
        let viewModel = makeViewModel(assistant: balance.assistant)
        viewModel.generate()
        try await waitUntil { !viewModel.state.suggestions.isEmpty }
        try await Task.sleep(for: .milliseconds(50))
        #expect(balance.loads == 0)
        MoodURLProtocol.server.isLossHeld = false
        try await waitUntil { viewModel.state.phase != .generating }
    }
    
    @Test("Used up: the server isn't asked, the ideas stay, and once there are more the next tap makes one")
    func usedUp() async throws {
        let balance = Balance(5000)
        let assistant = balance.assistant
        let viewModel = try await finishedRound(assistant: assistant)
        try await waitUntil { viewModel.ideaCard?.saysCreditsAreLow == true }
        balance.remaining = 0
        await assistant.credits.refresh()
        
        viewModel.moodTapped(Self.mood("dry"))
        #expect(viewModel.ideaCard?.note == .outOfCredits)
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false)
        #expect(viewModel.moodInProgress == nil)
        try await waitUntil { balance.loads == 3 }
        viewModel.generate()
        #expect(viewModel.ideaCard?.note == .outOfCredits)
        #expect(viewModel.state.phase == .ready)
        #expect(viewModel.state.cards.count == 3)
        try await waitUntil { balance.loads == 4 }
        #expect(MoodURLProtocol.server.asked.count == 1)
        
        // The other ideas of the round are free, which doesn't bring the credits back.
        viewModel.moodTapped(Self.mood("kind"))
        #expect(viewModel.idea?.text == "Second")
        #expect(viewModel.ideaCard?.note == .outOfCredits)
        viewModel.stepIdea(by: -1)
        #expect(viewModel.idea?.text == "First")
        #expect(viewModel.ideaCard?.note == .outOfCredits)
        
        balance.remaining = 2_000_000
        clock.now += 1
        viewModel.moodTapped(Self.mood("dry"))
        try await waitUntil { viewModel.ideaCard?.note == nil }
        #expect(MoodURLProtocol.server.asked.count == 1)
        try await oneMore(1, in: viewModel, balance)
        #expect(MoodURLProtocol.server.asked.count == 2)
    }
    
    @Test("The menu of the mascot says that there are no credits where it says else that an idea uses some")
    func menuWithoutCredits() {
        #expect(WitlyMascotMenuRow.idea.subtitle(hasNoCredits: true) == "Out of AI credits")
        #expect(WitlyMascotMenuRow.idea.subtitle(hasNoCredits: false) == "Uses AI credits")
        #expect(WitlyMascotMenuRow.ask.subtitle(hasNoCredits: true) == nil)
    }
    
    @Test("A round that nobody asked for waits without a word until there are credits")
    func automaticRoundWhileUsedUp() async throws {
        let balance = Balance(0)
        let assistant = balance.assistant
        await assistant.credits.refresh()
        let viewModel = makeViewModel(assistant: assistant)
        viewModel.generate(isAutomatic: true)
        try await waitUntil { balance.loads == 2 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(viewModel.ideaCard?.note == nil)
        #expect(MoodURLProtocol.server.asked.isEmpty)
        
        balance.remaining = 2_000_000
        viewModel.generate(isAutomatic: true)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("A refusal takes the notice away, for a round and for one more", arguments: [true, false])
    func refusalTakesTheNoticeAway(isRound: Bool) async throws {
        let viewModel = isRound ? makeViewModel() : try await finishedRound()
        viewModel.ideaCard?.sayCreditsAreLow()
        if isRound {
            MoodURLProtocol.server.repliesEvents = "event: error\ndata: {\"code\":\"credit_exceeded\",\"message\":\"Token budget exceeded\"}\n\n"
            viewModel.generate()
        } else {
            MoodURLProtocol.server.moreStatus = 402
            viewModel.moodTapped(Self.mood("dry"))
        }
        try await waitUntil { viewModel.ideaCard?.note == .outOfCredits }
        #expect(viewModel.ideaCard?.saysCreditsAreLow == false)
        #expect(viewModel.assistant.credits.isUsedUp)
    }
}

// MARK: - The row under the card

extension WitlyMoodTests {
    @Test("The first tap on the mascot makes one round, and says so until the first reply is there. After that a tap is free")
    func firstTap() async throws {
        let viewModel = makeViewModel()
        viewModel.fieldMascotTapped()
        #expect(viewModel.isThinkingShowing)
        #expect(viewModel.isCardThinking)
        #expect(viewModel.fieldMascot == .think)
        #expect(viewModel.fieldMascotLabel(.dub) == "Put Dub away")
        #expect(viewModel.ideaCard?.row == .makeAndSuggestions)
        
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        #expect(!viewModel.isCardThinking)
        #expect(viewModel.idea?.text == "First")
        #expect(viewModel.ideaCard?.row == .makeAndSuggestions)
        
        viewModel.fieldMascotTapped()
        #expect(!viewModel.isIdeaShowing)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("A second tap while Witly thinks puts the card away and costs nothing more, and the reply waits")
    func secondTap() async throws {
        let viewModel = makeViewModel()
        viewModel.fieldMascotTapped()
        viewModel.fieldMascotTapped()
        #expect(!viewModel.isThinkingShowing)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.hasWaitingIdea)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("Typing while Witly thinks puts the card away, and the reply waits")
    func typingWhileThinking() async throws {
        let viewModel = makeViewModel()
        viewModel.fieldMascotTapped()
        composer.context.plainComposerText = .init(string: "My own words")
        #expect(!viewModel.isThinkingShowing)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.hasWaitingIdea)
    }
    
    @Test("Without credits a tap says so, and the server isn't asked")
    func tapWithoutCredits() {
        let assistant = WitlyAssistant.inert()
        assistant.credits.requestWasRefused()
        let viewModel = makeViewModel(assistant: assistant)
        viewModel.fieldMascotTapped()
        #expect(viewModel.ideaCard?.note == .outOfCredits)
        #expect(!viewModel.isThinkingShowing)
        #expect(viewModel.ideaCard?.isOpen == false)
        #expect(MoodURLProtocol.server.asked.isEmpty)
    }
    
    @Test("When the round fails the card goes, and the line says so")
    func failedWhileThinking() async throws {
        MoodURLProtocol.server.repliesEvents = ""
        let viewModel = makeViewModel()
        viewModel.fieldMascotTapped()
        try await waitUntil { viewModel.ideaCard?.note == .failed }
        #expect(!viewModel.isThinkingShowing)
        #expect(viewModel.ideaCard?.isOpen == false)
    }
    
    @Test("A tap swaps what is in the row, and each time the card comes the row starts with Make and Suggestions")
    func rows() async throws {
        let viewModel = try await finishedRound()
        let card = try #require(viewModel.ideaCard)
        viewModel.openMoods()
        #expect(card.row == .moods)
        #expect(viewModel.idea?.text == "First", "the reply stays")
        card.show(.make)
        #expect(card.row == .make)
        
        viewModel.fieldMascotTapped()
        card.show(.moods)
        viewModel.fieldMascotTapped()
        #expect(card.row == .makeAndSuggestions)
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("\"GIFs and memes\" takes the place of the reply and the row, and back brings the same reply and row")
    func popularCard() async throws {
        let klipy = PopularFake()
        await klipy.answer("", in: .gif, with: ["cat"])
        let assistant = WitlyAssistant.inert(popular: .init(client: klipy))
        let viewModel = try await finishedRound(assistant: assistant)
        let card = try #require(viewModel.ideaCard)
        #expect(!viewModel.hasPopularPill, "Not before the server has said that they are on")
        await assistant.popular.refresh()
        #expect(viewModel.hasPopularPill)
        let reply = viewModel.idea?.id
        #expect(viewModel.isIdeaShowing)
        
        viewModel.openPopular()
        #expect(viewModel.isPopularUp)
        #expect(!viewModel.isDubShowing)
        #expect(!viewModel.isRowUp(isOnSide: false))
        #expect(viewModel.popularSearch.kind == .gif)
        #expect(viewModel.popularSearch.words.isEmpty)
        viewModel.popularSearch.start()
        try await waitUntil { viewModel.popularSearch.feed.phase == .ready }
        #expect(await klipy.asked == ["gifs  1"], "No word goes to KLIPY")
        
        viewModel.closePopular()
        #expect(!viewModel.isPopularUp)
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.idea?.id == reply)
        #expect(card.row == .makeAndSuggestions)
        
        viewModel.openPopular()
        viewModel.fieldMascotTapped()
        #expect(!viewModel.isPopularUp)
        #expect(!viewModel.isDubShowing, "A tap on the mascot puts all of it away")
        #expect(MoodURLProtocol.server.asked.count == 1, "None of it costs credits")
    }
    
    @Test("Without credits the row has only \"GIFs and memes\", after a tap, and back leads to the same line")
    func popularWithoutCredits() async {
        let assistant = WitlyAssistant.inert(popular: .init(client: PopularFake()))
        await assistant.popular.refresh()
        assistant.credits.requestWasRefused()
        let viewModel = makeViewModel(assistant: assistant)
        #expect(!viewModel.isOnlyPopularPillUp, "It never comes by itself")
        viewModel.fieldMascotTapped()
        #expect(viewModel.ideaCard?.note == .outOfCredits)
        #expect(viewModel.isOnlyPopularPillUp)
        
        viewModel.openPopular()
        #expect(viewModel.isPopularUp)
        #expect(!viewModel.isOnlyPopularPillUp)
        viewModel.closePopular()
        #expect(viewModel.ideaCard?.note == .outOfCredits)
        #expect(viewModel.isOnlyPopularPillUp)
        
        // The app measures the note before it shows.
        viewModel.ideaCard?.leastNoteHeights = [.outOfCredits: 72]
        viewModel.ideaCard?.roomHeight = 120
        #expect(!viewModel.isOnlyPopularPillUp, "The note comes first where both don't fit")
    }
    
    @Test("From the row, the menu of the mascot and a held message the same sheet opens: on GIFs, floating and with the list, whatever was there before")
    func popularOpensTheSameWay() async {
        let held = message("held", at: clock.now)
        let (viewModel, _) = await chatWithPopular([held])
        let (search, spot) = (viewModel.popularSearch, viewModel.popularSpot)
        let ways: [() -> Void] = [
            { viewModel.openPopular() },
            {
                viewModel.fieldMascotHeld()
                viewModel.choose(WitlyMascotCardRow.popular)
            },
            {
                viewModel.openMascotMenu()
                viewModel.choose(.row(.popular))
                #expect(!viewModel.isPopularUp, "Not while the menu is still there")
                viewModel.mascotMenuClosed()
            },
            { viewModel.openPopular(replyingTo: held) },
            {
                viewModel.draftToMake = .init(scope: .room(id: viewModel.roomID), kind: .meme)
                #expect(viewModel.openPopularFromMake())
                #expect(viewModel.draftToMake == nil)
                #expect(!viewModel.isPopularUp, "Not while the Make sheet is still there")
                viewModel.makeSheetClosed()
            }
        ]
        for (index, open) in ways.enumerated() {
            open()
            #expect(viewModel.isPopularUp, "\(index)")
            #expect(search.kind == .gif, "\(index)")
            #expect(search.words.isEmpty && search.searchedWords.isEmpty, "\(index)")
            #expect(!spot.isPulledUp, "\(index)")
            #expect(spot.choice.opened == nil, "\(index)")
            
            search.show(.meme)
            search.words = "karaoke"
            search.search()
            spot.isPulledUp = true
            spot.choice.open(PopularFake.item("cat", kind: .meme), at: 3, foundWith: "karaoke")
            viewModel.closePopular()
            #expect(!viewModel.isPopularUp, "\(index)")
        }
        #expect(MoodURLProtocol.server.asked.isEmpty, "None of it costs credits")
    }
    
    @Test("A Make sheet that closes for anything else opens no GIFs and memes")
    func makeClosesWithoutPopular() async {
        let (viewModel, _) = await chatWithPopular([])
        viewModel.make(.meme)
        viewModel.draftToMake = nil
        viewModel.makeSheetClosed()
        #expect(!viewModel.isPopularUp)
        
        viewModel.make(.meme)
        #expect(viewModel.openPopularFromMake())
        viewModel.assistant.actions.send(.showCredits)
        viewModel.makeSheetClosed()
        #expect(!viewModel.isPopularUp, "The user goes somewhere else")
    }
    
    @Test("The sheet is drawn over the app only while its chat is there, and never in another window, as that of the app lock")
    func popularGoesWithItsChat() async throws {
        let (viewModel, _) = await chatWithPopular([])
        let card = try #require(viewModel.ideaCard)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let (window, lock) = (UIWindow(windowScene: scene), UIWindow(windowScene: scene))
        defer {
            window.isHidden = true
            lock.isHidden = true
        }
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        func app(hasChat: Bool) -> some View {
            VStack(spacing: 0) {
                Button("Below") { }
                Spacer()
                if hasChat {
                    WitlyPopularRoom(viewModel: viewModel, card: card)
                }
            }
            .witlyPopularOverChats(in: window)
        }
        let host = UIHostingController(rootView: app(hasChat: true))
        window.rootViewController = host
        window.isHidden = false
        lock.rootViewController = UIHostingController(rootView: Button("Unlock") { }.witlyPopularOverChats(in: lock))
        lock.isHidden = false
        
        viewModel.openPopular()
        try await waitUntil { window.accessibleButton("Close") != nil }
        #expect(lock.accessibleButton("Unlock") != nil)
        #expect(lock.accessibleButton("Close") == nil)
        
        host.rootView = app(hasChat: false)
        try await waitUntil { window.accessibleButton("Close") == nil }
        #expect(window.accessibleButton("Below") != nil)
        #expect(!viewModel.popularSpot.isInView)
        
        // It comes back with its chat.
        host.rootView = app(hasChat: true)
        try await waitUntil { window.accessibleButton("Close") != nil }
        
        // The chat is closed for good, as at a sign-out, and its view may still be there for a moment.
        viewModel.stop()
        #expect(!viewModel.isPopularUp)
        #expect(!WitlyPopularLayer.shared.chats.contains { $0 === viewModel })
        try await waitUntil { window.accessibleButton("Close") == nil }
        
        let (next, _) = await chatWithPopular([])
        #expect(next.popularSearch.words.isEmpty && next.popularSearch.feed.items.isEmpty, "The next account finds nothing of it")
    }
    
    @Test("Going somewhere closes the sheet, and so does leaving the chat")
    func popularClosesForOtherPages() async {
        let (viewModel, _) = await chatWithPopular([])
        viewModel.openPopular()
        #expect(viewModel.isPopularUp)
        viewModel.assistant.actions.send(.showCredits)
        #expect(!viewModel.isPopularUp)
        
        viewModel.openPopular()
        #expect(viewModel.isPopularUp)
        viewModel.stop()
        #expect(!viewModel.isPopularUp)
    }
    
    @Test("On its side the keyboard for the search takes all the room, and the reply beside a draft is still there after it")
    func popularSearchKeepsReply() async throws {
        composer.context.plainComposerText = .init(string: "My own words")
        let assistant = WitlyAssistant.inert(popular: .init(client: PopularFake()))
        await assistant.popular.refresh()
        let viewModel = try await finishedRound(assistant: assistant)
        let card = try #require(viewModel.ideaCard)
        card.isOnSide = true
        card.roomHeight = 300
        card.fieldHeight = 60
        if !viewModel.isIdeaShowing {
            viewModel.fieldMascotTapped()
        }
        // Long after a tap that put the keyboard away.
        composer.context.composerFocused = true
        composer.context.composerFocused = false
        #expect(viewModel.isIdeaShowing)
        let reply = viewModel.idea?.id
        
        viewModel.openPopular()
        card.roomHeight = 115
        // The × with the keyboard still there, which goes a moment later, in steps.
        viewModel.closePopular()
        card.roomHeight = 120
        card.roomHeight = 300
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.idea?.id == reply)
        
        // The user's own keyboard still makes it wait.
        composer.context.composerFocused = true
        card.roomHeight = 115
        composer.context.composerFocused = false
        card.roomHeight = 300
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.hasWaitingIdea)
    }
    
    @Test("A chat that is built anew keeps its sheet, whether the new view comes before the old one goes or after", arguments: [true, false])
    func popularStaysInNewView(isNewFirst: Bool) async {
        let (viewModel, _) = await chatWithPopular([])
        let (spot, layer) = (viewModel.popularSpot, WitlyPopularLayer.shared)
        let (narrow, wide) = (CGRect(x: 0, y: 300, width: 400, height: 500), CGRect(x: 300, y: 200, width: 600, height: 200))
        defer { layer.remove(viewModel) }
        func come(_ area: String, _ room: CGRect) {
            spot.measured(room, of: area)
            layer.appeared(viewModel, area: area)
            spot.cameIntoView(area: area, in: nil)
        }
        func go(_ area: String) {
            spot.wentOutOfView(area: area)
            layer.disappeared(viewModel, area: area)
            spot.forget(area: area)
        }
        var isThere: Bool {
            layer.chats.contains { $0 === viewModel } && spot.isInView
        }
        come("old", narrow)
        #expect(isThere && spot.room == narrow)
        if isNewFirst {
            come("new", wide)
            // The old one can still move on its way out.
            spot.measured(.zero, of: "old")
            go("old")
        } else {
            go("old")
            #expect(!isThere)
            come("new", wide)
        }
        #expect(isThere && spot.room == wide)
        go("new")
        #expect(!isThere)
    }
    
    @Test("An iPhone that is turned on its side keeps the sheet, which is the full page there")
    func popularOnSide() async throws {
        let (viewModel, _) = await chatWithPopular([])
        let card = try #require(viewModel.ideaCard)
        viewModel.openPopular()
        card.isOnSide = true
        #expect(viewModel.isPopularUp)
        #expect(!viewModel.popularSpot.isPulledUp, "Upright it floats again")
        viewModel.closePopular()
        viewModel.openPopular()
        #expect(viewModel.isPopularUp)
    }
    
    @Test("What was typed into the message field stays while the sheet is there, and a tap in the field closes only the sheet")
    func popularKeepsDraft() async {
        let (viewModel, _) = await chatWithPopular([])
        composer.context.plainComposerText = .init(string: "My own words")
        viewModel.openPopular()
        #expect(viewModel.isPopularUp)
        #expect(composer.context.plainComposerText.string == "My own words")
        composer.context.composerFocused = true
        #expect(!viewModel.isPopularUp)
        #expect(composer.context.plainComposerText.string == "My own words")
    }
    
    @Test("The sheet is 62% of the screen and leaves 80 of the chat", arguments: [(852.0, 690.0, 60.0, 528.24), (667, 559, 60, 413.54), (852, 560, 60, 420), (852, 300, 60, 200)])
    func popularHeight(phone: CGFloat, room: CGFloat, field: CGFloat, height: CGFloat) {
        let card = WitlyIdeaCard(composer: composer.context)
        card.phoneHeight = phone
        card.roomHeight = room
        card.fieldHeight = field
        #expect(abs(card.popularHeight - height) < 0.01)
    }
    
    @Test("For a held message the sheet has its quote, and it goes with its × or when the sheet opens without a message")
    func popularReply() async {
        let held = message("held", at: clock.now)
        let (viewModel, timeline) = await chatWithPopular([held, message("newest", at: clock.now)])
        #expect(viewModel.canOpenPopular(replyingTo: held))
        #expect(viewModel.popularReply == nil)
        viewModel.openPopular(replyingTo: held)
        #expect(viewModel.isPopularUp)
        #expect(viewModel.popularReply?.eventID == "held")
        #expect(viewModel.popularReply?.roomID == "!a:b")
        #expect(viewModel.popularReply.map { ComposerMode.reply(eventID: $0.eventID, replyDetails: $0.details, isThread: false) } == reply(to: "held"), "The quote of a normal reply, in the chat")
        #expect(viewModel.popularReply?.text == held.witlyQuote)
        #expect(composer.state.composerMode == .default, "The message field has no quote")
        
        update(timeline, [held, message("newest", at: clock.now), message("newer", at: clock.now.addingTimeInterval(1))])
        #expect(viewModel.popularReply?.eventID == "held", "Never the newest message")
        viewModel.openPopular(replyingTo: message("newest", at: clock.now))
        #expect(viewModel.popularReply?.eventID == "newest", "Another one was held")
        
        viewModel.popularTarget.removeReply()
        #expect(viewModel.popularReply == nil)
        #expect(viewModel.isPopularUp)
        
        viewModel.openPopular(replyingTo: held)
        viewModel.closePopular()
        viewModel.openPopular()
        #expect(viewModel.popularReply == nil, "From the row there is no message")
        
        viewModel.openPopular(replyingTo: held)
        viewModel.fieldMascotHeld()
        viewModel.choose(WitlyMascotCardRow.popular)
        #expect(viewModel.popularReply == nil, "And none from the menu of the mascot")
        #expect(MoodURLProtocol.server.asked.isEmpty, "None of it costs credits")
    }
    
    @Test("The quote in the message field hides behind that of the sheet, and comes back with what was typed. The next message still replies to it",
          arguments: [true, false])
    func quoteInField(isSent: Bool) async throws {
        let held = message("held", at: clock.now)
        let (viewModel, _) = await chatWithPopular([message("older", at: clock.now), held])
        composer.context.composerFormattingEnabled = false
        composer.process(timelineAction: .setMode(mode: reply(to: "older")))
        composer.context.plainComposerText = .init(string: "I know that one")
        composer.context.composerFocused = false
        #expect(!viewModel.hidesQuoteInField)
        viewModel.openPopular(replyingTo: held)
        #expect(viewModel.hidesQuoteInField)
        #expect(composer.state.composerMode == reply(to: "older"), "It is only hidden")
        
        if isSent {
            var file: URL?
            let sending = viewModel.assistant.actions.sink { action in
                if case .sendAtOnce(let sent, _) = action {
                    file = sent
                }
            }
            defer { sending.cancel() }
            let choice = WitlyPopularChoice(popular: viewModel.assistant.popular)
            choice.open(PopularFake.item("cat", kind: .gif), at: 0, foundWith: "")
            let opened = try #require(choice.opened)
            let task = Task { try await choice.confirm(opened, to: "!a:b", replyingTo: viewModel.popularTarget, through: viewModel.assistant.actions) }
            try await waitUntil { file != nil }
            try WitlySendAtOnce.finish(#require(file))
            try await task.value
            #expect(!viewModel.isPopularUp)
        } else {
            viewModel.popularTarget.removeReply()
            #expect(viewModel.isPopularUp)
        }
        #expect(!viewModel.hidesQuoteInField)
        #expect(composer.state.composerMode == reply(to: "older"))
        #expect(composer.context.plainComposerText.string == "I know that one")
        
        let mode = reply(to: "older")
        let deferred = deferFulfillment(composer.actions) { action in
            guard case .sendMessage(let text, _, let sentMode, _) = action else { return false }
            return text == "I know that one" && sentMode == mode
        }
        composer.process(viewAction: .sendMessage)
        try await deferred.fulfill()
    }
    
    @Test("The menu at the bottom has it too, with the largest text and on an iPhone on its side", arguments: [false, true])
    func popularInMenuAtBottom(isOnSide: Bool) async throws {
        let held = message("held", at: clock.now)
        let (viewModel, _) = await chatWithPopular([held])
        try #require(viewModel.ideaCard).isOnSide = isOnSide
        let actions = try #require(TimelineItemMenuActions(isReactable: true, actions: [.reply(isThread: false), .makeSomething], secondaryActions: [.viewSource],
                                                           emojiProvider: EmojiProvider(userSettings: .mock())))
        let menu = WitlyMessageMenu(item: held, actions: actions)
            .environmentObject(TimelineViewModel.mock(timelineKind: .live).context)
            .environment(\.dynamicTypeSize, isOnSide ? .large : .accessibility5)
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        defer { window.isHidden = true }
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        
        // In a thread, where nothing opens it.
        window.rootViewController = UIHostingController(rootView: menu)
        window.isHidden = false
        try await waitUntil { window.accessibleButton("Reply") != nil }
        #expect(window.accessibleButton("GIFs and memes") == nil)
        
        window.rootViewController = UIHostingController(rootView: menu.environment(\.witlyHeldMessageChat, viewModel))
        try await waitUntil { window.accessibleButton("GIFs and memes") != nil }
        #expect(try #require(window.accessibleButton("GIFs and memes")).accessibilityActivate())
        try await waitUntil { viewModel.popularReply?.eventID == "held" }
        #expect(viewModel.isPopularUp)
    }
    
    @Test("When the held message is deleted its quote goes, and no other message takes its place. An edited one shows its new words")
    func popularReplyIsDeleted() async {
        let (held, other) = (message("held", at: clock.now), message("other", at: clock.now))
        let (viewModel, timeline) = await chatWithPopular([held, other])
        viewModel.openPopular(replyingTo: held)
        update(timeline, [held, deleted(other)])
        #expect(viewModel.popularReply?.eventID == "held")
        
        let edited = TextRoomTimelineItem(id: held.id, timestamp: held.timestamp, isOutgoing: false, isEditable: false, canBeRepliedTo: true,
                                          sender: held.sender, content: .init(body: "New words"))
        update(timeline, [edited, deleted(other)])
        #expect(viewModel.popularReply == WitlyPopularReply(to: edited, in: "!a:b"))
        #expect(viewModel.popularReply != WitlyPopularReply(to: held, in: "!a:b"))
        
        update(timeline, [deleted(held), other])
        #expect(viewModel.popularReply == nil)
        #expect(viewModel.isPopularUp, "The sheet stays, without the quote")
        
        viewModel.closePopular()
        viewModel.openPopular(replyingTo: held)
        #expect(!viewModel.isPopularUp, "It was deleted while its menu was open")
    }
    
    @Test("Only a message that was sent can be answered with one, and only while the card can open")
    func canReplyWithPopular() async {
        let held = message("held", at: clock.now)
        let (viewModel, _) = await chatWithPopular([held])
        #expect(!makeViewModel().canOpenPopular(replyingTo: held), "Popular memes and GIFs are off")
        #expect(!viewModel.canOpenPopular(replyingTo: deleted(held)))
        let waiting = TextRoomTimelineItem(id: .event(uniqueID: .init("waiting"), eventOrTransactionID: .transactionID("waiting")), timestamp: clock.now,
                                           isOutgoing: true, isEditable: false, canBeRepliedTo: false, sender: .init(id: "@me:b"), content: .init(body: "waiting"))
        #expect(!viewModel.canOpenPopular(replyingTo: waiting))
        
        #expect(viewModel.canOpenPopular(replyingTo: held))
        composer.process(timelineAction: .setMode(mode: .edit(originalEventOrTransactionID: .eventID("mine"), type: .default)))
        #expect(!viewModel.canOpenPopular(replyingTo: held), "An edit has the field")
        viewModel.openPopular(replyingTo: held)
        #expect(viewModel.popularReply == nil)
    }
    
    private func chatWithPopular(_ items: [RoomTimelineItemProtocol]) async -> (WitlyRoomSuggestionsViewModel, TimelineControllerMock) {
        let assistant = WitlyAssistant.inert(popular: .init(client: PopularFake()))
        await assistant.popular.refresh()
        let timeline = TimelineControllerMock(.init(timelineItems: items))
        return (makeViewModel(timelineController: timeline, assistant: assistant), timeline)
    }
    
    private func deleted(_ message: TextRoomTimelineItem) -> RedactedRoomTimelineItem {
        .init(id: message.id, body: "", timestamp: message.timestamp, isOutgoing: message.isOutgoing, isEditable: false, canBeRepliedTo: false,
              sender: message.sender)
    }
    
    @Test("Going somewhere, as sending does, closes the card and keeps the draft")
    func popularCardClosesForSending() async throws {
        let viewModel = try await finishedRound(assistant: .inert(popular: .init(client: PopularFake())))
        composer.context.plainComposerText = .init(string: "My own words")
        viewModel.openPopular()
        #expect(viewModel.isPopularUp)
        // What every action of the assistant starts with.
        viewModel.closeMenus()
        #expect(!viewModel.isPopularUp)
        #expect(!viewModel.isDubShowing)
        #expect(composer.context.plainComposerText.string == "My own words")
    }
    
    @Test("An idea that comes by itself brings the same row")
    func rowOfAnAutomaticIdea() async throws {
        let viewModel = try await finishedRound()
        let card = try #require(viewModel.ideaCard)
        card.show(.make)
        card.roundStarted(isAsked: false, isForNews: true)
        #expect(!viewModel.isRowUp(isOnSide: false))
        card.ideaArrived()
        try await waitUntil { viewModel.isCardUp }
        #expect(viewModel.isRowUp(isOnSide: false))
        #expect(card.row == .makeAndSuggestions)
    }
    
    @Test("Only a reply that rests with Make and Suggestions, with other moods behind it, may say that it can be swiped")
    func replyToSwipe() async throws {
        let viewModel = try await finishedRound()
        let card = try #require(viewModel.ideaCard)
        try await waitUntil { viewModel.isCardUp }
        #expect(viewModel.ideaToSwipe == viewModel.idea?.id)
        let next = try #require(viewModel.nextIdea)
        #expect(next.mood?.id != viewModel.idea?.mood?.id)
        
        viewModel.openMoods()
        #expect(viewModel.ideaToSwipe == nil)
        card.show(.makeAndSuggestions)
        #expect(viewModel.ideaToSwipe != nil)
        viewModel.stepIdea(by: 1)
        #expect(viewModel.idea?.id == next.id)
        #expect(viewModel.ideaToSwipe == next.id, "each reply has its own wait")
        
        composer.context.plainComposerText = .init(string: "My own words")
        #expect(viewModel.ideaToSwipe == nil)
    }
    
    @Test("A single mood has nothing to swipe to")
    func oneMoodToSwipe() async throws {
        MoodURLProtocol.server.repliesEvents = "event: suggestion\ndata: \(Self.card("r1:0", "First", mood: "dry"))\n\n"
        let viewModel = try await finishedRound()
        try await waitUntil { viewModel.isCardUp }
        #expect(viewModel.nextIdea == nil)
        #expect(viewModel.ideaToSwipe == nil)
    }
    
    @Test("\"All\" makes one new round without the last hint, and not for the second of two quick taps on Suggestions")
    func allMoods() async throws {
        let viewModel = try await finishedRound()
        viewModel.giveHint("Tell him yes")
        try await waitUntil { viewModel.state.phase == .ready }
        clock.now += 1
        
        viewModel.openMoods()
        viewModel.refreshAllMoods()
        #expect(viewModel.state.phase == .ready)
        
        clock.now += 1
        viewModel.refreshAllMoods()
        #expect(viewModel.state.phase == .generating)
        #expect(viewModel.isThinkingShowing)
        #expect(viewModel.ideaCard?.row == .moods)
        #expect(viewModel.rowMoods.map(\.id) == ["dry", "kind", "daft"], "those of the round before, until the new ones are there")
        viewModel.refreshAllMoods()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.ideaCard?.row == .moods)
        #expect(MoodURLProtocol.server.asked.count == 3)
        let request = try #require(requests().last)
        #expect(request["mood"] == nil)
        #expect((request["variables"] as? [String: Any])?["draft_text"] as? String != "Tell him yes")
    }
    
    @Test("\"All\" waits for the one more that is being made")
    func allMoodsDuringOneMore() async throws {
        let viewModel = try await finishedRound()
        viewModel.moodTapped(Self.mood("dry"))
        viewModel.refreshAllMoods()
        #expect(viewModel.moodInProgress == "dry")
        #expect(viewModel.state.phase == .ready)
        viewModel.stop()
    }
    
    @Test("While the first replies are made the row has the moods of the catalog")
    func moodsWhileThinking() async throws {
        // The round starts and says nothing more.
        MoodURLProtocol.server.replies = []
        MoodURLProtocol.server.repliesLosses = 1
        MoodURLProtocol.server.isLossHeld = true
        MoodURLProtocol.server.moodsLeft = ["kind", "dry"]
        let viewModel = makeViewModel()
        viewModel.fieldMascotTapped()
        #expect(viewModel.rowMoods.isEmpty)
        viewModel.openMoods()
        try await waitUntil { viewModel.rowMoods.map(\.id) == ["kind", "dry"] }
        #expect(viewModel.state.phase == .generating)
        #expect(viewModel.isRoundInProgress)
        viewModel.stop()
        MoodURLProtocol.server.isLossHeld = false
    }
    
    @Test("A hint from the row makes a new round, and an empty one makes none")
    func hintFromTheRow() async throws {
        let viewModel = try await finishedRound()
        viewModel.openMoods()
        viewModel.ideaCard?.show(.hint)
        viewModel.giveHint("  ")
        #expect(viewModel.state.phase == .ready)
        #expect(viewModel.ideaCard?.row == .hint)
        
        viewModel.giveHint(" Tell him yes ")
        #expect(viewModel.state.phase == .generating)
        #expect(viewModel.ideaCard?.row == .moods)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        let request = try #require(requests().last)
        #expect((request["variables"] as? [String: Any])?["draft_text"] as? String == "Tell him yes")
    }
    
    @Test("A hint that is sent twice makes one round")
    func hintSentTwice() async throws {
        let viewModel = try await finishedRound()
        let card = try #require(viewModel.ideaCard)
        viewModel.openMoods()
        card.show(.hint)
        card.hint = "Tell him yes"
        viewModel.giveHint(card.hint)
        #expect(card.hint.isEmpty)
        viewModel.giveHint("Tell him yes")
        #expect(card.row == .moods)
        #expect(card.hint.isEmpty)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(MoodURLProtocol.server.asked.count == 2)
    }
    
    @Test("A hint waits while a round or one more idea is being made, and stays written", arguments: [true, false])
    func hintWhileThinking(isRound: Bool) async throws {
        MoodURLProtocol.server.moreDelay = 0.3
        let viewModel = isRound ? makeViewModel() : try await finishedRound()
        let card = try #require(viewModel.ideaCard)
        if isRound {
            viewModel.fieldMascotTapped()
        } else {
            viewModel.moodTapped(Self.mood("dry"))
        }
        card.show(.hint)
        card.hint = "Tell him yes"
        #expect(!viewModel.canGiveHint)
        viewModel.giveHint(card.hint)
        #expect(card.row == .hint)
        #expect(card.hint == "Tell him yes")
        
        try await waitUntil { viewModel.canGiveHint }
        #expect(MoodURLProtocol.server.asked.count == (isRound ? 1 : 2))
        viewModel.giveHint(card.hint)
        #expect(viewModel.state.request == "Tell him yes")
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(MoodURLProtocol.server.asked.count == (isRound ? 2 : 3))
    }
    
    @Test("A hint from the menu while a round is being made waits in the row")
    func menuHintWhileThinking() async throws {
        let viewModel = makeViewModel()
        viewModel.fieldMascotTapped()
        viewModel.giveHint("Tell him yes")
        #expect(viewModel.ideaCard?.row == .hint)
        #expect(viewModel.ideaCard?.hint == "Tell him yes")
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("A hint from the menu brings the card where none is up, with the hint in the row", arguments: [true, false])
    func menuHintWithoutACard(isAutomatic: Bool) async throws {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        if isAutomatic {
            viewModel.generate(isAutomatic: true)
        } else {
            viewModel.fieldMascotTapped()
            viewModel.fieldMascotTapped()
        }
        #expect(!card.isOpen)
        viewModel.giveHint("Tell him yes")
        #expect(viewModel.isThinkingShowing)
        #expect(card.row == .hint)
        #expect(card.hint == "Tell him yes")
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        #expect(card.row == .hint)
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("What was written for a hint is still there after a new message has taken the card away")
    func newMessageDuringHint() async throws {
        let old = message("old", at: clock.now)
        let timeline = TimelineControllerMock(.init(timelineItems: [old]))
        let viewModel = try await finishedRound(timelineController: timeline)
        let card = try #require(viewModel.ideaCard)
        card.show(.hint)
        card.hint = "Tell him"
        update(timeline, [old, message("new", at: clock.now.addingTimeInterval(60))])
        #expect(!card.isOpen)
        #expect(card.hint == "Tell him")
        
        clock.now += 1
        viewModel.fieldMascotTapped()
        try await waitUntil { viewModel.state.phase == .ready }
        card.show(.hint)
        #expect(card.hint == "Tell him")
        viewModel.stop()
    }
    
    @Test("Without credits a hint stays written")
    func hintWithoutCredits() async throws {
        let viewModel = try await finishedRound()
        viewModel.assistant.credits.requestWasRefused()
        viewModel.ideaCard?.show(.hint)
        viewModel.ideaCard?.hint = "Tell him yes"
        viewModel.giveHint("Tell him yes")
        #expect(viewModel.ideaCard?.note == .outOfCredits)
        #expect(viewModel.ideaCard?.hint == "Tell him yes")
        #expect(MoodURLProtocol.server.asked.count == 1)
        viewModel.stop()
    }
    
    @Test("A tap on the mascot just after a new message took the card away was meant to close it, and orders nothing")
    func tapAsTheCardGoes() async throws {
        let old = message("old", at: clock.now)
        let timeline = TimelineControllerMock(.init(timelineItems: [old]))
        let viewModel = try await finishedRound(timelineController: timeline)
        #expect(viewModel.isIdeaShowing)
        update(timeline, [old, message("new", at: clock.now.addingTimeInterval(60))])
        viewModel.fieldMascotTapped()
        #expect(viewModel.state.phase == .idle)
        
        clock.now += 1
        viewModel.fieldMascotTapped()
        #expect(viewModel.state.phase == .generating)
        viewModel.stop()
    }
    
    @Test("Where Witly was switched off neither the mascot nor \"All\" nor a hint asks for anything")
    func switchedOff() async throws {
        let fresh = makeViewModel()
        fresh.assistant.knows.loader.chatsOff.changed(fresh.roomID, isOff: true)
        fresh.fieldMascotTapped()
        #expect(fresh.state.phase == .idle)
        #expect(!fresh.isThinkingShowing)
        #expect(MoodURLProtocol.server.asked.isEmpty)
        
        let viewModel = try await finishedRound()
        viewModel.openMoods()
        clock.now += 1
        viewModel.assistant.knows.loader.chatsOff.changed(viewModel.roomID, isOff: true)
        viewModel.refreshAllMoods()
        viewModel.giveHint("Tell him yes")
        #expect(viewModel.state.phase == .ready)
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("When the row changes while the card comes up, the moods, \"Hint\", the reply and the line about low credits are all drawn",
          arguments: [nil, 0, 20, 60, 150, 300] as [Int?])
    func rowChangesAsTheCardComes(milliseconds: Int?) async throws {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        let window = try await window(of: viewModel, card, size: .init(width: 402, height: 600), textSize: .large)
        defer { window.isHidden = true }
        let automation = try WitlyTestAutomation()
        defer { automation.end() }
        #expect(!card.isUp)
        
        // It is called just before the card is up. Without a time the row changes right there, so in the same turn.
        withObservationTracking { _ = card.isUp } onChange: {
            MainActor.assumeIsolated {
                #expect(card.row == .makeAndSuggestions)
                guard let milliseconds else {
                    viewModel.openMoods()
                    return card.sayCreditsAreLow()
                }
                Task {
                    try? await Task.sleep(for: .milliseconds(milliseconds))
                    viewModel.openMoods()
                    card.sayCreditsAreLow()
                }
            }
        }
        viewModel.generate()
        try await waitUntil { card.row == .moods && viewModel.isCardUp && card.isLowCreditsLineThere }
        
        try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyDubHintField) != nil }
        try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyDubAllMoods) != nil }
        try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlySuggestionsTitle) == nil }
        try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyDubUse("First")) != nil }
        try await waitUntil { window.accessibleButton(UntranslatedL10n.screenWitlyCreditsAction) != nil }
        viewModel.stop()
    }
    
    // MARK: Leaving during a round
    
    /// The first idea is there and the others are still to come, when the user leaves.
    private func leaveDuringRound(_ assistant: WitlyAssistant, timelineController: TimelineControllerMock = .init(.init())) async throws {
        MoodURLProtocol.server.repliesLosses = 1
        MoodURLProtocol.server.isLossHeld = true
        let viewModel = makeViewModel(timelineController: timelineController, assistant: assistant)
        viewModel.generate()
        try await waitUntil { viewModel.idea?.text == "First" }
        viewModel.stop()
        MoodURLProtocol.server.isLossHeld = false
        // It is read to the end meanwhile.
        try await Task.sleep(for: .milliseconds(300))
    }
    
    @Test("A round that was being made when the user left is there when they are back, however late, and costs nothing more", arguments: [1, 600] as [TimeInterval])
    func leftDuringRound(later: TimeInterval) async throws {
        let assistant = WitlyAssistant.inert()
        try await leaveDuringRound(assistant)
        clock.now += later
        let viewModel = makeViewModel(assistant: assistant)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.state.cards.map(\.text) == ["First", "Second", "Third"])
        #expect(!viewModel.isIdeaShowing, "nothing shows by itself in a chat that was just opened")
        #expect(viewModel.hasWaitingIdea)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("The same before the server has answered at all, also when the user is back sooner than the answer", arguments: [0, 0.8] as [TimeInterval])
    func leftBeforeTheAnswer(away: TimeInterval) async throws {
        MoodURLProtocol.server.askDelay = 0.4
        let assistant = WitlyAssistant.inert()
        let left = makeViewModel(assistant: assistant)
        left.fieldMascotTapped()
        try await waitUntil { MoodURLProtocol.server.asked.count == 1 }
        left.stop()
        try await Task.sleep(for: .seconds(away))
        
        let viewModel = makeViewModel(assistant: assistant)
        viewModel.fieldMascotTapped()
        try await waitUntil { viewModel.state.phase == .ready && viewModel.isIdeaShowing }
        #expect(viewModel.state.cards.count == 3)
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("When the connection broke while the user was away, it is read again for as long as the server has it", arguments: [(1, 1), (300, 2)] as [(TimeInterval, Int)])
    func lostWhileAway(later: TimeInterval, asked: Int) async throws {
        let assistant = WitlyAssistant.inert()
        MoodURLProtocol.server.replies = []
        MoodURLProtocol.server.repliesLosses = 2
        MoodURLProtocol.server.isLossHeld = true
        let left = makeViewModel(assistant: assistant)
        left.fieldMascotTapped()
        try await waitUntil { MoodURLProtocol.server.read.count == 1 }
        left.stop()
        try await waitUntil { MoodURLProtocol.server.read.count == 2 }
        MoodURLProtocol.server.isLossHeld = false
        try await Task.sleep(for: .milliseconds(300))
        MoodURLProtocol.server.replies = [Self.card("r1:0", "First", mood: "dry")]
        
        clock.now += later
        let viewModel = makeViewModel(assistant: assistant)
        viewModel.fieldMascotTapped()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.idea?.text == "First")
        #expect(MoodURLProtocol.server.asked.count == asked)
    }
    
    /// What makes the round that was left out of date.
    enum Meanwhile: CaseIterable {
        case theirMessage, ownMessage, switchedOff, forgotten
    }
    
    @Test("It isn't shown after a newer message, or when Witly was switched off or forgot something of the chat meanwhile", arguments: Meanwhile.allCases)
    func leftRoundIsOver(meanwhile: Meanwhile) async throws {
        let assistant = WitlyAssistant.inert()
        let old = message("old", at: clock.now)
        try await leaveDuringRound(assistant, timelineController: .init(.init(timelineItems: [old])))
        
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        switch meanwhile {
        case .switchedOff:
            assistant.knows.loader.chatsOff.changed("!a:b", isOff: true)
            assistant.knows.loader.chatsOff.changed("!a:b", isOff: false)
        case .forgotten:
            assistant.knows.loader.forgottenRooms.send("!a:b")
        case .theirMessage, .ownMessage:
            break
        }
        let viewModel = makeViewModel(timelineController: timeline, assistant: assistant)
        var items = [old]
        if meanwhile == .theirMessage || meanwhile == .ownMessage {
            items.append(message("new", at: clock.now.addingTimeInterval(60), isOutgoing: meanwhile == .ownMessage))
        }
        update(timeline, items)
        #expect(viewModel.state.phase == .idle)
        viewModel.stop()
    }
    
    @Test("The user's own message from before the round doesn't end it when the chat is opened again")
    func leftRoundAfterOwnMessage() async throws {
        let assistant = WitlyAssistant.inert()
        let mine = message("mine", at: clock.now.addingTimeInterval(-60), isOutgoing: true)
        try await leaveDuringRound(assistant, timelineController: .init(.init(timelineItems: [mine])))
        
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(timelineController: timeline, assistant: assistant)
        update(timeline, [mine])
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.state.cards.count == 3)
        #expect(MoodURLProtocol.server.asked.count == 1)
        viewModel.stop()
    }
    
    @Test("A message that the server hadn't confirmed when the user left doesn't end the round once it has the server's time")
    func leftRoundAfterUnconfirmedMessage() async throws {
        let assistant = WitlyAssistant.inert()
        let old = message("old", at: clock.now.addingTimeInterval(-60))
        let sending = TextRoomTimelineItem(id: .event(uniqueID: .init("mine"), eventOrTransactionID: .transactionID("t1")), timestamp: clock.now, isOutgoing: true,
                                           isEditable: false, canBeRepliedTo: true, sender: .init(id: "@me:b"), content: .init(body: "mine"))
        try await leaveDuringRound(assistant, timelineController: .init(.init(timelineItems: [old, sending])))
        
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(timelineController: timeline, assistant: assistant)
        // Not after the opening, or it would be one that was written in the empty chat.
        update(timeline, [old, message("mine", at: clock.now.addingTimeInterval(0.01), isOutgoing: true)])
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.state.cards.count == 3)
        #expect(MoodURLProtocol.server.asked.count == 1)
        viewModel.stop()
    }
    
    @Test("One more idea that was being made when the user left is in its round when they are back, and costs nothing more",
          arguments: [0, 0.6] as [TimeInterval])
    func leftDuringOneMore(away: TimeInterval) async throws {
        MoodURLProtocol.server.moreDelay = 0.3
        let assistant = WitlyAssistant.inert()
        let left = try await finishedRound(assistant: assistant)
        left.moodTapped(Self.mood("dry"))
        try await waitUntil { MoodURLProtocol.server.asked.count == 2 }
        left.stop()
        try await Task.sleep(for: .seconds(away))
        
        let viewModel = makeViewModel(assistant: assistant)
        #expect(viewModel.state.cards.count == 3)
        #expect(viewModel.moodInProgress == "dry")
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.state.cards.count == 4)
        #expect(!viewModel.isIdeaShowing, "nothing shows by itself in a chat that was just opened")
        #expect(viewModel.hasWaitingIdea)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.idea?.text == "One more")
        #expect(MoodURLProtocol.server.asked.count == 2)
    }
    
    @Test("One more idea whose time ends while it is brought back isn't ordered anew, as nobody asked for it")
    func oneMoreEndsAsItComesBack() async throws {
        let assistant = WitlyAssistant.inert()
        let left = try await finishedRound(assistant: assistant)
        // The connection breaks for the read that starts with the answer, and for the one after leaving. So only the server has it. If the phone
        // had it all, it would come back whatever the time.
        MoodURLProtocol.server.askDelay = 0.3
        MoodURLProtocol.server.moreLosses = 2
        left.moodTapped(Self.mood("dry"))
        try await waitUntil { MoodURLProtocol.server.asked.count == 2 }
        left.stop()
        try await waitUntil { MoodURLProtocol.server.moreLosses == 0 }
        try await Task.sleep(for: .milliseconds(200))
        
        // It is still kept when it is taken back, and no longer right after that.
        #expect(assistant.leftRounds.hasAny(in: "!a:b", replyTo: nil))
        let start = clock.now
        clock.isTooLate = { !assistant.leftRounds.hasAny(in: "!a:b", replyTo: nil) }
        let viewModel = makeViewModel(assistant: assistant)
        #expect(clock.now > start, "it was taken back, and the time looked at after that")
        #expect(viewModel.state.cards.count == 3, "its round is there")
        #expect(viewModel.moodInProgress == nil)
        try await Task.sleep(for: .milliseconds(200))
        #expect(MoodURLProtocol.server.asked.count == 2)
        #expect(MoodURLProtocol.server.read.count { $0 == "more" } == 2)
    }
    
    @Test("A round for a quoted message is found again when the quote is back before the messages, also if its message isn't loaded",
          arguments: [true, false])
    func leftRoundForAMessage(isLoaded: Bool) async throws {
        MoodURLProtocol.server.repliesLosses = 1
        MoodURLProtocol.server.isLossHeld = true
        let assistant = WitlyAssistant.inert()
        let quoted = message("quoted", at: clock.now.addingTimeInterval(-60))
        let newest = message("newest", at: clock.now)
        let left = makeViewModel(timelineController: .init(.init(timelineItems: [quoted, newest])), assistant: assistant)
        left.suggestReply(toEventID: "quoted")
        try await waitUntil { left.idea?.text == "First" }
        left.stop()
        MoodURLProtocol.server.isLossHeld = false
        
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(timelineController: timeline, assistant: assistant)
        viewModel.composerReplyChanged(eventID: "quoted")
        #expect(viewModel.state.phase == .idle)
        update(timeline, isLoaded ? [quoted, newest] : [newest])
        viewModel.fieldMascotTapped()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.replyTo?.eventID == "quoted")
        #expect(viewModel.state.cards.count == 3)
        #expect(MoodURLProtocol.server.asked.count == 1)
        viewModel.stop()
    }
    
    // MARK: Coming back to a round that was kept
    
    @Test("A round that was done stays when the chat looks for one that was left, and isn't ordered again")
    func keptRoundStays() async throws {
        let assistant = WitlyAssistant.inert()
        let left = try await finishedRound(assistant: assistant)
        left.stop()
        
        let viewModel = makeViewModel(assistant: assistant)
        #expect(viewModel.state.cards.count == 3)
        viewModel.composerReplyChanged(eventID: nil)
        #expect(viewModel.state.cards.count == 3)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        viewModel.showIdeas()
        #expect(viewModel.state.cards.count == 3)
        #expect(MoodURLProtocol.server.asked.count == 1)
    }
    
    @Test("A round for a quoted message is found beside it when the quote is back last, and the one about the chat is there again afterwards")
    func leftRoundBesideKept() async throws {
        let assistant = WitlyAssistant.inert()
        let items = [message("quoted", at: clock.now.addingTimeInterval(-60)), message("newest", at: clock.now)]
        let left = try await finishedRound(timelineController: .init(.init(timelineItems: items)), assistant: assistant)
        MoodURLProtocol.server.repliesLosses = 1
        MoodURLProtocol.server.isLossHeld = true
        left.suggestReply(toEventID: "quoted")
        try await waitUntil { left.state.replyTo?.eventID == "quoted" && left.idea?.text == "First" }
        left.stop()
        MoodURLProtocol.server.isLossHeld = false
        
        let viewModel = makeViewModel(timelineController: .init(.init(timelineItems: items)), assistant: assistant)
        #expect(viewModel.state.cards.count == 3)
        viewModel.composerReplyChanged(eventID: "quoted")
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.state.replyTo?.eventID == "quoted")
        #expect(viewModel.state.cards.count == 3)
        
        viewModel.composerReplyChanged(eventID: nil)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.replyTo == nil)
        #expect(MoodURLProtocol.server.asked.count == 2)
        viewModel.stop()
    }
    
    @Test("With a quote only a card for that message shows, whoever wrote it, and none is paid for twice", arguments: [false, true])
    func cardBelongsToItsQuote(isOwn: Bool) async throws {
        let items = [message("first", at: clock.now.addingTimeInterval(-60), isOutgoing: isOwn),
                     message("second", at: clock.now.addingTimeInterval(-30), isOutgoing: isOwn),
                     message("newest", at: clock.now)]
        let timeline = TimelineControllerMock(.init(timelineItems: items))
        let viewModel = try await finishedRound(timelineController: timeline)
        #expect(viewModel.isIdeaShowing)
        
        viewModel.composerReplyChanged(eventID: "first")
        #expect(viewModel.idea == nil, "It is about the chat")
        #expect(viewModel.fieldMascot == .rest)
        viewModel.composerReplyChanged(eventID: nil)
        #expect(viewModel.idea != nil)
        #expect(MoodURLProtocol.server.asked.count == 1)
        
        viewModel.composerReplyChanged(eventID: "first")
        viewModel.fieldMascotTapped()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        let variables = try #require(requests().last?["variables"] as? [String: Any])
        let replyTo = try #require(variables["reply_to"] as? [String: Any])
        #expect(replyTo["event_id"] as? String == "first")
        #expect(replyTo["is_own"] as? Bool == isOwn)
        
        viewModel.composerReplyChanged(eventID: "second")
        #expect(viewModel.idea == nil, "It is for the other message")
        viewModel.composerReplyChanged(eventID: "first")
        #expect(!viewModel.isIdeaShowing)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.replyTo?.eventID == "first")
        
        viewModel.composerReplyChanged(eventID: nil)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.replyTo == nil)
        // Also while the one about the chat shows.
        viewModel.composerReplyChanged(eventID: "first")
        #expect(!viewModel.isIdeaShowing)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.replyTo?.eventID == "first")
        viewModel.composerReplyChanged(eventID: nil)
        #expect(MoodURLProtocol.server.asked.count == 2)
        
        // Those from before the user's message are out of date.
        update(timeline, items + [message("mine", at: clock.now.addingTimeInterval(60), isOutgoing: true)])
        viewModel.composerReplyChanged(eventID: "first")
        #expect(viewModel.idea == nil)
        viewModel.stop()
    }
    
    @Test("Suggest asks about the message it was chosen for, also one of the user's own, and only a tap on an idea fills the field", arguments: [false, true])
    func suggestForAMessage(isOwn: Bool) async throws {
        let items = [message("held", at: clock.now.addingTimeInterval(-60), isOutgoing: isOwn), message("newest", at: clock.now)]
        let viewModel = makeViewModel(timelineController: .init(.init(timelineItems: items)))
        let cancellable = try connectField(to: viewModel)
        defer { cancellable.cancel() }
        
        suggest("held", in: viewModel)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        #expect(MoodURLProtocol.server.asked.count == 1)
        let variables = try #require(requests().last?["variables"] as? [String: Any])
        let replyTo = try #require(variables["reply_to"] as? [String: Any])
        #expect(replyTo["event_id"] as? String == "held")
        #expect(replyTo["body"] as? String == "held")
        #expect(replyTo["is_own"] as? Bool == isOwn)
        #expect(composer.context.plainComposerText.string.isEmpty)
        #expect(composer.state.composerMode == reply(to: "held"), "As after Reply and a tap on the mascot")
        viewModel.stop()
    }
    
    @Test("An idea that waited as a draft ends its round once it is sent, also with one more on its way")
    func usedIdeaOfALeftRound() async throws {
        MoodURLProtocol.server.moreDelay = 0.3
        let assistant = WitlyAssistant.inert()
        let old = message("old", at: clock.now)
        let left = try await finishedRound(timelineController: .init(.init(timelineItems: [old])), assistant: assistant)
        try left.insertSuggestion(#require(left.idea))
        left.moodTapped(Self.mood("dry"))
        try await waitUntil { MoodURLProtocol.server.asked.count == 2 }
        left.stop()
        
        let timeline = TimelineControllerMock(.init(timelineItems: [old]))
        let viewModel = makeViewModel(timelineController: timeline, assistant: assistant)
        #expect(viewModel.moodInProgress == "dry")
        update(timeline, [old, message("mine", at: clock.now.addingTimeInterval(60), isOutgoing: true)])
        #expect(viewModel.idea == nil)
        try await waitUntil { viewModel.moodInProgress == nil }
        #expect(viewModel.idea == nil)
        #expect(assistant.keptRounds.round(in: "!a:b") == nil)
        viewModel.stop()
    }
    
    @Test("\"Suggest a reply\" again for the same message makes one round, also when the quote was taken away in between", arguments: [true, false])
    func suggestReplyTwice(isTakenAway: Bool) async throws {
        MoodURLProtocol.server.askDelay = 0.3
        let viewModel = makeViewModel(timelineController: .init(.init(timelineItems: [message("quoted", at: clock.now)])))
        viewModel.suggestReply(toEventID: "quoted")
        try await waitUntil { MoodURLProtocol.server.asked.count == 1 }
        if isTakenAway {
            viewModel.composerReplyChanged(eventID: nil)
            #expect(viewModel.state.phase == .idle)
        }
        viewModel.suggestReply(toEventID: "quoted")
        #expect(viewModel.isThinkingShowing)
        #expect(viewModel.ideaCard?.row == .moods)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.cards.count == 3)
        #expect(MoodURLProtocol.server.asked.count == 1)
        viewModel.stop()
    }
    
    @Test("\"Suggest a reply\" again shows the ideas that are done, and makes new ones only while they show", arguments: [true, false])
    func suggestReplyWithADoneRound(isTakenAway: Bool) async throws {
        let viewModel = makeViewModel(timelineController: .init(.init(timelineItems: [message("quoted", at: clock.now)])))
        viewModel.suggestReply(toEventID: "quoted")
        try await waitUntil { viewModel.state.phase == .ready }
        if isTakenAway {
            viewModel.composerReplyChanged(eventID: nil)
            #expect(viewModel.idea == nil)
        } else {
            viewModel.ideaCard?.putAway()
        }
        #expect(!viewModel.isIdeaShowing)
        
        viewModel.suggestReply(toEventID: "quoted")
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.ideaCard?.row == .moods)
        #expect(viewModel.state.cards.count == 3)
        #expect(viewModel.state.phase == .ready)
        
        viewModel.suggestReply(toEventID: "quoted")
        #expect(viewModel.state.phase == .generating)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(MoodURLProtocol.server.asked.count == 2)
        viewModel.stop()
    }
    
    @Test("\"Suggest a reply\" closes the card with popular memes and GIFs, and shows the ideas behind it for free")
    func suggestReplyOverPopular() async throws {
        let assistant = WitlyAssistant.inert(popular: .init(client: PopularFake()))
        let viewModel = makeViewModel(timelineController: .init(.init(timelineItems: [message("quoted", at: clock.now)])), assistant: assistant)
        viewModel.suggestReply(toEventID: "quoted")
        try await waitUntil { viewModel.state.phase == .ready }
        viewModel.openPopular()
        #expect(viewModel.isPopularUp)
        #expect(!viewModel.isIdeaShowing)
        
        viewModel.suggestReply(toEventID: "quoted")
        #expect(!viewModel.isPopularUp)
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.ideaCard?.row == .moods)
        #expect(MoodURLProtocol.server.asked.count == 1, "None of it costs credits")
        viewModel.stop()
    }
    
    @Test("A done round is there again with its quote while the message isn't loaded, and not after a Forget", arguments: [false, true])
    func doneRoundWithoutItsMessage(isForgotten: Bool) async throws {
        let assistant = WitlyAssistant.inert()
        let newest = message("newest", at: clock.now)
        let timeline = TimelineControllerMock(.init(timelineItems: [message("quoted", at: clock.now.addingTimeInterval(-60)), newest]))
        let viewModel = makeViewModel(timelineController: timeline, assistant: assistant)
        viewModel.suggestReply(toEventID: "quoted")
        try await waitUntil { viewModel.state.phase == .ready }
        viewModel.composerReplyChanged(eventID: nil)
        timeline.timelineItems = [newest]
        if isForgotten {
            assistant.knows.loader.forgottenRooms.send("!a:b")
        }
        
        viewModel.composerReplyChanged(eventID: "quoted")
        #expect((viewModel.idea == nil) == isForgotten)
        #expect(viewModel.state.replyTo?.eventID == (isForgotten ? nil : "quoted"))
        #expect(MoodURLProtocol.server.asked.count == 1)
        viewModel.stop()
    }
    
    // MARK: Ideas put away while another reply was in progress
    
    @Test("Ideas put away for the reply from before show again, with their own quote and without a second round", arguments: [false, true], [false, true])
    func ideasPutAway(isDone: Bool, isTapped: Bool) async throws {
        MoodURLProtocol.server.askDelay = isDone ? 0 : 0.3
        let items = [message("first", at: clock.now.addingTimeInterval(-60)), message("second", at: clock.now)]
        let viewModel = makeViewModel(timelineController: .init(.init(timelineItems: items)))
        let cancellable = try connectField(to: viewModel)
        defer { cancellable.cancel() }
        composer.process(timelineAction: .setMode(mode: reply(to: "first")))
        composer.context.plainComposerText = .init(string: "home by 8")
        
        suggest("second", in: viewModel)
        try await waitUntil { MoodURLProtocol.server.asked.count == 1 && (!isDone || viewModel.state.phase == .ready) }
        #expect(isDone ? viewModel.isIdeaShowing : viewModel.isThinkingShowing)
        clock.now += 1
        
        viewModel.fieldMascotTapped()
        #expect(composer.state.composerMode == reply(to: "first"))
        #expect(viewModel.idea == nil, "It would answer the wrong message")
        composer.process(timelineAction: .removeFocus)
        
        if isTapped {
            // At once, as the second of two quick taps.
            viewModel.fieldMascotTapped()
            #expect(!composer.state.bindings.composerFocused)
        } else {
            suggest("second", in: viewModel)
        }
        #expect(composer.state.composerMode == reply(to: "second"))
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.cards.count == 3)
        #expect(MoodURLProtocol.server.asked.count == 1)
        
        viewModel.ideaCard?.putAway()
        #expect(composer.state.composerMode == reply(to: "first"))
        #expect(composer.context.plainComposerText.string == "home by 8")
        viewModel.stop()
    }
    
    @Test("Once the user has written on, a tap on the mascot is about the reply in progress, not the ideas that were put away")
    func ideasPutAwayThenWritten() async throws {
        let items = [message("first", at: clock.now.addingTimeInterval(-60)), message("second", at: clock.now)]
        let viewModel = makeViewModel(timelineController: .init(.init(timelineItems: items)))
        let cancellable = try connectField(to: viewModel)
        defer { cancellable.cancel() }
        composer.process(timelineAction: .setMode(mode: reply(to: "first")))
        composer.context.plainComposerText = .init(string: "home by 8")
        suggest("second", in: viewModel)
        try await waitUntil { viewModel.state.phase == .ready }
        viewModel.ideaCard?.putAway()
        
        composer.context.plainComposerText = .init(string: "home by 8, promise")
        clock.now += 1
        viewModel.fieldMascotTapped()
        try await waitUntil { MoodURLProtocol.server.asked.count == 2 && viewModel.state.phase == .ready }
        #expect(composer.state.composerMode == reply(to: "first"))
        #expect(composer.context.plainComposerText.string == "home by 8, promise")
        #expect(viewModel.state.replyTo?.eventID == "first")
        viewModel.stop()
    }
    
    /// As `RoomScreenCoordinator` does.
    private func connectField(to viewModel: WitlyRoomSuggestionsViewModel) throws -> AnyCancellable {
        let card = try #require(viewModel.ideaCard)
        card.onPutAway = { [composer] in composer.process(timelineAction: .witlyIdeasPutAway) }
        card.onBringBack = { [composer] in composer.process(timelineAction: .witlyIdeasBroughtBack) }
        return composer.context.$viewState
            .map(\.composerMode.replyEventID)
            .removeDuplicates()
            .sink { [weak viewModel] in viewModel?.composerReplyChanged(eventID: $0) }
    }
    
    /// As the menu of a message does.
    private func suggest(_ eventID: String, in viewModel: WitlyRoomSuggestionsViewModel) {
        composer.process(timelineAction: .witlyReplyForIdeas(mode: reply(to: eventID)))
        viewModel.suggestReply(toEventID: eventID)
    }
    
    private func reply(to eventID: String) -> ComposerMode {
        .reply(eventID: eventID, replyDetails: .loaded(sender: .init(id: "@sam:b"), eventID: eventID, eventContent: .message(.text(.init(body: eventID)))), isThread: false)
    }
    
    @Test("Make opens one empty sheet of that kind, and asks for nothing")
    func makeFromTheRow() async throws {
        let viewModel = try await finishedRound()
        #expect(viewModel.kindsToMake == [.meme, .image, .video])
        viewModel.make(.image)
        viewModel.make(.video)
        #expect(viewModel.draftToMake?.kind == .image)
        #expect(viewModel.assistant.isPanelPresented)
        #expect(MoodURLProtocol.server.asked.count == 1)
        
        viewModel.assistant.actions.send(.showCredits)
        #expect(viewModel.draftToMake == nil)
        viewModel.make(.video)
        #expect(viewModel.draftToMake?.kind == .video)
        viewModel.stop()
        #expect(viewModel.draftToMake == nil)
    }
}

// MARK: - Where the moods are

extension WitlyMoodTests {
    @Test("A full row of moods fills what is left between the way back and \"All\"",
          arguments: [(402, 0, 8), (375, 0, 8), (874, 62, 24)] as [(CGFloat, CGFloat, Int)])
    func fullRow(width: CGFloat, safeArea: CGFloat, count: Int) async throws {
        let row = try await moodRow((0..<count).map { "Mood \($0)" }, width: width, safeArea: safeArea, textSize: .large)
        // 12 from the edge, the button of 44 and 7 between the two.
        #expect(abs(row.minX - safeArea - 63) < 0.5)
        let end = width - safeArea - 12 - row.maxX
        #expect(end > 7 + 44 && end < 7 + 90, "\(end) for \"All\"")
        #expect(abs(row.height - WitlyDubRow.height) < 0.5)
    }
    
    @Test("A mood of one very long word takes two lines and no more, and the row starts where it always does")
    func veryLongWord() async throws {
        let largest = UIContentSizeCategory.accessibilityExtraExtraExtraLarge
        let others = (1..<8).map { "Mood \($0)" }
        let twoLines = try await moodRow(["Straight to the point"] + others, width: 375, textSize: largest)
        #expect(twoLines.height > WitlyDubRow.height + 5)
        
        // The longest that the server takes.
        let row = try await moodRow([String(repeating: "wonder", count: 7).prefix(40).capitalized] + others, width: 375, textSize: largest)
        #expect(abs(row.height - twoLines.height) < 0.5)
        #expect(abs(row.minX - 63) < 0.5)
        #expect(abs(row.maxX - twoLines.maxX) < 0.5)
    }
    
    @Test("What one types for a hint grows with the text, up to the first accessibility size, and stays on one line",
          arguments: [(.large, .large), (.extraExtraExtraLarge, .extraExtraExtraLarge), (.accessibilityMedium, .accessibilityMedium),
                      (.accessibilityExtraExtraExtraLarge, .accessibilityMedium)] as [(UIContentSizeCategory, UIContentSizeCategory)])
    func textOfAHint(textSize: UIContentSizeCategory, expected: UIContentSizeCategory) async throws {
        let viewModel = try await finishedRound()
        let card = try #require(viewModel.ideaCard)
        card.show(.hint)
        card.hint = String(repeating: "tell him yes, ", count: 10)
        let window = try await window(of: viewModel, card, size: .init(width: 402, height: 600), textSize: textSize)
        defer { window.isHidden = true }
        
        try await waitUntil { textField(in: window) != nil }
        try await Task.sleep(for: .seconds(0.5))
        let field = try #require(textField(in: window))
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: .init(preferredContentSizeCategory: expected))
        #expect(try abs(#require(field.font).pointSize - font.pointSize) < 0.5)
        #expect(field.bounds.height < 2 * font.lineHeight)
        #expect(card.dubRowHeight == (textSize.isAccessibilityCategory ? 54 : 48))
    }
    
    private func textField(in view: UIView) -> UITextField? {
        view as? UITextField ?? view.subviews.lazy.compactMap { textField(in: $0) }.first
    }
    
    /// Where the row is under the card of a round with these moods, the first of them chosen.
    private func moodRow(_ names: [String], width: CGFloat, safeArea: CGFloat = 0, textSize: UIContentSizeCategory) async throws -> CGRect {
        MoodURLProtocol.server.replies = names.enumerated().map { index, name in
            #"{"index":\#(index),"id":"r1:\#(index)","format":"text","text":"Idea \#(index)","mood":{"id":"m\#(index)","name":"\#(name)","emoji":"🙂"}}"#
        }
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.moods.count == names.count)
        viewModel.openMoods()
        
        let window = try await window(of: viewModel, card, size: .init(width: width, height: 402), safeArea: safeArea, textSize: textSize)
        defer { window.isHidden = true }
        
        try await waitUntil { sideScroller(in: window) != nil }
        // The width of the row is measured first, and then a long name wraps.
        try await Task.sleep(for: .seconds(0.5))
        let row = try #require(sideScroller(in: window))
        return row.convert(row.bounds, to: window)
    }
    
    /// The card with the moods and the line, without a chat.
    private func window(of viewModel: WitlyRoomSuggestionsViewModel, _ card: WitlyIdeaCard, size: CGSize, safeArea: CGFloat = 0,
                        textSize: UIContentSizeCategory) async throws -> UIWindow {
        let screen = try PhoneScreen(WitlyIdeaCardArea(viewModel: viewModel, card: card), size: size, textSize: textSize)
        try await screen.setSafeArea(.init(top: 62, left: safeArea, bottom: 0, right: safeArea))
        return screen.window
    }
    
    /// Of what scrolls to the side here there is only the row.
    private func sideScroller(in view: UIView) -> UIScrollView? {
        if let scroller = view as? UIScrollView, scroller.contentSize.width > scroller.bounds.width + 1, scroller.bounds.width > 0 {
            return scroller
        }
        return view.subviews.lazy.compactMap { sideScroller(in: $0) }.first
    }
}

// MARK: - The chat in a low room

extension WitlyMoodTests {
    /// The keyboard leaves less there than the card, its moods and the field have taken. `height` is between the top bar and the bottom of
    /// the screen, or the keyboard.
    enum LowRoom: CaseIterable {
        case largestText
        case smallPhone
        case onItsSide
        
        var size: CGSize {
            switch self {
            case .largestText: .init(width: 402, height: 724)
            case .smallPhone: .init(width: 375, height: 603)
            case .onItsSide: .init(width: 750, height: 320)
            }
        }
        
        var heightWithKeyboard: CGFloat {
            switch self {
            case .largestText: 422
            // The card gets no more than about a sixth of the screen there.
            case .smallPhone: 200
            case .onItsSide: 150
            }
        }
        
        var fieldHeight: CGFloat {
            self == .largestText ? 150 : 60
        }
        
        var textSize: UIContentSizeCategory {
            self == .largestText ? .accessibilityExtraExtraExtraLarge : .large
        }
    }
    
    @Test("When an idea is chosen the messages stay in sight, however little the keyboard leaves", arguments: LowRoom.allCases)
    func messagesInLowRoom(phone: LowRoom) async throws {
        let idea = String(repeating: "we let him do it on one condition: he wears the cape. ", count: 12)
        MoodURLProtocol.server.replies[0] = #"{"index":0,"id":"r1:0","format":"text","text":"\#(idea)","mood":{"id":"dry","name":"Dry","emoji":"🙂"}}"#
        // The keyboard never says that it is there, so all of this is the layout's doing.
        let viewModel = makeViewModel(keyboardWait: .seconds(3600))
        let card = try #require(viewModel.ideaCard)
        let room = Room(height: phone.size.height)
        let screen = try PhoneScreen(ChatInRoom(viewModel: viewModel, card: card, room: room, fieldHeight: phone.fieldHeight),
                                     // Higher, so that the room is clear of the clock of the phone that runs the test.
                                     size: .init(width: phone.size.width, height: phone.size.height + 200), isOnSide: phone == .onItsSide, textSize: phone.textSize)
        defer { screen.window.isHidden = true }
        try await waitUntil { card.roomHeight == phone.size.height && card.fieldHeight == phone.fieldHeight }
        
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && viewModel.isCardUp }
        // The rows and the card are measured one after the other.
        try await Task.sleep(for: .seconds(0.5))
        let height = card.heightBelowChat
        #expect(height > phone.heightWithKeyboard, "or this isn't the case that it is for")
        #expect(abs(room.endOfChat - (phone.size.height - height)) < 0.5)
        
        try viewModel.insertSuggestion(#require(viewModel.idea))
        try await waitUntil { card.heightBelowChat == phone.fieldHeight }
        try await Task.sleep(for: .seconds(0.1))
        #expect(abs(room.endOfChat - (phone.size.height - height)) < 0.5, "the messages stay until the keyboard comes")
        #expect(abs(room.endOfField - phone.size.height) < 0.5)
        
        room.height = phone.heightWithKeyboard
        try await waitUntil { card.roomHeight == phone.heightWithKeyboard }
        try await Task.sleep(for: .seconds(0.1))
        #expect(card.keptRoom != nil)
        #expect(abs(room.endOfChat - (phone.heightWithKeyboard - phone.fieldHeight)) < 0.5, "right above the field")
        #expect(abs(room.endOfField - phone.heightWithKeyboard) < 0.5)
    }
    
    @Observable
    final class Room {
        var height: CGFloat
        /// From the top bar.
        @ObservationIgnored var endOfChat: CGFloat = 0
        @ObservationIgnored var endOfField: CGFloat = 0
        
        init(height: CGFloat) {
            self.height = height
        }
    }
    
    /// As `RoomScreen` stacks them.
    private struct ChatInRoom: View {
        let viewModel: WitlyRoomSuggestionsViewModel
        let card: WitlyIdeaCard
        let room: Room
        let fieldHeight: CGFloat
        
        var body: some View {
            Color.red
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 0) {
                        WitlyIdeaCardArea(viewModel: viewModel, card: card)
                        Color.blue.frame(height: fieldHeight)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("room")).maxY } action: { room.endOfField = $0 }
                    }
                    .witlyKeepsRoom(card)
                    .background {
                        Color.clear
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("room")).minY } action: { room.endOfChat = $0 }
                    }
                }
                .witlyRoomForCard(card)
                .frame(height: room.height)
                .coordinateSpace(.named("room"))
                .frame(maxHeight: .infinity, alignment: .top)
                .onAppear { card.fieldHeight = fieldHeight }
        }
    }
}

// MARK: - The card beside a quiet line

extension WitlyMoodTests {
    @Test("Beside a quiet line the card needs room for two lines of the idea, and by itself for one", arguments: WitlyIdeaCard.Note.allCases)
    func twoLinesBesideNote(note: WitlyIdeaCard.Note) async throws {
        let (viewModel, card) = try await cardWithRoom(for: 100)
        #expect(viewModel.isIdeaShowing, "one line fits")
        #expect(card.maxHeight(isOnSide: true) == 100)
        
        card.expectIdea()
        card.roundEnded(with: note)
        card.rowHeights[.note] = 120
        card.roomHeight = 60 + 18 + 120 + 145
        #expect(!viewModel.isIdeaShowing, "one line of the two would fit")
        #expect(viewModel.fieldMascot == .idea)
        #expect(viewModel.fieldMascotLabel(.dub) == "Dub, show reply ideas")
        
        card.roomHeight = 60 + 18 + 120 + 146
        #expect(viewModel.isIdeaShowing)
        #expect(card.maxHeight(isOnSide: true) == 146)
        #expect(card.maxHeight(isOnSide: false) == 146, "also where that is more than its share of the room")
        #expect(!card.hasRoomForMoods(isOnSide: true), "the two lines come before the moods")
    }
    
    @Test("An idea of one line shows beside a quiet line where that line fits")
    func oneLineBesideNote() async throws {
        let (viewModel, card) = try await cardWithRoom(for: 100)
        card.leastHeightBesideNote = 83
        card.expectIdea()
        card.roundEnded(with: .outOfCredits)
        card.rowHeights[.note] = 120
        card.roomHeight = 60 + 18 + 120 + 83
        #expect(viewModel.isIdeaShowing)
        #expect(card.maxHeight(isOnSide: true) == 83)
    }
    
    @Test("The card comes when the quiet line goes, by itself or for a tap on the mascot", arguments: [true, false])
    func cardAfterNote(isTap: Bool) async throws {
        let (viewModel, card) = try await cardWithRoom(for: 100)
        card.expectIdea()
        card.roundEnded(with: .outOfCredits)
        card.rowHeights[.note] = 1
        #expect(!viewModel.isIdeaShowing, "99 are left for the card")
        
        if isTap {
            viewModel.fieldMascotTapped()
        } else {
            card.clearNote()
        }
        #expect(card.note == nil)
        #expect(viewModel.isIdeaShowing)
        #expect(!viewModel.isMascotMenuPresented)
        #expect(card.maxHeight(isOnSide: true) == 100, "one line is enough again")
    }
    
    @Test("On the smallest iPhone with the largest text a short idea is whole beside the line about credits, and a longer one shows two lines or nothing",
          arguments: [("deal", 1), ("six minutes. someone warn the neighbours", 2)] as [(String, Int)])
    func realCardBesideNote(idea: String, lines: Int) async throws {
        MoodURLProtocol.server.replies = [#"{"index":0,"id":"r1:0","format":"text","text":"\#(idea)","mood":{"id":"dry","name":"Dry","emoji":"🙂"}}"#]
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        // Higher than the phone, so that all of it is there whatever the room is said to be.
        let window = try await window(of: viewModel, card, size: .init(width: 375, height: 1200), textSize: .accessibilityExtraExtraExtraLarge)
        defer { window.isHidden = true }
        try await waitUntil { card.leastHeightBesideNote != nil && card.leastHeight > 48 }
        #expect(card.note == nil, "it is measured before a line comes")
        
        let least = try #require(card.leastHeightBesideNote)
        let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        let line = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).witlyTextLine
        // 10 above the text and 10 below it.
        let expected = CGFloat(lines) * line + 20
        #expect(abs(least - expected) < 4)
        
        card.fieldHeight = 60
        card.expectIdea()
        card.roundEnded(with: .outOfCredits)
        try await waitUntil { card.rowHeights[.note, default: 0] > 0 }
        try await Task.sleep(for: .seconds(0.5))
        let noteHeight = try #require(card.rowHeights[.note])
        let room = 60 + noteHeight + WitlyIdeaCard.spaceAbove + WitlyIdeaCard.spaceBelow + least
        card.roomHeight = room - 1
        #expect(!viewModel.isIdeaShowing)
        
        card.roomHeight = room + 0.1
        #expect(viewModel.isIdeaShowing)
        try await Task.sleep(for: .seconds(0.5))
        #expect(viewModel.isIdeaShowing)
        let scroller = scroller(in: window)
        // Only what scrolls has the fade.
        #expect((scroller != nil) == (lines > 1))
        if let scroller {
            let height = 2 * line
            #expect(abs(scroller.bounds.height - height) < 4)
        }
    }
    
    /// On an iPhone on its side, where the card gets all the room there is. One line of the idea makes a card of 83, and two one of 146.
    private func cardWithRoom(for height: CGFloat) async throws -> (WitlyRoomSuggestionsViewModel, WitlyIdeaCard) {
        let viewModel = makeViewModel()
        let card = try #require(viewModel.ideaCard)
        card.isOnSide = true
        card.fieldHeight = 60
        card.leastHeight = 83
        card.leastHeightBesideNote = 146
        card.leastNoteHeights = [:]
        card.roomHeight = 60 + 18 + height
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        return (viewModel, card)
    }
    
    /// The line about credits fits here, so only the card can scroll.
    private func scroller(in view: UIView) -> UIScrollView? {
        if let scroller = view as? UIScrollView, scroller.bounds.height > 0 {
            return scroller
        }
        return view.subviews.lazy.compactMap { scroller(in: $0) }.first
    }
}

// MARK: - The menus

extension WitlyMoodTests {
    @Test("A hint in the menu of a held mascot makes a new round too. Without words it only opens the field, and costs nothing")
    func heldMenuHint() async throws {
        let viewModel = try await finishedRound()
        let card = try #require(viewModel.ideaCard)
        viewModel.fieldMascotHeld()
        card.menuHint = "  "
        viewModel.sendHint()
        #expect(card.isMenuShown)
        #expect(card.isHintFocused)
        #expect(viewModel.state.phase == .ready)
        
        card.menuHint = " Tell him yes "
        viewModel.sendHint()
        #expect(!card.isMenuShown)
        #expect(viewModel.state.phase == .generating)
        viewModel.sendHint()
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.isIdeaShowing)
        #expect(MoodURLProtocol.server.asked.count == 2)
        let request = try #require(requests().last)
        #expect((request["variables"] as? [String: Any])?["draft_text"] as? String == "Tell him yes")
    }
    
    @Test("A hint in that menu waits in the row while something is being made, and the one that was in the row isn't lost before")
    func heldMenuHintWaits() async throws {
        let viewModel = try await finishedRound()
        let card = try #require(viewModel.ideaCard)
        card.hint = "Ask about Friday"
        viewModel.fieldMascotHeld()
        #expect(card.menuHint.isEmpty)
        #expect(card.hint == "Ask about Friday")
        card.closeMenu()
        
        viewModel.generate()
        viewModel.fieldMascotHeld()
        #expect(viewModel.livelySituation.isMenuShown)
        card.menuHint = "Tell him yes"
        viewModel.sendHint()
        #expect(!card.isMenuShown)
        #expect(card.hint == "Tell him yes")
        #expect(card.row == .hint)
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(MoodURLProtocol.server.asked.count == 2)
    }
    
    @Test("The rows of a held mascot lead to their pages at once, only the first counts, and none costs anything")
    func heldMenuPages() {
        let viewModel = makeViewModel()
        var opened: [WitlyChatMenuItem] = []
        viewModel.onMenuItem = { opened.append($0) }
        for row in [WitlyMascotCardRow.chat, .ask] {
            viewModel.fieldMascotHeld()
            viewModel.choose(row)
            viewModel.choose(WitlyMascotCardRow.popular)
        }
        #expect(opened == [.witly, .ask])
        #expect(!viewModel.isPopularUp)
        
        viewModel.fieldMascotHeld()
        viewModel.choose(WitlyMascotCardRow.make)
        #expect(viewModel.isMakePresented)
        #expect(viewModel.assistant.isPanelPresented)
        viewModel.stop()
        #expect(!viewModel.isMakePresented)
        #expect(viewModel.state.phase == .idle)
    }
    
    @Test("Only one menu is open at a time, and leaving the chat closes it")
    func oneMenu() {
        let viewModel = makeViewModel()
        var opened: [WitlyChatMenuItem] = []
        viewModel.onMenuItem = { opened.append($0) }
        viewModel.fieldMascotHeld()
        viewModel.openChatMenu()
        #expect(viewModel.isChatMenuShown)
        #expect(viewModel.ideaCard?.isMenuShown == false)
        viewModel.fieldMascotHeld()
        #expect(!viewModel.isChatMenuShown)
        #expect(viewModel.ideaCard?.isMenuShown == true)
        viewModel.closeMenus()
        #expect(viewModel.ideaCard?.isMenuShown == false)
        
        viewModel.openChatMenu()
        viewModel.choose(WitlyChatMenuItem.media)
        viewModel.choose(WitlyChatMenuItem.info)
        #expect(opened == [.media])
        viewModel.openChatMenu()
        viewModel.stop()
        #expect(!viewModel.isChatMenuShown)
    }
}

/// The screen of a phone of any size, with a safe area of its own, so that neither depends on the phone that runs the test. A window of that
/// size isn't enough: on an iPhone 17 with iOS 27.3 one of 874 x 402 is as high as the phone held upright.
@MainActor
private final class PhoneScreen {
    /// Larger than any iPhone, upright and on its side. The screen is at its left, and `top` lower.
    let window: UIWindow
    private let size: CGSize
    private let screen = UIViewController()
    /// Below the clock of the phone that runs the test. It would count for the safe area, and can be higher than the clock here.
    static let top: CGFloat = 100
    
    init(_ content: some View, size: CGSize, isOnSide: Bool = false, textSize: UIContentSizeCategory) throws {
        window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: 1000, height: 1400)
        self.size = size
        let root = UIViewController()
        window.rootViewController = root
        root.addChild(screen)
        screen.view.autoresizingMask = []
        screen.view.frame = CGRect(origin: .init(x: 0, y: Self.top), size: size)
        root.view.addSubview(screen.view)
        screen.didMove(toParent: root)
        screen.traitOverrides.verticalSizeClass = isOnSide ? .compact : .regular
        screen.traitOverrides.horizontalSizeClass = .compact
        screen.traitOverrides.preferredContentSizeCategory = textSize
        
        let controller = UIHostingController(rootView: content)
        // Not the keyboard of the phone that runs the test, which another test may have opened.
        controller.safeAreaRegions = .container
        screen.addChild(controller)
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        controller.view.frame = screen.view.bounds
        screen.view.addSubview(controller.view)
        controller.didMove(toParent: screen)
        window.isHidden = false
    }
    
    /// What the window has there already is part of it.
    func setSafeArea(_ safeArea: UIEdgeInsets) async throws {
        for _ in 0..<5 where screen.view.safeAreaInsets != safeArea {
            let current = screen.view.safeAreaInsets
            screen.additionalSafeAreaInsets.top += safeArea.top - current.top
            screen.additionalSafeAreaInsets.left += safeArea.left - current.left
            screen.additionalSafeAreaInsets.bottom += safeArea.bottom - current.bottom
            screen.additionalSafeAreaInsets.right += safeArea.right - current.right
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
        }
        try #require(screen.view.safeAreaInsets == safeArea)
        try #require(screen.view.frame == CGRect(origin: .init(x: 0, y: Self.top), size: size))
    }
}

/// Answers a round, and a request for one more, as `server` says.
private final nonisolated class MoodURLProtocol: URLProtocol {
    struct Server {
        var replies = [#"{"index":0,"id":"r1:0","format":"text","text":"First","mood":{"id":"dry","name":"Dry","emoji":"🙂"}}"#,
                       #"{"index":1,"id":"r1:1","format":"text","text":"Second","mood":{"id":"kind","name":"Kind","emoji":"🙂"}}"#,
                       #"{"index":2,"id":"r1:2","format":"text","text":"Third","mood":{"id":"daft","name":"Daft","emoji":"🙂"}}"#]
        /// In place of `replies`.
        var repliesEvents: String?
        /// How long the answer to `POST /suggestions` takes.
        var askDelay: TimeInterval = 0
        /// How often the connection is lost while they are read.
        var repliesLosses = 0
        /// The first of them comes, and the connection is lost once this is false again.
        var isLossHeld = false
        /// What a lost connection looks like.
        var loss = URLError.Code.networkConnectionLost
        var moreStatus = 202
        var more = #"{"index":0,"id":"r2:0","format":"text","text":"One more","mood":{"id":"dry","name":"Dry","emoji":"🙂"}}"#
        /// In place of `more`.
        var moreEvents: String?
        var moreDelay: TimeInterval = 0
        var moreLosses = 0
        /// In the catalog.
        var moodsLeft = ["dry", "kind", "daft"]
        /// The bodies of `POST /suggestions`.
        var asked: [Data] = []
        /// The keys of the streams that were read.
        var read: [String] = []
    }
    
    private static let state = OSAllocatedUnfairLock(initialState: Server())
    
    static var server: Server {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        let server = Self.server
        switch request.url?.path() ?? "" {
        case let path where path.hasSuffix("/suggestions"):
            let body = Self.body(of: request)
            Self.state.withLock { $0.asked.append(body) }
            Thread.sleep(forTimeInterval: server.askDelay)
            let isOneMore = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["mood"] != nil
            switch isOneMore ? server.moreStatus : 202 {
            case 202: answer(202, #"{"task_id":"t1","stream_key":"\#(isOneMore ? "more" : "replies")","request_id":"r1"}"#)
            case 409: answer(409, #"{"detail":{"code":"mood_gone","message":"This mood isn't available any more"}}"#)
            case 402: answer(402, #"{"detail":{"code":"credit_exceeded","message":"Token budget exceeded"}}"#)
            case let status: answer(status, "{}")
            }
        case let path where path.hasSuffix("/ai/stream/replies"):
            Self.state.withLock { $0.read.append("replies") }
            guard server.repliesLosses == 0 else {
                Self.state.withLock { $0.repliesLosses -= 1 }
                if server.isLossHeld {
                    send(200, server.replies.prefix(1).map(Self.event).joined())
                }
                return loseConnectionOnceReleased()
            }
            answer(200, server.repliesEvents ?? Self.stream(server.replies))
        case let path where path.hasSuffix("/ai/stream/more"):
            Self.state.withLock { $0.read.append("more") }
            guard server.moreLosses == 0 else {
                Self.state.withLock { $0.moreLosses -= 1 }
                return loseConnection()
            }
            Thread.sleep(forTimeInterval: server.moreDelay)
            answer(200, server.moreEvents ?? Self.stream([server.more]))
        case let path where path.hasSuffix("/ai/catalog"):
            let moods = server.moodsLeft.map { #"{"id":"\#($0)","name":"\#($0)","emoji":"🙂"}"# }.joined(separator: ",")
            answer(200, #"{"prompts":[{"feature":"suggestions/me_wittier","is_default":true,"moods":[\#(moods)]}]}"#)
        default:
            answer(404, "")
        }
    }
    
    override func stopLoading() {
        NSObject.cancelPreviousPerformRequests(withTarget: self)
    }
    
    private func answer(_ status: Int, _ body: String) {
        send(status, body)
        client?.urlProtocolDidFinishLoading(self)
    }
    
    /// With a type, or the system holds the first bytes back to guess one.
    private func send(_ status: Int, _ body: String) {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                                                    headerFields: ["Content-Type": "text/event-stream"]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
    }
    
    /// All requests share a thread, so it can't wait there.
    @objc private func loseConnectionOnceReleased() {
        guard !Self.server.isLossHeld else { return perform(#selector(loseConnectionOnceReleased), with: nil, afterDelay: 0.02) }
        loseConnection()
    }
    
    private func loseConnection() {
        client?.urlProtocol(self, didFailWithError: URLError(Self.server.loss))
    }
    
    private static func stream(_ cards: [String]) -> String {
        cards.map(event).joined() + "event: done\ndata: {\"total\":\(cards.count),\"tokens_used\":0}\n\n"
    }
    
    private static func event(_ card: String) -> String {
        "event: suggestion\ndata: \(card)\n\n"
    }
    
    /// A request's body reaches a `URLProtocol` as a stream.
    private static func body(of request: URLRequest) -> Data {
        guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }
        stream.open()
        defer { stream.close() }
        var body = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            body.append(contentsOf: buffer.prefix(count))
        }
        return body
    }
}

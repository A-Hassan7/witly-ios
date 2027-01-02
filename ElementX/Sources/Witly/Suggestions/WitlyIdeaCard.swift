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
    enum Note: CaseIterable {
        case nothing
        case failed
        case outOfCredits
        /// One more idea was asked for in a mood that the server has switched off.
        case moodGone
    }
    
    /// What the user had written, with its mentions and formatting.
    private enum Draft {
        case plain(NSAttributedString)
        case formatted(html: String)
    }
    
    /// The height of all that is below the chat, as it was with the card.
    ///
    /// The layout keeps it only until the keyboard makes the room lower. So the field and the messages go to their places above the keyboard in
    /// one movement, the keyboard's. A change of its own, however soon after the keyboard's, would first send the messages too far up.
    nonisolated struct KeptRoom: Equatable {
        let height: CGFloat
        /// The `roomHeight` of that moment.
        let roomHeight: CGFloat?
        
        /// - Parameter room: The same as it is now. SwiftUI asks twice: first with the room, and when it places the view, with the height that it
        ///   got for an answer. That has to stay the same, or the field would stand at the upper end of what is kept.
        func height(in room: CGFloat?) -> CGFloat {
            guard let roomHeight, let room else { return height }
            let isWhole = room > roomHeight - 0.5
            let isAnswer = abs(room - height) < 0.2
            return isWhole || isAnswer ? height : 0
        }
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
    
    private(set) var isOpen = false {
        didSet {
            guard isOpen != oldValue else { return }
            if isOpen {
                if row != .makeAndSuggestions {
                    row = .makeAndSuggestions
                }
                comeUp()
            } else {
                isThinking = false
                goDown()
            }
            onChange?()
        }
    }
    
    /// What the row under the card has. Each tap on the mascot starts with the first.
    nonisolated enum Row: Hashable {
        case makeAndSuggestions
        case moods
        /// What can be made.
        case make
        case hint
    }
    
    private(set) var row = Row.makeAndSuggestions {
        didSet {
            // Its field goes without saying that it has lost the cursor.
            if row != .hint {
                isRowHintFocused = false
            }
            changed(from: oldValue, to: row)
        }
    }
    
    /// Whether the cursor is in the field for a hint in the row. `isHintFocused` is that of the menu.
    var isRowHintFocused = false
    /// What the user has written for a hint and not sent yet. It stays when the card goes, as with a new message in the chat.
    var hint = ""
    /// The card is open for an idea that isn't there yet.
    @ObservationIgnored private(set) var isThinking = false
    
    /// Whether the card, its moods and the stickers stand there, and the messages make room for them. All of that starts together, a moment
    /// after the card was opened: the mascot moves first.
    private(set) var isUp = false {
        didSet { changed(from: oldValue, to: isUp) }
    }
    
    /// Whether the card goes without shrinking into the mascot, as its words are in the field now.
    @ObservationIgnored private(set) var goesAtOnce = false
    /// From the moment an idea is chosen until the keyboard is there. Without it the messages would drop into the place of the card, and
    /// then rise with the keyboard.
    private(set) var keptRoom: KeptRoom?
    /// The same as it is now. Set by `witlyKeepsRoom(_:)`.
    @ObservationIgnored var heightBelowChat: CGFloat = 0
    private(set) var note: Note? {
        didSet { changed(from: oldValue, to: note) }
    }
    
    /// One that came while there was no room for it, for VoiceOver to say at once.
    private(set) var noteToSay: Note? {
        didSet { changed(from: oldValue, to: noteToSay) }
    }
    
    private(set) var isFieldFree = true {
        didSet { changed(from: oldValue, to: isFieldFree) }
    }
    
    private(set) var isFieldFocused = false {
        didSet { changed(from: oldValue, to: isFieldFocused) }
    }
    
    /// Whether the row under the card has "Make". Only with the Make sheet: today's tool has no field for the words of a meme.
    var offersMaking = WitlyRedesign.showsMakeSheet {
        didSet { changed(from: oldValue, to: offersMaking) }
    }
    
    /// Whether ideas for pictures peek out beside the card. The row has their place now, so there they show only on made-up data. The server is
    /// still asked for them, for the Make sheet.
    var showsStickers = WitlyIdeaCard.newCardsShowStickers {
        didSet { changed(from: oldValue, to: showsStickers) }
    }
    
    /// Changed only by the made-up app with stickers, which can't reach the card of its chat.
    static var newCardsShowStickers = false
    /// A warning about someone's identity shows above the message field. A joke next to it would make it look like one. Set by
    /// `WitlyIdeaStickersContainer`.
    var hasWarning = false {
        didSet { changed(from: oldValue, to: hasWarning) }
    }
    
    /// Not in a chat that is only for reading or was replaced. No round starts there, as it costs credits and an idea has nowhere
    /// to go. Set by `witlyMessageField(_:hasField:isShown:)` too, as it can change.
    var hasField = true {
        didSet {
            closeMenuWithoutField()
            changed(from: oldValue, to: hasField)
        }
    }
    
    /// Not while messages are selected. Set by `witlyMessageField(_:hasField:isShown:)`.
    var isFieldShown = true {
        didSet {
            closeMenuWithoutField()
            changed(from: oldValue, to: isFieldShown)
        }
    }
    
    /// Other things between the chat and the message field.
    enum Neighbour {
        /// About somebody's identity.
        case warning
        /// What `WitlyMessageFieldArea` has above the card, such as "Not encrypted".
        case notices
        /// The pill about what is being made. It floats over the chat, and the card stays below it.
        case making
        /// What there is to say under the card, or in its place.
        case note
    }
    
    /// Between the top bar and the keyboard or the end of the screen, for the chat and all that is below it. Set by
    /// `witlyRoomForCard(_:)`. It doesn't change with what stands in it, even where that doesn't fit.
    var roomHeight: CGFloat? {
        willSet { waitWithoutRoom() }
        didSet { changed(from: oldValue, to: roomHeight) }
    }
    
    /// Of the message field. Set by `witlyMessageField(_:hasField:isShown:)`. On an iPhone on its side with large text the field
    /// takes what the card leaves, two lines or one. That can't go back and forth: a lower field only allows a higher card, which
    /// leaves the field no more. But the field may stay at one line until the card closes. It doesn't change while the field is gone for a hint.
    var fieldHeight: CGFloat = 0 {
        didSet { changed(from: oldValue, to: fieldHeight) }
    }
    
    /// Of the whole screen, whatever the keyboard covers. Set by `witlyRoomForCard(_:)`.
    var phoneHeight: CGFloat? {
        didSet { changed(from: oldValue, to: phoneHeight) }
    }
    
    /// One of the five accessibility text sizes. Set by `WitlyIdeaCardArea`.
    var hasLargestText = false {
        didSet { changed(from: oldValue, to: hasLargestText) }
    }
    
    /// Set by `witlyRowAboveCard(_:_:)`.
    var rowHeights: [Neighbour: CGFloat] = [:] {
        didSet {
            if let note, let height = rowHeights[.note], height > 0, height != oldValue[.note] {
                knownNoteHeights[note] = height
            }
            changed(from: oldValue, to: rowHeights)
        }
    }
    
    /// Of the notes that have shown, for the moment in which one comes back and isn't measured yet. Without it a card without room would
    /// show for that long.
    @ObservationIgnored private var knownNoteHeights: [Note: CGFloat] = [:]
    /// Of a card with one whole line of any idea of the round. Set by `WitlyIdeaCardArea`, as it depends on the text size.
    var leastHeight: CGFloat = 48 {
        didSet { changed(from: oldValue, to: leastHeight) }
    }
    
    /// Of a card with two whole lines of the idea that is on it, or with all of a shorter one. Beside a note it doesn't show with less, as one
    /// word of a longer idea says nothing. Set by `WitlyIdeaCardArea` as well, and nil until it is measured.
    var leastHeightBesideNote: CGFloat? {
        didSet { changed(from: oldValue, to: leastHeightBesideNote) }
    }
    
    /// Of each note with one whole line and its button. Set by `WitlyIdeaCardArea` too.
    var leastNoteHeights: [Note: CGFloat] = [:] {
        didSet { changed(from: oldValue, to: leastNoteHeights) }
    }
    
    /// An iPhone on its side, where the keyboard leaves no room for anything but the message field. Set by `WitlyIdeaCardArea` too.
    var isOnSide = false {
        didSet {
            if isOnSide {
                closePopular()
            }
            changed(from: oldValue, to: isOnSide)
        }
    }
    
    /// A long idea gets at most 60% of the room above the field and about a sixth of the screen, so that some of the chat stays in sight. On
    /// an iPhone on its side that is too little for a few words of large text, so there it may go up to the top bar. The largest text sizes
    /// have only the first limit.
    func maxHeight(isOnSide: Bool) -> CGFloat? {
        limited(share(isOnSide: isOnSide), isOnSide: isOnSide)
    }
    
    /// The same with the row under it, so that the two take no more of the room than a card by itself.
    func maxHeightAboveMoods(isOnSide: Bool) -> CGFloat? {
        limited(share(isOnSide: isOnSide).map { $0 - dubRowHeight - WitlyDubRow.spaceBelow }, isOnSide: isOnSide)
    }
    
    private func limited(_ height: CGFloat?, isOnSide: Bool) -> CGFloat? {
        guard let height else { return nil }
        guard !isOnSide, !hasLargestText, let phoneHeight else { return max(leastHeightNow, height) }
        return max(leastHeightNow, min(height, phoneHeight * (phoneHeight <= 620 ? 0.2 : 0.17)))
    }
    
    /// Whether the row fits under one whole line, and beside a note under two, or all of a shorter idea. On a small iPhone with the largest
    /// text and the keyboard open it doesn't, for example. The swipe and the menu of the mascot are there all the same.
    func hasRoomForMoods(isOnSide: Bool) -> Bool {
        share(isOnSide: isOnSide).map { $0 >= leastHeightNow + Self.moodsHeight } ?? true
    }
    
    /// Whether one whole line and the whole message field fit, and beside a note two lines, or all of a shorter idea. With the keyboard
    /// open on an iPhone on its side they don't, or with a note in large text. Then the card stays away until there is room.
    var hasRoom: Bool {
        hasRoom(for: leastHeightNow, besideNote: noteHeight)
    }
    
    /// Whether a tap can bring that room, as it takes the note and the keyboard away.
    var canGetRoom: Bool {
        isFieldFocused || hasRoomWithoutNote
    }
    
    /// Not with the keyboard open on an iPhone on its side. The note is there once the keyboard is gone.
    var hasRoomForNote: Bool {
        guard let note, let roomWithoutNote else { return true }
        return roomWithoutNote >= leastNoteHeights[note, default: 72]
    }
    
    /// Whether a tap on the mascot brings a note, as it takes the keyboard away.
    var hasWaitingNote: Bool {
        note != nil && !hasRoomForNote && isFieldFocused && canTakeIdea
    }
    
    /// The text of a note scrolls when it is higher, so that it never pushes the message field away. The card doesn't count, as it gives
    /// way to the note.
    var maxNoteHeight: CGFloat? {
        roomWithoutNote
    }
    
    /// Around the card.
    static let spaceAbove: CGFloat = 10
    static let spaceBelow: CGFloat = 8
    private static let moodsHeight = WitlyDubRow.height + WitlyDubRow.spaceBelow
    
    /// Of the row as it is now. At the accessibility text sizes the field for a hint is higher, as its text is larger there, but not where one
    /// line of the idea and the message field would then no longer fit.
    var dubRowHeight: CGFloat {
        guard row == .hint, hasLargestText else { return WitlyDubRow.height }
        guard let roomWithoutNote else { return WitlyDubRow.largestHintHeight }
        let room = roomWithoutNote - noteHeight - (isLowCreditsLineThere ? lowCreditsHeight : 0)
        let needed = leastHeightNow + Self.spaceAbove + Self.spaceBelow + WitlyDubRow.largestHintHeight + WitlyDubRow.spaceBelow
        return room >= needed ? WitlyDubRow.largestHintHeight : WitlyDubRow.height
    }
    
    private var hasRoomWithoutNote: Bool {
        hasRoom(for: leastHeight, besideNote: 0)
    }
    
    private func hasRoom(for leastHeight: CGFloat, besideNote noteHeight: CGFloat) -> Bool {
        roomWithoutNote.map { $0 - noteHeight >= leastHeight + Self.spaceAbove + Self.spaceBelow } ?? true
    }
    
    /// Around the menu of the mascot.
    static let spaceAboveMenu: CGFloat = 10
    static let spaceBelowMenu: CGFloat = 14
    /// Of the chat, as long as the whole menu fits under it.
    private static let chatAboveMenu: CGFloat = 88
    /// With all its rows and the field, at the usual text size.
    private static let wholeMenuHeight: CGFloat = 270
    /// Its field and a few rows, which scroll.
    private static let leastMenuHeight: CGFloat = 180
    /// Its field alone.
    private var hintHeight: CGFloat {
        hasLargestText ? 80 : 58
    }
    
    /// The row by itself, with the space above it.
    private static let rowHeight = moodsHeight + spaceBelow
    
    /// While the user writes a hint in the menu or in the row, and the keyboard leaves no room for that field and the message field: on an iPhone
    /// on its side, where the hint would go under the top bar. The message field is gone until then, and the menu is only the field for the hint.
    var isHintInPlaceOfField: Bool {
        guard let roomWithoutNote, let menuRoom else { return false }
        if isMenuShown {
            return isHintFocused && menuRoom < hintHeight
        }
        return isOpen && row == .hint && isRowHintFocused && roomWithoutNote < Self.rowHeight
    }
    
    /// Its rows scroll when it would be higher. The message field stays whole, or is gone.
    var maxMenuHeight: CGFloat? {
        guard !isHintInPlaceOfField else { return hintHeight }
        return menuRoom.map { max($0 - Self.chatAboveMenu, min($0, Self.wholeMenuHeight), hintHeight) }
    }
    
    private var menuRoom: CGFloat? {
        roomWithoutNote.map { $0 - Self.spaceAboveMenu - Self.spaceBelowMenu }
    }
    
    /// The card with popular memes and GIFs is never lower.
    private static let leastPopularHeight: CGFloat = 250
    
    /// Around the card with popular memes and GIFs.
    static let spaceAroundPopular: CGFloat = 10
    
    /// Of the card with popular memes and GIFs: 40% of the screen, with some of the chat above it. With the largest text it goes up to the top bar.
    /// - Parameter quoteHeight: Of the message above it that it was opened for.
    func popularHeight(below quoteHeight: CGFloat = 0) -> CGFloat {
        guard let roomWithoutNote else { return Self.leastPopularHeight }
        let room = roomWithoutNote - 2 * Self.spaceAroundPopular - quoteHeight
        guard !hasLargestText, let phoneHeight else { return max(Self.leastPopularHeight, room) }
        return max(Self.leastPopularHeight, min(phoneHeight * 0.4, room - Self.chatAboveMenu))
    }
    
    /// Whether the row fits under the note that stands in place of a reply.
    var hasRoomForRowUnderNote: Bool {
        guard note != nil, hasRoomForNote else { return false }
        return roomWithoutNote.map { $0 - noteHeight >= Self.rowHeight } ?? true
    }
    
    private var leastHeightNow: CGFloat {
        guard note != nil, hasRoomForNote else { return leastHeight }
        return leastHeightBesideNote ?? leastHeight
    }
    
    private var noteHeight: CGFloat {
        guard let note, hasRoomForNote else { return 0 }
        if let height = rowHeights[.note], height > 0 {
            return height
        }
        return knownNoteHeights[note] ?? leastNoteHeights[note, default: 0]
    }
    
    private var roomWithoutNote: CGFloat? {
        roomHeight.map { $0 - fieldHeight - rowHeights.filter { $0.key != .note }.values.reduce(0, +) }
    }
    
    /// Of the room, for the card and the moods.
    private func share(isOnSide: Bool) -> CGFloat? {
        roomWithoutNote.map { share(of: $0 - noteHeight - (isLowCreditsLineThere ? lowCreditsHeight : 0), isOnSide: isOnSide) }
    }
    
    private func share(of room: CGFloat, isOnSide: Bool) -> CGFloat {
        isOnSide ? room - Self.spaceAbove - Self.spaceBelow : room * 0.6
    }
    
    /// Whether an idea could go into the field now. Without that there is no card, and nothing to say in its place either.
    var canTakeIdea: Bool {
        isFieldFree && isFieldShown && hasField
    }
    
    /// Whether to show the hint. Element's formatting editor has one of its own.
    private(set) var needsHint = true {
        didSet { changed(from: oldValue, to: needsHint) }
    }
    
    var hasReplacedDraft: Bool {
        replacedDraft != nil
    }
    
    /// The user hasn't seen the idea yet. The card stays away until they tap the mascot, which has the face for it meanwhile.
    private(set) var isWaiting = false {
        didSet { changed(from: oldValue, to: isWaiting) }
    }
    
    /// The user has sent something after using an idea of this round, so the card has no more to offer: the others are for a message that is answered.
    /// "Get an idea" in the menu of the mascot makes a new round.
    private(set) var isDone = false {
        didSet { changed(from: oldValue, to: isDone) }
    }
    
    /// "AI credits are running low", for a moment.
    private(set) var saysCreditsAreLow = false {
        didSet { changed(from: oldValue, to: saysCreditsAreLow) }
    }
    
    /// Of that line, with the space around it. Set by `WitlyIdeaCardArea`, before it shows.
    var lowCreditsHeight: CGFloat = 66 {
        didSet { changed(from: oldValue, to: lowCreditsHeight) }
    }
    
    /// Whether it has its place above the card now.
    var isLowCreditsLineThere: Bool {
        saysCreditsAreLow && hasRoomForLowCredits
    }
    
    /// Nothing gives way to it: neither the card nor the row under it, and a note comes first.
    var hasRoomForLowCredits: Bool {
        guard note == nil else { return false }
        guard let roomWithoutNote else { return true }
        let room = roomWithoutNote - lowCreditsHeight
        let leastWithRow = leastHeight + Self.moodsHeight
        let hasRow = share(of: roomWithoutNote, isOnSide: isOnSide) >= leastWithRow
        return room >= leastHeight + Self.spaceAbove + Self.spaceBelow && (!hasRow || share(of: room, isOnSide: isOnSide) >= leastWithRow)
    }
    
    /// For the log: what `hasRoomForLowCredits` goes by.
    var lowCreditsMeasures: String {
        "room: \(roomWithoutNote.map { "\(Int($0))" } ?? "not measured"), card: \(Int(leastHeight)), line: \(Int(lowCreditsHeight)), note: \(note != nil)"
    }
    
    /// Another page is on top of the chat, or it was closed.
    @ObservationIgnored private(set) var isPageGone = false
    /// The `WitlyIdeaCardArea` that appeared last.
    @ObservationIgnored private var area: AnyHashable?
    
    /// Also by a sheet of any kind.
    var isChatCovered: Bool {
        isPageGone || lively.isCovered()
    }
    
    /// - Parameter area: Which view it is. The chat can be built anew with the same card, as when a window gets wider, and the new view can appear
    ///   before the old one has gone.
    func appeared(area: AnyHashable) {
        self.area = area
        isPageGone = false
    }
    
    func disappeared(area: AnyHashable) {
        guard area == self.area else { return }
        isPageGone = true
    }
    
    /// Whether the menu of the mascot is there, in place of the card. An idea that comes meanwhile waits.
    private(set) var isMenuShown = false {
        didSet { changed(from: oldValue, to: isMenuShown) }
    }
    
    /// Whether popular memes and GIFs stand in place of the card, the row and a note. Those stay as they are behind it, for the way back.
    private(set) var isPopularShown = false {
        didSet { changed(from: oldValue, to: isPopularShown) }
    }
    
    let menuSlide = WitlyMenuSlide()
    /// The middle of the mascot on the screen, for the tip of its menu.
    var mascotX: CGFloat?
    /// What is in the field of the menu. It goes with the menu, unlike `hint`.
    var menuHint = ""
    var isHintFocused = false
    /// The menu has closed while its hint had the place of the message field, so the mascot in that field is a new one.
    @ObservationIgnored private var hasMascotToFocus = false
    
    /// The card comes up, by itself or after a tap.
    @ObservationIgnored var onOpen: (() -> Void)?
    /// Something that the views of the card go by has changed, and has its new value already.
    @ObservationIgnored var onChange: (() -> Void)?
    /// An idea was put into the field, or taken back with Undo.
    @ObservationIgnored var onUse: ((Bool) -> Void)?
    /// The user closed the card without choosing an idea.
    @ObservationIgnored var onPutAway: (() -> Void)?
    /// During `onPutAway`, which can give the field back the reply that was there before.
    @ObservationIgnored private(set) var isPuttingAway = false
    /// Ideas that were put away show again, so the field has to reply to their message again.
    @ObservationIgnored var onBringBack: (() -> Void)?
    
    /// The card moves the chat up, which must not happen while the user reads further up. Set by `WitlyIdeaStickersContainer`.
    @ObservationIgnored var isChatAtBottom = true {
        didSet { lively.isReading = !isChatAtBottom }
    }
    
    /// How the mascot in the field moves.
    @ObservationIgnored let lively = WitlyLivelyDirector()
    /// Whether there is anything in the field, also a space.
    private(set) var hasDraft = false {
        didSet { changed(from: oldValue, to: hasDraft) }
    }
    
    /// The words left the field a moment ago.
    var hasJustSent: Bool {
        emptiedAt.map { $0.duration(to: .now) < .seconds(2) } ?? false
    }
    
    @ObservationIgnored private var emptiedAt: ContinuousClock.Instant?
    /// For as long as it can be brought back.
    private var replacedDraft: Draft? {
        didSet { changed(from: oldValue != nil, to: replacedDraft != nil) }
    }
    
    @ObservationIgnored private var replacedDraftTask: Task<Void, Never>?
    /// The idea that is in the field now, as the field has it.
    @ObservationIgnored private var insertedText: String?
    /// The user asked for the round, and has done nothing else since.
    @ObservationIgnored private var isExpected = false
    /// The same, but typing doesn't end it. On an iPhone on its side there is an answer even then.
    @ObservationIgnored private var isAsked = false
    /// The round is for a message that came in while the user had the chat open.
    @ObservationIgnored private var isForNews = false
    @ObservationIgnored private var isAnswered = false
    /// One of this round's ideas was put into the field, and not taken back.
    @ObservationIgnored private var hasUsedIdea = false {
        didSet { onUse?(hasUsedIdea) }
    }
    
    @ObservationIgnored private var field = Field()
    @ObservationIgnored private var isInserting = false
    /// When the card put the keyboard away. Nil once the user is in the field again.
    @ObservationIgnored private var keyboardPutAwayAt: ContinuousClock.Instant?
    @ObservationIgnored private let composer: ComposerToolbarViewModelType.Context
    @ObservationIgnored private let undoStay: Duration
    @ObservationIgnored private let lowCreditsStay: Duration
    @ObservationIgnored private var lowCreditsTask: Task<Void, Never>?
    @ObservationIgnored private let cardDelay: Duration
    @ObservationIgnored private let keyboardWait: Duration
    @ObservationIgnored private let notificationCenter: NotificationCenter
    @ObservationIgnored private let cardDelayAfterTap: Duration
    @ObservationIgnored private let reducesMotion: () -> Bool
    /// The mascot hops for an idea that has just come. It doesn't move beside a draft.
    @ObservationIgnored private var isHopping = false
    /// The user has just tapped the mascot, which hops for that too.
    @ObservationIgnored private var isTapped = false
    @ObservationIgnored private var upTask: Task<Void, Never>?
    @ObservationIgnored private var keptRoomTask: Task<Void, Never>?
    @ObservationIgnored private var keyboardCancellables = Set<AnyCancellable>()
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    /// - Parameters:
    ///   - composer: Of the chat.
    ///   - hasField: Until the screen is there and knows it, as a round can be asked for before that.
    ///   - undoStay: How long Undo is offered.
    ///   - lowCreditsStay: How long it says that the credits are running low. As long as with Undo, as it has a button too.
    ///   - cardDelay: From the moment the mascot gets the idea to that of the card.
    ///   - cardDelayAfterTap: The same from a tap on the mascot, when the finger lifts.
    ///   - reducesMotion: Then the card waits for neither.
    ///   - keyboardWait: How long the messages stay where they are when no keyboard comes, as with one of hardware.
    ///   - notificationCenter: Where the keyboard says that it comes.
    init(composer: ComposerToolbarViewModelType.Context, hasField: Bool = true, undoStay: Duration = WitlyTokens.Stay.messageWithUndo,
         lowCreditsStay: Duration = WitlyTokens.Stay.messageWithUndo, cardDelay: Duration = .seconds(WitlyTokens.Motion.cardDelay),
         cardDelayAfterTap: Duration = .seconds(WitlyTokens.Motion.cardDelayAfterTap),
         reducesMotion: @escaping () -> Bool = { UIAccessibility.isReduceMotionEnabled },
         keyboardWait: Duration = .seconds(0.7), notificationCenter: NotificationCenter = .default) {
        self.composer = composer
        self.hasField = hasField
        self.undoStay = undoStay
        self.lowCreditsStay = lowCreditsStay
        self.cardDelay = cardDelay
        self.cardDelayAfterTap = cardDelayAfterTap
        self.reducesMotion = reducesMotion
        self.keyboardWait = keyboardWait
        self.notificationCenter = notificationCenter
        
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
                    if isFieldFocused {
                        keyboardPutAwayAt = nil
                        lively.somethingHappened()
                        // For a reply, for example. A hint that has the place of the field gives it back, or the field could never take the cursor.
                        isRowHintFocused = false
                        closeMenu()
                        closePopular()
                    }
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
        if isAsked, isOpen {
            // The user asks from the card, which would else go and come back.
            clearNote()
        } else {
            close()
        }
        forgetWaiting()
        self.isForNews = isForNews
        isAnswered = false
        hasUsedIdea = false
        isDone = false
        if isAsked {
            waitForAnswer()
        }
    }
    
    /// The user asks for an idea while the round that brings it is under way.
    func expectIdea() {
        clearNote()
        isAnswered = false
        waitForAnswer()
    }
    
    /// Shows at once that the idea the user asked for is being made.
    func openToThink() {
        guard canTakeIdea, isExpected else { return }
        isHopping = false
        onOpen?()
        isOpen = true
        isThinking = true
    }
    
    /// Observation tells a view only once, and before the value is there. When one change moves and another in the same turn doesn't, the view
    /// can be drawn in between with the old value, and nothing would tell it again.
    private func changed<Value: Equatable>(from oldValue: Value, to value: Value) {
        if value != oldValue {
            onChange?()
        }
    }
    
    func show(_ row: Row) {
        guard isOpen, self.row != row else { return }
        self.row = row
    }
    
    /// On an iPhone on its side the keyboard goes, so that there is room for the idea, or for the reason why there is none. What the user
    /// has typed stays. When they open it again meanwhile, that is up to them, and the answer waits.
    private func waitForAnswer() {
        isExpected = true
        isAsked = true
        if isFieldFocused, isOnSide || !hasRoomWithoutNote {
            putKeyboardAway()
        }
    }
    
    private func putKeyboardAway() {
        keyboardPutAwayAt = .now
        composer.composerFocused = false
    }
    
    /// The user wrote back, or sent a photo or anything else. An idea they haven't seen comes too late, though a tap on the
    /// mascot still shows it.
    func userAnswered() {
        close()
        forgetWaiting()
        isAnswered = true
        isDone = hasUsedIdea
    }
    
    /// The user sent an idea of this round that they had put into the field before they left the chat.
    func endRound() {
        close()
        forgetWaiting()
        isDone = true
    }
    
    /// The first idea of a round is there. The card comes up by itself only for somebody who asked, or for a message that came
    /// in before their eyes, at the end of the chat and without a draft.
    /// - Parameter isForField: false when the user has begun or ended a reply since the round started.
    func ideaArrived(isForField: Bool = true) {
        isAsked = false
        isThinking = false
        guard !isAnswered else { return }
        moveForIdea()
        if isForField, canTakeIdea, !isMenuShown, isExpected || (isForNews && isChatAtBottom && field.isEmpty) {
            open(isNew: true)
        } else {
            if isOpen {
                isOpen = false
            }
            isWaiting = true
        }
    }
    
    func roundEnded(with note: Note) {
        if isThinking {
            isOpen = false
        }
        guard isExpected || (isAsked && isOnSide) else { return }
        self.note = note
        noteToSay = hasWaitingNote ? note : nil
        if isOnSide {
            comeUpBesideNote()
        }
    }
    
    /// The note comes first, and a card that waits comes with it where both fit. Else that waits for the next tap on the mascot.
    private func comeUpBesideNote() {
        if isWaiting {
            isHopping = false
            isOpen = true
        }
    }
    
    /// One more idea is there. If the card is still up it is on it. Else the card comes up only if the user has done nothing else
    /// since they asked.
    /// - Parameter isForField: false when the user has begun or ended a reply meanwhile.
    func oneMoreArrived(isForField: Bool) {
        // One that comes by itself, as after the user was away, only gives the mascot the face.
        let wasAsked = isAsked
        isAsked = false
        if wasAsked {
            moveForIdea()
        }
        guard !isOpen, !isAnswered else { return }
        if isForField, canTakeIdea, !isMenuShown, isExpected {
            open(isNew: true)
        } else {
            isWaiting = true
        }
    }
    
    /// Beside a draft only the face changes: the mascot must not hop at somebody who is writing.
    private func moveForIdea() {
        if field.isEmpty, !isAnswered {
            lively.suggestionsArrived()
        }
    }
    
    func sayCreditsAreLow() {
        lowCreditsTask?.cancel()
        animateLowCredits { saysCreditsAreLow = true }
        lowCreditsTask = Task { [weak self, lowCreditsStay] in
            try? await Task.sleep(for: lowCreditsStay)
            guard !Task.isCancelled else { return }
            self?.putLowCreditsAway()
        }
    }
    
    /// They are used up by now, or the user went to see them.
    func putLowCreditsAway() {
        lowCreditsTask?.cancel()
        if saysCreditsAreLow {
            animateLowCredits { saysCreditsAreLow = false }
        }
    }
    
    /// The messages make room for the line.
    private func animateLowCredits(_ change: () -> Void) {
        WitlyTokens.Motion.play(UIAccessibility.isReduceMotionEnabled ? nil : .easeOut(duration: 0.2), change)
    }
    
    /// The user looks at another idea.
    func clearNote() {
        if note != nil {
            note = nil
        }
        if noteToSay != nil {
            noteToSay = nil
        }
    }
    
    /// The idea is seen, or no longer worth it.
    func forgetWaiting() {
        if isWaiting {
            isWaiting = false
        }
    }
    
    /// Without a movement. An idea that nobody has seen goes on waiting.
    func close() {
        isExpected = false
        isAsked = false
        if isOpen {
            isOpen = false
        }
        clearNote()
    }
    
    /// The user types. A note that they couldn't see goes on waiting too.
    private func closeForTyping() {
        if isOpen, !isThinking, !hasRoom {
            waitForTap()
        }
        guard hasWaitingNote || (note == nil && isAsked && isOnSide) else { return close() }
        isExpected = false
        if isOpen {
            isOpen = false
        }
    }
    
    // MARK: - The user
    
    /// - Parameter isNew: The idea has just come, and the mascot hops for it.
    func open(isNew: Bool = false) {
        clearNote()
        isHopping = isNew && field.isEmpty
        if hasRoom {
            forgetWaiting()
        } else {
            isWaiting = true
        }
        onOpen?()
        isOpen = true
    }
    
    /// Everything that a tap on the mascot does goes through this, so that a card that it brings comes at the top of the hop.
    func mascotTapped(_ action: () -> Void) {
        isTapped = true
        action()
        isTapped = false
    }
    
    /// After a tap on the mascot. Where the card doesn't fit above the keyboard, the keyboard goes. What the user has typed stays.
    func openWithRoom() {
        clearNote()
        if !hasRoom, isFieldFocused {
            putKeyboardAway()
        }
        open()
    }
    
    /// After a tap on the mascot, for a note that had no room beside the keyboard.
    func showNote() {
        putKeyboardAway()
        comeUpBesideNote()
    }
    
    func putAway() {
        WitlyTokens.Motion.play(UIAccessibility.isReduceMotionEnabled ? nil : WitlyTokens.Motion.putAway) { close() }
        isPuttingAway = true
        onPutAway?()
        isPuttingAway = false
    }
    
    /// Takes the place of the card. The idea on it is still there, and the next tap on the mascot shows it. The keyboard goes only where
    /// it leaves too little room.
    func openMenu() {
        guard !isMenuShown else { return }
        closePopular()
        close()
        menuHint = ""
        hasMascotToFocus = false
        if isFieldFocused, let menuRoom, menuRoom < Self.leastMenuHeight {
            putKeyboardAway()
        }
        isMenuShown = true
    }
    
    /// Without a movement.
    func closeMenu() {
        guard isMenuShown else { return }
        hasMascotToFocus = isHintInPlaceOfField
        isMenuShown = false
        isHintFocused = false
    }
    
    /// Whether VoiceOver goes to the mascot that has just appeared, as it does to one that was there when the menu closed. Only once.
    func takesMascotToFocus() -> Bool {
        defer { hasMascotToFocus = false }
        return hasMascotToFocus && !isFieldFocused
    }
    
    /// The keyboard goes, and what the user has typed stays.
    func openPopular() {
        guard !isPopularShown, canTakeIdea else { return }
        closeMenu()
        if isFieldFocused {
            putKeyboardAway()
        }
        isPopularShown = true
    }
    
    /// Back to what was there before.
    func closePopular() {
        if isPopularShown {
            isPopularShown = false
        }
    }
    
    private func closeMenuWithoutField() {
        if !hasField || !isFieldShown {
            closePopular()
            closeMenu()
        }
    }
    
    nonisolated enum Swipe {
        case putAway
        case next
        case previous
    }
    
    /// What a drag on the card was for. Nil if it was too short.
    nonisolated static func swipe(_ translation: CGSize, predicted: CGSize, isRightToLeft: Bool) -> Swipe? {
        if isSwipeDown(translation, predicted: predicted) {
            return .putAway
        }
        let isFarEnough = abs(translation.width) >= 38 || (abs(predicted.width) >= 120 && translation.width.sign == predicted.width.sign)
        guard abs(translation.width) > abs(translation.height), isFarEnough else { return nil }
        // The next one comes in from the side that the text ends at.
        return (translation.width < 0) == isRightToLeft ? .previous : .next
    }
    
    /// Where the card is while a finger drags it. It goes along down and to the sides, but only gives a little where there is no idea.
    nonisolated static func cardOffset(_ translation: CGSize, hasNext: Bool, hasPrevious: Bool, isRightToLeft: Bool) -> CGSize {
        if translation.height > abs(translation.width) {
            return .init(width: 0, height: translation.height)
        }
        guard abs(translation.width) > abs(translation.height) else { return .zero }
        let isToNext = (translation.width < 0) != isRightToLeft
        guard !(isToNext ? hasNext : hasPrevious) else { return .init(width: translation.width, height: 0) }
        let limit: CGFloat = 30
        return .init(width: translation.width * limit / (abs(translation.width) + 2 * limit), height: 0)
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
        lively.suggestionUsed()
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
    
    // MARK: - The movements
    
    /// Long enough for SwiftUI to have drawn what changed before. In one go with that, the movement would be lost.
    private static let nextFrame: Duration = .milliseconds(30)
    
    private var delay: Duration {
        guard !reducesMotion() else { return Self.nextFrame }
        if isTapped {
            return cardDelayAfterTap
        }
        return isHopping ? cardDelay : Self.nextFrame
    }
    
    private func comeUp() {
        goesAtOnce = false
        upTask = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            WitlyTokens.Motion.play(UIAccessibility.isReduceMotionEnabled ? nil : WitlyTokens.Motion.cardRoom) { self?.isUp = true }
        }
    }
    
    /// In the movement of whoever closes the card, or without one.
    private func goDown() {
        upTask?.cancel()
        if isUp {
            isUp = false
        }
    }
    
    /// The card goes at once, and the messages stay until they can move straight to their place above the keyboard.
    private func goDownForWords() {
        guard isUp else { return }
        goesAtOnce = true
        guard heightBelowChat > 0 else { return }
        keptRoom = .init(height: heightBelowChat, roomHeight: roomHeight)
        guard !isFieldFocused else { return giveRoomBack(after: Self.nextFrame) }
        giveRoomBack(after: keyboardWait)
        notificationCenter.publisher(for: UIResponder.keyboardWillShowNotification)
            .sink { [weak self, keyboardWait] _ in self?.giveRoomBack(after: keyboardWait) }
            .store(in: &keyboardCancellables)
        notificationCenter.publisher(for: UIResponder.keyboardDidShowNotification)
            .sink { [weak self] _ in self?.giveRoomBack(after: .zero) }
            .store(in: &keyboardCancellables)
    }
    
    /// With the keyboard there, usually all of it was given back already and nothing moves.
    private func giveRoomBack(after wait: Duration) {
        keptRoomTask?.cancel()
        keptRoomTask = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled else { return }
            self?.keyboardCancellables = []
            WitlyTokens.Motion.play(UIAccessibility.isReduceMotionEnabled ? nil : WitlyTokens.Motion.cardRoom) { self?.keptRoom = nil }
        }
    }
    
    // MARK: - The words
    
    private func insert(_ draft: Draft) {
        goDownForWords()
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
        if hasDraft == new.text.isEmpty {
            hasDraft = !new.text.isEmpty
        }
        
        guard !isInserting else { return }
        // Not when an edit of a sent message begins or ends.
        if new.text != old.text, new.isFree, old.isFree {
            lively.textChanged(isFirst: old.text.isEmpty, isEmpty: new.text.isEmpty)
            emptiedAt = new.text.isEmpty ? .now : nil
        }
        if new.text != old.text || new.isFormatted != old.isFormatted {
            if !isLastCorrection(new) {
                closeMenu()
                closePopular()
                closeForTyping()
            }
            // After an edit, or once it was sent, there is nothing left to undo.
            insertedText = nil
            offerUndo(nil)
        } else if new.isFree != old.isFree {
            close()
            closeMenu()
            closePopular()
        }
    }
    
    /// Before the card could get room again. It comes back by itself only to an empty field. With text in it, it waits as it does upright
    /// after the user has typed. Not after a tap on the mascot, which put the keyboard away for the card.
    private func waitWithoutRoom() {
        // The field for a hint opens a keyboard of its own.
        if isOpen, !isThinking, row != .hint, !hasRoom, !field.isEmpty, keyboardPutAwayAt == nil {
            waitForTap()
        }
    }
    
    private func waitForTap() {
        isOpen = false
        isWaiting = true
    }
    
    /// The keyboard may still correct the last word as it goes, which isn't the user typing. A message that was sent leaves nothing.
    private func isLastCorrection(_ new: Field) -> Bool {
        guard let keyboardPutAwayAt, !new.isEmpty else { return false }
        return keyboardPutAwayAt.duration(to: .now) < .seconds(1)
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
    /// The idea for the card.
    var idea: WitlySuggestion? {
        isOff || ideaCard?.isDone == true ? nil : state.topCard
    }
    
    var isIdeaShowing: Bool {
        guard let ideaCard, !ideaCard.isPopularShown else { return false }
        return ideaCard.isOpen && ideaCard.canTakeIdea && ideaCard.hasRoom && idea != nil
    }
    
    /// Whether the card says that the idea the user asked for is being made.
    var isThinkingShowing: Bool {
        guard let ideaCard, !ideaCard.isPopularShown, idea == nil, state.phase == .generating, !isOff else { return false }
        return ideaCard.isOpen && ideaCard.canTakeIdea && ideaCard.hasRoom
    }
    
    /// While the user writes a hint the row stays, though the keyboard can leave no room for the card.
    private var isHintShowing: Bool {
        guard let ideaCard, !ideaCard.isPopularShown, idea != nil || state.phase == .generating, !isOff else { return false }
        return ideaCard.isOpen && ideaCard.canTakeIdea && ideaCard.row == .hint
    }
    
    /// Whether a tap on the mascot puts something away.
    var isDubShowing: Bool {
        isIdeaShowing || isThinkingShowing || isHintShowing
    }
    
    /// Whether the card is to be seen: a moment later than the mascot gets the idea.
    var isCardUp: Bool {
        (isIdeaShowing || isThinkingShowing) && ideaCard?.isUp == true
    }
    
    func isRowUp(isOnSide: Bool) -> Bool {
        guard let ideaCard, ideaCard.isUp else { return false }
        return isHintShowing || (isCardUp && ideaCard.hasRoomForMoods(isOnSide: isOnSide))
    }
    
    /// In place of the words on the card: an idea is being made for it.
    var isCardThinking: Bool {
        guard let idea else { return true }
        return moodInProgress != nil && moodInProgress == idea.mood?.id
    }
    
    /// The reply on the card, while it is right to say that it can be swiped: it is done, others in more than one mood are behind it, and the
    /// user does nothing else with the row or the message field.
    var ideaToSwipe: WitlySuggestion.ID? {
        guard let ideaCard, state.phase == .ready, isIdeaShowing, isRowUp(isOnSide: ideaCard.isOnSide), !isCardThinking, ideaCard.row == .makeAndSuggestions,
              state.moods.count > 1, nextIdea?.mood != nil, ideaCard.needsHint, !ideaCard.isFieldFocused, ideaCard.note == nil else { return nil }
        return idea?.id
    }
    
    /// What a swipe goes to.
    var nextIdea: WitlySuggestion? {
        let cards = state.cards
        guard cards.count > 1, let index = cards.firstIndex(where: { $0.id == idea?.id }) else { return nil }
        return cards[(index + 1) % cards.count]
    }
    
    /// One that the user hasn't seen, or that has no room.
    var hasWaitingIdea: Bool {
        guard let ideaCard, !isIdeaShowing, idea != nil else { return false }
        return ideaCard.isWaiting || (ideaCard.isOpen && !ideaCard.hasRoom)
    }
    
    /// Not while a sent message is changed, where an idea would take its place, or while nothing can be sent.
    var hasFieldMascot: Bool {
        !isOff && ideaCard?.isFieldFree == true
    }
    
    /// The mascot in the message field. It has three states there.
    var fieldMascot: WitlyMascotState {
        if ideaCard?.isMenuShown == true {
            .read
        } else if moodInProgress != nil || assistant.making.isMaking {
            .think
        } else if isIdeaShowing || hasWaitingIdea {
            .idea
        } else {
            state.phase == .generating ? .think : .rest
        }
    }
    
    /// What the mascot in the field stands for, for one that has its own movements there.
    var livelySituation: WitlyLivelyDirector.Situation {
        var jobs = Set(assistant.making.inProgress.map { "creation \($0.id)" })
        if state.phase == .generating {
            jobs.insert("round")
        }
        if let moodInProgress {
            jobs.insert("mood \(moodInProgress)")
        }
        return .init(jobs: jobs, isMenuShown: isMascotMenuPresented || ideaCard?.isMenuShown == true, hasIdea: isIdeaShowing || hasWaitingIdea, hasDraft: ideaCard?.hasDraft == true)
    }
    
    /// For VoiceOver: what a tap on the mascot does.
    /// - Parameter mascot: The one the user chose.
    func fieldMascotLabel(_ mascot: WitlyMascot) -> String {
        if isDubShowing || ideaCard?.isMenuShown == true || ideaCard?.isPopularShown == true {
            UntranslatedL10n.screenWitlyDubPutAway(mascot.name)
        } else if idea != nil, ideaCard?.canGetRoom == false, ideaCard?.hasWaitingNote != true {
            UntranslatedL10n.screenWitlyIdeasMascot
        } else {
            UntranslatedL10n.screenWitlyDubShow(mascot.name)
        }
    }
    
    /// Shows the card or puts it away. A note that waits for room comes first. Without an idea it asks for one, which uses AI credits. Where the
    /// card can't get room it opens the menu. While the menu of a held mascot is there it only closes that.
    func fieldMascotTapped() {
        ideaCard?.mascotTapped(tapMascot)
    }
    
    private func tapMascot() {
        guard let ideaCard else { return }
        // It may not be known yet, if the phone was offline when the app started.
        Task { await assistant.popular.refresh() }
        if ideaCard.isMenuShown {
            ideaCard.closeMenu()
        } else if ideaCard.isPopularShown {
            putPopularAway()
        } else if isDubShowing {
            ideaCard.putAway()
        } else if ideaCard.hasWaitingNote {
            ideaCard.showNote()
        } else if idea == nil {
            guard !hasCardJustGone else { return }
            getIdea()
        } else if ideaCard.canGetRoom {
            ideaCard.openWithRoom()
        } else {
            openMascotMenu()
        }
    }
    
    func fieldMascotHeld() {
        openMascotCard()
    }
}

extension WitlyRedesign {
    /// The idea card and the message field with the mascot, in place of the bar with suggestions. Off in the normal app. A debug
    /// build can be started with `WITLY_IDEA_CARD=1`.
    nonisolated static let showsIdeaCard = isOn("WITLY_IDEA_CARD")
}

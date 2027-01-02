//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension WitlyRoomSuggestionsViewModel {
    /// Whether the row under the card has "GIFs and memes". It costs no AI credits, so it is there without any too.
    var hasPopularPill: Bool {
        assistant.popular.isAvailable
    }
    
    /// Whether the row has only "GIFs and memes": after a tap on the mascot that brought a note and no reply.
    var isOnlyPopularPillUp: Bool {
        guard let ideaCard, hasPopularPill, !isOff, !isCardUp, !isRowUp(isOnSide: ideaCard.isOnSide) else { return false }
        return ideaCard.canTakeIdea && !ideaCard.isMenuShown && !ideaCard.isPopularShown && ideaCard.hasRoomForRowUnderNote
    }
    
    var isPopularUp: Bool {
        guard let ideaCard, !isOff else { return false }
        return ideaCard.isPopularShown && ideaCard.canTakeIdea
    }
    
    /// "GIFs and memes", on the tab used last. Asks KLIPY only for what is popular, as the page does. An iPhone on its side has
    /// no room for the card, and gets the page.
    func openPopular() {
        openPopular(for: nil)
    }
    
    /// - Parameter reply: The held message that it was opened for.
    func openPopular(for reply: WitlyPopularReply?) {
        guard let ideaCard, popularTarget.open(for: reply) else { return }
        if ideaCard.isOnSide {
            openPopularPage(assistant.popularTab.kind, keepsReply: true)
        } else {
            if reply == nil {
                popularSearch.show(assistant.popularTab.kind)
            } else {
                // What was searched for before had nothing to do with this message.
                popularSearch.showPopular(assistant.popularTab.kind)
            }
            movePopular { ideaCard.openPopular() }
        }
    }
    
    /// Back to the row, with the same reply or note.
    func closePopular() {
        movePopular { ideaCard?.closePopular() }
    }
    
    /// A tap on the mascot, or a pull: all of it goes.
    func putPopularAway() {
        guard let ideaCard else { return }
        movePopular {
            ideaCard.closePopular()
            if isDubShowing {
                ideaCard.putAway()
            } else {
                ideaCard.close()
            }
        }
    }
    
    /// - Parameters:
    ///   - isTyping: Whether it opens with the cursor in the field.
    ///   - keepsReply: Whether it has the quote of the card. Otherwise it is opened for no message.
    func openPopularPage(_ kind: WitlyKlipyKind = .meme, isTyping: Bool = false, keepsReply: Bool = false) {
        guard keepsReply || popularTarget.open(for: nil) else { return }
        popularPage = (kind, isTyping)
        isPopularPresented = true
    }
    
    func movePopular(_ change: () -> Void) {
        WitlyTokens.Motion.play(UIAccessibility.isReduceMotionEnabled ? nil : WitlyTokens.Motion.cardRoom, change)
    }
}

/// The place of the card with popular memes and GIFs, right above the message field. Usually empty.
struct WitlyPopularCardArea: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.witlyNeedsButtonRow) private var hasButtonRow
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    
    @State private var quoteHeight: CGFloat = 0
    
    var body: some View {
        // The stack is there without the card too, so that it can grow.
        VStack(spacing: 0) {
            if viewModel.isPopularUp {
                VStack(spacing: 0) {
                    if let reply = viewModel.popularReply {
                        WitlyPopularQuote(reply: reply, onRemove: viewModel.removePopularReply)
                            .disabled(viewModel.popularTarget.isSending)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { quoteHeight = $0 }
                            .transition(.opacity)
                    }
                    WitlyPopularCard(assistant: viewModel.assistant, roomID: viewModel.roomID, roomName: viewModel.room.name, search: viewModel.popularSearch,
                                     target: viewModel.popularTarget, isCovered: viewModel.isPopularPresented,
                                     maxHeight: card.popularHeight(below: viewModel.popularReply == nil ? 0 : quoteHeight), onBack: viewModel.closePopular,
                                     onSearch: { viewModel.openPopularPage(viewModel.popularSearch.kind, isTyping: true, keepsReply: true) },
                                     onPutAway: viewModel.putPopularAway)
                }
                .padding(.horizontal, WitlyTokens.Space.chatEdge)
                .padding(.vertical, WitlyIdeaCard.spaceAroundPopular)
                .transition(transition)
            }
        }
    }
    
    /// As the card with the reply.
    private var transition: AnyTransition {
        reduceMotion ? .opacity.animation(.easeOut(duration: 0.2))
            : .init(WitlyIdeaCardTransition(card: card, isRightToLeft: layoutDirection == .rightToLeft, fieldHeight: hasButtonRow ? card.fieldHeight : nil))
    }
}

/// Popular memes and GIFs in place of the reply idea and its row. It has the results, the picture and the sending of the page, and a tap on
/// its search field opens that page. So nobody types here, but a quick word beside it shows its results in the card.
struct WitlyPopularCard: View {
    /// Around what is in it.
    static let edge: CGFloat = 10
    private static let waitingHeight: CGFloat = 106
    
    let assistant: WitlyAssistant
    let roomID: String
    let roomName: String
    let search: WitlyPopularSearch
    /// The message in the quote above it, which what is sent replies to.
    let target: WitlyPopularTarget
    /// The page is over it, so nothing moves here.
    let isCovered: Bool
    /// The results take all of it, and one that is open only what its picture needs.
    let maxHeight: CGFloat
    let onBack: () -> Void
    let onSearch: () -> Void
    let onPutAway: () -> Void
    
    @State private var choice: WitlyPopularChoice
    @State private var place = WitlyPopularPlace()
    @State private var finger = WitlyFinger()
    /// The place of the result that VoiceOver is on.
    @AccessibilityFocusState private var focusedIndex: Int?
    @AccessibilityFocusState private var isBackFocused: Bool
    @Environment(\.witlyAccent) private var accent
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    init(assistant: WitlyAssistant, roomID: String, roomName: String, search: WitlyPopularSearch, target: WitlyPopularTarget = .init(), isCovered: Bool,
         maxHeight: CGFloat, onBack: @escaping () -> Void, onSearch: @escaping () -> Void, onPutAway: @escaping () -> Void) {
        self.assistant = assistant
        self.roomID = roomID
        self.roomName = roomName
        self.search = search
        self.target = target
        self.isCovered = isCovered
        self.maxHeight = maxHeight
        self.onBack = onBack
        self.onSearch = onSearch
        self.onPutAway = onPutAway
        _choice = State(initialValue: .init(popular: assistant.popular))
    }
    
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        let opened = choice.opened
        WitlyAtMostHigh(maxHeight: maxHeight) {
            ZStack {
                if let opened {
                    WitlyPopularItemPage(popular: assistant.popular, item: opened.item, isFull: false,
                                         sendTitle: opened.isReport ? nil : destination.sendTitle, onBack: choice.close, onPullDown: onPutAway) {
                        try await choice.confirm(opened, to: roomID, replyingTo: target, through: assistant.actions)
                    }
                } else {
                    list
                }
            }
        }
        .background(WitlyTokens.paper)
        .clipShape(shape)
        .overlay {
            // In dark the shadow can't be seen, and the card is as dark as the chat.
            if colorScheme == .dark {
                shape.strokeBorder(WitlyTokens.edge, lineWidth: 1).allowsHitTesting(false)
            }
        }
        .background { shape.fill(WitlyTokens.paper).shadow(color: accent.fill.opacity(0.3), radius: 8, y: 5) }
        .background { WitlyFingerMoveWatch(finger: finger).allowsHitTesting(false) }
        .environment(\.witlyFinger, finger)
        .environment(\.witlyIsPopularCard, true)
        .witlyEndsNotice(of: choice)
        .witlyAnswersHold(of: choice)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("witly-popular-card")
        .onAppear {
            search.start()
            isBackFocused = true
        }
        .onDisappear { search.stop() }
        .onChange(of: target.reply?.eventID) { _, held in
            // For another message it starts with the results again.
            if held != nil {
                choice.close()
            }
        }
        .onChange(of: choice.opened) { old, new in
            guard new == nil else { return }
            // VoiceOver can't go to it before it is there again.
            Task {
                try? await Task.sleep(for: .milliseconds(150))
                focusedIndex = old?.index
            }
        }
        .onChange(of: message?.title) { _, title in
            if let title {
                AccessibilityNotification.Announcement(title).post()
            }
        }
    }
    
    // MARK: - Private
    
    private var isLargestText: Bool {
        dynamicTypeSize.isAccessibilitySize
    }
    
    private var columns: Int {
        WitlyPopularLayout.columns(inWidth: 0, isOnItsSide: false, isLargestText: isLargestText)
    }
    
    private var destination: WitlyAssistant.Destination {
        .init(roomID: roomID, name: assistant.sources.roomName(for: roomID) ?? roomName)
    }
    
    /// Nil while there are results, or tiles in their place.
    private var message: WitlyPopularMessage.Content? {
        guard search.feed.phase != .searching, var content = WitlyPopularMessage.Content(feed: search.feed, isSearch: !search.searchedWords.isEmpty) else { return nil }
        // It stands right below, in the message field.
        content.mascot = nil
        return content
    }
    
    private func open(_ item: WitlyKlipyItem, at index: Int, isReport: Bool = false) {
        place.leave()
        choice.open(item, at: index, foundWith: search.searchedWords, isReport: isReport)
    }
    
    private func press(_ button: WitlyPopularMessage.Content.Button) {
        switch button {
        case .tryAgain: search.tryAgain()
        case .clearSearch: search.clear()
        }
    }
    
    private var list: some View {
        VStack(spacing: WitlyPopularLayout.gap) {
            if !isLargestText {
                head
            }
            // To the edges of the card, which cut off the results that go on below.
            ScrollView {
                VStack(spacing: WitlyPopularLayout.gap) {
                    if isLargestText {
                        head
                    }
                    results
                }
                // Or a slow scroll also opens the one it starts on: Apple's FB18927179, see `WitlyMessageMenu`.
                .simultaneousGesture(TapGesture())
            }
            .witlyComesBack(to: place, among: "\(search.kind) \(search.searchedWords)")
            .overlay(alignment: .bottom) {
                if let notice = choice.notice {
                    WitlyUndoNotice(text: notice)
                        .padding(.bottom, Self.edge)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
        }
        .padding(.top, Self.edge)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onBack)
    }
    
    private var head: some View {
        VStack(spacing: WitlyPopularLayout.gap) {
            if isLargestText {
                topLine
            } else {
                topLine.witlyPullsCardDown(onPutAway)
            }
            if isLargestText {
                searchButton
                    .padding(.horizontal, Self.edge)
                quickWords(margin: Self.edge)
            } else {
                HStack(spacing: WitlyPopularLayout.gap) {
                    searchButton.fixedSize()
                    quickWords(margin: 0)
                }
                .padding(.leading, Self.edge)
            }
        }
    }
    
    private var topLine: some View {
        HStack(spacing: WitlyPopularLayout.gap) {
            WitlyPopularBackButton(title: UntranslatedL10n.screenWitlyDubBack, action: onBack)
                .accessibilityFocused($isBackFocused)
            WitlyPopularTabs(chosen: search.kind) {
                assistant.popularTab.kind = $0
                search.show($0)
            }
        }
        .padding(.horizontal, Self.edge)
    }
    
    /// Nobody types on the card: it opens the page.
    private var searchButton: some View {
        WitlySteadyButton(action: onSearch) {
            WitlyPopularSearchWords()
                .foregroundStyle(WitlyTokens.muted)
                .padding(.horizontal, 13)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, alignment: .leading)
                .background(WitlyTokens.field, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(UntranslatedL10n.screenWitlyPopularSearch)
        .accessibilityIdentifier("witly-popular-card-search")
    }
    
    private func quickWords(margin: CGFloat) -> some View {
        WitlyPopularQuickWords(chosen: search.quickWord, margin: margin, onTap: search.tap)
    }
    
    @ViewBuilder
    private var results: some View {
        let feed = search.feed
        if feed.phase == .searching {
            waitingTiles
        } else {
            if !feed.items.isEmpty {
                WitlyPopularGrid(popular: assistant.popular, search: search, columns: columns, canMove: !isCovered, finger: finger, focusedIndex: $focusedIndex,
                                 onOpen: { open($0, at: $1) }, onReport: { open($0, at: $1, isReport: true) })
                    .padding([.horizontal, .bottom], WitlyPopularLayout.tileEdge)
            }
            if let message {
                WitlyPopularMessage(content: message, onButton: press)
                    .padding([.horizontal, .bottom], Self.edge)
                    .frame(minHeight: feed.items.isEmpty && !isLargestText ? roomForResults : nil)
            } else if feed.phase == .loadingMore {
                Text(UntranslatedL10n.screenWitlyPopularLoadingMore)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.bottom, Self.edge)
            }
        }
    }
    
    /// Below the two rows at the top.
    private var roomForResults: CGFloat {
        max(0, maxHeight - Self.edge - 2 * (WitlyTokens.tapSize + WitlyPopularLayout.gap))
    }
    
    private var waitingTiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: WitlyPopularLayout.tileGap), count: columns), spacing: WitlyPopularLayout.tileGap) {
            ForEach(0..<(3 * columns), id: \.self) { _ in
                RoundedRectangle(cornerRadius: WitlyPopularLayout.tileRadius)
                    .fill(WitlyTokens.soft)
                    .frame(height: Self.waitingHeight)
            }
        }
        .padding([.horizontal, .bottom], WitlyPopularLayout.tileEdge)
        .accessibilityElement()
        .accessibilityLabel(UntranslatedL10n.screenWitlyPopularSearching)
    }
}

/// KLIPY's rules ask for these words. They are its only mark on the card, so they are never cut: where they don't fit, the magnifier goes first,
/// and only then do they get smaller.
struct WitlyPopularSearchWords: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: WitlyPopularLayout.gap) {
                CompoundIcon(\.search, size: .custom(19), relativeTo: WitlyTokens.Fonts.body)
                words
            }
            words
        }
    }
    
    private var words: some View {
        Text(UntranslatedL10n.screenWitlyPopularSearch)
            .font(WitlyTokens.Fonts.body)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// The arrow at the top left of the card.
struct WitlyPopularBackButton: View {
    let title: String
    let action: () -> Void
    
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        WitlySteadyButton(action: action) {
            Image(systemName: "arrow.backward")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(accent.text)
                .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier("witly-popular-back")
    }
}

extension View {
    /// For the top line of the card: a pull of more than 40 down puts the card away.
    func witlyPullsCardDown(_ action: @escaping () -> Void) -> some View {
        contentShape(.rect)
            .simultaneousGesture(DragGesture(minimumDistance: WitlyFinger.slack, coordinateSpace: .global).onEnded { pull in
                if pull.translation.height > 40, pull.translation.height > abs(pull.translation.width) {
                    action()
                }
            })
    }
}

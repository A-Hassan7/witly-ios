//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Popular memes and GIFs": three beside each other from KLIPY, more with the iPhone on its side, with a search. A tap shows
/// one whole before it is sent, and a hold reports it. All in one sheet, so that the way back leads to the same place among the results.
struct WitlyPopularSheet: View {
    let assistant: WitlyAssistant
    /// The chat it goes to. Without one the user picks it.
    let roomID: String?
    /// Whether it opens with the cursor in the field.
    let isTyping: Bool
    
    @State private var search: WitlyPopularSearch
    @State private var choice: WitlyPopularChoice
    /// The chat that the user picked for the one that is open, where there was none.
    @State private var chosenChat: WitlyAssistant.Destination?
    @State private var isChoosingChat = false
    /// To its full height, by the user or for a search.
    @State private var isPulledUp = false
    /// The place of the result that VoiceOver is on.
    @AccessibilityFocusState private var focusedIndex: Int?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    /// Opens with what is popular now and an empty field: no word that Witly chose goes to KLIPY.
    init(assistant: WitlyAssistant, roomID: String?) {
        self.init(assistant: assistant, roomID: roomID, search: .init(popular: assistant.popular))
    }
    
    /// With a search of its own: from the card in a chat, which has chosen the tab, and for made-up screens.
    init(assistant: WitlyAssistant, roomID: String?, search: WitlyPopularSearch, isTyping: Bool = false) {
        self.assistant = assistant
        self.roomID = roomID
        self.isTyping = isTyping
        _search = State(initialValue: search)
        _choice = State(initialValue: .init(popular: assistant.popular))
        _isPulledUp = State(initialValue: isTyping)
    }
    
    var body: some View {
        let opened = choice.opened
        ZStack(alignment: .top) {
            WitlyPopularResults(popular: assistant.popular, search: search, isCovered: opened != nil, isFull: isFull, isTyping: isTyping,
                                notice: choice.notice, focusedIndex: $focusedIndex, onHandle: isAlwaysFull ? nil : { isPulledUp = !isFull },
                                onOpen: { choice.open($0, at: $1, foundWith: search.searchedWords) },
                                onReport: { choice.open($0, at: $1, foundWith: search.searchedWords, isReport: true) }, onSearching: { isPulledUp = true },
                                onClose: { dismiss() })
            if let opened {
                WitlyPopularItemPage(popular: assistant.popular, item: opened.item, isFull: isFull,
                                     sendTitle: opened.isReport ? nil : destination.sendTitle,
                                     onBack: choice.close) { try await confirm(opened) }
            }
        }
        .background(WitlyTokens.input)
        .witlySheetHeight(nil, or: isAlwaysFull ? [.large] : [lowDetent, .large], selection: .init { isFull ? .large : lowDetent } set: { isPulledUp = $0 == .large })
        // The results scroll in the low sheet too. The handle and what is around it pull the sheet, at its full height only down.
        .presentationContentInteraction(.scrolls)
        // The page has its own, with a name for VoiceOver.
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(isFull ? 22 : WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.input)
        .witlyChoosesChat(isPresented: $isChoosingChat, assistant: assistant) { chosenChat = $0 }
        .onAppear { search.start() }
        .onDisappear { search.stop() }
        .onChange(of: choice.opened) { old, new in
            guard new == nil else { return }
            chosenChat = nil
            // VoiceOver can't go to it before it is there again.
            Task {
                try? await Task.sleep(for: .milliseconds(150))
                focusedIndex = old?.index
            }
        }
        .witlyEndsNotice(of: choice)
        .witlyAnswersHold(of: choice)
    }
    
    // MARK: - Private
    
    private var isAlwaysFull: Bool {
        WitlyPopularLayout.isAlwaysFull(windowSize: WitlyPopularLayout.windowSize, textSize: dynamicTypeSize, isOnItsSide: verticalSizeClass == .compact)
    }
    
    private var isFull: Bool {
        isAlwaysFull || isPulledUp
    }
    
    private var lowDetent: PresentationDetent {
        .height(WitlyPopularLayout.lowHeight(windowSize: WitlyPopularLayout.windowSize))
    }
    
    private var destination: WitlyAssistant.Destination {
        chosenChat ?? .init(roomID: roomID, name: roomID.flatMap { assistant.sources.roomName(for: $0) })
    }
    
    private func confirm(_ opened: WitlyPopularChoice.Opened) async throws {
        let roomID = destination.namedRoomID
        if roomID == nil, !opened.isReport {
            isChoosingChat = true
        } else {
            // Sending also closes the sheet, as every way out of one of Witly's sheets does.
            try await choice.confirm(opened, to: roomID, through: assistant.actions)
        }
    }
}

/// The sizes of the page.
nonisolated enum WitlyPopularLayout {
    static let edge: CGFloat = 12
    /// Between two results, and between the parts above them.
    static let gap: CGFloat = 8
    /// Of a result, and of one that is shown whole.
    static let pictureRadius: CGFloat = 22
    
    /// Of the phone, whichever way it is held.
    @MainActor static var windowSize: CGSize {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return (windows.first(where: \.isKeyWindow) ?? windows.first)?.bounds.size ?? .zero
    }
    
    /// A low sheet would leave the results too little room on a short phone, on its side and with large text.
    static func isAlwaysFull(windowSize: CGSize, textSize: DynamicTypeSize, isOnItsSide: Bool) -> Bool {
        let height = max(windowSize.width, windowSize.height)
        return isOnItsSide || textSize >= .xxxLarge || (height > 0 && height < 716)
    }
    
    /// Four whole rows and the start of a fifth, so that it shows that there are more. Without the room for the home indicator, which iOS adds.
    static func lowHeight(windowSize: CGSize) -> CGFloat {
        // The field and the tabs, with what is around them.
        let header: CGFloat = 127
        let startOfFifth: CGFloat = 21
        let homeIndicator: CGFloat = 34
        // While the phone is turned back, its window can still be the wide one.
        let row = tileHeight(inWidth: min(windowSize.width, windowSize.height)) + gap
        return header + 4 * row + startOfFifth - homeIndicator
    }
    
    /// Three, and on its side as many as fit with 104 or more each, so that they don't get wider instead.
    static func columns(inWidth width: CGFloat, isOnItsSide: Bool) -> Int {
        guard isOnItsSide else { return 3 }
        return max(3, Int((width - 2 * edge + gap) / (104 + gap)))
    }
    
    /// Of a result, whatever the shape of its picture.
    static func tileHeight(inWidth width: CGFloat) -> CGFloat {
        min(max(width * 0.3, 94), 116)
    }
}

extension EnvironmentValues {
    /// Whether popular memes and GIFs stand on `WitlyTokens.paper`, in their card over the message field, and not in the sheet.
    @Entry var witlyIsPopularCard = false
}

/// Behind the field, the tabs and the round buttons, and where a picture is still loading. In dark the sheet is lighter than a page, and
/// these are as dark as one.
nonisolated struct WitlyPopularWell: ShapeStyle {
    /// Handed over, as `witlyIsPopularCard` can only be read on the main actor.
    var isCard = false
    
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark && !isCard ? WitlyTokens.paper : WitlyTokens.soft
    }
}

// MARK: - Tabs

/// "GIFs" and "Memes", in this order everywhere, whichever is chosen at the start. Always with the same letter size and the same height. When one of them doesn't fit, both get smaller.
struct WitlyPopularTabs: View {
    private struct Tab {
        let kind: WitlyKlipyKind
        let title: String
    }
    
    /// Both fit at the last one on every phone.
    private static let largestSizes: [DynamicTypeSize] = [.accessibility5, .accessibility4, .accessibility3, .accessibility2, .accessibility1, .xxxLarge]
    private static let tabs = [Tab(kind: .gif, title: UntranslatedL10n.screenWitlyPopularGifs), Tab(kind: .meme, title: UntranslatedL10n.screenWitlyPopularMemes)]
    
    let chosen: WitlyKlipyKind
    let onChoose: (WitlyKlipyKind) -> Void
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyIsPopularCard) private var isCard
    
    /// On the card only the chosen one has a ground.
    private var ground: AnyShapeStyle {
        isCard ? AnyShapeStyle(.clear) : AnyShapeStyle(WitlyPopularWell())
    }
    
    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Self.largestSizes, id: \.self) { size in
                HStack(spacing: WitlyPopularLayout.gap) {
                    ForEach(Self.tabs, id: \.kind, content: button)
                }
                .dynamicTypeSize(...size)
            }
        }
    }
    
    private func button(for tab: Tab) -> some View {
        let isChosen = tab.kind == chosen
        return WitlySteadyButton { onChoose(tab.kind) } label: {
            ZStack {
                // Each needs the width of the wider one, as the two share the row equally.
                ForEach(Self.tabs, id: \.kind) { Text($0.title).hidden() }
                Text(tab.title)
            }
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(isChosen ? accent.text : WitlyTokens.ink)
            .lineLimit(1)
            .padding(5)
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
            .background(isChosen ? AnyShapeStyle(accent.tint) : ground, in: .rect(cornerRadius: 24))
            .contentShape(.rect(cornerRadius: 24))
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

// MARK: - Results

private struct WitlyPopularResults: View {
    let popular: WitlyPopular
    @Bindable var search: WitlyPopularSearch
    /// One of them is open in its place. Nothing of this is there then, but what was typed and the place in the list stay.
    let isCovered: Bool
    /// Whether the sheet is at its full height.
    let isFull: Bool
    /// Whether the cursor is in the field from the start.
    let isTyping: Bool
    /// What came of a report.
    let notice: String?
    let focusedIndex: AccessibilityFocusState<Int?>.Binding
    /// Nil where the sheet has only one height.
    let onHandle: (() -> Void)?
    /// With its place among the results, as are those that are reported.
    let onOpen: (WitlyKlipyItem, Int) -> Void
    let onReport: (WitlyKlipyItem, Int) -> Void
    /// The cursor is in the field, and the keyboard takes its room.
    let onSearching: () -> Void
    let onClose: () -> Void
    
    @State private var place = WitlyPopularPlace()
    @State private var finger = WitlyFinger()
    @State private var width: CGFloat = 375
    @State private var hasAppeared = false
    @FocusState private var isSearching: Bool
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    var body: some View {
        ZStack {
            if !isCovered {
                page
            }
        }
        .background { WitlyFingerMoveWatch(finger: finger) }
        .environment(\.witlyFinger, finger)
        .onAppear {
            guard !hasAppeared else { return }
            hasAppeared = true
            isSearching = isTyping
        }
        .onChange(of: search.words) { search.wordsChanged() }
        .onChange(of: isSearching) {
            if isSearching {
                onSearching()
            }
        }
        .onChange(of: status) { _, status in
            if let status, !isCovered {
                AccessibilityNotification.Announcement(status).post()
            }
        }
    }
    
    // MARK: - Private
    
    private var isLargestText: Bool {
        dynamicTypeSize.isAccessibilitySize
    }
    
    private var page: some View {
        VStack(spacing: 0) {
            // The low sheet is pulled up by it.
            header.witlyTakesPulls(isFull)
            ScrollView {
                results
                    // Or a slow scroll also opens the one it starts on: Apple's FB18927179, see `WitlyMessageMenu`.
                    .simultaneousGesture(TapGesture())
            }
            .witlyComesBack(to: place, among: "\(search.kind) \(search.searchedWords)")
            // A finger on it pulls at the results behind it.
            .overlay(alignment: .bottom) { noticeAtEnd.allowsHitTesting(false) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .scrollDismissesKeyboard(.immediately)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyCreateSheetPopular)
        .accessibilityAction(.escape, onClose)
    }
    
    private var header: some View {
        VStack(alignment: .leading, spacing: WitlyPopularLayout.gap) {
            if isLargestText {
                // KLIPY's rules ask for the whole words in the field, which need the width.
                field
                HStack(spacing: WitlyPopularLayout.gap) {
                    tabs
                    WitlyPopularCloseButton(title: L10n.actionClose, action: onClose)
                }
            } else {
                HStack(spacing: WitlyPopularLayout.gap) {
                    field
                    WitlyPopularCloseButton(title: L10n.actionClose, action: onClose)
                }
                HStack(spacing: 0) {
                    tabs
                        .frame(width: max(0, width - 2 * WitlyPopularLayout.edge) * 0.74)
                    Spacer(minLength: 0)
                    WitlyMascotView(.idea, size: 40)
                }
            }
        }
        .padding(.horizontal, WitlyPopularLayout.edge)
        .padding(.top, 22)
        .padding(.bottom, 9)
        // Behind the field, which covers its lower half.
        .background(alignment: .top) { handle }
    }
    
    @ViewBuilder
    private var handle: some View {
        let bar = Capsule()
            .fill(WitlyTokens.muted)
            .frame(width: 38, height: 5)
            .padding(.top, 9)
            .frame(width: 78, height: WitlyTokens.tapSize, alignment: .top)
            .contentShape(.rect)
        if let onHandle {
            // A pull at it moves the sheet, and must not count as a tap as well.
            WitlySteadyButton(action: onHandle) { bar }
                .buttonStyle(.plain)
                .accessibilityLabel(isFull ? UntranslatedL10n.screenWitlyPopularCollapse : UntranslatedL10n.screenWitlyPopularExpand)
                .accessibilityIdentifier("witly-popular-handle")
        } else {
            bar.accessibilityHidden(true)
        }
    }
    
    private var field: some View {
        HStack(spacing: WitlyPopularLayout.gap) {
            if !isLargestText {
                CompoundIcon(\.search, size: .custom(19), relativeTo: WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.muted)
                    .accessibilityHidden(true)
            }
            // KLIPY's rules ask for these words. They are its only mark on the page.
            TextField(text: $search.words, prompt: Text(UntranslatedL10n.screenWitlyPopularSearch).foregroundStyle(WitlyTokens.muted)) {
                Text(UntranslatedL10n.screenWitlyPopularSearch)
            }
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .focused($isSearching)
            .submitLabel(.search)
            .onSubmit(startSearch)
            .frame(minHeight: WitlyTokens.tapSize)
            .accessibilityIdentifier("witly-popular-field")
            HStack(spacing: 0) {
                if isSearching, !search.words.isEmpty {
                    fieldButton(\.close, title: L10n.actionClear, color: WitlyTokens.ink) { search.words = "" }
                }
                searchButton
            }
        }
        .padding(.leading, 13)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .background(WitlyPopularWell(), in: .rect(cornerRadius: 24))
        .contentShape(.rect(cornerRadius: 24))
        .onTapGesture { isSearching = true }
    }
    
    /// Typing alone searches nothing. It is filled once there is something to search for, as the key on the keyboard can be overlooked.
    private var searchButton: some View {
        let hasWords = !search.words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return WitlySteadyButton(action: startSearch) {
            CompoundIcon(\.chevronRight, size: .small, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(hasWords ? accent.onFill : accent.text)
                // Also without the fill, or the field would grow with the first letter at the largest text.
                .padding(6)
                .background(hasWords ? accent.fill : .clear, in: .circle)
                .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(L10n.actionSearch)
        .accessibilityIdentifier("witly-popular-search")
    }
    
    private func fieldButton(_ icon: KeyPath<CompoundIcons, Image>, title: String, color: Color, action: @escaping () -> Void) -> some View {
        WitlySteadyButton(action: action) {
            CompoundIcon(icon, size: .small, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(color)
                .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(title)
    }
    
    private var tabs: some View {
        WitlyPopularTabs(chosen: search.kind) { search.show($0) }
    }
    
    private var results: some View {
        let feed = search.feed
        let columns = WitlyPopularLayout.columns(inWidth: width, isOnItsSide: verticalSizeClass == .compact)
        return VStack(spacing: 0) {
            WitlyPopularGrid(popular: popular, search: search, columns: columns, tileHeight: WitlyPopularLayout.tileHeight(inWidth: width), canMove: true,
                             finger: finger, focusedIndex: focusedIndex, onOpen: open, onReport: report)
            if let message = WitlyPopularMessage.Content(feed: feed, isSearch: !search.searchedWords.isEmpty) {
                WitlyPopularMessage(content: message, onButton: press)
                    .padding(.top, feed.items.isEmpty ? width * 0.17 : 18)
            } else if feed.phase == .loadingMore {
                Text(UntranslatedL10n.screenWitlyPopularLoadingMore)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, WitlyPopularLayout.edge)
        .padding(.bottom, 21)
    }
    
    @ViewBuilder
    private var noticeAtEnd: some View {
        if let notice {
            WitlyUndoNotice(text: notice)
                .padding(.bottom, WitlyFoot.room)
                .transition(.opacity)
        }
    }
    
    /// What VoiceOver says by itself.
    private var status: String? {
        search.feed.phase == .loadingMore ? UntranslatedL10n.screenWitlyPopularLoadingMore : WitlyPopularMessage.Content(feed: search.feed, isSearch: true)?.title
    }
    
    private func startSearch() {
        isSearching = false
        // The arrow is there while the sheet is low too.
        onSearching()
        search.search()
    }
    
    private func press(_ button: WitlyPopularMessage.Content.Button) {
        switch button {
        case .tryAgain: search.tryAgain()
        case .clearSearch: search.words = ""
        }
    }
    
    private func open(_ item: WitlyKlipyItem, at index: Int) {
        isSearching = false
        place.leave()
        onOpen(item, index)
    }
    
    private func report(_ item: WitlyKlipyItem, at index: Int) {
        isSearching = false
        place.leave()
        onReport(item, index)
    }
}

/// The results beside and below each other. The last one that comes into view asks for more.
struct WitlyPopularGrid: View {
    let popular: WitlyPopular
    let search: WitlyPopularSearch
    let columns: Int
    let tileHeight: CGFloat
    let canMove: Bool
    let finger: WitlyFinger
    let focusedIndex: AccessibilityFocusState<Int?>.Binding
    /// With its place among the results.
    let onOpen: (WitlyKlipyItem, Int) -> Void
    let onReport: (WitlyKlipyItem, Int) -> Void
    
    var body: some View {
        let items = search.feed.items
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: WitlyPopularLayout.gap), count: columns), spacing: WitlyPopularLayout.gap) {
            // By their place: KLIPY can send the same one twice, and none is taken out.
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                WitlyPopularTile(popular: popular, item: item, canMove: canMove, height: tileHeight, finger: finger,
                                 onOpen: { onOpen(item, index) }, onReport: { onReport(item, index) })
                    .accessibilityFocused(focusedIndex, equals: index)
                    .onAppear {
                        if index == items.count - 1 {
                            search.showMore()
                        }
                    }
            }
        }
    }
}

private struct WitlyPopularTile: View {
    private static let holdTime: Duration = .milliseconds(450)
    
    let popular: WitlyPopular
    let item: WitlyKlipyItem
    let canMove: Bool
    let height: CGFloat
    let finger: WitlyFinger
    let onOpen: () -> Void
    let onReport: () -> Void
    
    @State private var isVisible = false
    @State private var hold: Task<Void, Never>?
    
    var body: some View {
        Button(action: finger.pressing(onOpen)) {
            // A meme is whole, as its words are the joke.
            WitlyPopularPicture(popular: popular, file: item.fileForList, isMoving: item.kind == .gif && canMove && isVisible,
                                isFilling: item.kind == .gif, ground: item.kind == .gif ? nil : .init(WitlyTokens.soft))
                .id(item.id)
                .frame(height: height)
                .clipShape(.rect(cornerRadius: WitlyPopularLayout.pictureRadius))
                .contentShape(.rect(cornerRadius: WitlyPopularLayout.pictureRadius))
        }
        .buttonStyle(WitlyPopularTileStyle(onPress: pressed))
        // One that is scrolled away can stay in the list, and would go on moving there.
        .onScrollVisibilityChange(threshold: 0.01) { isVisible = $0 }
        .onDisappear { hold?.cancel() }
        .accessibilityLabel(UntranslatedL10n.screenWitlyPopularPreview(item.shownTitle))
        .accessibilityIdentifier("witly-popular-item")
        // Without a finger there is none that could scroll or hold.
        .accessibilityAction(.default, onOpen)
        .accessibilityAction(named: UntranslatedL10n.screenWitlyPopularReport, onReport)
    }
    
    /// Not a gesture: the button would keep a long press on it from ever being noticed. In a sheet it can stay pressed during a slow scroll.
    private func pressed(_ isPressed: Bool) {
        hold?.cancel()
        guard isPressed else { return }
        hold = Task {
            try? await Task.sleep(for: Self.holdTime)
            guard !Task.isCancelled, !finger.isScrolling() else { return }
            onReport()
        }
    }
}

private struct WitlyPopularTileStyle: ButtonStyle {
    let onPress: (Bool) -> Void
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .onChange(of: configuration.isPressed) { _, isPressed in onPress(isPressed) }
    }
}

// MARK: - One of them

/// One meme or GIF, whole: before it is sent, or before it is reported.
struct WitlyPopularItemPage: View {
    let popular: WitlyPopular
    let item: WitlyKlipyItem
    /// Whether the sheet is at its full height.
    let isFull: Bool
    /// Nil to report it.
    let sendTitle: String?
    let onBack: () -> Void
    /// Pulling down its top line, on the card.
    var onPullDown: () -> Void = { }
    let onConfirm: () async throws -> Void
    
    @Environment(\.witlyIsPopularCard) private var isCard
    @State private var isLoaded = false
    @State private var isBusy = false
    @State private var problem: WitlyKlipyError?
    /// How often its picture was asked for.
    @State private var attempts = 0
    @State private var task: Task<Void, Never>?
    /// Send comes up where a picture of the list was, so the second of two quick taps on that one would send it.
    /// VoiceOver starts on the title, so it can't get to Send by itself.
    @State private var rest = WitlyTapRest(stopsVoiceOver: false)
    @Environment(\.witlyPopularRestTime) private var restTime
    @AccessibilityFocusState private var isTitleFocused: Bool
    
    var body: some View {
        VStack(spacing: isCard ? WitlyPopularLayout.gap : 12) {
            if isCard {
                cardTopLine
            } else {
                HStack(spacing: WitlyPopularLayout.gap) {
                    titleText(WitlyTokens.Fonts.message)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    WitlyPopularCloseButton(title: L10n.actionBack, action: onBack)
                }
                .frame(minHeight: 48)
            }
            picture
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let problem {
                note(WitlyPopularMessage.Content(error: problem, hasButton: !isLoaded))
            }
            button
        }
        .padding(.horizontal, isCard ? WitlyPopularCard.edge : WitlyPopularLayout.edge)
        .padding(.top, isCard ? WitlyPopularCard.edge : 9)
        .padding(.bottom, isCard ? WitlyPopularCard.edge : 6)
        // A finger drawn slowly along Send would otherwise send.
        .witlySteadyButtons()
        .witlyPageTakesPulls(isFull)
        .background(isCard ? WitlyTokens.paper : WitlyTokens.input)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onBack)
        .onAppear {
            rest.began()
            isTitleFocused = true
        }
        .onDisappear { task?.cancel() }
        .task(id: isLoaded) {
            guard isLoaded else { return }
            // Until Send is drawn as one that can be pressed.
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            rest.shown(for: restTime)
        }
        .onChange(of: problem) { _, problem in
            if let problem {
                AccessibilityNotification.Announcement(WitlyPopularMessage.Content(error: problem, hasButton: !isLoaded).title).post()
            }
        }
    }
    
    // MARK: - Private
    
    /// The way back, and what it is in the middle.
    private var cardTopLine: some View {
        HStack(spacing: 0) {
            WitlyPopularBackButton(title: L10n.actionBack, action: onBack)
            titleText(WitlyTokens.Fonts.barTitle)
                .frame(maxWidth: .infinity)
            Color.clear.frame(width: WitlyTokens.tapSize, height: 1)
        }
        .witlyPullsCardDown(onPullDown)
    }
    
    private func titleText(_ font: Font) -> some View {
        Text(title)
            .font(font)
            .foregroundStyle(WitlyTokens.ink)
            .minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($isTitleFocused)
    }
    
    private var title: String {
        guard sendTitle == nil else { return item.kind.title }
        return item.kind == .gif ? UntranslatedL10n.screenWitlyPopularReportGif : UntranslatedL10n.screenWitlyPopularReportMeme
    }
    
    /// The very file that is sent.
    private var picture: some View {
        let file = item.fileToSend?.file
        return WitlyPopularPicture(popular: popular, file: file, isMoving: item.kind == .gif) { error in
            isLoaded = error == nil
            if sendTitle != nil {
                problem = error
            }
        }
        .id(attempts)
        .aspectRatio(file?.ratio ?? 4 / 3, contentMode: .fit)
        .clipShape(.rect(cornerRadius: WitlyPopularLayout.pictureRadius))
        .accessibilityElement()
        .accessibilityLabel(item.shownTitle)
        .accessibilityAddTraits(.isImage)
    }
    
    private func note(_ content: WitlyPopularMessage.Content) -> some View {
        VStack(spacing: 3) {
            Text(content.title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(WitlyTokens.ink)
            if let message = content.message {
                Text(message)
                    .font(WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.muted)
            }
        }
        .multilineTextAlignment(.center)
    }
    
    @ViewBuilder
    private var button: some View {
        if let sendTitle {
            if problem?.canTryAgain == true, !isLoaded, item.fileToSend != nil {
                WitlyMainButton(title: L10n.actionTryAgain) {
                    problem = nil
                    attempts += 1
                    // Send takes the place of this button.
                    rest.began()
                }
            } else {
                WitlyMainButton(title: sendTitle, isBusy: isBusy, action: confirm)
                    .disabled(!isLoaded || isBusy)
                    .environment(\.witlyTapRest, rest)
                    .accessibilityIdentifier("witly-popular-send")
            }
        } else {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyPopularReport, isBusy: isBusy, action: confirm)
                .disabled(isBusy)
        }
    }
    
    private func confirm() {
        guard !isBusy else { return }
        isBusy = true
        problem = nil
        task = Task {
            do {
                try await onConfirm()
            } catch {
                guard !Task.isCancelled else { return }
                problem = error as? WitlyKlipyError ?? .failed
            }
            isBusy = false
        }
    }
}

// MARK: - Parts

/// The round × at the top right.
private struct WitlyPopularCloseButton: View {
    let title: String
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            Image.compound.close
                .resizable()
                .frame(width: 21, height: 21)
                .foregroundStyle(WitlyTokens.ink)
                .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                .background(WitlyPopularWell(), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier("witly-popular-close")
    }
}

/// What there is to say in place of the results, or below them.
struct WitlyPopularMessage: View {
    nonisolated struct Content: Equatable {
        nonisolated enum Button {
            case tryAgain
            case clearSearch
        }
        
        let title: String
        var message: String?
        var button: Button?
        /// Only where it stands alone.
        var mascot: WitlyMascotState?
    }
    
    let content: Content
    let onButton: (Content.Button) -> Void
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyIsPopularCard) private var isCard
    
    var body: some View {
        VStack(spacing: 0) {
            if let mascot = content.mascot {
                WitlyMascotView(mascot, size: 82, isAnimated: mascot == .think)
                    .padding(.bottom, 12)
            }
            Text(content.title)
                .font(isCard ? WitlyTokens.Fonts.barTitle : content.mascot == nil ? WitlyTokens.Fonts.bodyStrong : WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            if let message = content.message {
                Text(message)
                    .font(isCard ? WitlyTokens.Fonts.preview : WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.top, 8)
            }
            if let button = content.button {
                WitlySteadyButton { onButton(button) } label: {
                    Text(button == .tryAgain ? L10n.actionTryAgain : UntranslatedL10n.screenWitlyPopularClear)
                        .font(WitlyTokens.Fonts.bodyStrong)
                        .foregroundStyle(accent.text)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 5)
                        .frame(minHeight: WitlyTokens.tapSize)
                        .background(accent.tint, in: .rect(cornerRadius: 23))
                        .contentShape(.rect(cornerRadius: 23))
                }
                .buttonStyle(WitlyBoardPressedStyle())
                .padding(.top, content.message == nil ? 16 : 22)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

extension WitlyPopularMessage.Content {
    /// Nil while there is nothing to say, or only that more is loading.
    /// - Parameter isSearch: whether the user searched for it, so that there is something to clear.
    init?(feed: WitlyPopularSearch.Feed, isSearch: Bool) {
        let isAlone = feed.items.isEmpty
        switch feed.phase {
        case .searching:
            self.init(title: UntranslatedL10n.screenWitlyPopularSearching, mascot: .think)
        case .ready where isAlone:
            self.init(title: UntranslatedL10n.screenWitlyPopularNoneTitle, message: UntranslatedL10n.screenWitlyPopularNoneMessage,
                      button: isSearch ? .clearSearch : nil, mascot: WitlyMascotState.none)
        case .ready, .loadingMore:
            return nil
        case .failed(let error):
            self.init(error: error, hasButton: true)
            button = error.canTryAgain ? .tryAgain : nil
            mascot = isAlone ? (error == .noConnection ? .off : WitlyMascotState.none) : nil
        }
    }
    
    /// - Parameter hasButton: whether there is a "Try again" for it. Then the words don't say it too.
    init(error: WitlyKlipyError, hasButton: Bool) {
        switch error {
        case .limitReached:
            self.init(title: UntranslatedL10n.screenWitlyPopularLimitTitle, message: UntranslatedL10n.screenWitlyPopularLimitMessage)
        case .noConnection where hasButton:
            self.init(title: UntranslatedL10n.screenWitlyCreateSheetNoSignal)
        case .noConnection, .failed, .unavailable:
            self.init(title: hasButton ? UntranslatedL10n.screenWitlyPopularFailed : UntranslatedL10n.screenWitlyInboxActionFailed)
        }
    }
}

private extension WitlyKlipyKind {
    var title: String {
        self == .gif ? UntranslatedL10n.screenWitlyPopularGif : UntranslatedL10n.screenWitlyIdeasMeme
    }
}

private extension WitlyKlipyItem {
    /// KLIPY's title, or what it is.
    var shownTitle: String {
        if let title, !title.isEmpty {
            return title
        }
        return kind.title
    }
}

private extension WitlyKlipyItem.File {
    var ratio: CGFloat {
        width > 0 && height > 0 ? CGFloat(width) / CGFloat(height) : 4 / 3
    }
}

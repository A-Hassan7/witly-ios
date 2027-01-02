//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// GIFs and memes from KLIPY, with a search. A tap shows one whole before it is sent, and a hold reports it. All in one sheet, so that the way back
/// leads to the same place among the results. Over a chat it floats, see `WitlyPopularOverChat`. Anywhere else it is a page, `WitlyPopularPage`.
struct WitlyPopularSheet: View {
    let assistant: WitlyAssistant
    /// The chat it goes to. Without one the user picks it.
    let roomID: String?
    var roomName: String?
    let search: WitlyPopularSearch
    /// The held message whose quote is in the sheet, which what is sent replies to.
    var target = WitlyPopularTarget()
    let choice: WitlyPopularChoice
    let place: WitlyPopularPlace
    /// Whether iOS presents it, as a sheet of full height.
    var isPage = false
    let isFull: Bool
    /// Nil where it has only one height.
    var onGrip: (() -> Void)?
    /// The cursor is in the field, and the keyboard needs the room.
    var onSearching: () -> Void = { }
    let onClose: () -> Void
    
    /// The chat that the user picked for the one that is open, where there was none.
    @State private var chosenChat: WitlyAssistant.Destination?
    @State private var isChoosingChat = false
    /// The place of the result that VoiceOver is on.
    @AccessibilityFocusState private var focusedIndex: Int?
    
    var body: some View {
        let grip = WitlyPopularGrip(isFull: isFull, onTap: onGrip)
        ZStack(alignment: .top) {
            if let opened = choice.opened {
                WitlyPopularItemPage(popular: assistant.popular, item: opened.item, sendTitle: opened.isReport ? nil : destination.sendTitle, target: target,
                                     isPage: isPage, grip: grip, onBack: choice.close) { try await confirm(opened) }
            } else {
                WitlyPopularResults(popular: assistant.popular, search: search, target: target, choice: choice, place: place, isPage: isPage, isFull: isFull,
                                    grip: grip, focusedIndex: $focusedIndex, onSearching: onSearching, onClose: onClose)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("witly-popular-sheet")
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
    
    private var destination: WitlyAssistant.Destination {
        chosenChat ?? .init(roomID: roomID, name: roomID.flatMap { assistant.sources.roomName(for: $0) } ?? roomName)
    }
    
    private func confirm(_ opened: WitlyPopularChoice.Opened) async throws {
        let roomID = destination.namedRoomID
        if roomID == nil, !opened.isReport {
            isChoosingChat = true
        } else {
            // Sending also closes the sheet, as every way out of one of Witly's sheets does.
            try await choice.confirm(opened, to: roomID, replyingTo: target, through: assistant.actions)
        }
    }
}

private extension EnvironmentValues {
    /// Of what can be tapped in the sheet. iOS draws a sheet of its own a little smaller, and 44 would be less than 44 there.
    @Entry var witlyPopularTapSize = WitlyTokens.tapSize
}

/// The same as a page, where there is no message field to float over.
struct WitlyPopularPage: View {
    let assistant: WitlyAssistant
    let roomID: String?
    
    @State private var search: WitlyPopularSearch
    @State private var choice: WitlyPopularChoice
    @State private var place = WitlyPopularPlace()
    @Environment(\.dismiss) private var dismiss
    
    /// Opens with what is popular now and an empty field: no word that Witly chose goes to KLIPY.
    init(assistant: WitlyAssistant, roomID: String?) {
        self.init(assistant: assistant, roomID: roomID, search: .init(popular: assistant.popular, kind: .gif))
    }
    
    /// With a search of its own, for made-up screens.
    init(assistant: WitlyAssistant, roomID: String?, search: WitlyPopularSearch) {
        self.assistant = assistant
        self.roomID = roomID
        _search = State(initialValue: search)
        _choice = State(initialValue: .init(popular: assistant.popular))
    }
    
    var body: some View {
        WitlyPopularSheet(assistant: assistant, roomID: roomID, search: search, choice: choice, place: place, isPage: true, isFull: true) { dismiss() }
            .environment(\.witlyPopularTapSize, 46)
            .background(WitlyTokens.paper)
            .witlySheetHeight(nil, or: [.large])
            .presentationContentInteraction(.scrolls)
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(WitlyPopularPlacement.corner)
            .presentationBackground(WitlyTokens.paper)
    }
}

/// The sizes of the sheet.
nonisolated enum WitlyPopularLayout {
    /// Beside all that is above the results.
    static let edge: CGFloat = 12
    /// Between the parts above the results.
    static let gap: CGFloat = 8
    /// The grip with what is around it.
    static let gripHeight: CGFloat = 20
    /// Between two results, both ways.
    static let tileGap: CGFloat = 4
    /// Of the one that is open, where its page scrolls.
    static let scrolledPictureHeight: CGFloat = 200
    /// Beside the results, and under the last ones.
    static let tileEdge: CGFloat = 8
    /// Of a result.
    static let tileRadius: CGFloat = 6
    /// Of one that is open.
    static let pictureRadius: CGFloat = 22
    
    /// Floating it would leave the results too little room.
    static func isAlwaysFull(textSize: DynamicTypeSize, isOnItsSide: Bool) -> Bool {
        isOnItsSide || textSize.isAccessibilitySize
    }
    
    /// Three, or two with the largest text. On its side as many as fit with 104 or more each, so that they don't get wider instead.
    static func columns(inWidth width: CGFloat, isOnItsSide: Bool, isLargestText: Bool) -> Int {
        guard isOnItsSide else { return isLargestText ? 2 : 3 }
        return max(3, Int((width - 2 * tileEdge + tileGap) / (104 + tileGap)))
    }
    
    /// Of a result, from the shape of its picture: at most twice as high as it is wide, and high enough for a finger. Only one that is taller
    /// or wider than that has some ground around it, as nothing is ever cut off.
    static func tileHeight(of ratio: CGFloat, inWidth width: CGFloat) -> CGFloat {
        max(44, min(width / ratio, 2 * width))
    }
}

// MARK: - Results

private struct WitlyPopularResults: View {
    let popular: WitlyPopular
    @Bindable var search: WitlyPopularSearch
    let target: WitlyPopularTarget
    let choice: WitlyPopularChoice
    let place: WitlyPopularPlace
    let isPage: Bool
    let isFull: Bool
    let grip: WitlyPopularGrip
    let focusedIndex: AccessibilityFocusState<Int?>.Binding
    let onSearching: () -> Void
    let onClose: () -> Void
    
    @State private var finger = WitlyFinger()
    @State private var width: CGFloat = 375
    /// Of the place of the results, on the screen.
    @State private var end: CGFloat = 0
    @State private var keyboardTop = CGFloat.infinity
    @FocusState private var isSearching: Bool
    @AccessibilityFocusState private var isCloseFocused: Bool
    @Environment(\.witlyAccent) private var accent
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.witlyPopularTapSize) private var tapSize
    
    var body: some View {
        VStack(spacing: 0) {
            if !isLargestText {
                if isPage {
                    header.witlyTakesPulls()
                } else {
                    // precheck:ignore takes-pulls: this one is no sheet of iOS, and a pull here moves it, see `WitlyPopularPull`.
                    header
                }
            }
            // To the edges of the sheet, which cut off the results that go on below.
            ScrollView {
                VStack(spacing: 0) {
                    // It would leave them no room.
                    if isLargestText {
                        header
                    }
                    results
                }
                // A scroll view is only as wide as what is in it, and what stands over it too.
                .frame(maxWidth: .infinity)
                // Or a slow scroll also opens the one it starts on: Apple's FB18927179, see `WitlyMessageMenu`.
                .simultaneousGesture(TapGesture())
            }
            .witlyComesBack(to: place, among: "\(search.kind) \(search.searchedWords)")
            .scrollDismissesKeyboard(.immediately)
            .overlay {
                if !isLargestText, search.feed.items.isEmpty, let message {
                    messageView(message)
                        .frame(maxHeight: .infinity)
                        .padding(.bottom, coveredHeight)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { end = $0 }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                keyboardTop = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.minY ?? .infinity
            }
            // A finger on it pulls at the results behind it.
            .overlay(alignment: .bottom) { noticeAtEnd.allowsHitTesting(false) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background { WitlyFingerMoveWatch(finger: finger).allowsHitTesting(false) }
        .environment(\.witlyFinger, finger)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyDubPopular)
        .accessibilityAction(.escape, onClose)
        .onAppear {
            // Not on the way back from one of them, which VoiceOver goes to.
            if place.isAtStart {
                isCloseFocused = true
            }
        }
        .onChange(of: search.words) { search.wordsChanged() }
        .onChange(of: isSearching) {
            if isSearching {
                onSearching()
            }
        }
        .onChange(of: isFull) {
            // The keyboard would cover the floating sheet.
            if !isFull {
                isSearching = false
            }
        }
        .onChange(of: status) { _, status in
            if let status {
                AccessibilityNotification.Announcement(status).post()
            }
        }
    }
    
    // MARK: - Private
    
    private var isLargestText: Bool {
        dynamicTypeSize.isAccessibilitySize
    }
    
    /// By the keyboard, which lies over the sheet in a chat. The page has given it that room already.
    private var coveredHeight: CGFloat {
        isSearching ? max(0, end - keyboardTop) : 0
    }
    
    private var columns: Int {
        WitlyPopularLayout.columns(inWidth: width, isOnItsSide: verticalSizeClass == .compact, isLargestText: isLargestText)
    }
    
    private var header: some View {
        VStack(spacing: WitlyPopularLayout.gap) {
            if let reply = target.reply {
                WitlyPopularQuote(reply: reply, target: target)
            }
            if isLargestText {
                // KLIPY's rules ask for the whole words in the field, which need the width.
                field
                HStack(spacing: WitlyPopularLayout.gap) {
                    kinds
                    closeButton
                }
            } else {
                HStack(spacing: WitlyPopularLayout.gap) {
                    field
                    closeButton
                }
                kinds
            }
        }
        .padding(.horizontal, WitlyPopularLayout.edge)
        .padding(.bottom, WitlyPopularLayout.gap)
        .witlyBelowGrip(grip)
    }
    
    private var field: some View {
        HStack(spacing: WitlyPopularLayout.gap) {
            if !isLargestText {
                CompoundIcon(\.search, size: .custom(19), relativeTo: WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.muted)
                    .accessibilityHidden(true)
            }
            // KLIPY's rules ask for these words. They are its only mark on the sheet.
            TextField(text: $search.words, prompt: Text(UntranslatedL10n.screenWitlyPopularSearch).foregroundStyle(WitlyTokens.muted)) {
                Text(UntranslatedL10n.screenWitlyPopularSearch)
            }
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .focused($isSearching)
            .submitLabel(.search)
            .onSubmit(startSearch)
            .frame(minHeight: tapSize)
            .accessibilityIdentifier("witly-popular-field")
            if !search.words.isEmpty {
                HStack(spacing: 0) {
                    if isSearching {
                        clearButton
                    }
                    searchButton
                }
            }
        }
        .padding(.leading, 13)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .background(WitlyTokens.field, in: .rect(cornerRadius: 22))
        .contentShape(.rect(cornerRadius: 22))
        .onTapGesture { isSearching = true }
    }
    
    /// Typing alone searches nothing, and the key on the keyboard can be overlooked.
    private var searchButton: some View {
        WitlySteadyButton(action: startSearch) {
            CompoundIcon(\.chevronRight, size: .small, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(accent.onFill)
                .padding(6)
                .background(accent.fill, in: .circle)
                .frame(minWidth: tapSize, minHeight: tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(L10n.actionSearch)
        .accessibilityIdentifier("witly-popular-search")
    }
    
    private var clearButton: some View {
        WitlySteadyButton { search.words = "" } label: {
            CompoundIcon(\.close, size: .small, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.ink)
                .frame(minWidth: tapSize, minHeight: tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(L10n.actionClear)
    }
    
    private var closeButton: some View {
        WitlySteadyButton(action: onClose) {
            Image.compound.close
                .resizable()
                // The sign fills about half of it: 11, and 20 with the largest text.
                .frame(width: isLargestText ? 38 : 21, height: isLargestText ? 38 : 21)
                .foregroundStyle(WitlyTokens.ink)
                .frame(width: tapSize, height: tapSize)
                .background(WitlyTokens.field, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel(L10n.actionClose)
        .accessibilityFocused($isCloseFocused)
        .accessibilityIdentifier("witly-popular-close")
    }
    
    @ViewBuilder
    private var kinds: some View {
        if isLargestText {
            ViewThatFits(in: .horizontal) {
                slider
                WitlyChoiceList(choices: Self.choices, selection: search.kind, label: UntranslatedL10n.screenWitlyDubPopular, identifier: "witly-popular-kind",
                                track: WitlyTokens.field, fill: fill, onChoose: search.show)
            }
        } else {
            slider
        }
    }
    
    private var slider: some View {
        WitlyChoiceSlider(choices: Self.choices, selection: search.kind, label: UntranslatedL10n.screenWitlyDubPopular, identifier: "witly-popular-kind",
                          track: WitlyTokens.field, fill: fill, leastHeight: tapSize, onChoose: search.show)
    }
    
    private static let choices: [WitlyChoice<WitlyKlipyKind>] = [.init(id: .gif, name: UntranslatedL10n.screenWitlyPopularGifs),
                                                                 .init(id: .meme, name: UntranslatedL10n.screenWitlyPopularMemes)]
    
    /// In dark the sheet is darker than the track, and the tint stands out instead.
    private var fill: Color? {
        colorScheme == .dark ? nil : WitlyTokens.paper
    }
    
    private var message: WitlyPopularMessage.Content? {
        WitlyPopularMessage.Content(feed: search.feed, isSearch: !search.searchedWords.isEmpty)
    }
    
    @ViewBuilder
    private var results: some View {
        let feed = search.feed
        if !feed.items.isEmpty {
            WitlyPopularGrid(popular: popular, search: search, columns: columns, finger: finger, focusedIndex: focusedIndex,
                             onOpen: { open($0, at: $1) }, onReport: { open($0, at: $1, isReport: true) })
                .padding([.horizontal, .bottom], WitlyPopularLayout.tileEdge)
        }
        if let message, isLargestText || !feed.items.isEmpty {
            messageView(message)
                .padding(.bottom, WitlyPopularLayout.edge)
        } else if feed.phase == .loadingMore {
            Text(UntranslatedL10n.screenWitlyPopularLoadingMore)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
                .padding(.bottom, WitlyPopularLayout.edge)
        }
    }
    
    private func messageView(_ message: WitlyPopularMessage.Content) -> some View {
        WitlyPopularMessage(content: message, onButton: press)
            .padding(.horizontal, WitlyPopularLayout.edge)
    }
    
    @ViewBuilder
    private var noticeAtEnd: some View {
        if let notice = choice.notice {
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
        search.search()
    }
    
    private func press(_ button: WitlyPopularMessage.Content.Button) {
        switch button {
        case .tryAgain: search.tryAgain()
        case .clearSearch: search.clear()
        }
    }
    
    private func open(_ item: WitlyKlipyItem, at index: Int, isReport: Bool = false) {
        isSearching = false
        place.leave()
        choice.open(item, at: index, foundWith: search.searchedWords, isReport: isReport)
    }
}

// MARK: - One of them

/// One meme or GIF, whole: before it is sent, or before it is reported.
struct WitlyPopularItemPage: View {
    let popular: WitlyPopular
    let item: WitlyKlipyItem
    /// Nil to report it.
    let sendTitle: String?
    var target = WitlyPopularTarget()
    var isPage = false
    var grip = WitlyPopularGrip(isFull: false)
    let onBack: () -> Void
    let onConfirm: () async throws -> Void
    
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
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.witlyPopularTapSize) private var tapSize
    
    /// With the quote and large text an iPhone on its side has no room for the picture and Send.
    private var scrolls: Bool {
        target.reply != nil && dynamicTypeSize.isAccessibilitySize && verticalSizeClass == .compact
    }
    
    var body: some View {
        ZStack {
            if scrolls {
                ScrollView { content }
            } else if isPage {
                content.witlyPageTakesPulls()
            } else {
                content
            }
        }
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
    
    private var content: some View {
        VStack(spacing: WitlyPopularLayout.gap) {
            if let reply = target.reply {
                WitlyPopularQuote(reply: reply, target: target)
                    .padding(.horizontal, WitlyPopularLayout.edge - WitlyPopularLayout.tileEdge)
            }
            topLine
            picture
                .frame(height: scrolls ? WitlyPopularLayout.scrolledPictureHeight : nil)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let problem {
                note(WitlyPopularMessage.Content(error: problem, hasButton: !isLoaded))
            }
            button
        }
        .padding(.horizontal, WitlyPopularLayout.tileEdge)
        .padding(.bottom, 10)
        .witlyBelowGrip(grip)
        // A finger drawn slowly along Send would otherwise send.
        .witlySteadyButtons()
    }
    
    /// The way back, and what it is in the middle.
    private var topLine: some View {
        HStack(spacing: 0) {
            WitlySteadyButton(action: onBack) {
                Image(systemName: "arrow.backward")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(accent.text)
                    .frame(width: tapSize, height: tapSize)
                    .contentShape(.rect)
            }
            .buttonStyle(WitlyBoardPressedStyle())
            .accessibilityLabel(L10n.actionBack)
            .accessibilityIdentifier("witly-popular-back")
            Text(title)
                .font(WitlyTokens.Fonts.barTitle)
                .foregroundStyle(WitlyTokens.ink)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)
                .frame(maxWidth: .infinity)
            Color.clear.frame(width: tapSize, height: 1)
        }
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
        .aspectRatio(file?.ratio ?? WitlyKlipyItem.File.usualRatio, contentMode: .fit)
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
                // It can fail at once, and the second of two quick taps would send it unseen.
                rest.began()
                rest.shown(for: restTime)
            }
            isBusy = false
        }
    }
}

// MARK: - Parts

/// At the top of the sheet. Pulling it is up to the sheet.
struct WitlyPopularGrip: View {
    let isFull: Bool
    /// Nil where the sheet has only one height.
    var onTap: (() -> Void)?
    
    var body: some View {
        let bar = Capsule()
            .fill(WitlyTokens.muted)
            .frame(width: 38, height: 5)
            .padding(.top, 8)
            .frame(width: 78, height: WitlyTokens.tapSize, alignment: .top)
            .contentShape(.rect)
        if let onTap {
            // A pull at it moves the sheet, and must not count as a tap as well.
            WitlySteadyButton(action: onTap) { bar }
                .buttonStyle(.plain)
                .accessibilityLabel(isFull ? UntranslatedL10n.screenWitlyPopularCollapse : UntranslatedL10n.screenWitlyPopularExpand)
                .accessibilityIdentifier("witly-popular-handle")
        } else {
            bar.accessibilityHidden(true)
        }
    }
}

private extension View {
    /// Its lower half lies behind what comes below it.
    func witlyBelowGrip(_ grip: WitlyPopularGrip) -> some View {
        padding(.top, WitlyPopularLayout.gripHeight)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) { grip }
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
    @Environment(\.witlyPopularTapSize) private var tapSize
    
    var body: some View {
        // Under the keyboard there can be too little room for both.
        ViewThatFits(in: .vertical) {
            if let mascot = content.mascot {
                VStack(spacing: 12) {
                    WitlyMascotView(mascot, size: 82, isAnimated: mascot == .think)
                    words
                }
            }
            words
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
    
    private var words: some View {
        VStack(spacing: 0) {
            Text(content.title)
                .font(WitlyTokens.Fonts.barTitle)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            if let message = content.message {
                Text(message)
                    .font(WitlyTokens.Fonts.preview)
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
                        .frame(minHeight: tapSize)
                        .background(accent.tint, in: .rect(cornerRadius: 23))
                        .contentShape(.rect(cornerRadius: 23))
                }
                .buttonStyle(WitlyBoardPressedStyle())
                .padding(.top, content.message == nil ? 16 : 22)
            }
        }
        .multilineTextAlignment(.center)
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

extension WitlyKlipyItem {
    /// KLIPY's title, or what it is.
    var shownTitle: String {
        if let title, !title.isEmpty {
            return title
        }
        return kind.title
    }
}

nonisolated extension WitlyKlipyItem.File {
    /// For one that KLIPY sends without its size.
    static let usualRatio: CGFloat = 4 / 3
    
    /// Width by height. Known before the picture is there.
    var ratio: CGFloat {
        width > 0 && height > 0 ? CGFloat(width) / CGFloat(height) : Self.usualRatio
    }
}

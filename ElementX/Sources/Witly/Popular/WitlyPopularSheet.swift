//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Popular": memes and GIFs from KLIPY, with a search. A tap shows one before it is sent, and a hold reports it. All in one sheet, so
/// that the way back leads to the same place among the results.
struct WitlyPopularSheet: View {
    private static let lowDetent = PresentationDetent.fraction(0.72)
    
    private struct Opened: Equatable {
        let item: WitlyKlipyItem
        /// The search that found it.
        let words: String
        let isFromFirstSearch: Bool
        var isReport = false
        /// The chat that the user picked for it, where there was none.
        var chosen: WitlyAssistant.Destination?
    }
    
    let assistant: WitlyAssistant
    /// The chat it goes to. Without one the user picks it.
    let roomID: String?
    /// Is called once one is in its chat, which is after the sheet has closed. Only for one of the results that it opened with.
    let onSent: () -> Void
    
    @State private var search: WitlyPopularSearch
    @State private var opened: Opened?
    @State private var isChoosingChat = false
    /// What came of a report.
    @State private var notice: String?
    @State private var detent = Self.lowDetent
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    /// - Parameters:
    ///   - words: what to search for at once. Empty for what is popular now.
    init(assistant: WitlyAssistant, roomID: String?, kind: WitlyKlipyKind = .meme, words: String = "", onSent: @escaping () -> Void = { }) {
        self.assistant = assistant
        self.roomID = roomID
        self.onSent = onSent
        _search = State(initialValue: .init(popular: assistant.popular, kind: kind, words: words))
    }
    
    var body: some View {
        ZStack(alignment: .top) {
            WitlyPopularResults(popular: assistant.popular, search: search, isCovered: opened != nil, scrollsAll: scrollsAll, notice: notice,
                                onOpen: { open($0) }, onReport: { open($0, isReport: true) }, onSearching: { detent = .large }, onCancel: { dismiss() })
                // Kept, so that it is still where the user left it.
                .opacity(opened == nil ? 1 : 0)
                .allowsHitTesting(opened == nil)
                .accessibilityHidden(opened != nil)
            if let opened {
                WitlyPopularItemPage(popular: assistant.popular, item: opened.item, sendTitle: opened.isReport ? nil : (opened.chosen ?? destination).sendTitle,
                                     onBack: { close() }, onConfirm: { try await confirm(opened) })
            }
        }
        .background(WitlyTokens.paper)
        .witlySheetHeight(nil, or: scrollsAll ? [.large] : [Self.lowDetent, .large], selection: .init { scrollsAll ? .large : detent } set: { detent = $0 })
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.paper)
        .witlyChoosesChat(isPresented: $isChoosingChat, assistant: assistant) { opened?.chosen = $0 }
        .onAppear { search.start() }
        .onDisappear { search.stop() }
        .task(id: notice) {
            guard notice != nil else { return }
            try? await Task.sleep(for: WitlyTokens.Stay.shortMessage)
            guard !Task.isCancelled else { return }
            notice = nil
        }
    }
    
    // MARK: - Private
    
    /// Otherwise the heading, the field and "Cancel" would leave no room for the results.
    private var scrollsAll: Bool {
        dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact
    }
    
    private var destination: WitlyAssistant.Destination {
        .init(roomID: roomID, name: roomID.flatMap { assistant.sources.roomName(for: $0) })
    }
    
    private func open(_ item: WitlyKlipyItem, isReport: Bool = false) {
        // When the finger that held one lifts, its button takes that for a tap.
        guard opened == nil else { return }
        opened = .init(item: item, words: search.searchedWords, isFromFirstSearch: search.isFirstSearch, isReport: isReport)
        AccessibilityNotification.ScreenChanged().post()
    }
    
    private func close() {
        opened = nil
        AccessibilityNotification.ScreenChanged().post()
    }
    
    private func confirm(_ opened: Opened) async throws {
        if opened.isReport {
            notice = nil
            var words = UntranslatedL10n.screenWitlyPopularReported
            do {
                try await assistant.popular.report(opened.item)
            } catch {
                words = UntranslatedL10n.screenWitlyInboxActionFailed
            }
            // The user may have gone back meanwhile, and opened another one.
            try Task.checkCancellation()
            close()
            notice = words
        } else if let roomID = (opened.chosen ?? destination).namedRoomID {
            // This also closes the sheet, as every way out of one of Witly's sheets does.
            try await assistant.popular.send(opened.item, foundWith: opened.words, to: roomID, through: assistant.actions,
                                             onSent: opened.isFromFirstSearch ? onSent : { })
        } else {
            isChoosingChat = true
        }
    }
}

// MARK: - Results

private struct WitlyPopularResults: View {
    let popular: WitlyPopular
    @Bindable var search: WitlyPopularSearch
    /// One of them is open over it, so nothing moves here.
    let isCovered: Bool
    let scrollsAll: Bool
    /// What came of a report.
    let notice: String?
    let onOpen: (WitlyKlipyItem) -> Void
    let onReport: (WitlyKlipyItem) -> Void
    /// The cursor is in the field, and the keyboard takes its room.
    let onSearching: () -> Void
    let onCancel: () -> Void
    
    @State private var position = ScrollPosition(edge: .top)
    @State private var finger = WitlyFinger()
    @FocusState private var isSearching: Bool
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Group {
            if scrollsAll {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 0) {
                            header
                            // The end of the results moves on while they are scrolled.
                            WitlyPopularMark()
                                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                                .padding(.bottom, 12)
                            results
                        }
                        .padding(.top, 26 - WitlyGrabberStrip.height)
                        .simultaneousGesture(TapGesture())
                    }
                    .scrollPosition($position)
                    .witlyFadesWhereCut(height: 48)
                    .witlyScrollsBelowGrabber()
                    .overlay(alignment: .bottom) { noticeAboveFoot }
                    cancelButton
                }
            } else {
                VStack(spacing: 0) {
                    header
                        .padding(.top, 26)
                    ScrollView {
                        // Or a slow scroll also opens the one it starts on: Apple's FB18927179, see `WitlyMessageMenu`.
                        results.simultaneousGesture(TapGesture())
                    }
                    .scrollPosition($position)
                    .witlyFadesWhereCut(height: 48, alsoAtTop: true)
                    .overlay(alignment: .bottom) { noticeAboveFoot }
                    WitlyPopularMark()
                        .padding(.top, 9)
                        .padding(.horizontal, WitlyTokens.Space.screenEdge)
                    cancelButton
                }
            }
        }
        .background { WitlyFingerMoveWatch(finger: finger) }
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: search.words) { search.wordsChanged() }
        .onChange(of: isSearching) {
            if isSearching {
                onSearching()
            }
        }
        .onChange(of: "\(search.kind) \(search.searchedWords)") { position.scrollTo(edge: .top) }
        .onChange(of: status) { _, status in
            if let status, !isCovered {
                AccessibilityNotification.Announcement(status).post()
            }
        }
    }
    
    // MARK: - Private
    
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(UntranslatedL10n.screenWitlyPopularTitle)
                .font(WitlyTokens.Fonts.dialogTitle)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            // The button goes below the field when large text leaves no room beside it.
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                field
                searchButton
            }
            segments
        }
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
        .padding(.bottom, 12)
    }
    
    private var field: some View {
        HStack(spacing: 8) {
            CompoundIcon(\.search, size: .small, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
                .accessibilityHidden(true)
            // KLIPY's rules ask for these words.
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
            if !search.words.isEmpty {
                Button { search.words = "" } label: {
                    CompoundIcon(\.close, size: .small, relativeTo: WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.actionClear)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, search.words.isEmpty ? 14 : 0)
        .background(WitlyTokens.field, in: .capsule)
        .overlay {
            Capsule().strokeBorder(accent.text, lineWidth: isSearching ? 2 : 0)
        }
        .contentShape(.capsule)
        .onTapGesture { isSearching = true }
    }
    
    private var searchButton: some View {
        Button(action: startSearch) {
            Text(L10n.actionSearch)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(accent.text)
                .padding(.horizontal, 15)
                .frame(minHeight: WitlyTokens.tapSize)
                .background(accent.tint, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityIdentifier("witly-popular-search")
    }
    
    private var segments: some View {
        HStack(spacing: 3) {
            segment(UntranslatedL10n.screenWitlyPopularMemes, kind: .meme)
            segment(UntranslatedL10n.screenWitlyPopularGifs, kind: .gif)
        }
        .padding(4)
        .background(WitlyTokens.field, in: .rect(cornerRadius: 18))
        .fixedSize(horizontal: false, vertical: true)
    }
    
    private func segment(_ title: String, kind: WitlyKlipyKind) -> some View {
        let isSelected = search.kind == kind
        return Button { search.show(kind) } label: {
            Text(title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(isSelected ? WitlyTokens.ink : WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .padding(5)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, maxHeight: .infinity)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 15)
                            .fill(WitlyTokens.paper)
                            .shadow(color: .black.opacity(0.13), radius: 2.5, y: 1)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    private var results: some View {
        let feed = search.feed
        return VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: 2), spacing: 9) {
                // By their place: KLIPY can send the same one twice, and none is taken out.
                ForEach(Array(feed.items.enumerated()), id: \.offset) { index, item in
                    WitlyPopularTile(popular: popular, item: item, isMoving: !isCovered, finger: finger, onOpen: { open(item) }, onReport: { report(item) })
                        .onAppear {
                            if index == feed.items.count - 1 {
                                search.showMore()
                            }
                        }
                }
            }
            switch feed.phase {
            case .searching:
                WitlyPopularNote(title: UntranslatedL10n.screenWitlyPopularSearching)
            case .ready:
                if feed.items.isEmpty {
                    WitlyPopularNote(title: UntranslatedL10n.screenWitlyPopularNoneTitle, message: UntranslatedL10n.screenWitlyPopularNoneMessage)
                }
            case .loadingMore:
                Text(UntranslatedL10n.screenWitlyPopularLoadingMore)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.vertical, 12)
            case .failed(let error):
                WitlyPopularNote(error: error, hasButton: true, onTryAgain: { search.tryAgain() })
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, WitlyTokens.Space.screenEdge)
    }
    
    /// At the end of what scrolls, so it covers neither KLIPY's mark nor "Cancel", however high they are.
    @ViewBuilder
    private var noticeAboveFoot: some View {
        if let notice {
            WitlyUndoNotice(text: notice)
                .padding(.bottom, 8)
                .transition(.opacity)
        }
    }
    
    private var cancelButton: some View {
        WitlyTextButton(title: L10n.actionCancel, action: onCancel)
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, 6)
    }
    
    /// What VoiceOver says by itself.
    private var status: String? {
        switch search.feed.phase {
        case .searching: UntranslatedL10n.screenWitlyPopularSearching
        case .ready: search.feed.items.isEmpty ? UntranslatedL10n.screenWitlyPopularNoneTitle : nil
        case .loadingMore: UntranslatedL10n.screenWitlyPopularLoadingMore
        case .failed(let error): WitlyPopularNote.texts(of: error, hasButton: true).title
        }
    }
    
    private func startSearch() {
        isSearching = false
        search.search()
    }
    
    private func open(_ item: WitlyKlipyItem) {
        isSearching = false
        onOpen(item)
    }
    
    private func report(_ item: WitlyKlipyItem) {
        isSearching = false
        onReport(item)
    }
}

private struct WitlyPopularTile: View {
    let popular: WitlyPopular
    let item: WitlyKlipyItem
    let isMoving: Bool
    let finger: WitlyFinger
    let onOpen: () -> Void
    let onReport: () -> Void
    
    @State private var hold: Task<Void, Never>?
    /// Goes up with every one that is held, for the phone to answer.
    @State private var holds = 0
    
    var body: some View {
        Button(action: finger.pressing(onOpen)) {
            WitlyPopularPicture(popular: popular, file: item.fileForList, isMoving: item.kind == .gif && isMoving, isFilling: true)
                .id(item.id)
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    if item.kind == .gif {
                        badge
                    }
                }
                .clipShape(.rect(cornerRadius: WitlyTokens.Radius.notice))
                .contentShape(.rect(cornerRadius: WitlyTokens.Radius.notice))
        }
        .buttonStyle(WitlyPopularTileStyle(onPress: pressed))
        .sensoryFeedback(.impact(weight: .heavy), trigger: holds)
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
            try? await Task.sleep(for: WitlyChatSwipe.holdTime)
            guard !Task.isCancelled, !finger.isScrolling() else { return }
            holds += 1
            onReport()
        }
    }
    
    private var badge: some View {
        Text(UntranslatedL10n.screenWitlyPopularGif)
            .font(WitlyTokens.Fonts.count)
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(.black.opacity(0.6), in: .rect(cornerRadius: 6))
            .padding(8)
            // It lies on a picture, which doesn't grow with the text.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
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
private struct WitlyPopularItemPage: View {
    let popular: WitlyPopular
    let item: WitlyKlipyItem
    /// Nil to report it.
    let sendTitle: String?
    let onBack: () -> Void
    let onConfirm: () async throws -> Void
    
    @State private var isLoaded = false
    @State private var isBusy = false
    @State private var problem: WitlyKlipyError?
    /// How often its picture was asked for.
    @State private var attempts = 0
    @State private var task: Task<Void, Never>?
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(WitlyTokens.Fonts.dialogTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 14)
                picture
                    .frame(maxWidth: .infinity)
                WitlyPopularMark()
                    .padding(.top, 9)
                if let problem {
                    WitlyPopularNote(error: problem, hasButton: !isLoaded)
                }
                button
                    .padding(.top, 14)
                WitlyTextButton(title: UntranslatedL10n.screenWitlyPopularBack, action: onBack)
                    .padding(.top, 4)
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.top, 26 - WitlyGrabberStrip.height)
            .padding(.bottom, 6)
            .simultaneousGesture(TapGesture())
        }
        .scrollBounceBehavior(.basedOnSize)
        .witlyScrollsBelowGrabber()
        .background(WitlyTokens.paper)
        .onDisappear { task?.cancel() }
    }
    
    // MARK: - Private
    
    private var title: String {
        guard sendTitle == nil else { return item.shownTitle }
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
        .clipShape(.rect(cornerRadius: WitlyTokens.Radius.notice))
        .frame(maxHeight: 320)
        .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var button: some View {
        if let sendTitle {
            if problem?.canTryAgain == true, !isLoaded, item.fileToSend != nil {
                WitlyMainButton(title: L10n.actionTryAgain) {
                    problem = nil
                    attempts += 1
                }
            } else {
                WitlyMainButton(title: sendTitle, isBusy: isBusy, action: confirm)
                    .disabled(!isLoaded || isBusy)
                    .accessibilityIdentifier("witly-popular-send")
            }
        } else {
            Button(UntranslatedL10n.screenWitlyPopularReport, action: confirm)
                .buttonStyle(WitlyMainButtonStyle(isDestructive: true))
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

private struct WitlyPopularMark: View {
    var body: some View {
        Text(UntranslatedL10n.screenWitlyPopularMark)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

/// What there is to say in place of the results, or below them.
private struct WitlyPopularNote: View {
    let title: String
    var message: String?
    var onTryAgain: (() -> Void)?
    
    init(title: String, message: String? = nil) {
        self.title = title
        self.message = message
    }
    
    /// - Parameters:
    ///   - hasButton: whether there is a "Try again" for it, here or below. Then the words don't say it too.
    ///   - onTryAgain: is offered only where it can help at once.
    init(error: WitlyKlipyError, hasButton: Bool, onTryAgain: (() -> Void)? = nil) {
        (title, message) = Self.texts(of: error, hasButton: hasButton)
        self.onTryAgain = error.canTryAgain ? onTryAgain : nil
    }
    
    static func texts(of error: WitlyKlipyError, hasButton: Bool) -> (title: String, message: String?) {
        switch error {
        case .limitReached: (UntranslatedL10n.screenWitlyPopularLimitTitle, UntranslatedL10n.screenWitlyPopularLimitMessage)
        case .noConnection: (UntranslatedL10n.screenWitlyCreateSheetNoSignal, nil)
        case .failed: (hasButton ? UntranslatedL10n.screenWitlyPopularFailed : UntranslatedL10n.screenWitlyInboxActionFailed, nil)
        case .unavailable: (L10n.commonSomethingWentWrong, nil)
        }
    }
    
    var body: some View {
        VStack(spacing: 3) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(WitlyTokens.ink)
            if let message {
                Text(message)
                    .font(WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.muted)
            }
            if let onTryAgain {
                WitlyTextButton(title: L10n.actionTryAgain, action: onTryAgain)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(18)
        .accessibilityElement(children: .contain)
    }
}

private extension WitlyKlipyItem {
    /// KLIPY's title, or what it is.
    var shownTitle: String {
        if let title, !title.isEmpty {
            return title
        }
        return kind == .gif ? UntranslatedL10n.screenWitlyPopularGif : UntranslatedL10n.screenWitlyIdeasMeme
    }
}

private extension WitlyKlipyItem.File {
    var ratio: CGFloat {
        width > 0 && height > 0 ? CGFloat(width) / CGFloat(height) : 4 / 3
    }
}

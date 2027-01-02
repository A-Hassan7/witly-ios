//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import PhotosUI
import SwiftUI

extension WitlyRedesign {
    /// The new Ask Witly, in its tab and for one chat. It needs the bottom bar too. Off in the normal app. A debug build can be started
    /// with `WITLY_ASK=1` and `WITLY_BAR=1`.
    static let showsAskPage = showsBar && isOn("WITLY_ASK")
}

/// Ask Witly as a chat, in the look of the redesign: the page of its tab, and "Ask about this chat" as a sheet.
///
/// It needs a navigation stack around it, as it pushes the past questions.
struct WitlyAskPage: View {
    private enum Sheet: Identifiable {
        /// `entryID` is the tool in the conversation that it was opened from.
        case make(WitlyCreationDraft, entryID: WitlyAskConversation.Entry.ID?)
        case sources(WitlyAskAnswer, WitlyAskReferences)
        case creations
        
        var id: String {
            switch self {
            case .make: "make"
            case .sources: "sources"
            case .creations: "creations"
            }
        }
    }
    
    private static let noticesID = "notices"
    /// Scrolled to the end, the buttons under an answer stand clear of the field.
    private static let roomAtEnd: CGFloat = 24
    private static let roomAtStart: CGFloat = 15
    /// Until a sheet of the system has gone. Another one can't open before that.
    private static let sheetTime: Duration = .milliseconds(600)
    
    @Bindable var conversation: WitlyAskConversation
    let assistant: WitlyAssistant
    /// The chat it is about.
    var room: WitlyAskRoom?
    /// Goes back to that chat. Nil in the tab.
    var onBack: (() -> Void)?
    /// Goes back to the search that it was opened from.
    var onBackToSearch: (() -> Void)?
    /// Told when the past questions open and close. The tab hides the bar for them, as it has the last word on that.
    var onPushedPage: (Bool) -> Void = { _ in }
    /// The menu of the +.
    @State var isAddMenuShown = false
    
    @State private var sheet: Sheet?
    @State private var pillPlace = WitlyPillPlace()
    /// The message that was tapped in Sources. It opens once that sheet is gone: this page may be a sheet too, and two that
    /// close together take longer than `WitlyAssistantNavigator` waits.
    @State private var tappedSource: WitlyAskSource?
    @State private var isPastShown = false
    @State private var visibleHeight: CGFloat = 0
    @State private var noticeScroll = WitlyAskNoticeScroll()
    @State private var noticeScrollCheck: Task<Void, Never>?
    @State private var hasNoticeHeight = false
    @State private var isEndHidden = false
    @State private var scrollPhase = ScrollPhase.idle
    @FocusState private var isFocused: Bool
    @AccessibilityFocusState private var isAddFocused: Bool
    @State private var footTop: CGFloat = 0
    @State private var footHeight: CGFloat = 0
    @State private var isPickingPhoto = false
    @State private var pickedPhoto: PhotosPickerItem?
    /// Closing the photos leads back to the menu, unless one was chosen or the page has something else to show.
    @State private var returnsToAddMenu = false
    @State private var isLoadingPhoto = false
    @State private var photoProblem: WitlyCreationProblem?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.witlyAccent) private var accent
    
    /// Not without credits: questions about Witly itself are free, and only the server can tell them apart.
    var fieldDisabledReason: String? {
        conversation.isUnavailable ? UntranslatedL10n.screenWitlyAskFieldUnavailable : nil
    }
    
    /// Questions to start with. They all need credits. Not over something the user typed, as a tap on one takes its place.
    var chips: [String] {
        guard conversation.isEmpty, !conversation.hasText, !conversation.isOffline, !conversation.isEnded, fieldDisabledReason == nil, !assistant.credits.isUsedUp else { return [] }
        return WitlyAskIntroduction.examples(for: room)
    }
    
    /// What the + offers. Without any of it there is no +.
    var addItems: [WitlyAskAddItem] {
        WitlyAskAddItem.items(canMake: assistant.creations.isAvailable, hasCreations: !assistant.creations.creations.isEmpty)
    }
    
    /// What the Make sheet starts with from the +: an empty meme, or a picture with this photo. Nobody has agreed to the photo yet.
    func draft(with photo: WitlyCreationPhoto? = nil, hasMemes: Bool = WitlyRedesign.showsMakeSheet) -> WitlyCreationDraft {
        if let photo {
            .init(scope: conversation.creationScope, kind: .image, photos: [photo])
        } else {
            // Today's tool can't make one.
            .init(scope: conversation.creationScope, kind: hasMemes ? .meme : .image)
        }
    }
    
    /// Not on the start page of the tab, unless a search is behind it.
    var showsBack: Bool {
        onBack != nil || onBackToSearch != nil || !conversation.isEmpty
    }
    
    /// Only one mascot moves at a time: the one that is working, or says what went wrong, stands above the notice.
    var isNoticeAnimated: Bool {
        guard !conversation.isAnswering else { return false }
        return switch conversation.entries.last?.content {
        case .problem(.outOfCredits), .problem(.helpLimit): true
        case .problem: false
        default: true
        }
    }
    
    /// The Make sheet that opens by itself after an answer. Not while the user types, also with the keyboard put away in the middle of a
    /// question, or is elsewhere: "Edit idea" under the answer opens it too. Text in a chat can lead to it, but nothing is made, sent or charged without a tap on Make.
    func toolToOpen(isTyping: Bool) -> (id: WitlyAskConversation.Entry.ID, draft: WitlyCreationDraft)? {
        guard !isTyping, !conversation.hasText, assistant.shownScopes.contains(conversation.scope) else { return nil }
        return conversation.latestTool
    }
    
    /// Without what opens over it.
    private var page: some View {
        VStack(spacing: 0) {
            header
                // Over a chat Element's message stands below this bar, as on every page there.
                .witlySaysConnection(room == nil ? WitlyPageSignal.ask : nil)
                .witlyConnectionLine(WitlyPageSignal.ask, isOverAChat: room != nil)
            messages
                .overlay(alignment: .top) {
                    if WitlyRedesign.showsCreations {
                        // Over a chat too: that one is covered, and what was just made here has to be seen here.
                        WitlyMakingPillContainer(assistant: assistant, pillPlace: pillPlace, chat: room.map { .init(roomID: $0.id, name: $0.name) }) {
                            assistant.isPanelPresented = $0
                        }
                    }
                }
        }
        // A tap anywhere above the field puts the keyboard away, which covers the bottom bar. Together with what else is tapped there, so
        // buttons, links and holding the text of an answer work as before.
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { isFocused = false })
        .safeAreaInset(edge: .bottom, spacing: 0) {
            foot
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { footTop = $0 }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footHeight = $0 }
        }
        .witlyKeyboardGoesFirst(isFocused: $isFocused, fieldTop: footTop)
        .background(WitlyTokens.paper.ignoresSafeArea())
    }
    
    private var pageWithAddMenu: some View {
        page
            .accessibilityHidden(isAddMenuShown)
            .overlay {
                WitlyAskAddMenu(isShown: isAddMenuShown, items: addItems, footHeight: footHeight, onChoose: choose) {
                    showAddMenu(false)
                    isAddFocused = true
                }
            }
            .photosPicker(isPresented: $isPickingPhoto, selection: $pickedPhoto, matching: .images)
            .onChange(of: pickedPhoto) { _, photo in
                guard let photo else { return }
                pickedPhoto = nil
                returnsToAddMenu = false
                showAddMenu(false)
                Task { await make(from: photo) }
            }
            .onChange(of: isPickingPhoto) { _, isPicking in
                if !isPicking {
                    Task { await photosClosed() }
                }
            }
    }
    
    var body: some View {
        pageWithAddMenu
            .toolbar(.hidden, for: .navigationBar)
            .witlyFindsWindowButtons()
            .navigationDestination(isPresented: $isPastShown) {
                WitlyPastQuestionsPage(list: .init(conversation: conversation, assistant: assistant))
            }
            .onChange(of: isPastShown) { _, isPastShown in onPushedPage(isPastShown) }
            .sheet(item: $sheet, onDismiss: openTappedSource) { sheetView($0) }
            .task {
                conversation.screenOpened()
                conversation.takeBackUnsentQuestion()
                assistant.shownScopes.insert(conversation.scope)
                await assistant.refresh()
            }
            .onDisappear {
                assistant.shownScopes.remove(conversation.scope)
                isAddMenuShown = false
            }
            .onChange(of: conversation.isAnswering) { _, isAnswering in
                guard !isAnswering else { return }
                conversation.takeBackUnsentQuestion()
                if sheet == nil, !isAddMenuShown, !isPickingPhoto, !isLoadingPhoto, let tool = toolToOpen(isTyping: isFocused) {
                    sheet = .make(tool.draft, entryID: tool.id)
                }
            }
            .onChange(of: conversation.isOffline) { _, isOffline in
                // The question left the conversation, which nothing else tells VoiceOver.
                guard isOffline else { return }
                AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyAskOffline).post()
            }
            .witlySaysItEnded(conversation)
            .onChange(of: conversation.isEnded) { _, isEnded in
                // The + is gone with the field.
                if isEnded {
                    isAddMenuShown = false
                }
            }
            .onChange(of: sheet != nil || isPickingPhoto) { _, isCovered in assistant.isPanelPresented = isCovered }
            .onChange(of: conversation.text) { photoProblem = nil }
            // What it asks for shows outside of this page, so the sheets make room.
            .onReceive(assistant.actions) { _ in
                sheet = nil
                returnsToAddMenu = false
                isPickingPhoto = false
                isAddMenuShown = false
            }
            // The user may be coming back from the iPhone's settings.
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                assistant.area.reload()
            }
    }
    
    // MARK: - Header
    
    private var header: some View {
        HStack(spacing: 1) {
            if showsBack {
                headerButton(\.chevronLeft, room.map { UntranslatedL10n.screenWitlyAskBackToChat($0.name) } ?? L10n.actionBack, color: accent.text, action: goBack)
            }
            Text(UntranslatedL10n.screenWitlyAskTitle)
                .font(WitlyTokens.Fonts.askTitle)
                .foregroundStyle(WitlyTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
                .padding(.leading, showsBack ? 0 : 7)
            Spacer(minLength: 10)
            WitlyMakingSmall(assistant: assistant, pillPlace: pillPlace)
            headerButton(\.history, UntranslatedL10n.screenWitlyAskPastTitle) { isPastShown = true }
                // The answer that is on its way shows here.
                .disabled(conversation.isAnswering)
                .opacity(conversation.isAnswering ? 0.4 : 1)
            headerButton(\.edit, UntranslatedL10n.screenWitlyAskNewQuestion, action: conversation.newQuestion)
        }
        .witlyClearsWindowButtons(margin: showsBack ? 9 : 16)
        .padding(.horizontal, 9)
        .frame(minHeight: WitlyTokens.rowHeight)
        // A slow pull at the sheet of a chat can start on one of them.
        .witlySteadyButtons()
        .overlay(alignment: .bottom) {
            WitlyTokens.edge.frame(height: 1)
        }
        .witlyIsTopBar()
    }
    
    /// To the chat or the search it was opened from. Else in the tab to the start page, where the conversation is among the recent questions.
    func goBack() {
        if let onBack {
            onBack()
        } else if let onBackToSearch {
            onBackToSearch()
        } else if conversation.isEnded {
            // Also what was refused waits in the field then.
            conversation.newQuestion()
        } else {
            conversation.leave()
        }
    }
    
    private func headerButton(_ icon: KeyPath<CompoundIcons, Image>, _ title: String, color: Color = WitlyTokens.muted,
                              action: @escaping () -> Void) -> some View {
        WitlySteadyButton {
            isFocused = false
            action()
        } label: {
            CompoundIcon(icon)
                // About one and a half times as large. More leaves no room for the title.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(color)
                .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
    
    // MARK: - Conversation
    
    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    if conversation.isEmpty {
                        beginning
                            // All that is in view.
                            .frame(minHeight: max(0, visibleHeight - Self.roomAtStart - Self.roomAtEnd))
                            .id(Self.noticesID)
                    } else {
                        ForEach(conversation.shownEntries) { entry in
                            entryView(entry)
                                // A little more between two questions than between a question and its answer.
                                .padding(.top, entry.isQuestion && entry.id != conversation.shownEntries.first?.id ? 4 : 0)
                                .id(entry.id)
                        }
                        notices
                            .id(Self.noticesID)
                    }
                    if conversation.isEnded, dynamicTypeSize.isAccessibilitySize {
                        ending
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.top, Self.roomAtStart)
                .padding(.bottom, Self.roomAtEnd)
                .witlySteadyButtons()
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { visibleHeight = $0 }
            // With `.interactively` the finger has to come down as far as the keyboard first.
            .scrollDismissesKeyboard(.immediately)
            // A conversation that is opened again shows its latest answer.
            .onAppear { showLatest(proxy) }
            .onChange(of: conversation.entries.last?.id) {
                withAnimation { showLatest(proxy) }
            }
            .onChange(of: conversation.isAnswering) { _, isAnswering in
                // An answer takes the place of its steps, and is longer than them.
                guard !isAnswering else { return }
                withAnimation { showLatest(proxy) }
            }
            // Also when the page comes back while it is so.
            .onChange(of: conversation.isOffline, initial: true) { _, isOffline in
                // Not when it goes, as the user is typing then.
                guard isOffline else {
                    noticeScroll.stop()
                    hasNoticeHeight = false
                    return
                }
                noticeScroll.start()
                withAnimation { showLatest(proxy) }
            }
            .onChange(of: hasNoticeHeight) { checkNoticeScroll(proxy) }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height + geometry.contentInsets.bottom - geometry.visibleRect.maxY > Self.roomAtEnd + 1
            } action: { _, isHidden in
                isEndHidden = isHidden
                checkNoticeScroll(proxy)
            }
            .onScrollPhaseChange { _, phase in
                scrollPhase = phase
                if phase == .tracking || phase == .interacting {
                    noticeScroll.stop()
                }
                checkNoticeScroll(proxy)
            }
        }
    }
    
    /// Once everything that changed together is known.
    private func checkNoticeScroll(_ proxy: ScrollViewProxy) {
        noticeScrollCheck?.cancel()
        noticeScrollCheck = Task {
            guard !Task.isCancelled,
                  noticeScroll.shouldScroll(hasNoticeHeight: hasNoticeHeight, isEndHidden: isEndHidden, isIdle: scrollPhase == .idle) else { return }
            withAnimation { showLatest(proxy) }
        }
    }
    
    /// The start of an answer stays in view, as long ones are read from there.
    private func showLatest(_ proxy: ScrollViewProxy) {
        // It stands below the last answer, which may fill the screen.
        guard !conversation.isOffline else {
            proxy.scrollTo(Self.noticesID, anchor: .bottom)
            return
        }
        // A tool is only a button under its answer.
        let shown = conversation.entries.last { entry in
            if case .tool = entry.content {
                conversation.isToolOnItsOwn(entry.id)
            } else {
                true
            }
        }
        guard let shown else { return }
        proxy.scrollTo(shown.id, anchor: .top)
    }
    
    /// Before the first question.
    @ViewBuilder
    private var beginning: some View {
        if conversation.isOffline || assistant.credits.isUsedUp {
            notices
        } else {
            WitlyAskStart(conversation: conversation, assistant: assistant, chips: chips) { question in
                conversation.text = question
                // After the tap on the page, which puts the keyboard away.
                Task { isFocused = true }
            }
        }
    }
    
    var usedUpWords: WitlyAskUsedUpWords {
        .init(title: UntranslatedL10n.screenWitlyAskNoCreditsTitle,
              message: assistant.credits.resetDateText.map { UntranslatedL10n.screenWitlyAskNoCreditsMessageDate($0) }
                  ?? UntranslatedL10n.screenWitlyAskNoCreditsMessage,
              credits: assistant.credits)
    }
    
    /// What stays until it is over, below the latest answer.
    @ViewBuilder
    private var notices: some View {
        if conversation.isOffline {
            WitlyQuietState(.off, title: UntranslatedL10n.screenWitlyAskOffline, isAnimated: isNoticeAnimated,
                            actionTitle: L10n.actionTryAgain, action: conversation.send)
                .onGeometryChange(for: Bool.self) { $0.size.height > 0 } action: { hasNoticeHeight = $0 }
        } else if assistant.credits.isUsedUp {
            let words = usedUpWords
            let isAnimated = isNoticeAnimated
            SwiftUI.TimelineView(.everyMinute) { time in
                WitlyQuietState(.doze, title: words.at(time.date).title, message: words.at(time.date).message,
                                isAnimated: isAnimated, actionTitle: UntranslatedL10n.screenWitlyCreditsAction) { assistant.actions.send(.showCredits) }
            }
        } else if assistant.credits.isNearlyUsedUp, !conversation.isAnswering {
            WitlyAskNote(title: UntranslatedL10n.screenWitlyCreditsNearlyUsedUpTitle,
                         message: assistant.credits.resetDateText.map { UntranslatedL10n.screenWitlyCreditsNearlyUsedUpMessage($0) })
        }
    }
    
    @ViewBuilder
    private func entryView(_ entry: WitlyAskConversation.Entry) -> some View {
        switch entry.content {
        case .question(let text, let photo):
            WitlyAskBubble(text: text, photo: photo?.image)
        case .progress(let steps):
            WitlyAskThinking(step: steps.last, isSlow: conversation.isSlow)
        case .answer(let answer):
            reply(answer, in: entry.id)
        case .problem(let error):
            problem(error, in: entry.id)
        case .tool(let draft):
            // Otherwise it is in the bubble of the answer.
            if conversation.isToolOnItsOwn(entry.id) {
                WitlyAskEditIdeaButton(isInBubble: false) { sheet = .make(draft, entryID: entry.id) }
            }
        case .creation(let id, let kind, _):
            WitlyCreationStatusView(id: id, kind: kind, assistant: assistant, roomID: room?.id ?? conversation.scope.roomID,
                                    recipientName: room?.name, onOpenTool: { sheet = .make($0, entryID: nil) }) {
                conversation.remove(creationID: id)
            }
        }
    }
    
    private func reply(_ answer: WitlyAskAnswer, in id: WitlyAskConversation.Entry.ID) -> some View {
        WitlyAskReply(answer: answer, thumbnails: assistant.thumbnails, area: area(under: id),
                      onEditIdea: conversation.tool(after: id).map { tool in { sheet = .make(tool.draft, entryID: tool.id) } },
                      onKnows: conversation.traceSubject(of: answer, in: id).map { subject in { assistant.openKnows(.trace(subject)) } }) { references in
            isFocused = false
            sheet = .sources(answer, references)
        }
    }
    
    /// The offer to use the user's general area, where the answer would be better with it.
    private func area(under id: WitlyAskConversation.Entry.ID) -> WitlyAskReply.Area? {
        guard conversation.showsAreaPrompt(under: id) else { return nil }
        return .init(isRefused: assistant.area.isRefused) {
            Task { await conversation.useArea(for: id) }
        } onOpenSettings: {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                openURL(url)
            }
        }
    }
    
    @ViewBuilder
    private func problem(_ error: WitlyAskError, in id: WitlyAskConversation.Entry.ID) -> some View {
        let isAnimated = conversation.entries.last?.id == id && !conversation.isAnswering
        switch error {
        case .failed, .undecided:
            WitlyQuietState(.none, title: UntranslatedL10n.screenWitlyAskFailedTitle, message: UntranslatedL10n.screenWitlyAskFailedMessage,
                            isAnimated: isAnimated, actionTitle: L10n.actionTryAgain) { conversation.tryAgain(id) }
        case .busy:
            WitlyQuietState(.think, title: UntranslatedL10n.screenWitlyCreateSheetBusyTitle, message: UntranslatedL10n.screenWitlyCreateSheetBusyMessage,
                            isAnimated: isAnimated, actionTitle: L10n.actionTryAgain) { conversation.tryAgain(id) }
        case .unavailable:
            // The server doesn't say why, and it may work a moment later.
            WitlyQuietState(.think, title: UntranslatedL10n.screenWitlyAskUnavailableTitle, message: UntranslatedL10n.screenWitlyAskUnavailableMessage,
                            isAnimated: isAnimated, actionTitle: L10n.actionTryAgain) { conversation.tryAgain(id) }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("witlyAskRefusal")
        case .offline:
            WitlyQuietState(.off, title: UntranslatedL10n.screenWitlyAskOffline, isAnimated: isAnimated,
                            actionTitle: L10n.actionTryAgain) { conversation.tryAgain(id) }
        case .outOfCredits, .helpLimit, .ended:
            // Shown below, for as long as it is so.
            EmptyView()
        }
    }
    
    // MARK: - Field
    
    @ViewBuilder
    private var foot: some View {
        if !conversation.isEnded {
            fieldAndNotices
        } else if !dynamicTypeSize.isAccessibilitySize {
            ending
                .witlyIsFoot()
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.vertical, 8)
                // As the buttons beside the field.
                .witlySteadyButtons()
                .background(WitlyTokens.paper.ignoresSafeArea())
        }
    }
    
    /// In place of the field. Large text would leave no room for the conversation, so it stands at its end then.
    private var ending: some View {
        VStack(spacing: 12) {
            Text(UntranslatedL10n.screenWitlyAskEnded)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            WitlyMainButton(title: UntranslatedL10n.screenWitlyAskNewQuestion, action: conversation.newQuestion)
                .accessibilityIdentifier(WitlyAskEnding.buttonID)
        }
        .frame(maxWidth: .infinity)
    }
    
    private var fieldAndNotices: some View {
        VStack(spacing: 4) {
            WitlyAskDraftNotice(conversation: conversation, spacing: 4)
            if let photoProblem {
                WitlyAskNote(title: photoProblem.title, message: photoProblem.message)
                    .padding(.horizontal, WitlyTokens.Space.screenEdge)
                    .padding(.bottom, 4)
            }
            WitlyAskField(text: $conversation.text,
                          placeholder: conversation.isEmpty ? UntranslatedL10n.screenWitlyAskMessageWitly : UntranslatedL10n.screenWitlyAskPlaceholderFollowUp,
                          disabledReason: fieldDisabledReason, isBusy: conversation.isAnswering, isFocused: $isFocused,
                          isAddBusy: isLoadingPhoto, isAddFocused: $isAddFocused, onAdd: addItems.isEmpty ? nil : { openAddMenu() }) {
                isFocused = false
                conversation.send()
            }
            .background { WitlyPillMark { assistant.making.travel.add(field: $0) }.allowsHitTesting(false) }
        }
        .witlyIsFoot()
        .padding(.top, 4)
        .padding(.bottom, 8)
        // Also behind the keyboard, where the conversation would show through.
        .background {
            WitlyTokens.paper.ignoresSafeArea()
                // Beside the field too. Not around all of it: a tap on the field has to open the keyboard.
                .onTapGesture { isFocused = false }
                .accessibilityHidden(true)
        }
        .witlyTakesTapsAfterNotice(conversation.replacedDraft)
    }
    
    // MARK: - The +
    
    private func openAddMenu() {
        isFocused = false
        photoProblem = nil
        showAddMenu(true)
    }
    
    private func showAddMenu(_ isShown: Bool) {
        WitlyTokens.Motion.play(reduceMotion ? nil : .easeOut(duration: 0.2)) { isAddMenuShown = isShown }
    }
    
    private func choose(_ item: WitlyAskAddItem) {
        showAddMenu(false)
        switch item {
        case .make:
            sheet = .make(draft(), entryID: nil)
        case .photo:
            returnsToAddMenu = true
            isPickingPhoto = true
        case .creations:
            sheet = .creations
        }
    }
    
    /// The photos say that they are closing before or after they say which one was chosen.
    private func photosClosed() async {
        try? await Task.sleep(for: .milliseconds(300))
        guard returnsToAddMenu, !isPickingPhoto, sheet == nil, !conversation.isEnded else { return }
        returnsToAddMenu = false
        showAddMenu(true)
    }
    
    /// It stays on the iPhone until the user presses Make.
    private func make(from item: PhotosPickerItem) async {
        let conversationID = conversation.id
        let pickedAt = ContinuousClock.now
        isLoadingPhoto = true
        defer { isLoadingPhoto = false }
        do {
            guard let data = try? await item.loadTransferable(type: Data.self) else { throw WitlyCreationProblem.photoUnreadable }
            let photo = try await WitlyCreationPhoto.load(data)
            try? await Task.sleep(until: pickedAt + Self.sheetTime, clock: .continuous)
            // It can take a while from iCloud, and the user may be elsewhere by now.
            guard sheet == nil, !isPickingPhoto, conversation.id == conversationID, assistant.shownScopes.contains(conversation.scope) else { return }
            showAddMenu(false)
            isFocused = false
            sheet = .make(draft(with: photo), entryID: nil)
        } catch {
            let problem = WitlyCreationProblem(error)
            photoProblem = problem
            AccessibilityNotification.Announcement("\(problem.title). \(problem.message)").post()
        }
    }
    
    // MARK: - Sheets
    
    private func openTappedSource() {
        guard let source = tappedSource else { return }
        tappedSource = nil
        assistant.open(source, from: conversation.scope)
    }
    
    @ViewBuilder
    private func sheetView(_ sheet: Sheet) -> some View {
        switch sheet {
        case .make(let draft, let entryID):
            // Today's tool, or the one Make sheet where that is switched on. Nothing else here knows which one it is.
            WitlyCreateScreen(assistant: assistant, recipientName: room?.name, onMade: { creation in
                if let entryID {
                    conversation.toolMade(creation, in: entryID)
                } else {
                    conversation.add(creation)
                }
            }, draft: draft)
        case .sources(let answer, let references):
            WitlyAskSourcesSheet(answer: answer, references: references, loader: assistant.sources) { source in
                tappedSource = source
            }
        case .creations:
            WitlyCreationsScreen(assistant: assistant, roomID: conversation.creationsRoomID, recipientName: room?.name) { self.sheet = nil }
        }
    }
}

/// The + with its menu, the text and the button that sends it.
private struct WitlyAskField: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// A new number makes a new field.
    @State private var emptyFieldNumber = 0
    /// Another number of lines makes SwiftUI measure the field again.
    @State private var hasOneLineLess = false
    
    @Binding var text: String
    let placeholder: String
    /// Shown instead of the text while the field can't be used.
    let disabledReason: String?
    let isBusy: Bool
    let isFocused: FocusState<Bool>.Binding
    /// The chosen photo is on its way.
    let isAddBusy: Bool
    let isAddFocused: AccessibilityFocusState<Bool>.Binding
    /// Nil while it would have nothing to offer.
    let onAdd: (() -> Void)?
    let onSend: () -> Void
    
    private var canSend: Bool {
        disabledReason == nil && !isBusy && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            if let onAdd {
                WitlySteadyButton(action: onAdd) {
                    CompoundIcon(\.plus)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(WitlyTokens.ink)
                        .opacity(isAddBusy ? 0 : 1)
                        .overlay {
                            if isAddBusy {
                                ProgressView()
                            }
                        }
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // As in the header. Not around the text, which has touches of its own.
                .witlySteadyButtons()
                .disabled(isAddBusy)
                .accessibilityLabel(UntranslatedL10n.screenWitlyAskMakeAndPhotos)
                .accessibilityFocused(isAddFocused)
            }
            Group {
                if let disabledReason {
                    Text(disabledReason)
                        .foregroundStyle(WitlyTokens.muted)
                } else {
                    ZStack(alignment: .topLeading) {
                        // The field's own placeholder is cut off after one line.
                        if text.isEmpty {
                            Text(placeholder)
                                .foregroundStyle(WitlyTokens.muted)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityHidden(true)
                        }
                        TextField("", text: $text, axis: .vertical)
                            .foregroundStyle(WitlyTokens.ink)
                            .tint(accent.text)
                            .lineLimit(1...(hasOneLineLess ? 4 : 5))
                            .focused(isFocused)
                            // On a keyboard with that key.
                            .onKeyPress(.escape) {
                                isFocused.wrappedValue = false
                                return .handled
                            }
                            .accessibilityLabel(placeholder)
                    }
                    .id(emptyFieldNumber)
                    .contentShape(Rectangle())
                    // Also on the second line of the placeholder.
                    .onTapGesture { isFocused.wrappedValue = true }
                }
            }
            .font(WitlyTokens.Fonts.body)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 11)
            .padding(.leading, 15)
            .padding(.trailing, 13)
            .frame(minHeight: WitlyTokens.tapSize)
            .onChange(of: dynamicTypeSize) { measureAgain() }
            .background(WitlyTokens.field, in: field)
            .witlyFieldMark(isInUse: isFocused.wrappedValue, in: field)
            // Its placeholder comes back while the field goes down with the keyboard. By itself it would be at the end of that way already,
            // below the field.
            .geometryGroup()
            WitlySteadyButton(action: onSend) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(canSend ? accent.onFill : WitlyTokens.muted)
                    .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                    .background(canSend ? accent.fill : WitlyTokens.soft, in: .circle)
            }
            .buttonStyle(.plain)
            .witlySteadyButtons()
            .disabled(!canSend)
            .accessibilityLabel(UntranslatedL10n.screenWitlyAskSendQuestion)
        }
        .padding(.horizontal, onAdd == nil ? WitlyTokens.Space.screenEdge : 9)
    }
    
    /// By itself the field stays as high as it was with larger text, until the next letter.
    private func measureAgain() {
        if !text.isEmpty {
            // The same field, as a new one would break off a word that is still being composed, such as in Japanese.
            Task { hasOneLineLess.toggle() }
            return
        }
        // Read before the old field goes, as the keyboard goes with it.
        let hadKeyboard = isFocused.wrappedValue
        emptyFieldNumber += 1
        guard hadKeyboard else { return }
        // Off first, as setting it to what it still is may change nothing.
        isFocused.wrappedValue = false
        Task { isFocused.wrappedValue = true }
    }
    
    /// A pill while it has one line.
    private var field: RoundedRectangle {
        RoundedRectangle(cornerRadius: WitlyTokens.tapSize / 2)
    }
}

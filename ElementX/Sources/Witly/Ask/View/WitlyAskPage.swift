//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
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
    
    @Bindable var conversation: WitlyAskConversation
    let assistant: WitlyAssistant
    /// The chat it is about.
    var room: WitlyAskRoom?
    let mediaProvider: MediaProviderProtocol?
    /// Goes back to that chat.
    var onBack: (() -> Void)?
    /// Told when the past questions open and close. The tab hides the bar for them, as it has the last word on that.
    var onPushedPage: (Bool) -> Void = { _ in }
    
    @State private var sheet: Sheet?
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
    @State private var footTop: CGFloat = 0
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    /// Not without credits: questions about Witly itself are free, and only the server can tell them apart.
    var fieldDisabledReason: String? {
        conversation.isUnavailable ? UntranslatedL10n.screenWitlyAskFieldUnavailable : nil
    }
    
    /// Questions to start with. They all need credits. Not over something the user typed, as a tap on one takes its place.
    var chips: [String] {
        guard conversation.isEmpty, !conversation.hasText, !conversation.isOffline, !conversation.isEnded, fieldDisabledReason == nil, !assistant.credits.isUsedUp else { return [] }
        return WitlyAskIntroduction.examples(for: room)
    }
    
    /// Only one mascot moves at a time: the one that is working, or says what went wrong, stands above the notice.
    var isNoticeAnimated: Bool {
        guard !conversation.isAnswering else { return false }
        return switch conversation.entries.last?.content {
        case .problem(let error): error == .outOfCredits
        default: true
        }
    }
    
    /// The Make sheet that opens by itself after an answer. Not while the user types, also with the keyboard put away in the middle of a
    /// question, or is elsewhere: "Edit idea" under the answer opens it too. Text in a chat can lead to it, but nothing is made, sent or charged without a tap on Make.
    func toolToOpen(isTyping: Bool) -> (id: WitlyAskConversation.Entry.ID, draft: WitlyCreationDraft)? {
        guard !isTyping, !conversation.hasText, assistant.shownScopes.contains(conversation.scope) else { return nil }
        return conversation.latestTool
    }
    
    var body: some View {
        VStack(spacing: 0) {
            header
            messages
        }
        // A tap anywhere above the field puts the keyboard away, which covers the bottom bar. Together with what else is tapped there, so
        // buttons, links and holding the text of an answer work as before.
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { isFocused = false })
        .safeAreaInset(edge: .bottom, spacing: 0) {
            foot.onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { footTop = $0 }
        }
        .witlyKeyboardGoesFirst(isFocused: $isFocused, fieldTop: footTop)
        .background(WitlyTokens.paper.ignoresSafeArea())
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
        .onDisappear { assistant.shownScopes.remove(conversation.scope) }
        .onChange(of: conversation.isAnswering) { _, isAnswering in
            guard !isAnswering else { return }
            conversation.takeBackUnsentQuestion()
            if sheet == nil, let tool = toolToOpen(isTyping: isFocused) {
                sheet = .make(tool.draft, entryID: tool.id)
            }
        }
        .onChange(of: conversation.isOffline) { _, isOffline in
            // The question left the conversation, which nothing else tells VoiceOver.
            guard isOffline else { return }
            AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyAskOffline).post()
        }
        .witlySaysItEnded(conversation)
        .onChange(of: sheet?.id) { assistant.isPanelPresented = sheet != nil }
        // What it asks for shows outside of this page, so the sheets make room.
        .onReceive(assistant.actions) { _ in sheet = nil }
        // The user may be coming back from the iPhone's settings.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            assistant.area.reload()
        }
    }
    
    // MARK: - Header
    
    private var header: some View {
        HStack(spacing: 2) {
            Text(UntranslatedL10n.screenWitlyAskTitle)
                .font(WitlyTokens.Fonts.askTitle)
                .foregroundStyle(WitlyTokens.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 10)
            if assistant.creations.isAvailable || !assistant.creations.creations.isEmpty {
                headerButton(\.image, UntranslatedL10n.screenWitlyCreationsTitle) { sheet = .creations }
            }
            headerButton(\.history, UntranslatedL10n.screenWitlyAskPastTitle) { isPastShown = true }
                // The answer that is on its way shows here.
                .disabled(conversation.isAnswering)
                .opacity(conversation.isAnswering ? 0.4 : 1)
            headerButton(\.edit, UntranslatedL10n.screenWitlyAskNewQuestion, action: conversation.newQuestion)
        }
        .witlyClearsWindowButtons(margin: WitlyTokens.Space.screenEdge + 2)
        .padding(.leading, WitlyTokens.Space.screenEdge + 2)
        .padding(.trailing, WitlyTokens.Space.screenEdge - 6)
        .padding(.vertical, 6)
    }
    
    private func headerButton(_ icon: KeyPath<CompoundIcons, Image>, _ title: String, action: @escaping () -> Void) -> some View {
        Button {
            isFocused = false
            action()
        } label: {
            CompoundIcon(icon)
                // About one and a half times as large. More leaves no room for the title.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(WitlyTokens.muted)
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
                VStack(alignment: .leading, spacing: 18) {
                    if let room, let onBack {
                        WitlyTextButton(title: UntranslatedL10n.screenWitlyAskBackToChat(room.name), action: onBack)
                    }
                    if conversation.isEmpty {
                        beginning
                            .frame(minHeight: visibleHeight * 0.76)
                            .id(Self.noticesID)
                    } else {
                        ForEach(conversation.entries) { entry in
                            entryView(entry)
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
                .padding(.top, 12)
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
            VStack(spacing: 8) {
                WitlyMascotView(.idea, size: 68, isAnimated: true)
                Text(UntranslatedL10n.screenWitlyAskHello)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity)
        }
    }
    
    /// What stays until it is over, below the latest answer.
    @ViewBuilder
    private var notices: some View {
        if conversation.isOffline {
            WitlyQuietState(.off, title: UntranslatedL10n.screenWitlyAskOffline, isAnimated: isNoticeAnimated,
                            actionTitle: L10n.actionTryAgain, action: conversation.send)
                .onGeometryChange(for: Bool.self) { $0.size.height > 0 } action: { hasNoticeHeight = $0 }
        } else if assistant.credits.isUsedUp {
            WitlyQuietState(.doze, title: UntranslatedL10n.screenWitlyAskNoCreditsTitle,
                            message: assistant.credits.resetDateText.map { UntranslatedL10n.screenWitlyAskNoCreditsMessageDate($0) }
                                ?? UntranslatedL10n.screenWitlyAskNoCreditsMessage,
                            isAnimated: isNoticeAnimated, actionTitle: UntranslatedL10n.screenWitlyCreditsAction) { assistant.actions.send(.showCredits) }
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
            // Otherwise it is one of the small buttons under the answer.
            if conversation.isToolOnItsOwn(entry.id) {
                WitlyAskQuietButton(title: UntranslatedL10n.screenWitlyAskEditIdea, icon: \.edit) { sheet = .make(draft, entryID: entry.id) }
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
            WitlyQuietState(.think, title: UntranslatedL10n.screenWitlyAskBusyTitle, message: UntranslatedL10n.screenWitlyAskBusyMessage,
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
        case .outOfCredits, .ended:
            // Shown below, for as long as it is so.
            EmptyView()
        }
    }
    
    // MARK: - Field
    
    @ViewBuilder
    private var foot: some View {
        if !conversation.isEnded {
            fieldAndQuestions
        } else if !dynamicTypeSize.isAccessibilitySize {
            ending
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.vertical, 8)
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
    
    private var fieldAndQuestions: some View {
        VStack(spacing: 4) {
            WitlyAskDraftNotice(conversation: conversation)
            // The keyboard leaves no room for them.
            if !isFocused, !chips.isEmpty {
                WitlyAskChips(questions: chips) { question in
                    conversation.text = question
                    isFocused = true
                }
            }
            WitlyAskField(text: $conversation.text,
                          placeholder: conversation.isEmpty ? UntranslatedL10n.screenWitlyAskMessageWitly : UntranslatedL10n.screenWitlyAskPlaceholderFollowUp,
                          disabledReason: fieldDisabledReason, isBusy: conversation.isAnswering, isFocused: $isFocused,
                          onAdd: assistant.creations.isAvailable ? { add() } : nil) {
                isFocused = false
                conversation.send()
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
        // Also behind the keyboard, where the conversation would show through.
        .background {
            WitlyTokens.paper.ignoresSafeArea()
                // Beside the field too. Not around all of it: a tap on the field has to open the keyboard.
                .onTapGesture { isFocused = false }
                .accessibilityHidden(true)
        }
    }
    
    private func add() {
        isFocused = false
        sheet = .make(.init(scope: conversation.creationScope), entryID: nil)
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
            WitlyAskSourcesSheet(answer: answer, references: references, loader: assistant.sources, mediaProvider: mediaProvider) { source in
                tappedSource = source
            }
        case .creations:
            WitlyCreationsScreen(assistant: assistant, roomID: conversation.creationsRoomID, recipientName: room?.name,
                                 isFromAskWitly: true) { self.sheet = nil }
        }
    }
}

/// Quiet questions to start with. A tap only fills the field in, so it costs nothing.
private struct WitlyAskChips: View {
    let questions: [String]
    let onChoose: (String) -> Void
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(questions, id: \.self) { question in
                    Button { onChoose(question) } label: {
                        Text(question)
                            .font(WitlyTokens.Fonts.note)
                            .foregroundStyle(WitlyTokens.muted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(WitlyTokens.soft, in: .capsule)
                            .frame(minHeight: WitlyTokens.tapSize)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
        }
    }
}

/// The + for the Make sheet, the text and the button that sends it.
private struct WitlyAskField: View {
    @Environment(\.witlyAccent) private var accent
    
    @Binding var text: String
    let placeholder: String
    /// Shown instead of the text while the field can't be used.
    let disabledReason: String?
    let isBusy: Bool
    let isFocused: FocusState<Bool>.Binding
    /// Nil while nothing can be made.
    let onAdd: (() -> Void)?
    let onSend: () -> Void
    
    private var canSend: Bool {
        disabledReason == nil && !isBusy && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            if let onAdd {
                Button(action: onAdd) {
                    CompoundIcon(\.plus)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(accent.text)
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(UntranslatedL10n.screenWitlyAskAddOrMake)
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
                            .lineLimit(1...5)
                            .focused(isFocused)
                            .accessibilityLabel(placeholder)
                    }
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
            .background(WitlyTokens.field, in: field)
            .overlay {
                if isFocused.wrappedValue {
                    field.stroke(accent.text, lineWidth: 2)
                }
            }
            // Its placeholder comes back while the field goes down with the keyboard. By itself it would be at the end of that way already,
            // below the field.
            .geometryGroup()
            Button(action: onSend) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(canSend ? accent.onFill : WitlyTokens.muted)
                    .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                    .background(canSend ? accent.fill : WitlyTokens.soft, in: .circle)
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel(UntranslatedL10n.screenWitlyAskSendQuestion)
            .padding(.leading, 2)
        }
        .padding(.horizontal, onAdd == nil ? WitlyTokens.Space.screenEdge : WitlyTokens.Space.chatEdge)
    }
    
    /// A pill while it has one line.
    private var field: RoundedRectangle {
        RoundedRectangle(cornerRadius: WitlyTokens.tapSize / 2)
    }
}

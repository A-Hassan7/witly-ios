//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The chat a conversation is about, as its screens name it.
struct WitlyAskRoom: Equatable {
    let id: String
    let name: String
    let isDirect: Bool
}

/// A conversation with Ask Witly and its field, for the sheet over the inbox and for the panel in a chat.
struct WitlyAskView: View {
    @Bindable var conversation: WitlyAskConversation
    let assistant: WitlyAssistant
    var room: WitlyAskRoom?
    let mediaProvider: MediaProviderProtocol?
    
    @State private var createDraft: WitlyCreationDraft?
    @State private var isPhotoPickerPresented = false
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if conversation.isEmpty {
                            WitlyAskIntroduction(room: room,
                                                 showsExamples: !isFocused && fieldDisabledReason == nil && !conversation.isEnded && !assistant.credits.isUsedUp,
                                                 showsCreate: room == nil && !conversation.isEnded && assistant.creations.isAvailable,
                                                 onAsk: { conversation.ask($0) },
                                                 onCreate: openCreate)
                        }
                        ForEach(conversation.shownEntries) { entry in
                            entryView(entry)
                                .id(entry.id)
                        }
                        notices
                        if conversation.isEnded, dynamicTypeSize.isAccessibilitySize {
                            ending
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    // The tool to make something can be in the conversation.
                    .witlySteadyButtons(hasSwitch: true)
                }
                .scrollDismissesKeyboard(.interactively)
                .environment(\.witlyScrollTo) { proxy.scrollTo($0) }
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
            }
            if !conversation.isEnded {
                bottomBar
            } else if !dynamicTypeSize.isAccessibilitySize {
                ending
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
        }
        .background(Color.compound.bgCanvasDefault)
        .witlyPhotoPicker(isPresented: $isPhotoPickerPresented, limit: 1) { data in
            await conversation.addPhoto(data ?? Data())
        }
        .sheet(item: $createDraft) { draft in
            WitlyCreateScreen(assistant: assistant, recipientName: room?.name, onMade: conversation.add, draft: draft)
        }
        .task {
            conversation.screenOpened()
            assistant.shownScopes.insert(conversation.scope)
            await assistant.refresh()
        }
        .onDisappear { assistant.shownScopes.remove(conversation.scope) }
        .witlySaysItEnded(conversation)
        // The user may be coming back from the iPhone's settings.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            assistant.area.reload()
        }
    }
    
    // MARK: - Conversation
    
    /// The start of an answer stays in view, as long ones are read from there.
    private func showLatest(_ proxy: ScrollViewProxy) {
        guard let id = conversation.entries.last?.id else { return }
        proxy.scrollTo(id, anchor: .top)
    }
    
    @ViewBuilder
    private func entryView(_ entry: WitlyAskConversation.Entry) -> some View {
        switch entry.content {
        case .question(let text, let photo):
            WitlyAskQuestionView(text: text, photo: photo?.image)
        case .progress(let steps):
            WitlyAskProgressView(steps: steps, isSlow: conversation.isSlow)
        case .answer(let answer):
            VStack(alignment: .leading, spacing: 10) {
                WitlyAskAnswerView(answer: answer, sources: assistant.sources, mediaProvider: mediaProvider,
                                   references: references(of: entry.id), isLatest: entry.id == latestAnswerID,
                                   onKnows: openTrace(of: answer, in: entry.id), thumbnails: assistant.thumbnails) { source in
                    isFocused = false
                    assistant.open(source, from: conversation.scope)
                }
                if conversation.showsAreaPrompt(under: entry.id) {
                    areaPrompt(under: entry.id)
                }
            }
        case .problem(let error):
            problemCard(error, entryID: entry.id)
        case .tool(let draft):
            WitlyCreationToolView(draft: draft, assistant: assistant, style: .conversation, onClose: { conversation.closeTool(entry.id) }) { creation in
                conversation.toolMade(creation, in: entry.id)
            }
        case .creation(let id, let kind, _):
            WitlyCreationStatusView(id: id, kind: kind, assistant: assistant, roomID: room?.id ?? conversation.scope.roomID,
                                    recipientName: room?.name, onOpenTool: { createDraft = $0 }) {
                conversation.remove(creationID: id)
            }
        }
    }
    
    private func areaPrompt(under id: WitlyAskConversation.Entry.ID) -> some View {
        WitlyAskAreaPrompt(isRefused: assistant.area.isRefused) {
            Task { await conversation.useArea(for: id) }
        } onDecline: {
            conversation.declineArea()
        } onOpenSettings: {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                openURL(url)
            }
        }
    }
    
    private var latestAnswerID: WitlyAskConversation.Entry.ID? {
        conversation.entries.last { entry in
            if case .answer = entry.content {
                true
            } else {
                false
            }
        }?.id
    }
    
    private func openTrace(of answer: WitlyAskAnswer, in entryID: WitlyAskConversation.Entry.ID) -> (() -> Void)? {
        conversation.traceSubject(of: answer, in: entryID).map { subject in
            { assistant.openKnows(.trace(subject)) }
        }
    }
    
    /// Kept with the conversation, so that "Back to answer" shows them as they were.
    private func references(of id: WitlyAskConversation.Entry.ID) -> Binding<WitlyAskReferences> {
        Binding { conversation.references[id] ?? .hidden } set: { conversation.references[id] = $0 }
    }
    
    @ViewBuilder
    private func problemCard(_ error: WitlyAskError, entryID: WitlyAskConversation.Entry.ID) -> some View {
        switch error {
        case .failed, .undecided, .offline:
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlyAskFailedTitle, message: UntranslatedL10n.screenWitlyAskFailedMessage,
                            actionTitle: L10n.actionTryAgain) { conversation.tryAgain(entryID) }
        case .busy:
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlyAskBusyTitle, message: UntranslatedL10n.screenWitlyAskBusyMessage,
                            actionTitle: L10n.actionTryAgain) { conversation.tryAgain(entryID) }
        case .unavailable:
            // The server doesn't say why, and it may work a moment later.
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlyAskUnavailableTitle, message: UntranslatedL10n.screenWitlyAskUnavailableMessage,
                            actionTitle: L10n.actionTryAgain, actionIdentifier: "witlyAskRefusalTryAgain") { conversation.tryAgain(entryID) }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("witlyAskRefusal")
        case .outOfCredits, .helpLimit, .ended:
            // Shown below, for as long as it is so.
            EmptyView()
        }
    }
    
    var usedUpWords: WitlyAskUsedUpWords {
        .init(title: UntranslatedL10n.screenWitlyCreditsUsedUpTitle,
              message: assistant.credits.resetDateText.map { UntranslatedL10n.screenWitlyCreditsUsedUpMessage($0) },
              credits: assistant.credits)
    }
    
    @ViewBuilder
    private var notices: some View {
        if assistant.credits.isUsedUp {
            let words = usedUpWords
            SwiftUI.TimelineView(.everyMinute) { time in
                WitlyNoticeCard(title: words.at(time.date).title, message: words.at(time.date).message,
                                actionTitle: UntranslatedL10n.screenWitlyCreditsAction) { assistant.actions.send(.showCredits) }
            }
        } else if assistant.credits.isNearlyUsedUp, !conversation.isAnswering {
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlyCreditsNearlyUsedUpTitle,
                            message: assistant.credits.resetDateText.map { UntranslatedL10n.screenWitlyCreditsNearlyUsedUpMessage($0) })
        }
        if let problem = conversation.photoProblem {
            WitlyNoticeCard(title: problem.title, message: problem.message)
        }
    }
    
    // MARK: - Field
    
    /// In place of the field. Large text would leave no room for the conversation, so it stands at its end then.
    private var ending: some View {
        VStack(spacing: 12) {
            Text(UntranslatedL10n.screenWitlyAskEnded)
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            WitlyPrimaryButton(title: UntranslatedL10n.screenWitlyAskNewQuestion, action: conversation.newQuestion)
                .accessibilityIdentifier(WitlyAskEnding.buttonID)
        }
        .frame(maxWidth: .infinity)
    }
    
    /// Not without credits: questions about Witly itself are free, and only the server can tell them apart.
    var fieldDisabledReason: String? {
        conversation.isUnavailable ? UntranslatedL10n.screenWitlyAskFieldUnavailable : nil
    }
    
    private var placeholder: String {
        if conversation.photo != nil {
            return UntranslatedL10n.screenWitlyCreateIdeaPlaceholder
        }
        if !conversation.isEmpty {
            return UntranslatedL10n.screenWitlyAskPlaceholderFollowUp
        }
        return room == nil ? UntranslatedL10n.screenWitlyAskPlaceholder : UntranslatedL10n.screenWitlyAskPlaceholderChat
    }
    
    private var bottomBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            WitlyAskDraftNotice(conversation: conversation, spacing: 8)
            // The card in the introduction says the same with more room.
            if assistant.creations.isAvailable, room != nil || !conversation.isEmpty {
                WitlyPillButton(title: UntranslatedL10n.screenWitlyCreateTitle, icon: \.image, action: openCreate)
                    .padding(.leading, 4)
            }
            HStack(alignment: .bottom, spacing: 8) {
                if assistant.creations.isAvailable {
                    WitlyRoundButton(icon: \.plus, accessibilityLabel: UntranslatedL10n.screenWitlyCreateAddPhoto) {
                        isPhotoPickerPresented = true
                    }
                    .disabled(conversation.isAnswering)
                }
                WitlyMessageField(text: $conversation.text, placeholder: placeholder, disabledReason: fieldDisabledReason,
                                  isBusy: conversation.isAnswering, hasAttachment: conversation.photo != nil,
                                  sendLabel: UntranslatedL10n.screenWitlyAskSend, isFocused: $isFocused, onSend: send) {
                    if let photo = conversation.photo {
                        Image(uiImage: photo.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .accessibilityLabel(L10n.commonImage)
                            .overlay(alignment: .topTrailing) {
                                Button(action: conversation.removePhoto) { WitlyRemoveLabel() }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(UntranslatedL10n.screenWitlyCreateRemovePhoto)
                            }
                    }
                }
            }
        }
        .witlyIsFoot()
        .padding(.top, 8)
        .padding(.leading, assistant.creations.isAvailable ? 12 : 16)
        .padding(.trailing, 12)
        .padding(.bottom, 10)
        .background(Color.compound.bgCanvasDefault)
        .witlyTakesTapsAfterNotice(conversation.replacedDraft)
    }
    
    private func send() {
        isFocused = false
        conversation.send()
    }
    
    private func openCreate() {
        isFocused = false
        createDraft = .init(scope: conversation.creationScope)
    }
}

/// What Ask Witly is for, until something was asked.
struct WitlyAskIntroduction: View {
    let room: WitlyAskRoom?
    let showsExamples: Bool
    let showsCreate: Bool
    let onAsk: (String) -> Void
    let onCreate: () -> Void
    
    /// Questions to start with, which all need credits.
    static func examples(for room: WitlyAskRoom?) -> [String] {
        guard let room else {
            return [UntranslatedL10n.screenWitlyAskExampleWeekend,
                    UntranslatedL10n.screenWitlyAskExampleDecline,
                    UntranslatedL10n.screenWitlyAskExampleHiking]
        }
        return [UntranslatedL10n.screenWitlyAskExampleCatchUp,
                UntranslatedL10n.screenWitlyAskExampleDecline,
                room.isDirect ? UntranslatedL10n.screenWitlyAskExampleBirthday(room.name) : UntranslatedL10n.screenWitlyAskExampleGroupPlan]
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(room == nil ? UntranslatedL10n.screenWitlyAskIntroductionTitle : UntranslatedL10n.screenWitlyAskIntroductionTitleChat)
                    .font(.compound.headingSMSemibold)
                    .foregroundStyle(.compound.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(UntranslatedL10n.screenWitlyAskIntroductionMessage)
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textSecondary)
            }
            if showsExamples {
                VStack(spacing: 8) {
                    ForEach(Self.examples(for: room), id: \.self) { example in
                        exampleButton(example)
                    }
                }
            }
            if showsCreate {
                createCard
            }
            Text(UntranslatedL10n.screenWitlyAskIntroductionFootnote)
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textSecondary)
        }
    }
    
    private func exampleButton(_ example: String) -> some View {
        WitlySteadyButton { onAsk(example) } label: {
            HStack(spacing: 8) {
                Text(example)
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textPrimary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                CompoundIcon(\.arrowUpRight, size: .custom(18), relativeTo: .compound.bodyMD)
                    .foregroundStyle(WitlyBrand.colorScheme.accentText)
            }
            .padding(.vertical, 13)
            .padding(.leading, 16)
            .padding(.trailing, 14)
            .background {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color.compound.borderInteractiveSecondary)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
    
    private var createCard: some View {
        WitlySteadyButton(action: onCreate) {
            HStack(spacing: 12) {
                CompoundIcon(\.image, size: .small, relativeTo: .compound.bodyMD)
                    .foregroundStyle(WitlyBrand.colorScheme.accentText)
                    .frame(width: 40, height: 40)
                    .background(WitlyBrand.colorScheme.accentTint, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(UntranslatedL10n.screenWitlyCreateCardTitle)
                        .font(.compound.bodyMDSemibold)
                        .foregroundStyle(.compound.textPrimary)
                    Text(UntranslatedL10n.screenWitlyCreateCardMessage)
                        .font(.compound.bodySM)
                        .foregroundStyle(.compound.textSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                CompoundIcon(\.chevronRight, size: .xSmall, relativeTo: .compound.bodyMD)
                    .foregroundStyle(.compound.iconSecondary)
            }
            .padding(12)
            .witlySuggestionCardBackground()
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

/// Ask Witly about all chats: over the inbox, or as a tab.
struct WitlyAskScreen: View {
    let conversation: WitlyAskConversation
    let assistant: WitlyAssistant
    let mediaProvider: MediaProviderProtocol?
    /// Nil as a tab, where there is nothing to close.
    var onClose: (() -> Void)?
    
    var body: some View {
        VStack(spacing: 0) {
            WitlySheetHeader(title: UntranslatedL10n.screenWitlyAskTitle, titleInset: 108, onClose: onClose) {
                WitlyAskHistoryButton(conversation: conversation, assistant: assistant, style: .round)
                if !conversation.isEmpty {
                    WitlyRoundButton(icon: \.compose, accessibilityLabel: UntranslatedL10n.screenWitlyAskNewQuestion,
                                     action: conversation.newQuestion)
                }
            }
            WitlyAskView(conversation: conversation, assistant: assistant, mediaProvider: mediaProvider)
        }
        .background(Color.compound.bgCanvasDefault)
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Previews

struct WitlyAskView_Previews: PreviewProvider, TestablePreview {
    static let empty = WitlyAssistant.preview()
    static let answered = WitlyAssistant.preview(events: [.step(.searching), .step(.reading), .answer(.preview)])
    static let withoutSources = WitlyAssistant.preview(events: [.answer(.init(text: "I couldn't find anything about that in your chats.", found: false))])
    static let general = WitlyAssistant.preview(events: [.answer(.init(text: "Layers, a waterproof jacket, boots that are already worn in, water and a snack."))])
    static let failed = WitlyAssistant.preview(error: .failed)
    static let refused = WitlyAssistant.preview(error: .unavailable)
    static let outOfCredits = WitlyAssistant.preview(error: .outOfCredits)
    static let creating = WitlyAssistant.preview(events: [.answer(.init(text: "Add a photo, and change anything you like.",
                                                                        create: .init(kind: .image, prompt: "Two friends as astronauts on the moon")))])
    
    static var previews: some View {
        screen(empty)
            .previewDisplayName("Empty")
        WitlyAskView(conversation: empty.conversation(for: .room(id: "!sam:example.com")), assistant: empty,
                     room: .init(id: "!sam:example.com", name: "Sam", isDirect: true), mediaProvider: nil)
            .previewDisplayName("In a chat")
        asked(answered, "When does Sam land?")
            .previewDisplayName("Answer")
        asked(withoutSources, "What's the wifi password at Priya's?")
            .previewDisplayName("Answer without sources")
        asked(general, "What should I pack for a day's hike?")
            .previewDisplayName("General answer")
        asked(failed, "When does Sam land?")
            .previewDisplayName("Failed")
        asked(refused, "When does Sam land?")
            .previewDisplayName("Not ready")
        asked(outOfCredits, "When does Sam land?")
            .previewDisplayName("Out of credits")
        asked(creating, "Make a picture of us on the moon")
            .previewDisplayName("Create")
    }
    
    private static func screen(_ assistant: WitlyAssistant) -> some View {
        WitlyAskScreen(conversation: assistant.conversation(for: .inbox), assistant: assistant, mediaProvider: nil) { }
    }
    
    private static func asked(_ assistant: WitlyAssistant, _ question: String) -> some View {
        let conversation = assistant.conversation(for: .inbox)
        if conversation.isEmpty {
            conversation.ask(question)
        }
        return screen(assistant)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
import Observation
import SwiftUI

@Observable
final class WitlyKnowsTraceModel {
    /// A topic of the chat, or of the user.
    struct RowID: Hashable {
        let page: WitlyKnowsSubject
        let kind: WitlyKnowsTopic.Kind
    }
    
    let subject: WitlyKnowsTraceSubject
    private(set) var state: WitlyKnowsState<WitlyKnowsTrace> = .loading
    /// The topics that are open.
    private var openRows: Set<RowID> = []
    /// The note that shows its source, in the new look. One at a time.
    private(set) var openNoteID: WitlyKnowsWhyNote.ID?
    /// Whether that note shows all messages behind it, and not only the newest.
    private(set) var showsAllMessages = false
    
    @ObservationIgnored private let loader: WitlyKnowsLoader
    @ObservationIgnored private var cancellable: AnyCancellable?
    
    var changeCount: Int {
        loader.changeCount
    }
    
    /// What the new look shows. Nothing Witly learned in a chat that it has been switched off in, whatever was loaded before.
    var shownTrace: WitlyKnowsTrace? {
        guard var trace = state.value else { return nil }
        if loader.chatsOff.isOff(subject.roomID) {
            trace.topics = []
        }
        return trace
    }
    
    /// "Describe Sam", when the user hasn't. Nil for a chat without a name to use.
    var describeTitle: String? {
        loader.chat(roomID: subject.roomID)?.describeTitle
    }
    
    init(subject: WitlyKnowsTraceSubject, loader: WitlyKnowsLoader) {
        self.subject = subject
        self.loader = loader
        guard case .replies = subject else { return }
        // What was forgotten is gone at once, and not only when the rest has loaded again.
        cancellable = loader.forgottenRooms
            .filter { $0 == subject.roomID }
            .sink { [weak self] _ in self?.state = .loading }
    }
    
    func load() async {
        let changeCount = loader.changeCount
        let loaded = await state.updated { try await loader.trace(of: subject) }
        // Something was saved or forgotten meanwhile, so this may still have it. The screen loads again.
        guard changeCount == loader.changeCount else { return }
        state = loaded
    }
    
    func retry() async {
        state = .loading
        await load()
    }
    
    func isOpen(_ row: RowID) -> Bool {
        openRows.contains(row)
    }
    
    func toggle(_ row: RowID) {
        openRows.formSymmetricDifference([row])
    }
    
    func toggleNote(_ id: WitlyKnowsWhyNote.ID) {
        openNoteID = openNoteID == id ? nil : id
        showsAllMessages = false
    }
    
    func showAllMessages() {
        showsAllMessages = true
    }
}

// MARK: - Sentence

extension WitlyKnowsTrace {
    /// "Witly used this chat, your words and 23 things it knows about Sam." Built from what there is, without AI.
    var sentence: AttributedString {
        let parts = parts
        let list = parts.map(\.text).formatted(.list(type: .and).locale(Self.locale))
        let format = isOnlyChat ? UntranslatedL10n.screenWitlyKnowsTraceOnly : UntranslatedL10n.screenWitlyKnowsTraceUsed
        var sentence = AttributedString(format(list))
        
        // In their order, as a name could be the same as another part.
        var position = sentence.startIndex
        for part in parts {
            guard let range = sentence[position...].range(of: part.text),
                  let highlight = sentence[range].range(of: part.highlight) else { continue }
            sentence[highlight].foregroundColor = WitlyBrand.colorScheme.accentText
            sentence[highlight].backgroundColor = WitlyBrand.colorScheme.accentTint
            position = range.upperBound
        }
        return sentence
    }
    
    /// The words around the list are English for now, so its "and" has to be too.
    private static let locale = Locale(identifier: "en_GB")
    
    private var parts: [(text: String, highlight: String)] {
        func part(_ text: String) -> (String, String) {
            (text, text)
        }
        func known(_ topics: [WitlyKnowsTopic], about name: String) -> (String, String)? {
            let count = topics.map(\.lines.count).reduce(0, +)
            guard count > 0 else { return nil }
            return (UntranslatedL10n.screenWitlyKnowsTraceKnown(Self.things(count), name), Self.things(count))
        }
        
        var parts = [part(UntranslatedL10n.screenWitlyKnowsThisChat)]
        if !words.isEmpty || !yourWords.isEmpty {
            parts.append(part(UntranslatedL10n.screenWitlyKnowsTraceYourWords))
        }
        if !rules.isEmpty {
            parts.append(part(UntranslatedL10n.screenWitlyKnowsTraceYourRules))
        }
        parts += [known(topics, about: chat.nameInSentence), known(yourTopics, about: UntranslatedL10n.screenWitlyKnowsYou)].compactMap(\.self)
        if otherChats.count == 1, let chat = otherChats.first {
            parts.append(part(chat.name.isEmpty ? UntranslatedL10n.screenWitlyKnowsTraceAnotherChat : UntranslatedL10n.screenWitlyKnowsTraceOtherChat(chat.name)))
        } else if !otherChats.isEmpty {
            parts.append(part(UntranslatedL10n.screenWitlyKnowsTraceOtherChats(otherChats.count)))
        }
        return parts
    }
    
    static func things(_ count: Int) -> String {
        count == 1 ? UntranslatedL10n.screenWitlyKnowsOneThing : UntranslatedL10n.screenWitlyKnowsThings(count)
    }
    
    /// Where a topic can be corrected.
    var openPageTitle: String {
        if chat.isGroup {
            UntranslatedL10n.screenWitlyKnowsOpenGroupPage
        } else {
            chat.name.isEmpty ? UntranslatedL10n.screenWitlyKnowsOpenChatPage : UntranslatedL10n.screenWitlyKnowsOpenPage(chat.name)
        }
    }
}

// MARK: - Screen

/// "Why these replies?": what Witly used, in one sentence and then piece by piece.
struct WitlyKnowsTraceScreen: View {
    let model: WitlyKnowsTraceModel
    let lock: WitlyKnowsLock
    let mediaProvider: MediaProviderProtocol?
    /// Reads the message behind a note.
    var sources: WitlyAskSourceLoaderProtocol?
    let onOpen: (WitlyKnowsSubject) -> Void
    var onDescribe: () -> Void = { }
    var onOpenRules: () -> Void = { }
    var onOpenMessage: (WitlyContextSource) -> Void = { _ in }
    /// Each time it appears, also when coming back from a message. Cancelled when it goes.
    var onShown: () async -> Void = { }
    var onClose: (() -> Void)?
    
    @Environment(\.witlyShowsNewKnows) private var isNewLook
    
    /// The page under an answer of Ask Witly looks like today's in both looks.
    private var showsWhyPage: Bool {
        if case .replies = model.subject { isNewLook } else { false }
    }
    
    private var page: WitlyKnowsSubject {
        .chat(roomID: model.subject.roomID)
    }
    
    var body: some View {
        Group {
            if showsWhyPage {
                WitlyKnowsWhyPage(model: model, lock: lock, mediaProvider: mediaProvider, sources: sources,
                                  onOpenKnows: { onOpen(page) }, onOpenRules: onOpenRules, onOpenMessage: onOpenMessage)
            } else {
                form
            }
        }
        .witlyKnowsPrivacy(lock, title: UntranslatedL10n.screenWitlyKnowsWhyTheseReplies, isFirstPage: onClose != nil)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close, action: onClose)
                }
            }
        }
        // Today's page has all of it as today, also the parts it shares with the other pages.
        .environment(\.witlyShowsNewKnows, showsWhyPage)
        // Also runs when coming back from a page, once something was saved there, and once the lock opens.
        .task(id: lock.isOpen ? model.changeCount : nil) {
            guard lock.isOpen else { return }
            await model.load()
        }
        .task { await onShown() }
    }
    
    private var form: some View {
        Form {
            if let trace = model.state.value {
                sentenceSection(trace)
                chatSection(trace)
                yourSection(trace)
                otherChatsSection(trace)
            } else {
                WitlyKnowsStatusSection(state: model.state, hasAvatars: true) {
                    Task { await model.retry() }
                }
            }
        }
        .compoundList()
    }
    
    private func sentenceSection(_ trace: WitlyKnowsTrace) -> some View {
        Section {
            Text(trace.sentence)
                .font(.compound.headingMDBold)
                .foregroundStyle(.compound.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowInsets(.init(top: 4, leading: 4, bottom: 4, trailing: 4))
                .listRowBackground(Color.clear)
        }
    }
    
    private func chatSection(_ trace: WitlyKnowsTrace) -> some View {
        Section {
            WitlyKnowsTopicRow(style: .messages, title: UntranslatedL10n.screenWitlyKnowsTraceChat, preview: messages)
            if !trace.words.isEmpty {
                wordsRow(trace.words, on: page)
            }
            if !trace.rules.isEmpty {
                WitlyKnowsTopicRow(style: .rules, title: UntranslatedL10n.screenWitlyKnowsRulesYou, preview: trace.rules,
                                   accessory: .navigationLink) { onOpen(.you) }
            }
            topicRows(trace.topics, on: page, chat: trace.chat, openPageTitle: trace.openPageTitle)
        } footer: {
            if trace.isOnlyChat, let title = model.describeTitle {
                WitlyPillButton(title: title, action: onDescribe)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
            }
        }
    }
    
    /// Replies get the latest ones. An answer can come from older ones too.
    private var messages: String {
        switch model.subject {
        case .replies: UntranslatedL10n.screenWitlyKnowsTraceChatLatest
        case .answer: UntranslatedL10n.screenWitlyKnowsTraceChatMessages
        }
    }
    
    /// What an answer used about the user.
    @ViewBuilder
    private func yourSection(_ trace: WitlyKnowsTrace) -> some View {
        if !trace.yourWords.isEmpty || !trace.yourTopics.isEmpty {
            Section {
                if !trace.yourWords.isEmpty {
                    wordsRow(trace.yourWords, on: .you)
                }
                topicRows(trace.yourTopics, on: .you, chat: nil, openPageTitle: UntranslatedL10n.screenWitlyKnowsOpenYourPage)
            } header: {
                Text(UntranslatedL10n.screenWitlyKnowsTopicAboutYou)
                    .compoundListSectionHeader()
            }
        }
    }
    
    @ViewBuilder
    private func otherChatsSection(_ trace: WitlyKnowsTrace) -> some View {
        if !trace.otherChats.isEmpty {
            Section {
                ForEach(trace.otherChats) { chat in
                    WitlyKnowsSubjectRow(title: name(of: chat), subtitle: UntranslatedL10n.screenWitlyKnowsTraceFromChat(name(of: chat))) {
                        onOpen(.chat(roomID: chat.id))
                    } avatar: {
                        RoomAvatarImage(avatar: chat.avatar, avatarSize: .custom(40), mediaProvider: mediaProvider)
                            .accessibilityHidden(true)
                    }
                }
            } header: {
                Text(UntranslatedL10n.screenWitlyKnowsTraceOtherChatsTitle)
                    .compoundListSectionHeader()
            }
        }
    }
    
    private func name(of chat: WitlyKnowsChat) -> String {
        chat.name.isEmpty ? L10n.commonNoRoomName : chat.name
    }
    
    // MARK: - Rows
    
    private func wordsRow(_ words: String, on page: WitlyKnowsSubject) -> some View {
        WitlyKnowsTopicRow(style: .words, title: UntranslatedL10n.screenWitlyKnowsTraceYourWordsTitle, preview: words,
                           accessory: .navigationLink) { onOpen(page) }
    }
    
    /// They open in place, so that the user doesn't lose where they were.
    private func topicRows(_ topics: [WitlyKnowsTopic], on page: WitlyKnowsSubject, chat: WitlyKnowsChat?, openPageTitle: String) -> some View {
        ForEach(topics) { topic in
            let row = WitlyKnowsTraceModel.RowID(page: page, kind: topic.kind)
            let isOpen = model.isOpen(row)
            WitlyKnowsTopicRow(style: topic.kind.style, title: topic.kind.title(for: chat),
                               preview: isOpen ? WitlyKnowsTrace.things(topic.lines.count) : topic.preview,
                               count: topic.lines.count, accessory: .disclosure(isOpen: isOpen)) {
                withAnimation { model.toggle(row) }
            }
            if isOpen {
                ForEach(topic.lines) { line in
                    ListRow(kind: .custom {
                        WitlyKnowsLineText(line: line)
                            .padding(ListRowPadding.insets)
                    })
                    // Not that of a line with the same name in another topic.
                    .id("\(row.hashValue)-\(line.id)")
                }
                WitlyKnowsMoreRow(title: openPageTitle) { onOpen(page) }
            }
        }
    }
}

struct WitlyKnowsTraceScreen_Previews: PreviewProvider, TestablePreview {
    static let sam = "!sam:example.com"
    
    static var previews: some View {
        trace(.replies(roomID: sam)).previewDisplayName("Replies")
        trace(.replies(roomID: sam)).dynamicTypeSize(.accessibility3).previewDisplayName("Replies, large text")
        opened.previewDisplayName("Replies, a topic open")
        trace(.replies(roomID: "!mum:example.com")).previewDisplayName("Replies, no titles")
        trace(.answer(roomID: sam, otherRoomIDs: ["!priya:example.com"])).previewDisplayName("Ask Witly")
        trace(.replies(roomID: sam), .init()).previewDisplayName("Only the messages")
        trace(.replies(roomID: sam), .init(isStuck: true)).previewDisplayName("Loading")
        trace(.replies(roomID: sam), .init(error: URLError(.notConnectedToInternet))).previewDisplayName("Offline")
        trace(.replies(roomID: sam), .init(error: AGChatAPIError(status: 500, detail: ""))).previewDisplayName("Failed")
        
        newLines.previewDisplayName("New lines")
        newLines.dynamicTypeSize(.accessibility3).previewDisplayName("New lines, large text")
        
        Form {
            WitlyKnowsRow { true } action: { }
        }
        .compoundList()
        .previewDisplayName("Row with news")
    }
    
    static func trace(_ subject: WitlyKnowsTraceSubject, _ service: WitlyPreviewContextService = .samples) -> some View {
        let knows = WitlyKnows.preview(service: service)
        return ElementNavigationStack {
            WitlyKnowsTraceScreen(model: .init(subject: subject, loader: knows.loader), lock: knows.lock, mediaProvider: nil) { _ in }
        }
    }
    
    static var newLines: some View {
        let knows = WitlyKnows.preview()
        let seen = WitlyKnowsSeen(dates: [.chat(roomID: sam): Date(timeIntervalSince1970: 1_790_000_000 + 7 * 86400)])
        let model = WitlyKnowsCardModel(subject: .chat(roomID: sam), loader: knows.loader, seen: seen)
        return ElementNavigationStack {
            WitlyKnowsCardScreen(model: model, lock: knows.lock, mediaProvider: nil, onOpenEverything: { }, onOpenTopic: { _ in })
        }
    }
    
    /// With its topics open.
    static var opened: some View {
        let knows = WitlyKnows.preview()
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: sam), loader: knows.loader)
        model.toggle(.init(page: .chat(roomID: sam), kind: .jokes))
        return ElementNavigationStack {
            WitlyKnowsTraceScreen(model: model, lock: knows.lock, mediaProvider: nil) { _ in }
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import Observation
import SwiftUI

/// The page of the user, a person or a group. The screens of its topics share it.
@Observable
final class WitlyKnowsCardModel {
    enum Message: Equatable {
        case saved, removed, failed, forgotten
        
        var text: String {
            switch self {
            case .saved: UntranslatedL10n.screenWitlyKnowsSaved
            case .removed: UntranslatedL10n.screenWitlyKnowsRemoved
            case .failed: UntranslatedL10n.screenWitlyKnowsSaveFailed
            case .forgotten: UntranslatedL10n.screenWitlyKnowsForgotten
            }
        }
    }
    
    private struct Undo {
        let note: WitlyKnowsNote
        let before: String
        let after: String
    }
    
    let subject: WitlyKnowsSubject
    /// Who it is about. Nil on the user's own page.
    let chat: WitlyKnowsChat?
    private(set) var state: WitlyKnowsState<WitlyKnowsCard> = .loading {
        didSet { updatePeopleBesideLines() }
    }
    
    /// The pictures of the people in a group.
    private(set) var members: [WitlyKnowsMember] = []
    /// The people in a group, with those who have a page of their own. Loaded only for the screen that lists them.
    private(set) var people: WitlyKnowsPeople? {
        didSet { updatePeopleBesideLines() }
    }
    
    /// The same without the names that the lines above them have already. Kept, as working it out takes a while in a large group.
    private(set) var peopleBesideLines: WitlyKnowsPeople?
    
    /// The text that is open for editing.
    var editor: WitlyKnowsEditor?
    private(set) var message: Message?
    private var undoable: Undo?
    /// The user made Witly forget the whole chat while on this page.
    private(set) var hasForgottenAll = false
    /// Switches Witly off and on in this chat. Nil on the user's own page.
    @ObservationIgnored let chatSwitch: WitlyChatSwitch?
    
    /// Opens the editor as soon as what was saved is known, so that it never starts empty by mistake.
    @ObservationIgnored private var opensEditor: Bool
    /// Goes up with every change, so that something loaded before it isn't shown after it.
    @ObservationIgnored private var changeCount = 0
    @ObservationIgnored private var messageTask: Task<Void, Never>?
    @ObservationIgnored private let messageDuration: Duration
    @ObservationIgnored private let loader: WitlyKnowsLoader
    @ObservationIgnored private let seen: WitlyKnowsSeen?
    /// How far the user had seen the page when it opened. The marks stay while they look at it.
    private var seenBefore: Date?
    
    var isGroup: Bool {
        chat?.isGroup == true
    }
    
    var card: WitlyKnowsCard {
        state.value ?? .init()
    }
    
    var canUndo: Bool {
        undoable != nil
    }
    
    /// Without `seen` nothing is marked as new.
    init(subject: WitlyKnowsSubject, loader: WitlyKnowsLoader, seen: WitlyKnowsSeen? = nil, isDescribing: Bool = false,
         messageDuration: Duration = .seconds(5)) {
        self.subject = subject
        self.loader = loader
        self.seen = seen
        self.messageDuration = messageDuration
        opensEditor = isDescribing
        switch subject {
        case .you:
            chat = nil
            chatSwitch = nil
        case .chat(let roomID):
            chat = loader.anyChat(roomID: roomID)
            chatSwitch = .init(roomID: roomID, loader: loader)
        }
    }
    
    var isOff: Bool {
        chat.map { loader.chatsOff.isOff($0.id) } ?? false
    }
    
    /// Witly keeps what the user wrote about a chat it is off in, and doesn't use it.
    var hasUnusedWords: Bool {
        isOff && !card.words.isEmpty
    }
    
    /// Switched off or on. What the page held of Witly's goes at once, and is asked for again.
    func offChanged() async {
        changeCount += 1
        if isOff, case .loaded(var card) = state {
            card.topics = []
            state = .loaded(card)
        }
        await load()
    }
    
    // MARK: - Loading
    
    func load() async {
        if let seen, seenBefore == nil {
            seenBefore = await seen.date(for: subject) ?? .distantPast
        }
        var loadedState = state
        var count: Int
        repeat {
            count = changeCount
            loadedState = await state.updated { try await loader.card(for: subject) }
        } while count != changeCount
        state = loadedState
        guard state.value != nil else {
            return
        }
        
        if let seen {
            // Not part of this task, which ends when the user leaves the page.
            Task { await seen.save(card.lines.compactMap(\.lastSeen).max(), for: subject) }
        }
        if opensEditor {
            opensEditor = false
            edit(.words(about: subject))
        }
        if let chat, isGroup, members.isEmpty {
            members = await loader.members(of: chat.id)
        }
    }
    
    func retry() async {
        state = .loading
        await load()
    }
    
    func loadPeople() async {
        guard let chat, isGroup else { return }
        people = await (try? loader.people(in: chat.id)) ?? people
    }
    
    private func updatePeopleBesideLines() {
        guard people != nil || peopleBesideLines != nil else { return }
        peopleBesideLines = people?.leavingOut(peopleIn: card.topic(.people)?.lines ?? [])
    }
    
    // MARK: - What is on it
    
    /// "Close friend · WhatsApp"
    var subtitle: String {
        guard let chat else { return UntranslatedL10n.screenWitlyKnowsYourOwnPage }
        if isGroup {
            return chat.peopleCount > 1 ? UntranslatedL10n.screenWitlyKnowsGroupPeople(chat.peopleCount) : chat.platform.displayName ?? ""
        }
        return [card.role?.title, chat.platform.displayName].compactMap(\.self).joined(separator: " · ")
    }
    
    var widgets: [WitlyKnowsWidget] {
        WitlyKnowsWidget.widgets(for: card, isGroup: isGroup, hasPeople: isGroup && (chat?.peopleCount ?? 0) > 1)
    }
    
    /// How many things Witly knows, when that is more than what the widgets show.
    var everythingCount: Int? {
        let count = card.lines.count
        return count > widgets.flatMap(\.lines).count ? count : nil
    }
    
    func isNew(_ line: WitlyKnowsLine) -> Bool {
        guard let seenBefore, let lastSeen = line.lastSeen else { return false }
        return lastSeen > seenBefore
    }
    
    // MARK: - The user's own texts
    
    func edit(_ note: WitlyKnowsNote) {
        guard let card = state.value else { return }
        show(nil)
        editor = .init(note: note, saved: note.kind == .instructions ? card.rules : card.words, loader: loader)
    }
    
    /// Saves the text that is open and closes it. It stays open when that fails.
    func save() async {
        guard let editor else { return }
        let before = editor.note.kind == .instructions ? card.rules : card.words
        guard let after = await editor.save() else { return }
        replace(editor.note, with: after)
        self.editor = nil
        show(after.isEmpty ? .removed : .saved, undo: .init(note: editor.note, before: before, after: after))
    }
    
    /// The user saved their rules on the page for them. They show at once, also when loading again fails.
    func rulesSaved(_ rules: String) async {
        replace(.init(kind: .instructions), with: rules)
        show(.saved)
        await load()
    }
    
    func undo() async {
        guard let undoable else { return }
        show(nil)
        do {
            // Never puts an old text over something written since.
            try await loader.save(undoable.before, as: undoable.note, over: undoable.after)
            replace(undoable.note, with: undoable.before)
        } catch {
            WitlyLog.warning("knows: undoing failed: \(type(of: error))")
            show(.failed)
        }
    }
    
    // MARK: - Forget
    
    /// The check before forgetting a line of this page, or without one, the whole chat. Nil where that isn't offered.
    func forgetModel(for line: WitlyKnowsLine? = nil, retryDelay: Duration = .seconds(2)) -> WitlyKnowsForgetModel? {
        guard case .chat(let roomID) = subject, line == nil || line?.memoryID != nil else { return nil }
        return .init(roomID: roomID, chatName: chat?.name ?? "", line: line, service: loader.service, retryDelay: retryDelay) { [weak self] outcome in
            await self?.forgetEnded(outcome, roomID: roomID)
        }
    }
    
    private func forgetEnded(_ outcome: WitlyKnowsForgetModel.Outcome, roomID: String) async {
        if case .forgotten(let memoryIDs) = outcome {
            changeCount += 1
            show(.forgotten)
            // Gone at once, also when loading again fails.
            if case .loaded(var card) = state {
                card.topics = card.topics.compactMap { topic in
                    var topic = topic
                    topic.lines.removeAll { line in memoryIDs.map { ids in line.memoryID.map(ids.contains) ?? false } ?? true }
                    return topic.lines.isEmpty ? nil : topic
                }
                state = .loaded(card)
            }
            hasForgottenAll = hasForgottenAll || memoryIDs == nil
            await loader.forgot(roomID: roomID)
        } else if outcome == .unconfirmed {
            // It may have happened, so what was loaded and asked before goes all the same.
            await loader.forgot(roomID: roomID)
        }
        await load()
    }
    
    private func replace(_ note: WitlyKnowsNote, with text: String) {
        changeCount += 1
        guard case .loaded(var card) = state else { return }
        if note.kind == .instructions {
            card.rules = text
        } else {
            card.words = text
        }
        state = .loaded(card)
    }
    
    private func show(_ message: Message?, undo: Undo? = nil) {
        messageTask?.cancel()
        self.message = message
        undoable = undo
        guard let message else { return }
        AccessibilityNotification.Announcement(message.text).post()
        messageTask = Task { [weak self, messageDuration] in
            try? await Task.sleep(for: messageDuration)
            guard !Task.isCancelled else { return }
            self?.show(nil)
        }
    }
}

// MARK: - Names

extension WitlyKnowsChat {
    var describeTitle: String {
        isGroup ? UntranslatedL10n.screenWitlyKnowsDescribeGroup : UntranslatedL10n.screenWitlyKnowsDescribePerson(name)
    }
    
    /// As in "about Sam" and "about this group".
    var nameInSentence: String {
        if isGroup {
            UntranslatedL10n.screenWitlyKnowsThisGroup
        } else {
            name.isEmpty ? UntranslatedL10n.screenWitlyKnowsThisChat : name
        }
    }
}

extension WitlyKnowsCardModel {
    var name: String {
        chat?.name ?? L10n.commonYou
    }
    
    var nameInSentence: String {
        chat?.nameInSentence ?? UntranslatedL10n.screenWitlyKnowsYou
    }
    
    var describeTitle: String {
        chat?.describeTitle ?? UntranslatedL10n.screenWitlyKnowsDescribeYourself
    }
    
    func editorTitle(for note: WitlyKnowsNote) -> String {
        note.kind == .instructions ? UntranslatedL10n.screenWitlyKnowsRulesYou : describeTitle
    }
    
    func placeholder(for note: WitlyKnowsNote) -> String {
        guard note.kind != .instructions else { return UntranslatedL10n.screenWitlyKnowsPlaceholderRules }
        guard let chat else { return UntranslatedL10n.screenWitlyKnowsPlaceholderYou }
        return chat.isGroup ? UntranslatedL10n.screenWitlyKnowsPlaceholderGroup : UntranslatedL10n.screenWitlyKnowsPlaceholderPerson(chat.name)
    }
}

// MARK: - Screen

/// What Witly knows about the user, a person or a group: the user's own words, a few highlights and the way to the rest.
struct WitlyKnowsCardScreen: View {
    @Bindable var model: WitlyKnowsCardModel
    let lock: WitlyKnowsLock
    let mediaProvider: MediaProviderProtocol?
    let onOpenEverything: () -> Void
    let onOpenTopic: (WitlyKnowsTopic.Kind) -> Void
    /// "Your rules" in the new look. Today they are edited in the box for the user's own words.
    var onOpenRules: () -> Void = { }
    var onClose: (() -> Void)?
    
    /// The check before the whole chat is forgotten.
    @State private var forgetting: WitlyKnowsForgetModel?
    @Environment(\.witlyShowsNewKnows) private var isNewLook
    
    var body: some View {
        Group {
            if isNewLook {
                WitlyKnowsCardPage(model: model, mediaProvider: mediaProvider, onOpenEverything: onOpenEverything, onOpenTopic: onOpenTopic,
                                   onOpenRules: onOpenRules, onForget: { forgetting = model.forgetModel() })
            } else {
                form
            }
        }
        .witlyKnowsMessages(of: model)
        .witlyKnowsPrivacy(lock, title: UntranslatedL10n.screenWitlyKnowsTitle, isFirstPage: onClose != nil)
        .witlyMakesRoomForConnectionNotice(on: isNewLook ? WitlyKnowsSurface.soft.page : .compound.bgSubtleSecondaryLevel0, isPaused: lock.isCovered)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The name is right below. The title is for the back button of the next screen, and never the name.
            ToolbarItem(placement: .principal) {
                Text(verbatim: "")
                    .accessibilityHidden(true)
            }
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close, action: onClose)
                }
            }
        }
        .sheet(item: $model.editor) { editor in
            WitlyKnowsEditorScreen(model: model, editor: editor, lock: lock)
        }
        .witlyKnowsForget($forgetting, lock: lock)
        .witlyChatSwitch(model.chatSwitch, lock: lock)
        .onChange(of: model.isOff) { Task { await model.offChanged() } }
        .task(id: lock.isOpen) {
            guard lock.isOpen else { return }
            await model.load()
        }
    }
    
    private var form: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    header
                        .padding(.bottom, 4)
                    if model.state.value != nil, model.isOff {
                        words
                        offNotice
                    } else if model.state.value != nil, model.hasForgottenAll, model.card.lines.isEmpty {
                        words
                        nothingElse
                    } else if model.state.value != nil {
                        words
                        WitlyKnowsWidgetsView(model: model, mediaProvider: mediaProvider, onOpen: onOpenTopic)
                        if let count = model.everythingCount {
                            WitlyKnowsEverythingButton(count: count, isNew: model.card.lines.contains(where: model.isNew), action: onOpenEverything)
                        } else {
                            Text(UntranslatedL10n.screenWitlyKnowsMoreToCome)
                                .font(.compound.bodyMD)
                                .foregroundStyle(.compound.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.top, 6)
                        }
                    }
                }
                .listRowInsets(.init())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            if model.state.value != nil {
                if model.subject == .you {
                    rulesSection
                } else if model.isOff {
                    // Nothing to forget: it knows nothing from this chat.
                } else if !model.hasForgottenAll || !model.card.lines.isEmpty {
                    forgetSection
                } else {
                    turnOffSection
                }
            } else {
                WitlyKnowsStatusSection(state: model.state) {
                    Task { await model.retry() }
                }
            }
        }
        .compoundList()
        // The name is the title, so it goes where that would be.
        .contentMargins(.top, 4, for: .scrollContent)
    }
    
    private var header: some View {
        HStack(spacing: 14) {
            if let chat = model.chat {
                RoomAvatarImage(avatar: chat.avatar, avatarSize: .custom(56), mediaProvider: mediaProvider)
                    .accessibilityHidden(true)
            } else {
                WitlyKnowsYouAvatar(size: 56)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(model.name)
                    .font(.compound.headingMDBold)
                    .foregroundStyle(.compound.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if !model.subtitle.isEmpty {
                    Text(model.subtitle)
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    @ViewBuilder
    private var words: some View {
        let note = WitlyKnowsNote.words(about: model.subject)
        if model.card.words.isEmpty {
            WitlyKnowsDescribeButton(title: model.describeTitle) { model.edit(note) }
        } else {
            WitlyKnowsWordsBox(text: model.card.words) { model.edit(note) }
        }
    }
    
    private var nothingElse: some View {
        VStack(spacing: 4) {
            Text(UntranslatedL10n.screenWitlyKnowsForgetNothingElse)
                .font(.compound.bodyLGSemibold)
                .foregroundStyle(.compound.textPrimary)
            Text(UntranslatedL10n.screenWitlyKnowsForgetStillLearns)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textSecondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .accessibilityElement(children: .combine)
    }
    
    private var offNotice: some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                Text(UntranslatedL10n.screenWitlyOffPageTitle)
                    .font(.compound.bodyLGSemibold)
                    .foregroundStyle(.compound.textPrimary)
                Text(UntranslatedL10n.screenWitlyOffPageMessage)
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textSecondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            WitlyPrimaryButton(title: UntranslatedL10n.screenWitlyOffTurnOn) {
                Task { await model.chatSwitch?.turnOn() }
            }
            .disabled(model.chatSwitch?.isTurningOn == true)
            .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.turnOn)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }
    
    private var turnOffSection: some View {
        Section {
            ListRow(label: .action(title: UntranslatedL10n.screenWitlyOffRow, systemIcon: .pauseCircle),
                    kind: .button { model.chatSwitch?.set(false) })
                .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.turnOff)
        }
    }
    
    private var forgetSection: some View {
        Section {
            ListRow(label: .action(title: UntranslatedL10n.screenWitlyKnowsForgetChat, icon: \.delete, role: .destructive),
                    kind: .button { forgetting = model.forgetModel() })
                .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.forgetChat)
        }
    }
    
    /// How Witly should reply. It isn't a widget: it says what to do, not what is known.
    private var rulesSection: some View {
        Section {
            WitlyKnowsTopicRow(style: .rules, title: UntranslatedL10n.screenWitlyKnowsRulesYou,
                               preview: model.card.rules.isEmpty ? UntranslatedL10n.screenWitlyKnowsPlaceholderRules : model.card.rules,
                               accessory: .navigationLink) {
                model.edit(.init(kind: .instructions))
            }
        } footer: {
            WitlyKnowsFooter(text: UntranslatedL10n.screenWitlyKnowsRulesYouFooter)
        }
    }
}

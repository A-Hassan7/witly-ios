//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import Observation
import SwiftUI

@Observable
final class WitlyKnowsCardModel {
    enum Section: Hashable {
        case about, rules
    }
    
    let subject: WitlyKnowsSubject
    /// Who it is about. Nil on the user's own card.
    let chat: WitlyKnowsChat?
    private(set) var state: WitlyKnowsState<WitlyKnowsCard> = .loading
    /// Only of a group. They come after the lines, and are left out when they can't be loaded.
    private(set) var people: WitlyKnowsPeople?
    /// The sections that show every line.
    private(set) var expandedSections: Set<Section> = []
    
    let editor: WitlyKnowsEditor
    /// Shows the box for the user's own words.
    var isDescribing: Bool
    
    static let shortSectionCount = 5
    /// Goes up with every change, so that something loaded before it isn't shown after it.
    @ObservationIgnored private var changeCount = 0
    
    @ObservationIgnored private let loader: WitlyKnowsLoader
    @ObservationIgnored private let seen: WitlyKnowsSeen?
    /// How far the user had seen the card when it opened. The marks stay while they look at it.
    private var seenBefore: Date?
    
    var name: String {
        chat?.name ?? L10n.commonYou
    }
    
    /// Without `seen` nothing is marked as new.
    init(subject: WitlyKnowsSubject, loader: WitlyKnowsLoader, seen: WitlyKnowsSeen? = nil, isDescribing: Bool = false,
         messageDuration: Duration = .seconds(5)) {
        self.subject = subject
        self.loader = loader
        self.seen = seen
        self.isDescribing = isDescribing
        editor = WitlyKnowsEditor(subject: subject, loader: loader, messageDuration: messageDuration)
        chat = switch subject {
        case .you: nil
        // Without a summary it isn't in the inbox, so there is no better name for it.
        case .chat(let roomID): loader.chat(roomID: roomID) ?? .init(id: roomID, name: "", avatar: .room(id: roomID, name: nil, avatarURL: nil))
        }
        
        editor.ownLines = { [weak self] section in
            self?.allLines(in: section).filter { $0.origin == .own } ?? []
        }
        editor.onChange = { [weak self] section, lines in
            self?.replaceOwnLines(in: section, with: lines)
        }
    }
    
    func load() async {
        let isFirstLoad = state.value == nil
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
        
        if let seen, let card = state.value {
            // Not part of this task, which ends when the user leaves the card.
            Task { await seen.save(card.about.compactMap(\.lastSeen).max(), for: subject) }
        }
        // The user's own lines come first, and can push everything that is new out of sight.
        if isFirstLoad, allLines(in: .about).contains(where: isNew), !lines(in: .about).contains(where: isNew) {
            expandedSections.insert(.about)
        }
        
        if let chat, chat.isGroup, state.value != nil {
            people = await (try? loader.people(in: chat.id)) ?? people
        }
    }
    
    func retry() async {
        state = .loading
        await load()
    }
    
    private func replaceOwnLines(in section: Section, with lines: [WitlyKnowsLine]) {
        changeCount += 1
        guard case .loaded(var card) = state else { return }
        let count = allLines(in: section).count { $0.origin == .own }
        switch section {
        case .about: card.about = lines + card.about.filter { $0.origin != .own }
        case .rules: card.rules = lines
        }
        state = .loaded(card)
        // A new line goes after the others, where it could be out of sight.
        if lines.count > count, lines.count > Self.shortSectionCount {
            expandedSections.insert(section)
        }
    }
    
    // MARK: - Sections
    
    func title(of section: Section) -> String {
        switch (section, subject) {
        case (.about, .you): UntranslatedL10n.screenWitlyKnowsAboutYou
        case (.rules, .you): UntranslatedL10n.screenWitlyKnowsRulesYou
        case (.about, .chat) where chat?.isGroup == true: UntranslatedL10n.screenWitlyKnowsAboutGroup
        case (.rules, .chat) where chat?.isGroup == true: UntranslatedL10n.screenWitlyKnowsRulesGroup
        case (.about, .chat): UntranslatedL10n.screenWitlyKnowsAboutPerson(name)
        case (.rules, .chat): UntranslatedL10n.screenWitlyKnowsRulesPerson(name)
        }
    }
    
    /// Every line of a section.
    func allLines(in section: Section) -> [WitlyKnowsLine] {
        guard let card = state.value else { return [] }
        return section == .about ? card.about : card.rules
    }
    
    /// The lines to show now.
    func lines(in section: Section) -> [WitlyKnowsLine] {
        let lines = allLines(in: section)
        return expandedSections.contains(section) ? lines : Array(lines.prefix(Self.shortSectionCount))
    }
    
    func isNew(_ line: WitlyKnowsLine) -> Bool {
        guard let seenBefore, let lastSeen = line.lastSeen else { return false }
        return lastSeen > seenBefore
    }
    
    /// "Show all 23" or "Show fewer", when there are more lines than fit.
    func moreTitle(for section: Section) -> String? {
        let count = allLines(in: section).count
        guard count > Self.shortSectionCount else { return nil }
        return expandedSections.contains(section) ? UntranslatedL10n.screenWitlyKnowsShowFewer : UntranslatedL10n.screenWitlyKnowsShowAll(count)
    }
    
    func toggle(_ section: Section) {
        expandedSections.formSymmetricDifference([section])
    }
}

/// What Witly knows about the user, a person or a group.
struct WitlyKnowsCardScreen: View {
    @Bindable var model: WitlyKnowsCardModel
    let lock: WitlyKnowsLock
    let mediaProvider: MediaProviderProtocol?
    /// Reads the messages behind a line. Without it the lines don't say where they come from.
    var sources: WitlyAskSourceLoaderProtocol?
    let onOpen: (WitlyKnowsSubject) -> Void
    var onOpenMessage: (WitlyContextSource) -> Void = { _ in }
    var onClose: (() -> Void)?
    
    /// The line of Witly's that was tapped.
    @State private var openLineID: WitlyKnowsLine.ID?
    
    var body: some View {
        Form {
            header
            if let card = model.state.value {
                if card.isEmpty {
                    WitlyKnowsEmptyCardSection(model: model)
                } else {
                    describeButton
                    linesSection(.about)
                    linesSection(.rules)
                }
                if let people = model.people {
                    peopleSections(people)
                }
            } else {
                WitlyKnowsStatusSection(state: model.state) {
                    Task { await model.retry() }
                }
            }
        }
        .compoundList()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(model.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close, action: onClose)
                }
            }
        }
        .overlay(alignment: .bottom) { WitlyKnowsMessageBar(editor: model.editor) }
        .animation(.default, value: model.editor.message)
        .sheet(isPresented: $model.isDescribing) {
            WitlyKnowsDescribeScreen(model: model, lock: lock) { model.isDescribing = false }
        }
        .onDisappear { Task { await model.editor.finish() } }
        .witlyKnowsPrivacy(lock)
        .task(id: lock.isOpen) {
            guard lock.isOpen else { return }
            await model.load()
        }
    }
    
    // MARK: - Header
    
    private var header: some View {
        Section {
            HStack(spacing: 14) {
                if let chat = model.chat {
                    RoomAvatarImage(avatar: chat.avatar, avatarSize: .custom(64), mediaProvider: mediaProvider)
                        .accessibilityHidden(true)
                } else {
                    WitlyKnowsYouAvatar(size: 64)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.name)
                        .font(.compound.headingMDBold)
                        .foregroundStyle(.compound.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    if let chat = model.chat {
                        // Beside each other, unless the text is too large for that.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { details(of: chat) }
                            VStack(alignment: .leading, spacing: 4) { details(of: chat) }
                        }
                    } else {
                        detail(UntranslatedL10n.screenWitlyKnowsYourOwnCard)
                    }
                }
                Spacer(minLength: 0)
            }
            .listRowInsets(.init(top: 4, leading: 4, bottom: 4, trailing: 4))
            .listRowBackground(Color.clear)
        }
    }
    
    @ViewBuilder
    private func details(of chat: WitlyKnowsChat) -> some View {
        if let app = chat.platform.displayName {
            Text(app)
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .overlay { Capsule().strokeBorder(Color.compound.borderInteractiveSecondary) }
        }
        if chat.isGroup, chat.peopleCount > 1 {
            detail(UntranslatedL10n.screenWitlyKnowsPeopleCount(chat.peopleCount))
        }
    }
    
    private func detail(_ text: String) -> some View {
        Text(text)
            .font(.compound.bodyMD)
            .foregroundStyle(.compound.textSecondary)
    }
    
    // MARK: - Lines
    
    private var describeButton: some View {
        Section {
            Button { model.isDescribing = true } label: {
                Text(model.describeTitle)
                    .font(.compound.bodyLGSemibold)
                    .foregroundStyle(WitlyBrand.colorScheme.accentText)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(WitlyBrand.colorScheme.accentTint, in: Capsule())
            }
            .buttonStyle(.plain)
            .listRowInsets(.init())
            .listRowBackground(Color.clear)
        }
    }
    
    @ViewBuilder
    private func linesSection(_ section: WitlyKnowsCardModel.Section) -> some View {
        let lines = model.lines(in: section)
        let canEdit = model.editor.canEdit(section)
        if !lines.isEmpty || canEdit {
            Section {
                ForEach(lines) { line in
                    row(for: line, in: section)
                }
                if let title = model.moreTitle(for: section) {
                    WitlyKnowsMoreRow(title: title) {
                        withAnimation { model.toggle(section) }
                    }
                }
                if canEdit {
                    WitlyKnowsAddRow(section: section, editor: model.editor, lock: lock)
                }
            } header: {
                Text(model.title(of: section))
                    .compoundListSectionHeader()
            } footer: {
                switch (section, model.subject) {
                case (.rules, .you):
                    WitlyKnowsFooter(text: UntranslatedL10n.screenWitlyKnowsRulesYouFooter)
                case (.about, .chat) where model.chat?.isGroup == false:
                    WitlyKnowsFooter(text: UntranslatedL10n.screenWitlyKnowsStyleFooter)
                default:
                    EmptyView()
                }
            }
        }
    }
    
    @ViewBuilder
    private func row(for line: WitlyKnowsLine, in section: WitlyKnowsCardModel.Section) -> some View {
        if line.origin == .own {
            WitlyKnowsOwnLineRow(line: line, section: section, editor: model.editor, lock: lock)
        } else {
            WitlyKnowsFoundLineRow(line: line, isOpen: openLineID == line.id, isNew: model.isNew(line), loader: sources,
                                   onTap: { withAnimation { openLineID = openLineID == line.id ? nil : line.id } },
                                   onOpenMessage: onOpenMessage)
        }
    }
    
    // MARK: - People
    
    @ViewBuilder
    private func peopleSections(_ people: WitlyKnowsPeople) -> some View {
        if !people.talkMost.isEmpty {
            Section {
                entryRows(people.talkMost)
            } header: {
                Text(UntranslatedL10n.screenWitlyKnowsTalkMost)
                    .compoundListSectionHeader()
            }
        }
        if !people.alsoHere.isEmpty || !people.others.isEmpty {
            Section {
                entryRows(people.alsoHere)
                if !people.others.isEmpty {
                    ListRow(kind: .custom {
                        Text(people.others.formatted(.list(type: .and, width: .narrow)))
                            .font(.compound.bodyLG)
                            .foregroundStyle(.compound.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(ListRowPadding.insets)
                    })
                }
            } header: {
                Text(UntranslatedL10n.screenWitlyKnowsAlsoHere)
                    .compoundListSectionHeader()
            }
        }
    }
    
    private func entryRows(_ entries: [WitlyKnowsEntry]) -> some View {
        ForEach(entries) { entry in
            WitlyKnowsEntryRow(entry: entry, mediaProvider: mediaProvider) {
                onOpen(.chat(roomID: entry.id))
            }
        }
    }
}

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
    
    static let shortSectionCount = 5
    
    @ObservationIgnored private let loader: WitlyKnowsLoader
    @ObservationIgnored private let seen: WitlyKnowsSeen?
    /// How far the user had seen the card when it opened. The marks stay while they look at it.
    private var seenBefore: Date?
    
    var name: String {
        chat?.name ?? L10n.commonYou
    }
    
    /// Without `seen` nothing is marked as new.
    init(subject: WitlyKnowsSubject, loader: WitlyKnowsLoader, seen: WitlyKnowsSeen? = nil) {
        self.subject = subject
        self.loader = loader
        self.seen = seen
        chat = switch subject {
        case .you: nil
        // Without a summary it isn't in the inbox, so there is no better name for it.
        case .chat(let roomID): loader.chat(roomID: roomID) ?? .init(id: roomID, name: "", avatar: .room(id: roomID, name: nil, avatarURL: nil))
        }
    }
    
    func load() async {
        if let seen, seenBefore == nil {
            seenBefore = await seen.date(for: subject) ?? .distantPast
        }
        state = await state.updated { try await loader.card(for: subject) }
        if let seen, let card = state.value {
            // Not part of this task, which ends when the user leaves the card.
            Task { await seen.save(card.about.compactMap(\.lastSeen).max(), for: subject) }
        }
        if let chat, chat.isGroup, state.value != nil {
            people = await (try? loader.people(in: chat.id)) ?? people
        }
    }
    
    func retry() async {
        state = .loading
        await load()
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
    let model: WitlyKnowsCardModel
    let lock: WitlyKnowsLock
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (WitlyKnowsSubject) -> Void
    var onClose: (() -> Void)?
    
    var body: some View {
        Form {
            header
            if let card = model.state.value {
                if card.isEmpty {
                    WitlyKnowsNotice(title: model.chat == nil ? UntranslatedL10n.screenWitlyKnowsEmptyTitle
                        : UntranslatedL10n.screenWitlyKnowsEmptyCard(model.name))
                }
                linesSection(.about)
                linesSection(.rules)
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
        .navigationTitle(model.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close, action: onClose)
                }
            }
        }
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
    
    @ViewBuilder
    private func linesSection(_ section: WitlyKnowsCardModel.Section) -> some View {
        let lines = model.lines(in: section)
        if !lines.isEmpty {
            Section {
                ForEach(lines) { line in
                    WitlyKnowsLineRow(line: line, isNew: model.isNew(line))
                }
                if let title = model.moreTitle(for: section) {
                    WitlyKnowsMoreRow(title: title) {
                        withAnimation { model.toggle(section) }
                    }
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

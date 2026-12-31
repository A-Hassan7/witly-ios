//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import Observation
import SwiftUI

@Observable
final class WitlyKnowsListModel {
    private(set) var state: WitlyKnowsState<WitlyKnowsOverview> = .loading
    /// While the chats that couldn't be checked are tried again.
    private(set) var isCheckingAgain = false
    var query = ""
    var showsAll = false
    
    /// How many show before "See all".
    private static let shortListCount = 4
    
    @ObservationIgnored private let loader: WitlyKnowsLoader
    
    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    var isSearching: Bool {
        !trimmedQuery.isEmpty
    }
    
    /// Those to show now: the ones whose name matches, or the first few.
    var entries: [WitlyKnowsEntry] {
        let all = shownEntries
        if isSearching {
            return all.filter { matches($0.chat) }
        }
        return showsAll ? all : Array(all.prefix(Self.shortListCount))
    }
    
    /// How many there are, while some are left out.
    var seeAllCount: Int? {
        let count = shownEntries.count
        guard !isSearching, !showsAll, count > Self.shortListCount else { return nil }
        return count
    }
    
    /// Whether chats may be missing from the list because they couldn't be checked.
    var isIncomplete: Bool {
        state.value?.isIncomplete == true
    }
    
    /// The chats Witly is switched off in, those of them that are in the inbox.
    var offChats: [WitlyKnowsChat] {
        loader.chatsOff.roomIDs.compactMap(loader.chat).filter { !isSearching || matches($0) }
    }
    
    private var shownEntries: [WitlyKnowsEntry] {
        (state.value?.entries ?? []).filter { !loader.chatsOff.isOff($0.id) }
    }
    
    private func matches(_ chat: WitlyKnowsChat) -> Bool {
        chat.name.localizedStandardContains(trimmedQuery)
    }
    
    var changeCount: Int {
        loader.changeCount
    }
    
    init(loader: WitlyKnowsLoader) {
        self.loader = loader
    }
    
    func load() async {
        // Chats that keep failing can take a while to do so.
        if state.value != nil, let overview = try? await loader.overviewWithoutFailed() {
            state = .loaded(overview)
        }
        state = await state.updated { try await loader.overview() }
    }
    
    func retry() async {
        state = .loading
        await load()
    }
    
    /// Tries the chats that couldn't be checked. What is on the screen stays.
    func checkAgain() async {
        guard !isCheckingAgain else { return }
        isCheckingAgain = true
        defer { isCheckingAgain = false }
        await load()
    }
}

/// Everyone Witly knows something about.
struct WitlyKnowsListScreen: View {
    @Bindable var model: WitlyKnowsListModel
    let lock: WitlyKnowsLock
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (WitlyKnowsSubject) -> Void
    var onDescribe: () -> Void = { }
    var onClose: (() -> Void)?
    
    @Environment(\.witlyShowsNewKnows) private var isNewLook
    
    var body: some View {
        Group {
            if isNewLook {
                WitlyKnowsListPage(model: model, mediaProvider: mediaProvider, onOpen: onOpen, onDescribe: onDescribe)
            } else {
                form
            }
        }
        .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.list)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(UntranslatedL10n.screenWitlyKnowsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close, action: onClose)
                }
            }
        }
        .witlyKnowsPrivacy(lock)
        // Also runs when coming back from a page, once something was saved there, and once the lock opens.
        .task(id: lock.isOpen ? model.changeCount : nil) {
            guard lock.isOpen else { return }
            await model.load()
        }
    }
    
    private var form: some View {
        Form {
            if let overview = model.state.value {
                if overview.isEmpty, model.offChats.isEmpty, !model.isSearching {
                    emptySections
                } else {
                    searchSection
                    if !model.isSearching {
                        youSection
                    }
                    peopleSection
                    incompleteSection
                    offSection
                }
            } else {
                WitlyKnowsStatusSection(state: model.state, hasAvatars: true) {
                    Task { await model.retry() }
                }
            }
        }
        .compoundList()
    }
    
    private var emptySections: some View {
        Section {
            ListRow(kind: .custom {
                VStack(spacing: 12) {
                    WitlyKnowsYouAvatar(size: 64)
                    Text(UntranslatedL10n.screenWitlyKnowsEmptyTitle)
                        .font(.compound.bodyLGSemibold)
                        .foregroundStyle(.compound.textPrimary)
                    Text(UntranslatedL10n.screenWitlyKnowsEmptyMessage)
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textSecondary)
                    WitlyPrimaryButton(title: UntranslatedL10n.screenWitlyKnowsDescribeYourself, action: onDescribe)
                        .padding(.top, 4)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, ListRowPadding.horizontal)
                .padding(.vertical, 24)
            })
        } footer: {
            WitlyKnowsFooter(text: UntranslatedL10n.screenWitlyKnowsEmptyPeople)
        }
    }
    
    private var searchSection: some View {
        Section {
            ListRow(kind: .custom {
                HStack(spacing: 8) {
                    CompoundIcon(\.search, size: .small, relativeTo: .compound.bodyLG)
                        .foregroundStyle(.compound.iconTertiary)
                        .accessibilityHidden(true)
                    TextField(L10n.actionSearch, text: $model.query)
                        .font(.compound.bodyLG)
                        .foregroundStyle(.compound.textPrimary)
                        .autocorrectionDisabled()
                }
                .padding(ListRowPadding.textFieldInsets)
            })
        }
    }
    
    private var youSection: some View {
        Section {
            WitlyKnowsSubjectRow(title: L10n.commonYou, subtitle: UntranslatedL10n.screenWitlyKnowsYourOwnPage,
                                 action: { onOpen(.you) },
                                 avatar: { WitlyKnowsYouAvatar() })
        }
    }
    
    @ViewBuilder
    private var offSection: some View {
        let chats = model.offChats
        if !chats.isEmpty {
            Section {
                ForEach(chats) { chat in
                    WitlyKnowsSubjectRow(title: chat.name, subtitle: UntranslatedL10n.screenWitlyOffListRow,
                                         action: { onOpen(.chat(roomID: chat.id)) },
                                         avatar: {
                                             RoomAvatarImage(avatar: chat.avatar, avatarSize: .custom(40), mediaProvider: mediaProvider)
                                                 .accessibilityHidden(true)
                                         })
                                         .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.offListRow)
                }
            } header: {
                Text(UntranslatedL10n.screenWitlyOffListHeading)
                    .compoundListSectionHeader()
            }
        }
    }
    
    @ViewBuilder
    private var peopleSection: some View {
        let entries = model.entries
        if !entries.isEmpty {
            Section {
                ForEach(entries) { entry in
                    WitlyKnowsEntryRow(entry: entry, mediaProvider: mediaProvider) {
                        onOpen(.chat(roomID: entry.id))
                    }
                }
                if let count = model.seeAllCount {
                    WitlyKnowsMoreRow(title: UntranslatedL10n.screenWitlyKnowsSeeAll(count)) {
                        withAnimation { model.showsAll = true }
                    }
                }
            } header: {
                if !model.isSearching {
                    Text(UntranslatedL10n.screenWitlyKnowsPeopleAndGroups)
                        .compoundListSectionHeader()
                }
            }
        } else if model.offChats.isEmpty, model.isSearching || !model.isIncomplete {
            Section { } footer: {
                WitlyKnowsFooter(text: model.isSearching
                    ? UntranslatedL10n.screenWitlyKnowsNothingFound(model.query) : UntranslatedL10n.screenWitlyKnowsEmptyPeople)
            }
        }
    }
    
    @ViewBuilder
    private var incompleteSection: some View {
        if model.isIncomplete {
            Section {
                ListRow(label: .action(title: L10n.actionTryAgain, icon: \.restart),
                        details: model.isCheckingAgain ? .isWaiting(true) : nil,
                        kind: .button { Task { await model.checkAgain() } })
                    .disabled(model.isCheckingAgain)
                    .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.listTryAgain)
            } footer: {
                Text(UntranslatedL10n.screenRoomlistPlatformsPartial)
                    .compoundListSectionFooter()
            }
        }
    }
}

struct WitlyKnowsFooter: View {
    let text: String
    
    var body: some View {
        Text(text)
            .compoundListSectionFooter()
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}

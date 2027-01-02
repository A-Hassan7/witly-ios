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
    /// How often the user asked to try again. The screen loads each time, in the one task that ends with the lock.
    private(set) var tryCount = 0
    var query = ""
    var showsAll = false
    
    /// How many show before "See all".
    private static let shortListCount = 4
    
    @ObservationIgnored private let loader: WitlyKnowsLoader
    /// Goes up with every load. Only the newest one shows what it finds.
    @ObservationIgnored private var loadCount = 0
    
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
    
    /// What stands under the list while it isn't all there.
    enum Remainder: Equatable {
        case loading
        /// With whether chats can be missing. Those that failed are in the list, and say so themselves.
        case tryAgain(isMissingChats: Bool)
    }
    
    var remainder: Remainder? {
        guard let overview = state.value else { return nil }
        if overview.isLoading || hasOutdatedEntries, !isCheckingAgain {
            return .loading
        }
        return overview.isIncomplete || isCheckingAgain ? .tryAgain(isMissingChats: overview.isMissingChats) : nil
    }
    
    /// Whether to say that nobody was found, or that there is nobody yet.
    var saysNobody: Bool {
        guard entries.isEmpty, offChats.isEmpty, let overview = state.value else { return false }
        return !overview.isLoading && !overview.isMissingChats && !hasOutdatedEntries
    }
    
    /// The chats Witly is switched off in, those of them that are in the inbox.
    var offChats: [WitlyKnowsChat] {
        loader.chatsOff.roomIDs.compactMap(loader.chat).filter { !isSearching || matches($0) }
    }
    
    private var shownEntries: [WitlyKnowsEntry] {
        (state.value?.entries ?? []).filter { !loader.chatsOff.isOff($0.id) && isCurrent($0) }
    }
    
    /// Not when its line is from before a Forget. It goes at once, and what is left comes with the load that follows.
    private func isCurrent(_ entry: WitlyKnowsEntry) -> Bool {
        entry.version.map { $0 == loader.version(of: entry.id) } ?? true
    }
    
    private var hasOutdatedEntries: Bool {
        state.value?.entries.contains { !loader.chatsOff.isOff($0.id) && !isCurrent($0) } == true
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
        loadCount += 1
        let load = loadCount
        // Each opening of the page has a model of its own.
        if load == 1 {
            loader.listOpened()
        }
        defer {
            if load == loadCount {
                isCheckingAgain = false
            }
        }
        do {
            let overview = try await loader.overview { part in
                if load == loadCount, !losesChats(part) {
                    state = .loaded(part)
                }
            }
            guard load == loadCount else { return }
            state = .loaded(overview)
        } catch {
            guard load == loadCount else { return }
            state = await state.updated { throw error }
            // Nothing more comes. When the screen went away or the lock closed, it loads again once it is back.
            if !Task.isCancelled, !(error is CancellationError), var overview = state.value, overview.isLoading || hasOutdatedEntries {
                overview.isLoading = false
                overview.isMissingChats = overview.isMissingChats || hasOutdatedEntries
                overview.entries = overview.entries.filter(isCurrent)
                state = .loaded(overview)
            }
        }
    }
    
    /// Whether chats on the screen would go away until their answers are in, as after the lock has closed.
    private func losesChats(_ part: WitlyKnowsOverview) -> Bool {
        guard part.isMissingChats, let shown = state.value else { return false }
        return !Set(part.entries.map(\.id)).isSuperset(of: shown.entries.filter(isCurrent).map(\.id))
    }
    
    func retry() {
        state = .loading
        tryCount += 1
    }
    
    /// Tries the chats that couldn't be checked. What is on the screen stays.
    func checkAgain() {
        isCheckingAgain = true
        tryCount += 1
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
        .witlyKnowsPrivacy(lock, title: UntranslatedL10n.screenWitlyKnowsTitle, isFirstPage: onClose != nil)
        .witlyMakesRoomForConnectionNotice(on: isNewLook ? WitlyKnowsSurface.paper.page : .compound.bgSubtleSecondaryLevel0,
                                           space: isNewLook ? 12 : 0, isPaused: lock.isCovered)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close, action: onClose)
                }
            }
        }
        // Also runs when coming back from a page, once something was saved there, and once the lock opens.
        // A new one ends the one before, and so do leaving and the lock.
        .task(id: lock.isOpen ? [model.changeCount, model.tryCount] : nil) {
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
                    remainderSection
                    offSection
                }
            } else {
                WitlyKnowsStatusSection(state: model.state, hasAvatars: true) {
                    model.retry()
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
        } else if model.saysNobody {
            Section { } footer: {
                WitlyKnowsFooter(text: model.isSearching
                    ? UntranslatedL10n.screenWitlyKnowsNothingFound(model.query) : UntranslatedL10n.screenWitlyKnowsEmptyPeople)
            }
        }
    }
    
    @ViewBuilder
    private var remainderSection: some View {
        switch model.remainder {
        case .loading:
            Section {
                ListRow(kind: .custom {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(ListRowPadding.insets)
                        .accessibilityLabel(L10n.commonLoading)
                })
            }
        case .tryAgain(let isMissingChats):
            Section {
                ListRow(label: .action(title: L10n.actionTryAgain, icon: \.restart),
                        details: model.isCheckingAgain ? .isWaiting(true) : nil,
                        kind: .button { model.checkAgain() })
                    .disabled(model.isCheckingAgain)
                    .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.listTryAgain)
            } footer: {
                if isMissingChats {
                    Text(UntranslatedL10n.screenRoomlistPlatformsPartial)
                        .compoundListSectionFooter()
                }
            }
        case nil:
            EmptyView()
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

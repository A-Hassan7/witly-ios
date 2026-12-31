//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// "Your creations": everything of the last 7 days, or what was made for the chat it is opened from.
struct WitlyYourCreationsScreen: View {
    let assistant: WitlyAssistant
    let roomID: String?
    let isFromAskWitly: Bool
    let onClose: () -> Void
    
    @State private var openedID: WitlyCreation.ID?
    @State private var draft: WitlyCreationDraft?
    
    private var store: WitlyCreationStore {
        assistant.creations
    }
    
    init(assistant: WitlyAssistant, roomID: String?, isFromAskWitly: Bool = false, openedID: WitlyCreation.ID?, onClose: @escaping () -> Void) {
        self.assistant = assistant
        self.roomID = roomID
        self.isFromAskWitly = isFromAskWitly
        self.onClose = onClose
        _openedID = State(initialValue: openedID)
    }
    
    var body: some View {
        ElementNavigationStack {
            page
                .background(WitlyTokens.paper)
                .navigationTitle(UntranslatedL10n.screenWitlyCreationsTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        ToolbarButton(role: .close, action: onClose)
                    }
                }
                .navigationDestination(item: $openedID) { id in
                    WitlyCreationPage(id: id, assistant: assistant, place: .init(roomID: roomID), onClose: { close(id) },
                                      onCreations: { openedID = nil }, onOpenTool: { draft = $0 })
                        // Another one is a new page, with nothing saved yet.
                        .id(id)
                }
        }
        .task { await assistant.refresh() }
        .sheet(item: $draft) { draft in
            WitlyCreateScreen(assistant: assistant, isInChat: roomID != nil && !isFromAskWitly, onMade: { openedID = $0.id }, draft: draft)
        }
        .presentationDragIndicator(.visible)
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private var page: some View {
        let creations = store.creations(madeFor: roomID)
        let making = creations.filter(\.isInProgress)
        let shelves = WitlyCreationShelf.shelves(of: creations)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if roomID != nil {
                    Text(UntranslatedL10n.screenWitlyCreationsForThisChat)
                        .font(WitlyTokens.Fonts.preview)
                        .foregroundStyle(WitlyTokens.muted)
                }
                // What was loaded before stays, also when loading again fails.
                if !making.isEmpty || !shelves.isEmpty {
                    if !making.isEmpty {
                        makingRows(making)
                    }
                    ForEach(shelves) { shelf($0) }
                    Text(UntranslatedL10n.screenWitlyCreationsMessage)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    if store.canStartNew {
                        WitlyTextButton(title: UntranslatedL10n.screenWitlyCreationsMakeAnother, action: makeOne)
                    }
                } else {
                    nothing
                }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.vertical, 12)
            .witlySteadyButtons()
        }
    }
    
    @ViewBuilder
    private var nothing: some View {
        switch store.loadState {
        case .loading:
            ProgressView()
                .accessibilityLabel(L10n.commonLoading)
                .frame(maxWidth: .infinity)
                .padding(.top, 48)
        case .failed:
            WitlyNoticeCard(title: UntranslatedL10n.screenWitlyCreationsFailedTitle.withCurlyApostrophes, actionTitle: L10n.actionTryAgain) {
                Task { await store.refresh() }
            }
        case .loaded:
            WitlyCreationMessage(mascot: .rest, isAnimated: true, title: UntranslatedL10n.screenWitlyCreationsNoneTitle,
                                 message: UntranslatedL10n.screenWitlyCreationsNoneMessage) {
                if store.canStartNew {
                    WitlyMainButton(title: UntranslatedL10n.screenWitlyCreationsEmptyAction, action: makeOne)
                }
            }
            .padding(.top, 48)
        }
    }
    
    private func makingRows(_ creations: [WitlyCreation]) -> some View {
        VStack(spacing: 0) {
            ForEach(creations) { creation in
                WitlySteadyButton { openedID = creation.id } label: {
                    HStack(spacing: 12) {
                        WitlyMascotView(.think, size: 28, isAnimated: creation == creations.first)
                        Text(UntranslatedL10n.screenWitlyCreationsStillMaking(store.name(of: creation.kind).lowercased()))
                            .font(WitlyTokens.Fonts.body)
                            .foregroundStyle(WitlyTokens.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right")
                            .font(WitlyTokens.Fonts.note)
                            .foregroundStyle(WitlyTokens.muted)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, WitlyTokens.Space.insideRowVertical)
                    .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
                    .frame(minHeight: WitlyTokens.rowHeight)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) {
                    if creation != creations.first {
                        WitlyTokens.edge
                            .frame(height: 1)
                            // Where the text starts, after the mascot.
                            .padding(.leading, WitlyTokens.Space.insideRowHorizontal + 28 + 12)
                            .padding(.trailing, WitlyTokens.Space.insideRowHorizontal)
                    }
                }
            }
        }
        .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
    }
    
    private func shelf(_ shelf: WitlyCreationShelf) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(shelf.id.title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.muted)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(shelf.creations) { creation in
                    WitlySteadyButton { openedID = creation.id } label: {
                        WitlyCreationThumbnail(creation: creation, store: store, cornerRadius: 15)
                            .aspectRatio(1, contentMode: .fit)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel([store.name(of: creation.kind), creation.prompt].compactMap(\.self).joined(separator: ", "))
                }
            }
        }
    }
    
    /// Not another one that was opened while this one was being deleted.
    private func close(_ id: WitlyCreation.ID) {
        if openedID == id {
            openedID = nil
        }
    }
    
    private func makeOne() {
        draft = .init(scope: roomID.map { .room(id: $0) } ?? .inbox)
    }
}

private extension WitlyCreationShelf.Place {
    var title: String {
        switch self {
        case .justMade: UntranslatedL10n.screenWitlyCreationsJustMade
        case .goesToday: UntranslatedL10n.screenWitlyCreationsGoesToday
        case .goesTomorrow: UntranslatedL10n.screenWitlyCreationsGoesTomorrow
        case .thisWeek: UntranslatedL10n.screenWitlyCreationsThisWeek
        }
    }
}

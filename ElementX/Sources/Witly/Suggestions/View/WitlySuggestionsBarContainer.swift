//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Binds a live `WitlyRoomSuggestionsViewModel` to the presentational `WitlySuggestionsBarView`.
/// Kept as its own tiny type so `RoomScreen.swift`'s seam is a single, trivial line (see `PATCHES.md`).
///
/// Also owns the Witly bottom sheet's presentation (`viewModel.isPanelPresented`, toggled by the ✨
/// button) — a plain SwiftUI `.sheet`, so opening the deeper panel needed no `RoomFlowCoordinator`/
/// state-machine changes, only this existing Witly-owned container.
struct WitlySuggestionsBarContainer: View {
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    
    var body: some View {
        // Not a `Group`, which would give each of the two views sheets of its own.
        VStack(spacing: 0) {
            if let ideaCard = viewModel.ideaCard {
                WitlyIdeaCardArea(viewModel: viewModel, card: ideaCard)
                WitlyPopularCardArea(viewModel: viewModel, card: ideaCard)
                WitlyMascotCard(viewModel: viewModel, card: ideaCard)
            } else if viewModel.isOff {
                WitlyOffNote()
            } else {
                bar
            }
        }
        .onChange(of: viewModel.isOff) {
            if viewModel.isOff {
                viewModel.turnedOff()
            }
        }
        .sheet(isPresented: $viewModel.isPanelPresented) {
            WitlyPanelView(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.isMascotMenuPresented, onDismiss: viewModel.mascotMenuClosed) {
            WitlyMascotMenu(hasIdea: viewModel.mascotMenuIdea != nil, hasPopular: viewModel.assistant.popular.isAvailable,
                            hasNoCredits: viewModel.assistant.credits.isUsedUp, onChoose: viewModel.choose)
        }
        .sheet(isPresented: $viewModel.isMakePresented) {
            WitlyCreateScreen(assistant: viewModel.assistant, recipientName: viewModel.room.name, ideas: viewModel.ideasToMake,
                              onIdeaOver: { viewModel.removeIdea($0) }, onMade: { _ in },
                              draft: .init(scope: .room(id: viewModel.roomID)))
        }
        .sheet(isPresented: $viewModel.isPopularPresented) {
            WitlyPopularSheet(assistant: viewModel.assistant, roomID: viewModel.roomID,
                              search: .init(popular: viewModel.assistant.popular, kind: viewModel.popularPage.kind), isTyping: viewModel.popularPage.isTyping,
                              reply: viewModel.popularReply, onRemoveReply: viewModel.removePopularReply)
        }
        .sheet(item: $viewModel.draftToMake) { draft in
            WitlyMakeSheet(assistant: viewModel.assistant, draft: draft, chosenIdea: viewModel.ideaToFillIn(for: draft.kind),
                           lateIdea: viewModel.lateIdeaToFillIn(for: draft.kind), isLooking: viewModel.isLookingForMakeSheet,
                           ideas: viewModel.ideasToMake,
                           onIdeaOver: { viewModel.removeIdea($0) }) { _ in viewModel.ideaCard?.show(.makeAndSuggestions) }
        }
        .sheet(item: $viewModel.photoToMakeFrom) { photo in
            if photo.quote != nil {
                WitlyMakeFromMessageSheet(assistant: viewModel.assistant, roomID: viewModel.roomID, message: photo, ideas: viewModel.ideasToMake,
                                          onIdeaOver: { viewModel.removeIdea($0) })
            } else {
                WitlyMakeSomethingScreen(assistant: viewModel.assistant, roomID: viewModel.roomID,
                                         recipientName: viewModel.room.name, loadPhoto: photo.load)
            }
        }
    }
    
    private var bar: some View {
        WitlySuggestionsBarView(state: viewModel.state,
                                creditsResetDate: viewModel.assistant.credits.resetDateText,
                                hasReplacedDraft: viewModel.replacedDraft != nil,
                                onTapSuggestion: viewModel.insertSuggestion,
                                onRegenerate: viewModel.regenerate,
                                onUndo: viewModel.undoInsertion,
                                onOpenCredits: viewModel.openCredits,
                                onOpenWitly: viewModel.openWitly)
    }
}

/// The way back to an answer, while the chat shows a message that the answer is based on.
struct WitlyBackToAnswerContainer: View {
    let viewModel: WitlyRoomSuggestionsViewModel
    
    var body: some View {
        if viewModel.assistant.openedSource?.roomID == viewModel.roomID {
            WitlyBackToAnswerButton { viewModel.backToAnswer() }
                .padding(.top, 10)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

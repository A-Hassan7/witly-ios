//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Shows in a chat what was made for it, above the message field: being made, ready or not made, until the user sends it or
/// puts it away. It owns the sheets that open from there.
struct WitlyDeliveryContainer: View {
    private enum Sheet: Identifiable {
        case creation(WitlyCreation.ID)
        case make(WitlyCreationDraft, from: WitlyCreation.ID)
        
        var id: String {
            switch self {
            case .creation(let id): id
            case .make(let draft, _): draft.id.uuidString
            }
        }
    }
    
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    
    @State private var handler: WitlyCreationHandler
    @State private var sheet: Sheet?
    
    private var assistant: WitlyAssistant {
        viewModel.assistant
    }
    
    private var store: WitlyCreationStore {
        assistant.creations
    }
    
    private var place: WitlyAssistant.Destination {
        .init(roomID: viewModel.roomID, name: viewModel.room.name)
    }
    
    init(viewModel: WitlyRoomSuggestionsViewModel) {
        self.viewModel = viewModel
        _handler = State(initialValue: .init(assistant: viewModel.assistant))
    }
    
    var body: some View {
        // Always there, so that a sheet stays when its card goes.
        VStack(spacing: 4) {
            if let creation = store.delivery(in: viewModel.roomID) {
                VStack(spacing: 4) {
                    WitlyCreationCard(creation: creation, store: store, isBusy: handler.isBusy(with: creation), isAnimated: sheet == nil,
                                      onOpen: { sheet = .creation(creation.id) },
                                      onSend: { handler.send(creation, to: viewModel.roomID) },
                                      onCancel: { handler.cancel(creation) },
                                      onPutAway: { store.memory.putAway(creation.id) })
                    WitlyCreationNote(creation: creation, handler: handler) { assistant.actions.send(.showCreation(creation.id)) }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 10)
                .witlyIdeasEdge()
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .creation(let id):
                WitlyFinishedSheet(id: id, assistant: assistant, place: place) { draft in
                    // Not if it was closed while the photos were loading.
                    if self.sheet?.id == id {
                        self.sheet = .make(draft, from: id)
                    }
                }
            case .make(let draft, let id):
                WitlyCreateScreen(assistant: assistant, recipientName: place.name, isInChat: true, onMade: { _ in
                    // The new one takes the place of one that wasn't made.
                    if store.creation(id: id)?.problem != nil {
                        store.memory.putAway(id)
                    }
                }, draft: draft)
            }
        }
        .onChange(of: sheet == nil) { _, isGone in viewModel.isCreationPresented = !isGone }
        .onReceive(assistant.actions) { _ in sheet = nil }
        .onReceive(store.readyPublisher) { creation in
            guard store.delivery(in: viewModel.roomID)?.id == creation.id else { return }
            AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyCreationsCardReady(store.name(of: creation.kind))).post()
        }
        .onChange(of: store.delivery(in: viewModel.roomID)) { old, new in
            guard let new, let problem = new.problem, old?.id == new.id, old?.isInProgress == true else { return }
            AccessibilityNotification.Announcement(problem.newTexts.title).post()
        }
        .onAppear {
            assistant.chatsWithDelivery.insert(viewModel.roomID)
            handler.isShown = true
        }
        .onDisappear {
            assistant.chatsWithDelivery.remove(viewModel.roomID)
            handler.isShown = false
        }
        .task {
            if !store.hasLoaded {
                await store.refresh()
            }
        }
    }
}

/// A finished creation, opened from its card in the chat: send it, change it, or say how it was.
struct WitlyFinishedSheet: View {
    let id: WitlyCreation.ID
    let assistant: WitlyAssistant
    /// The chat it was opened in.
    let place: WitlyAssistant.Destination
    let onOpenTool: (WitlyCreationDraft) -> Void
    
    /// So that the main button is in view without scrolling, at the usual text size.
    private static let pictureHeight: CGFloat = 270
    
    @State private var handler: WitlyCreationHandler
    @State private var height: CGFloat = 560
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    init(id: WitlyCreation.ID, assistant: WitlyAssistant, place: WitlyAssistant.Destination, onOpenTool: @escaping (WitlyCreationDraft) -> Void) {
        self.id = id
        self.assistant = assistant
        self.place = place
        self.onOpenTool = onOpenTool
        _handler = State(initialValue: .init(assistant: assistant))
    }
    
    var body: some View {
        ScrollView {
            content
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.top, 26 - WitlyGrabberStrip.height)
                .padding(.bottom, 6)
                .trial("buttons") { $0.witlySteadyButtons() }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + WitlyGrabberStrip.height }
        }
        .trial("bounce") { $0.scrollBounceBehavior(.basedOnSize) }
        .trialLog()
        .trial("strip") { $0.witlyScrollsBelowGrabber() }
        .background(WitlyTokens.paper)
        .trial("height") { $0.witlySheetHeight(height) }
        .trialOnly("scrolls") { $0.presentationContentInteraction(.scrolls) }
        .presentationDragIndicator(.visible)
        .trial("corner") { $0.presentationCornerRadius(WitlyTokens.Radius.sheet) }
        .trial("background") { $0.presentationBackground(WitlyTokens.paper) }
        .onAppear { handler.isShown = true }
        .onDisappear { handler.isShown = false }
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private var content: some View {
        if let creation = assistant.creations.creation(id: id) {
            let destination = assistant.destination(of: creation, shownIn: place)
            if let problem = creation.problem {
                WitlyCreationFailedView(problem: problem, hasPhotos: creation.photoIDs?.isEmpty == false,
                                        onEdit: assistant.creations.canStartNew ? { prompt in
                                            handler.edit(creation, prompt: prompt, in: destination.scope, open: onOpenTool)
                                        } : nil)
                    .disabled(handler.isBusy)
            } else {
                finished(creation, destination: destination)
            }
        } else {
            WitlyCreationFailedView(problem: .expired)
        }
    }
    
    private func finished(_ creation: WitlyCreation, destination: WitlyAssistant.Destination) -> some View {
        let goal = handler.goal(of: creation, insteadOf: destination)
        return VStack(spacing: 0) {
            Text(assistant.creations.name(of: creation.kind))
                .font(WitlyTokens.Fonts.dialogTitle)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            WitlyPictureLayout(maxHeight: Self.pictureHeight) {
                WitlyCreationMediaView(creation: creation, store: assistant.creations, cornerRadius: 15, showsMark: false)
            }
            .padding(.top, 12)
            WitlyCreationPriceView(creation: creation, assistant: assistant)
                .padding(.top, 10)
            WitlyCreationRatingView(creation: creation, store: assistant.creations)
                .padding(.top, 8)
            if let result = creation.result {
                WitlyCreationFoot(expiresAt: result.expiresAt)
                    .padding(.top, 10)
            }
            WitlyMainButton(title: goal.sendTitle, isBusy: handler.isBusy(with: creation)) { handler.send(creation, to: goal) }
                .accessibilityIdentifier("witly-creation-send")
                .padding(.top, 14)
            WitlyCreationNote(creation: creation, handler: handler) { assistant.actions.send(.showCreation(id)) }
                .padding(.top, 6)
            if goal.offersAnotherChat {
                WitlyTextButton(title: UntranslatedL10n.screenWitlyCreateSendToAnotherChat) { handler.choosingID = creation.id }
            }
            // Below each other when large text needs the room.
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            layout { quietButtons(creation, destination: destination) }
        }
        .disabled(handler.isBusy(with: creation))
        .witlyChoosesChat(for: handler, assistant: assistant)
    }
    
    @ViewBuilder
    private func quietButtons(_ creation: WitlyCreation, destination: WitlyAssistant.Destination) -> some View {
        let isSaved = handler.savedID == creation.id
        WitlyTextButton(title: isSaved ? UntranslatedL10n.screenWitlyCreateSaved : L10n.actionSave) { handler.save(creation) }
            .disabled(isSaved)
        if assistant.creations.canMake(creation.kind) {
            WitlyTextButton(title: UntranslatedL10n.screenWitlyCreateChange) {
                handler.change(creation, in: destination.scope, open: onOpenTool)
            }
        }
    }
}

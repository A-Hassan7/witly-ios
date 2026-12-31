//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The place of the pill under the title of Chats, a chat, You and Ask Witly, with the space around it. Nothing while there is
/// nothing to say. It owns the sheets that open from there.
struct WitlyMakingPillContainer: View {
    private enum Sheet: Identifiable {
        case creation(WitlyCreation.ID)
        /// The page of one that is being made, which becomes the finished one by itself.
        case making(WitlyCreation.ID)
        /// Everything that was made for this chat.
        case all
        /// Everything, for whatever chat, as the pill counts it.
        case everything
        case make(WitlyCreationDraft)
        /// "Try again", filled in.
        case again(WitlyMakeForm, from: WitlyCreation.ID)
        
        var id: String {
            switch self {
            case .creation(let id): id
            case .making(let id): "making-\(id)"
            case .all: "all"
            case .everything: "everything"
            case .make(let draft): draft.id.uuidString
            case .again(_, let id): "again-\(id)"
            }
        }
    }
    
    /// An iPhone SE, or one on its side.
    private static var isShort: Bool {
        UIScreen.main.bounds.height <= 620
    }
    
    static var height: CGFloat {
        WitlyMakingPill.height + 2 * paddingVertical
    }
    
    /// Between the pill and what stands below it.
    private static let gap: CGFloat = 6
    
    private static var paddingVertical: CGFloat {
        isShort ? 3 : 6
    }
    
    let assistant: WitlyAssistant
    /// The chat it stands in. What was made for this one opens right here, where it can be sent.
    var chat: WitlyAssistant.Destination?
    /// Whether it may take the room it needs. Nil if it always can. The list of Chats gives and takes it when nothing moves under a finger.
    var hasRoom: Bool?
    /// One of its sheets came or went.
    var onPresented: (Bool) -> Void = { _ in }
    
    @State private var sheet: Sheet?
    @State private var isOnScreen = false
    @State private var isPreparing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    private var store: WitlyCreationStore {
        assistant.creations
    }
    
    private var place: WitlyAssistant.Destination {
        chat ?? .init()
    }
    
    /// Only in its own chat, where its page was.
    private var notStopped: (notice: WitlyMakeForm.Notice, creation: WitlyCreation)? {
        guard let roomID = chat?.roomID, let notStopped = assistant.making.notStopped, store.roomID(of: notStopped.creation) == roomID else { return nil }
        return notStopped
    }
    
    var body: some View {
        let content = hasRoom == false ? nil : assistant.making.content
        let notStopped = notStopped
        // Always there, so that a sheet stays when the pill goes.
        VStack(spacing: 0) {
            if let content {
                WitlyMakingPill(content: content, status: assistant.making, store: store, onOpen: open, onOpenAll: { sheet = .everything },
                                onTryAgain: tryAgain)
                    .padding(.vertical, Self.paddingVertical)
                    .padding(.horizontal, 12)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(y: -6).combined(with: .opacity),
                                                                      removal: .offset(y: -18).combined(with: .opacity)))
            }
            if let notStopped {
                WitlyMakeNotice(notice: notStopped.notice, kind: notStopped.creation.kind, onCreations: {
                    assistant.making.forgetNotStopped()
                    sheet = .all
                }, fill: WitlyTokens.input)
                    .shadow(color: .black.opacity(0.13), radius: 2, y: 1)
                    .padding(.top, Self.gap - Self.paddingVertical)
                    .padding(.bottom, Self.gap)
                    .padding(.horizontal, 12)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("witly-not-stopped")
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: hasRoom == true ? Self.height : nil)
        .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.18), value: content == nil)
        .animation(.easeOut(duration: reduceMotion ? 0.12 : 0.18), value: notStopped?.notice)
        .sheet(item: $sheet) { page(of: $0) }
        .onChange(of: sheet == nil) { _, isGone in onPresented(!isGone) }
        .onReceive(assistant.actions) { _ in sheet = nil }
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .task {
            if !store.hasLoaded {
                await store.refresh()
            }
        }
    }
    
    // MARK: - Private
    
    private func open(_ creation: WitlyCreation) {
        guard let roomID = chat?.roomID, store.roomID(of: creation) == roomID else {
            assistant.actions.send(.showCreation(creation.id))
            return
        }
        sheet = creation.isInProgress ? .making(creation.id) : .creation(creation.id)
    }
    
    private func tryAgain(_ creation: WitlyCreation) {
        guard !isPreparing else { return }
        isPreparing = true
        Task {
            // Its photos may have to be loaded first.
            let form = await assistant.making.formToTryAgain(creation, credits: assistant.credits)
            isPreparing = false
            // Not over another page.
            guard isOnScreen, sheet == nil else { return }
            if let form {
                sheet = .again(form, from: creation.id)
            } else {
                open(creation)
            }
        }
    }
    
    @ViewBuilder
    private func page(of sheet: Sheet) -> some View {
        switch sheet {
        case .creation(let id):
            WitlyFinishedSheet(id: id, assistant: assistant, place: place) { draft in
                // Not if it was closed while the photos were loading.
                if self.sheet?.id == id {
                    self.sheet = .make(draft)
                }
            }
        case .making(let id):
            makingPage(id)
        case .all:
            WitlyYourCreationsScreen(assistant: assistant, roomID: chat?.roomID, openedID: nil) { self.sheet = nil }
        case .everything:
            WitlyYourCreationsScreen(assistant: assistant, roomID: nil, openedID: nil) { self.sheet = nil }
        case .make(let draft):
            WitlyCreateScreen(assistant: assistant, recipientName: place.name, isInChat: true, onMade: { _ in }, draft: draft)
        case .again(let form, let id):
            WitlyMakeSheet(assistant: assistant, form: form, isInChat: chat != nil) { _ in
                // The new one takes the place of the one that wasn't made.
                store.memory.putAway(id)
            }
        }
    }
    
    private func makingPage(_ id: WitlyCreation.ID) -> some View {
        ElementNavigationStack {
            WitlyCreationPage(id: id, assistant: assistant, place: place, onClose: {
                // Not another one that was opened while this one was being stopped or deleted.
                if case .making(id) = sheet {
                    sheet = nil
                }
            }, onCreations: { sheet = .all }, onOpenTool: { draft in
                // Not if it was closed while the photos were loading.
                if case .making(id) = sheet {
                    sheet = .make(draft)
                }
            }, onNotStopped: { notice, creation in
                // Back to where the pill is, which says it.
                guard case .making(id) = sheet, assistant.making.couldNotStop(notice, creation) else { return false }
                sheet = nil
                return true
            })
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    ToolbarButton(role: .close) { sheet = nil }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }
}

extension View {
    /// What stands at the top of a chat, over its messages: the way back to an answer of Ask Witly, and above that the pill, which has
    /// a place of its own.
    func witlyTopOfChat(_ viewModel: WitlyRoomSuggestionsViewModel) -> some View {
        overlay(alignment: .top) { WitlyBackToAnswerContainer(viewModel: viewModel) }
            .safeAreaInset(edge: .top, spacing: 0) {
                if WitlyRedesign.showsCreations {
                    WitlyMakingPillContainer(assistant: viewModel.assistant, chat: .init(roomID: viewModel.roomID, name: viewModel.room.name)) {
                        viewModel.isCreationPresented = $0
                    }
                    .background(alignment: .bottom) {
                        // Its drawings go on in the list below.
                        // High enough for the pill and the notice below it with the largest text.
                        WitlyChatWallpaper().frame(height: WitlyWallpaper.tileSize.height * 8)
                    }
                    .clipped()
                    .witlyRowAboveCard(.making, viewModel.ideaCard)
                }
            }
    }
}

/// A finished creation, opened from the pill in its own chat: send it, change it, or say how it was.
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
                .witlySteadyButtons()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 + WitlyGrabberStrip.height }
        }
        .scrollBounceBehavior(.basedOnSize)
        .witlyScrollsBelowGrabber()
        .background(WitlyTokens.paper)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.paper)
        .onAppear {
            handler.isShown = true
            assistant.making.pageOpened(id)
        }
        .onDisappear {
            handler.isShown = false
            assistant.making.pageClosed(id)
        }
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// "Your creation": one of "Your creations", with everything that can be done with it. Also while it is being made, and when
/// it wasn't.
struct WitlyCreationPage: View {
    let id: WitlyCreation.ID
    let assistant: WitlyAssistant
    /// The chat it was opened in.
    let place: WitlyAssistant.Destination
    let onClose: () -> Void
    /// Opens the list of all.
    let onCreations: () -> Void
    let onOpenTool: (WitlyCreationDraft) -> Void
    
    @State private var handler: WitlyCreationHandler
    @State private var height: CGFloat = 700
    @State private var asksToDelete = false
    @State private var asksToStop = false
    /// Stays while the question goes away, which has its name in it.
    @State private var creationToStop: WitlyCreation?
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Grows with the text, as the faces of Good and Not funny do.
    @ScaledMetric(relativeTo: .body) private var quickIconSize: CGFloat = 21
    
    private var store: WitlyCreationStore {
        assistant.creations
    }
    
    init(id: WitlyCreation.ID, assistant: WitlyAssistant, place: WitlyAssistant.Destination, onClose: @escaping () -> Void,
         onCreations: @escaping () -> Void, onOpenTool: @escaping (WitlyCreationDraft) -> Void) {
        self.id = id
        self.assistant = assistant
        self.place = place
        self.onClose = onClose
        self.onCreations = onCreations
        self.onOpenTool = onOpenTool
        _handler = State(initialValue: .init(assistant: assistant))
    }
    
    var body: some View {
        ScrollView {
            content
                .disabled(store.creation(id: id).map(handler.isBusy(with:)) ?? handler.isBusy)
                .witlyChoosesChat(for: handler, assistant: assistant)
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.vertical, 12)
                .witlySteadyButtons()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .background(WitlyTokens.paper)
        .navigationTitle(UntranslatedL10n.screenWitlyCreationsOneTitle)
        .navigationBarTitleDisplayMode(.inline)
        // Not on its button, which goes once the creation is ready. The question then goes too, as there is nothing left to stop.
        .alert(UntranslatedL10n.screenWitlyCreationsStopTitle(creationToStop.map { store.name(of: $0.kind).lowercased() } ?? ""),
               isPresented: $asksToStop, presenting: creationToStop) { creation in
            Button(L10n.actionStop, role: .destructive) { handler.cancel(creation, onStopped: onClose) }
            Button(UntranslatedL10n.screenWitlyCreationsStopKeep, role: .cancel) { }
                .keyboardShortcut(.defaultAction)
        } message: { _ in
            Text(UntranslatedL10n.screenWitlyCreationsStopMessage)
        }
        .onChange(of: store.creation(id: id)?.isInProgress) { _, isInProgress in
            if isInProgress != true {
                asksToStop = false
            }
        }
        .onAppear {
            handler.isShown = true
            assistant.making.pageOpened(id)
        }
        .onDisappear {
            handler.isShown = false
            assistant.making.pageClosed(id)
        }
        .task {
            if assistant.credits.remaining == nil {
                await assistant.credits.refresh()
            }
        }
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private var content: some View {
        if let creation = store.creation(id: id) {
            let destination = assistant.destination(of: creation, shownIn: place)
            if creation.isInProgress {
                making(creation)
            } else if let problem = creation.problem {
                WitlyCreationFailedView(problem: problem, hasPhotos: creation.photoIDs?.isEmpty == false,
                                        onEdit: store.canStartNew ? { prompt in
                                            handler.edit(creation, prompt: prompt, in: destination.scope, open: onOpenTool)
                                        } : nil)
                    .padding(.top, 48)
            } else {
                finished(creation, destination: destination)
            }
        } else if store.hasLoaded {
            WitlyCreationFailedView(problem: .expired)
                .padding(.top, 48)
        } else {
            ProgressView()
                .accessibilityLabel(L10n.commonLoading)
                .padding(.top, 48)
        }
    }
    
    private func making(_ creation: WitlyCreation) -> some View {
        let name = store.name(of: creation.kind).lowercased()
        let title = UntranslatedL10n.screenWitlyCreationsMakingTitle(name)
        let hint = creation.kind == .video ? UntranslatedL10n.screenWitlyCreationsMakingVideoHint : UntranslatedL10n.screenWitlyCreationsMakingPictureHint
        return WitlyCreationMessage(mascot: .think, isAnimated: true, title: title, message: hint) {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyCreationsTitle, action: onCreations)
            WitlyTextButton(title: UntranslatedL10n.screenWitlyCreationsStop) {
                creationToStop = creation
                asksToStop = true
            }
            .accessibilityIdentifier("witly-creation-stop")
            .padding(.top, 4)
            WitlyCreationNote(creation: creation, handler: handler, onCreations: onCreations)
        }
        .padding(.top, 48)
    }
    
    private func finished(_ creation: WitlyCreation, destination: WitlyAssistant.Destination) -> some View {
        let goal = handler.goal(of: creation, insteadOf: destination)
        return VStack(spacing: WitlyTokens.Space.betweenGroups) {
            WitlyPictureLayout(maxHeight: max(height * 0.47, 200)) {
                WitlyCreationMediaView(creation: creation, store: store, cornerRadius: WitlyTokens.Radius.quickButton, showsMark: false)
            }
            WitlyCreationPriceView(creation: creation, assistant: assistant)
            WitlyCreationRatingView(creation: creation, store: store)
            if let result = creation.result {
                WitlyCreationFoot(expiresAt: result.expiresAt)
            }
            quickButtons(creation, destination: destination, goal: goal)
            WitlyCreationNote(creation: creation, handler: handler, onCreations: onCreations)
            rows(creation, destination: destination, goal: goal)
        }
    }
    
    private func quickButtons(_ creation: WitlyCreation, destination: WitlyAssistant.Destination, goal: WitlyAssistant.Destination) -> some View {
        let isSaved = handler.savedID == creation.id
        let spacing = WitlyTokens.Space.betweenQuickButtons
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
        return layout {
            quickButton(goal.sendTitle, icon: "paperplane") { handler.send(creation, to: goal) }
                .accessibilityIdentifier("witly-creation-send")
            quickButton(isSaved ? UntranslatedL10n.screenWitlyCreateSaved : L10n.actionSave, icon: isSaved ? "checkmark" : "square.and.arrow.down") {
                handler.save(creation)
            }
            .disabled(isSaved)
            if store.canMake(creation.kind) {
                quickButton(UntranslatedL10n.screenWitlyCreateChange, icon: "pencil") {
                    handler.change(creation, in: destination.scope, open: onOpenTool)
                }
            }
        }
        // All as high as the highest, as a name can need two lines.
        .fixedSize(horizontal: false, vertical: true)
    }
    
    private func quickButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        WitlySteadyButton(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: quickIconSize))
                    .foregroundStyle(accent.text)
                    .frame(height: quickIconSize * 24 / 21)
                Text(title)
                    .font(WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            }
            .padding(8)
            // Below each other they each have their own height.
            .frame(maxWidth: .infinity, minHeight: 76, maxHeight: dynamicTypeSize.isAccessibilitySize ? nil : .infinity)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.quickButton))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
    
    private func rows(_ creation: WitlyCreation, destination: WitlyAssistant.Destination, goal: WitlyAssistant.Destination) -> some View {
        WitlyBoardGroup {
            if goal.offersAnotherChat {
                row(UntranslatedL10n.screenWitlyCreateSendToAnotherChat, icon: "arrowshape.turn.up.right") { handler.choosingID = creation.id }
            }
            if creation.kind.medium == .image, store.canMake(.video) {
                row(UntranslatedL10n.screenWitlyCreationsMakeVideo, note: UntranslatedL10n.screenWitlyCreationsMoreCredits, icon: "video") {
                    handler.makeVideo(of: creation, in: destination.scope, open: onOpenTool)
                }
            }
            row(L10n.actionDelete, icon: "trash", isDanger: true) { asksToDelete = true }
                .alert(UntranslatedL10n.screenWitlyCreationsDeleteTitle, isPresented: $asksToDelete) {
                    Button(L10n.actionDelete, role: .destructive) { handler.delete(creation, onDeleted: onClose) }
                    Button(L10n.actionCancel, role: .cancel) { }
                        .keyboardShortcut(.defaultAction)
                } message: {
                    Text(UntranslatedL10n.screenWitlyCreationsDeleteMessage)
                }
        }
    }
    
    private func row(_ title: String, note: String? = nil, icon: String, isDanger: Bool = false, action: @escaping () -> Void) -> some View {
        WitlySteadyButton(action: action) {
            WitlyBoardRowLayout {
                WitlyBoardRowText(title: title, note: note, isDanger: isDanger)
            } icon: {
                Image(systemName: icon)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(isDanger ? WitlyTokens.danger : WitlyTokens.ink)
                    .accessibilityHidden(true)
            } end: { }
        }
        .buttonStyle(.plain)
    }
}

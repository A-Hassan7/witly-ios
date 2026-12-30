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
    @State private var asksToCancel = false
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var iconWidth = WitlyBoardIconWidth()
    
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
                .disabled(handler.isBusy)
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.vertical, 12)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .background(WitlyTokens.paper)
        .navigationTitle(UntranslatedL10n.screenWitlyCreationsOneTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { handler.isShown = true }
        .onDisappear { handler.isShown = false }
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
        let title = UntranslatedL10n.screenWitlyCreationsMakingTitle(store.name(of: creation.kind).lowercased())
        let hint = creation.kind == .video ? UntranslatedL10n.screenWitlyCreationsMakingVideoHint : UntranslatedL10n.screenWitlyCreationsMakingPictureHint
        return WitlyCreationMessage(mascot: .think, isAnimated: true, title: title, message: hint) {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyCreationsTitle, action: onCreations)
            WitlyTextButton(title: UntranslatedL10n.screenWitlyCreationsCancel) { asksToCancel = true }
                .padding(.top, 4)
                .confirmationDialog(UntranslatedL10n.screenWitlyCreationsCancelTitle, isPresented: $asksToCancel, titleVisibility: .visible) {
                    Button(UntranslatedL10n.screenWitlyCreationsCancel, role: .destructive) { handler.cancel(creation, onStopped: onClose) }
                } message: {
                    Text(UntranslatedL10n.screenWitlyCreationsCancelMessage)
                }
            WitlyCreationNote(creation: creation, handler: handler, onCreations: onCreations)
        }
        .padding(.top, 48)
    }
    
    private func finished(_ creation: WitlyCreation, destination: WitlyAssistant.Destination) -> some View {
        VStack(spacing: WitlyTokens.Space.betweenGroups) {
            WitlyPictureLayout(maxHeight: max(height * 0.47, 200)) {
                WitlyCreationMediaView(creation: creation, store: store, cornerRadius: WitlyTokens.Radius.quickButton, showsMark: false)
            }
            WitlyCreationPriceView(creation: creation, assistant: assistant)
            WitlyCreationRatingView(creation: creation, store: store)
            if let result = creation.result {
                WitlyCreationFoot(expiresAt: result.expiresAt)
            }
            quickButtons(creation, destination: destination)
            WitlyCreationNote(creation: creation, handler: handler, onCreations: onCreations)
            rows(creation, destination: destination)
        }
    }
    
    private func quickButtons(_ creation: WitlyCreation, destination: WitlyAssistant.Destination) -> some View {
        let isSaved = handler.savedID == creation.id
        let spacing = WitlyTokens.Space.betweenQuickButtons
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
        return layout {
            quickButton(destination.sendTitle, icon: "paperplane") { handler.send(creation, to: destination.namedRoomID) }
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
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 21))
                    .foregroundStyle(accent.text)
                    .frame(height: 24)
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
    
    private func rows(_ creation: WitlyCreation, destination: WitlyAssistant.Destination) -> some View {
        WitlyBoardGroup(hasIcons: !dynamicTypeSize.isAccessibilitySize) {
            if destination.offersAnotherChat {
                row(UntranslatedL10n.screenWitlyCreateSendToAnotherChat, icon: "arrowshape.turn.up.right") { handler.send(creation, to: nil) }
            }
            if creation.kind.medium == .image, store.canMake(.video) {
                row(UntranslatedL10n.screenWitlyCreationsMakeVideo, note: UntranslatedL10n.screenWitlyCreationsMoreCredits, icon: "video") {
                    handler.makeVideo(of: creation, in: destination.scope, open: onOpenTool)
                }
            }
            row(L10n.actionDelete, icon: "trash", color: WitlyTokens.danger) { asksToDelete = true }
                // On the row, as the question points at the view it belongs to.
                .confirmationDialog(UntranslatedL10n.screenWitlyCreationsDeleteTitle, isPresented: $asksToDelete, titleVisibility: .visible) {
                    Button(L10n.actionDelete, role: .destructive) { handler.delete(creation, onDeleted: onClose) }
                } message: {
                    Text(UntranslatedL10n.screenWitlyCreationsDeleteMessage)
                }
        }
    }
    
    private func row(_ title: String, note: String? = nil, icon: String, color: Color = WitlyTokens.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // The icon goes above the text when large text needs the room.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: WitlyBoardRow.iconSpacing))
            layout {
                Image(systemName: icon)
                    .font(WitlyTokens.Fonts.body)
                    .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : iconWidth.value)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(WitlyTokens.Fonts.body)
                    if let note {
                        Text(note)
                            .font(WitlyTokens.Fonts.note)
                            .foregroundStyle(WitlyTokens.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(color)
            .padding(.vertical, WitlyTokens.Space.insideRowVertical)
            .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
            .frame(minHeight: WitlyTokens.rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// "Your creation": one of "Your creations", with everything that can be done with it. Also when it
/// wasn't made. While it is being made there is `WitlyMakePage` instead: open it through `WitlyOpenedCreation`.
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
    /// How many failures the page has scrolled to.
    @State private var shownFailures = 0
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
        ScrollViewReader { scroll in
            ScrollView {
                content(scroll: scroll)
                    .witlyPauses(store.creation(id: id).map(handler.isBusy(with:)) ?? handler.isBusy,
                                 isShown: store.creation(id: id).map(handler.looksBusy(with:)) ?? handler.takesLong)
                    .witlyChoosesChat(for: handler, assistant: assistant)
                    .padding(.horizontal, WitlyTokens.Space.screenEdge)
                    .padding(.vertical, 12)
                    .witlySteadyButtons()
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .background(WitlyTokens.paper)
        .navigationTitle(UntranslatedL10n.screenWitlyCreationsOneTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            handler.isShown = true
            assistant.making.pageOpened(id)
        }
        .onDisappear {
            handler.isShown = false
            assistant.making.pageClosed(id)
        }
        .task { await assistant.credits.loadIfNeeded() }
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private func content(scroll: ScrollViewProxy) -> some View {
        if let creation = store.creation(id: id) {
            let destination = assistant.destination(of: creation, shownIn: place)
            if let problem = creation.problem {
                WitlyCreationFailedView(problem: problem, hasPhotos: creation.photoIDs?.isEmpty == false,
                                        onEdit: store.canStartNew ? { prompt in
                                            handler.edit(creation, prompt: prompt, in: destination.scope, open: onOpenTool)
                                        } : nil)
                    .padding(.top, 48)
            } else {
                finished(creation, destination: destination, scroll: scroll)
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
    
    private func finished(_ creation: WitlyCreation, destination: WitlyAssistant.Destination, scroll: ScrollViewProxy) -> some View {
        let goal = handler.goal(of: creation, insteadOf: destination)
        // With very large text the words stand under the button that failed, as the others are far from it. Under "Make a video" always.
        let action = handler.failedAction(with: creation)
        let failed = dynamicTypeSize.isAccessibilitySize || action == .makeVideo ? action : nil
        return VStack(spacing: WitlyTokens.Space.betweenGroups) {
            WitlyPictureLayout(maxHeight: max(height * 0.47, 200)) {
                WitlyCreationMediaView(creation: creation, store: store, cornerRadius: WitlyTokens.Radius.quickButton, showsMark: false)
            }
            // With very large text it would only come after a long scroll.
            if dynamicTypeSize.isAccessibilitySize {
                sendButton(creation, goal: goal)
            }
            if failed == .send {
                note(about: creation, scroll: scroll)
            }
            WitlyCreationPriceView(creation: creation, assistant: assistant)
            WitlyCreationRatingView(creation: creation, store: store)
            if let result = creation.result {
                WitlyCreationFoot(expiresAt: result.expiresAt)
            }
            quickButtons(creation, destination: destination, goal: goal, hasFailedToSave: failed == .save, scroll: scroll)
            if failed == nil {
                note(about: creation, scroll: scroll)
            }
            rows(creation, destination: destination, goal: goal, scroll: scroll)
            if failed == .delete {
                note(about: creation, scroll: scroll)
            }
        }
    }
    
    /// Scrolls just far enough to show it all, once each time something fails.
    @ViewBuilder
    private func note(about creation: WitlyCreation, scroll: ScrollViewProxy) -> some View {
        let id = "note"
        if handler.note(about: creation) != nil {
            WitlyCreationNote(creation: creation, handler: handler, onCreations: onCreations)
                .id(id)
                .task(id: handler.failures) {
                    // It runs again when the page comes back from behind another one.
                    guard shownFailures != handler.failures else { return }
                    shownFailures = handler.failures
                    // At the other sizes what is about Send leaves the page where it is.
                    guard dynamicTypeSize.isAccessibilitySize || handler.failedAction(with: creation) != .send else { return }
                    withAnimation(.easeOut(duration: 0.2)) { scroll.scrollTo(id) }
                }
        }
    }
    
    private func quickButtons(_ creation: WitlyCreation, destination: WitlyAssistant.Destination, goal: WitlyAssistant.Destination,
                              hasFailedToSave: Bool, scroll: ScrollViewProxy) -> some View {
        let isSaved = handler.savedID == creation.id
        let spacing = WitlyTokens.Space.betweenQuickButtons
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
        return layout {
            if !dynamicTypeSize.isAccessibilitySize {
                sendButton(creation, goal: goal)
            }
            quickButton(isSaved ? UntranslatedL10n.screenWitlyCreateSaved : L10n.actionSave, icon: isSaved ? "checkmark" : "square.and.arrow.down",
                        isHeld: handler.isAskingToSave(creation) && !handler.takesLong) {
                handler.save(creation)
            }
            .disabled(isSaved)
            if hasFailedToSave {
                // As far from both buttons as the words under Send.
                note(about: creation, scroll: scroll)
                    .padding(.vertical, WitlyTokens.Space.betweenGroups - spacing)
            }
            if store.canMake(creation.kind) {
                quickButton(UntranslatedL10n.screenWitlyCreateChange, icon: "pencil") {
                    handler.change(creation, in: destination.scope, open: onOpenTool)
                }
            }
        }
        // All as high as the highest, as a name can need two lines.
        .fixedSize(horizontal: false, vertical: true)
    }
    
    private func sendButton(_ creation: WitlyCreation, goal: WitlyAssistant.Destination) -> some View {
        let isSending = handler.isSending(creation)
        return quickButton(goal.sendTitle, icon: "arrow.up", isHeld: isSending && !handler.takesLong, isBusy: isSending && handler.takesLong) {
            handler.send(creation, to: goal)
        }
        .accessibilityIdentifier("witly-creation-send")
    }
    
    private func quickButton(_ title: String, icon: String, isHeld: Bool = false, isBusy: Bool = false, action: @escaping () -> Void) -> some View {
        WitlySteadyButton(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: quickIconSize))
                    .foregroundStyle(accent.text)
                    .opacity(isBusy ? 0 : 1)
                    .overlay {
                        if isBusy {
                            ProgressView().tint(accent.text)
                        }
                    }
                    .frame(height: quickIconSize * 24 / 21)
                    .accessibilityHidden(true)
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
        .buttonStyle(WitlyRestingButtonStyle(isHeld: isHeld))
    }
    
    private func rows(_ creation: WitlyCreation, destination: WitlyAssistant.Destination, goal: WitlyAssistant.Destination,
                      scroll: ScrollViewProxy) -> some View {
        WitlyBoardGroup {
            if goal.offersAnotherChat {
                row(UntranslatedL10n.screenWitlyCreateSendToAnotherChat, icon: "arrowshape.turn.up.right") { handler.choosingID = creation.id }
            }
            if creation.kind.medium == .image, store.canMake(.video) {
                // One row with its words, so that no line comes between them.
                VStack(spacing: 0) {
                    row(UntranslatedL10n.screenWitlyCreationsMakeVideo, note: UntranslatedL10n.screenWitlyCreationsMoreCredits, icon: "video") {
                        handler.makeVideo(of: creation, in: destination.scope, open: onOpenTool)
                    }
                    if handler.failedAction(with: creation) == .makeVideo {
                        note(about: creation, scroll: scroll)
                            .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
                            .padding(.bottom, 12)
                    }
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
        .buttonStyle(WitlyRestingButtonStyle())
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A creation on one line in an answer of Ask Witly: being made, ready, or not made.
struct WitlyCreationCard: View {
    let creation: WitlyCreation
    let store: WitlyCreationStore
    var isBusy = false
    /// Names the chat that Send goes to. Without it the button is only "Send".
    var sendTitle: String?
    let onOpen: () -> Void
    let onSend: () -> Void
    /// Asks for another chat than the one that is named.
    var onSendElsewhere: (() -> Void)?
    /// Of the buttons that come up once it is ready.
    var rest: WitlyTapRest?
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var name: String {
        store.name(of: creation.kind)
    }
    
    private var isLarge: Bool {
        dynamicTypeSize.isAccessibilitySize
    }
    
    private var isReady: Bool {
        creation.status == .done && creation.problem == nil
    }
    
    /// Send is below the rest. A name needs the width too.
    private var isStacked: Bool {
        isLarge || isReady && sendTitle != nil
    }
    
    var body: some View {
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            summary
            if isReady {
                sendButton
                    .environment(\.witlyTapRest, rest)
                if let onSendElsewhere {
                    WitlyTextButton(title: UntranslatedL10n.screenWitlyCreateSendToAnotherChat, action: onSendElsewhere)
                        .disabled(isBusy)
                        .environment(\.witlyTapRest, rest)
                }
            }
        }
        .padding(.vertical, 6)
        .padding(.leading, 6)
        .padding(.trailing, isStacked ? 6 : 8)
        .background(WitlyTokens.soft, in: .rect(cornerRadius: 19))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("witly-creation-card")
    }
    
    // MARK: - Private
    
    private var summary: some View {
        WitlySteadyButton(action: onOpen) {
            if creation.isInProgress {
                WitlyCreationCardLine(title: UntranslatedL10n.screenWitlyCreationsCardMaking(name.lowercased()),
                                      note: UntranslatedL10n.screenWitlyCreationsCardKeepChatting) {
                    WitlyMascotView(.think, size: 36)
                }
            } else if let problem = creation.problem {
                WitlyCreationCardLine(title: problem.newTexts.title,
                                      note: canEditDescription(after: problem) ? UntranslatedL10n.screenWitlyCreationsCardEdit : nil) {
                    WitlyMascotView(.none, size: 36)
                }
            } else {
                WitlyCreationCardLine(title: UntranslatedL10n.screenWitlyCreationsCardReady(name), note: UntranslatedL10n.screenWitlyCreationsCardPreview) {
                    WitlyCreationThumbnail(creation: creation, store: store, cornerRadius: 11)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("witly-creation-card-open")
    }
    
    /// Not when the page asks for another photo instead.
    private func canEditDescription(after problem: WitlyCreationProblem) -> Bool {
        store.canStartNew && problem != .expired && problem != .ideaGone && !(problem.isAboutPhoto && creation.photoIDs?.isEmpty == false)
    }
    
    private var sendButton: some View {
        WitlySteadyButton(action: onSend) {
            HStack(spacing: 6) {
                if isBusy {
                    ProgressView().tint(accent.onFill)
                } else {
                    // As on the page Make, and in the field for a hint.
                    Image(systemName: "arrow.up").accessibilityHidden(true)
                }
                Text(sendTitle ?? L10n.actionSend)
                    .lineLimit(sendTitle == nil ? 1 : 2)
                    .multilineTextAlignment(.center)
            }
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(accent.onFill)
            .padding(.horizontal, 14)
            .frame(maxWidth: isStacked ? .infinity : nil, minHeight: WitlyTokens.tapSize)
            .background(accent.fill, in: .capsule)
            .contentShape(.capsule)
        }
        // The plain style would also show a press that isn't taken. Like that one it is fainter while it is busy.
        .buttonStyle(WitlyBoardPressedStyle())
        .opacity(isBusy ? 0.5 : 1)
        .disabled(isBusy)
        .accessibilityIdentifier("witly-creation-card-send")
    }
}

private struct WitlyCreationCardLine<Picture: View>: View {
    let title: String
    let note: String?
    @ViewBuilder let picture: () -> Picture
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        HStack(spacing: 10) {
            picture().frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(WitlyTokens.Fonts.heading)
                    .foregroundStyle(WitlyTokens.ink)
                // Large text has no room for it.
                if let note, !dynamicTypeSize.isAccessibilitySize {
                    Text(note)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
    }
}

/// The card in an answer of Ask Witly. It stays there, and opens the page from "Your creations".
struct WitlyInlineCreation: View {
    let creation: WitlyCreation
    let assistant: WitlyAssistant
    let destination: WitlyAssistant.Destination
    let onOpenTool: (WitlyCreationDraft) -> Void
    let onRemoved: () -> Void
    
    @State private var handler: WitlyCreationHandler
    @State private var isOpen = false
    /// Its page lies over it, also while that goes away.
    @State private var isCovered = false
    @State private var rest = WitlyTapRest()
    /// Opened once the page is gone, as only one sheet can be shown at a time.
    @State private var nextDraft: WitlyCreationDraft?
    
    init(creation: WitlyCreation, assistant: WitlyAssistant, destination: WitlyAssistant.Destination,
         onOpenTool: @escaping (WitlyCreationDraft) -> Void, onRemoved: @escaping () -> Void) {
        self.creation = creation
        self.assistant = assistant
        self.destination = destination
        self.onOpenTool = onOpenTool
        self.onRemoved = onRemoved
        _handler = State(initialValue: .init(assistant: assistant))
    }
    
    var body: some View {
        let goal = handler.goal(of: creation, insteadOf: destination)
        VStack(alignment: .leading, spacing: 6) {
            WitlyCreationCard(creation: creation, store: assistant.creations, isBusy: handler.isBusy(with: creation), sendTitle: goal.sendTitle,
                              onOpen: { isOpen = true },
                              onSend: { handler.send(creation, to: goal) },
                              onSendElsewhere: goal.offersAnotherChat ? { handler.choosingID = creation.id } : nil,
                              rest: rest)
            WitlyCreationNote(creation: creation, handler: handler, onCreations: showCreations)
        }
        .witlyRestsFromTaps(rest, onceMade: creation.id, isInProgress: creation.isInProgress, isCovered: isCovered)
        .onChange(of: isOpen) {
            if isOpen {
                isCovered = true
            }
        }
        .onAppear { handler.isShown = true }
        .onDisappear { handler.isShown = false }
        // On a view of its own, beside the sheet below.
        .background { Color.clear.witlyChoosesChat(for: handler, assistant: assistant) }
        .sheet(isPresented: $isOpen, onDismiss: openNextDraft) {
            ElementNavigationStack {
                WitlyOpenedCreation(id: creation.id, assistant: assistant, place: destination, onClose: close, onCreations: showCreations, onOpenTool: { draft in
                    nextDraft = draft
                    isOpen = false
                })
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        ToolbarButton(role: .close) { isOpen = false }
                    }
                }
            }
        }
        .onReceive(assistant.actions) { _ in isOpen = false }
    }
    
    /// Also after it was stopped or deleted there. One that was stopped leaves the answer, as nothing came of it.
    private func close() {
        isOpen = false
        if creation.isInProgress, assistant.creations.creation(id: creation.id) == nil {
            onRemoved()
        }
    }
    
    private func showCreations() {
        assistant.actions.send(.showCreation(creation.id))
    }
    
    private func openNextDraft() {
        isCovered = false
        guard let draft = nextDraft else { return }
        nextDraft = nil
        onOpenTool(draft)
    }
}

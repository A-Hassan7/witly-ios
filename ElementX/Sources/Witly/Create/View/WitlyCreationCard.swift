//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A creation on one line: being made, ready, or not made. Above the message field of its chat, and in an answer of Ask Witly.
struct WitlyCreationCard: View {
    let creation: WitlyCreation
    let store: WitlyCreationStore
    var isBusy = false
    /// Whether the mascot moves. Only one on a screen does.
    var isAnimated = false
    let onOpen: () -> Void
    let onSend: () -> Void
    /// Cancels it while it is being made.
    let onCancel: () -> Void
    /// Without it the card stays.
    var onPutAway: (() -> Void)?
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var name: String {
        store.name(of: creation.kind)
    }
    
    private var isLarge: Bool {
        dynamicTypeSize.isAccessibilitySize
    }
    
    var body: some View {
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            HStack(spacing: 6) {
                summary
                if isLarge {
                    closeButton
                }
            }
            if creation.status == .done, creation.problem == nil {
                sendButton
            }
            if !isLarge {
                closeButton
            }
        }
        .padding(.vertical, 6)
        .padding(.leading, 6)
        .padding(.trailing, isLarge ? 6 : 8)
        .background(WitlyTokens.soft, in: .rect(cornerRadius: 19))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("witly-creation-card")
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private var summary: some View {
        if creation.isInProgress {
            line(UntranslatedL10n.screenWitlyCreationsCardMaking(name.lowercased()), UntranslatedL10n.screenWitlyCreationsCardKeepChatting) {
                WitlyMascotView(.think, size: 36, isAnimated: isAnimated)
            }
            .accessibilityElement(children: .combine)
        } else {
            Button(action: onOpen) {
                if let problem = creation.problem {
                    line(problem.title.withCurlyApostrophes, nil) { WitlyMascotView(.none, size: 36) }
                } else {
                    line(UntranslatedL10n.screenWitlyCreationsCardReady(name), UntranslatedL10n.screenWitlyCreationsCardPreview) {
                        WitlyCreationThumbnail(creation: creation, store: store, cornerRadius: 11)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }
    
    private func line(_ title: String, _ note: String?, @ViewBuilder picture: () -> some View) -> some View {
        HStack(spacing: 10) {
            picture().frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(WitlyTokens.Fonts.heading)
                    .foregroundStyle(WitlyTokens.ink)
                // Large text has no room for it.
                if let note, !isLarge {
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
    
    private var sendButton: some View {
        Button(action: onSend) {
            HStack(spacing: 6) {
                if isBusy {
                    ProgressView().tint(accent.onFill)
                } else {
                    Image(systemName: "paperplane.fill").imageScale(.small)
                }
                Text(L10n.actionSend).lineLimit(1)
            }
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(accent.onFill)
            .padding(.horizontal, 14)
            .frame(maxWidth: isLarge ? .infinity : nil, minHeight: WitlyTokens.tapSize)
            .background(accent.fill, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityIdentifier("witly-creation-card-send")
    }
    
    @ViewBuilder
    private var closeButton: some View {
        if creation.isInProgress {
            cross(UntranslatedL10n.screenWitlyCreationsCancel, action: onCancel)
        } else if let onPutAway {
            cross(UntranslatedL10n.screenWitlyCreationsCardDismiss, action: onPutAway)
        }
    }
    
    private func cross(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(WitlyTokens.muted)
                .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityLabel(label)
        .accessibilityIdentifier("witly-creation-card-close")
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
        VStack(alignment: .leading, spacing: 6) {
            WitlyCreationCard(creation: creation, store: assistant.creations, isBusy: handler.isBusy, onOpen: { isOpen = true },
                              onSend: { handler.send(creation, to: destination.roomID) },
                              onCancel: { handler.cancel(creation, onStopped: onRemoved) })
            WitlyCreationErrorText(message: handler.errorMessage)
        }
        .sheet(isPresented: $isOpen, onDismiss: openNextDraft) {
            ElementNavigationStack {
                WitlyCreationPage(id: creation.id, assistant: assistant, place: destination, onClose: { isOpen = false }, onOpenTool: { draft in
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
    
    private func openNextDraft() {
        guard let draft = nextDraft else { return }
        nextDraft = nil
        onOpenTool(draft)
    }
}

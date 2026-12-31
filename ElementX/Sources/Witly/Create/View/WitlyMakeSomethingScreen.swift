//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The entry in the menu of a photo in a chat.
enum WitlyMakeSomething {
    /// Whether anything can be made in this session. Timeline menus are built from plain values, so they read it here.
    static var isAvailable = false
}

/// Makes something from a photo in a chat, opened by pressing and holding it.
struct WitlyMakeSomethingScreen: View {
    private struct Idea: Identifiable {
        let title: String
        let prompt: String
        let kind: WitlyCreationKind
        
        var id: String {
            title
        }
    }
    
    let assistant: WitlyAssistant
    let roomID: String
    var recipientName: String?
    /// Loads the photo from the chat. Nothing is uploaded until the user presses Make.
    let loadPhoto: () async -> Data?
    
    @State private var draft: WitlyCreationDraft
    @State private var creation: WitlyCreation?
    @State private var isLoading = true
    @FocusState private var isPromptFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    
    private var ideas: [Idea] {
        [Idea(title: UntranslatedL10n.screenWitlyCreateIdeaSpace, prompt: UntranslatedL10n.screenWitlyCreateIdeaSpacePrompt, kind: .image),
         Idea(title: UntranslatedL10n.screenWitlyCreateIdeaPainting, prompt: UntranslatedL10n.screenWitlyCreateIdeaPaintingPrompt, kind: .image),
         Idea(title: UntranslatedL10n.screenWitlyCreateIdeaMove, prompt: UntranslatedL10n.screenWitlyCreateIdeaMovePrompt, kind: .video)]
            .filter { assistant.creations.kinds.contains($0.kind) }
    }
    
    init(assistant: WitlyAssistant, roomID: String, recipientName: String?, loadPhoto: @escaping () async -> Data?) {
        self.assistant = assistant
        self.roomID = roomID
        self.recipientName = recipientName
        self.loadPhoto = loadPhoto
        _draft = State(initialValue: .init(scope: .room(id: roomID), needsPhoto: true))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            WitlySheetHeader(title: UntranslatedL10n.screenWitlyAskTitle) { dismiss() }
            WitlyFormScrollView {
                if let creation {
                    WitlyCreationStatusView(id: creation.id, kind: creation.kind, assistant: assistant, roomID: roomID,
                                            recipientName: recipientName, onOpenTool: openTool, onRemoved: { self.creation = nil })
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .witlySteadyButtons()
                } else {
                    form
                        .padding(16)
                        .witlySteadyButtons()
                }
            }
        }
        .background(Color.compound.bgCanvasDefault)
        .presentationDragIndicator(.visible)
        .task { await load() }
    }
    
    // MARK: - Private
    
    private var form: some View {
        VStack(alignment: .leading, spacing: 16) {
            photo
                .frame(maxWidth: .infinity)
            
            VStack(alignment: .leading, spacing: 10) {
                TextField(UntranslatedL10n.screenWitlyCreateIdeaPlaceholder, text: $draft.prompt, axis: .vertical)
                    .font(.compound.bodyLG)
                    // More lines of large text don't fit above the keyboard.
                    .lineLimit(2...(dynamicTypeSize.isAccessibilitySize ? 4 : 6))
                    .focused($isPromptFocused)
                    .padding(.vertical, 11)
                    .padding(.horizontal, 14)
                    .background(Color.compound.bgSubtleSecondary, in: RoundedRectangle(cornerRadius: 14))
                    .witlyKeepsAboveKeyboard(text: draft.prompt, isFocused: isPromptFocused)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ideas) { idea in
                            WitlyPillButton(title: idea.title) {
                                draft.prompt = idea.prompt
                                draft.kind = idea.kind
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
            
            WitlyCreationProblemCard(draft: draft, assistant: assistant)
            
            VStack(spacing: 10) {
                WitlyPrimaryButton(title: draft.kind == .image ? UntranslatedL10n.screenWitlyCreateMakeImage : UntranslatedL10n.screenWitlyCreateMakeVideo,
                                   isBusy: draft.isStarting) {
                    isPromptFocused = false
                    Task { creation = await draft.make(in: assistant.creations) }
                }
                .disabled(!draft.canMake || assistant.credits.isUsedUp)
                WitlyPhotoUseLine()
            }
        }
        .disabled(draft.isStarting)
    }
    
    private var photo: some View {
        Group {
            if let photo = draft.photos.first {
                Image(uiImage: photo.image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel(L10n.commonImage)
            } else {
                Color.compound.bgSubtleSecondary
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if isLoading {
                            ProgressView()
                        }
                    }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .frame(maxHeight: 260)
    }
    
    private func load() async {
        guard draft.photos.isEmpty else { return }
        if let data = await loadPhoto() {
            await draft.addPhoto(data)
        } else {
            draft.photoCouldNotBeRead()
        }
        isLoading = false
    }
    
    private func openTool(_ draft: WitlyCreationDraft) {
        // Without a photo it is about the one in the chat again.
        self.draft = .init(scope: draft.scope, kind: draft.kind, prompt: draft.prompt, photos: draft.photos,
                           aspectRatio: draft.aspectRatio, seconds: draft.seconds, needsPhoto: true, requestID: draft.requestID)
        creation = nil
        isLoading = true
        Task { await load() }
    }
}

// MARK: - Previews

struct WitlyMakeSomethingScreen_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        WitlyMakeSomethingScreen(assistant: .preview(), roomID: "!sam:example.com", recipientName: "Sam") { nil }
    }
}

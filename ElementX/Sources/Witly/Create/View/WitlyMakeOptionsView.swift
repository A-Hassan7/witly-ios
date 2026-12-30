//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The second page of the Make sheet, for what takes photos: those, the shape and the length.
struct WitlyMakeOptionsView: View {
    private struct Idea: Identifiable {
        let id: String
        let prompt: String
        let kind: WitlyCreationKind
        let icon: String
    }
    
    @Bindable var form: WitlyMakeForm
    let assistant: WitlyAssistant
    let quote: String?
    let onBack: () -> Void
    let onMake: () -> Void
    let onFindOut: () -> Void
    
    @State private var isPickerPresented = false
    @State private var showsPhotoUse = false
    @State private var showsCreations = false
    @FocusState private var isPromptFocused: Bool
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var kinds: [WitlyMakeKind] {
        form.offeredKinds.filter(\.takesPhotos)
    }
    
    /// What to do with a photo.
    private var ideas: [Idea] {
        [Idea(id: UntranslatedL10n.screenWitlyCreateIdeaSpace, prompt: UntranslatedL10n.screenWitlyCreateIdeaSpacePrompt, kind: .image, icon: "photo"),
         Idea(id: UntranslatedL10n.screenWitlyCreateIdeaPainting, prompt: UntranslatedL10n.screenWitlyCreateIdeaPaintingPrompt, kind: .image, icon: "photo"),
         Idea(id: UntranslatedL10n.screenWitlyCreateIdeaMove, prompt: UntranslatedL10n.screenWitlyCreateIdeaMovePrompt, kind: .video, icon: "video")]
            .filter { idea in kinds.contains { $0.id == idea.kind } }
    }
    
    var body: some View {
        ElementNavigationStack {
            WitlyFormScrollView {
                if let kind = form.kind {
                    fields(kind)
                        .disabled(form.isStarting)
                        .padding(.horizontal, WitlyTokens.Space.screenEdge)
                        .padding(.vertical, 8)
                        // Or a slow scroll also presses the button it starts on: Apple's FB18927179, see `WitlyMessageMenu`.
                        .simultaneousGesture(TapGesture())
                }
            }
            .background(WitlyTokens.paper)
            .navigationTitle(UntranslatedL10n.screenWitlyCreateSheetMake)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onBack) { Image(systemName: "chevron.backward") }
                        .tint(WitlyTokens.ink)
                        .accessibilityLabel(L10n.actionBack)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showsCreations = true } label: { CompoundIcon(\.grid) }
                        .tint(WitlyTokens.ink)
                        .accessibilityLabel(UntranslatedL10n.screenWitlyCreationsTitle)
                }
            }
        }
        .witlyPhotoPicker(isPresented: $isPickerPresented, limit: form.remainingPhotos) { await form.addPhoto($0) }
        .sheet(isPresented: $showsPhotoUse) { WitlyPhotoUseView() }
        .sheet(isPresented: $showsCreations) {
            WitlyCreationsScreen(assistant: assistant, roomID: form.scope.roomID) { showsCreations = false }
        }
    }
    
    // MARK: - Private
    
    private func fields(_ kind: WitlyMakeKind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if kinds.count > 1 {
                    WitlyMakeChoices(choices: kinds.map { (value: $0.id, title: $0.name) }, selection: kind.id) { form.content.kind = $0 }
                }
                if let quote {
                    WitlyMakeQuote(text: quote)
                }
                description(kind)
                WitlyMakeQuietLine(form: form)
                    .padding(.horizontal, 12)
                photos(kind)
                shape(kind)
                if let length = kind.seconds, let seconds = form.seconds {
                    lengthRow(length, seconds: seconds)
                }
            }
            .disabled(form.isLocked)
            WitlyMakeFormNotice(form: form, kind: kind, onFindOut: onFindOut, onCredits: { assistant.actions.send(.showCredits) },
                                onCreations: { showsCreations = true })
            WitlyMakePrice(form: form, kind: kind, alignment: .center)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
            WitlyMainButton(title: UntranslatedL10n.screenWitlyCreateSheetMakeKind(kind.name.lowercased()), isBusy: form.isStarting) {
                isPromptFocused = false
                onMake()
            }
            .disabled(!form.canMake)
            footnote(UntranslatedL10n.screenWitlyCreateSheetShared)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            WitlyMakeTextButton(title: UntranslatedL10n.screenWitlyCreateSheetWho) { showsPhotoUse = true }
        }
    }
    
    @ViewBuilder
    private func description(_ kind: WitlyMakeKind) -> some View {
        if let box = kind.boxes.first(where: { $0.id == .prompt }) {
            heading(UntranslatedL10n.screenWitlyCreateDescription)
            TextField(text: $form.content.prompt, prompt: Text(UntranslatedL10n.screenWitlyCreateIdeaPlaceholder).foregroundStyle(WitlyTokens.muted), axis: .vertical) { }
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.ink)
                .lineLimit(3...(dynamicTypeSize.isAccessibilitySize ? WitlyMakeForm.allLines : 8))
                .focused($isPromptFocused)
                .accessibilityLabel(UntranslatedL10n.screenWitlyCreateDescription)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .background(WitlyTokens.field, in: .rect(cornerRadius: WitlyTokens.Radius.textBox))
                .witlyKeepsAboveKeyboard(text: form.content.prompt, isFocused: isPromptFocused)
            WitlyMakeCounter(text: form.counter(for: box))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
    
    @ViewBuilder
    private func photos(_ kind: WitlyMakeKind) -> some View {
        heading(UntranslatedL10n.screenWitlyCreateSheetPhotos(form.usedPhotos.count, kind.maxPhotos).witlyParts(at: dynamicTypeSize))
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(form.usedPhotos) { photo in
                    Button { form.content.photos.removeAll { $0 == photo } } label: {
                        Image(uiImage: photo.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 78, height: 78)
                            .overlay {
                                Image(systemName: "xmark")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 28, height: 28)
                                    .background(.black.opacity(0.55), in: .circle)
                            }
                            .clipShape(.rect(cornerRadius: WitlyTokens.Radius.smallPicture))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(UntranslatedL10n.screenWitlyCreateRemovePhoto)
                }
                if form.remainingPhotos > 0 {
                    addButton
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        if !form.usedPhotos.isEmpty {
            WitlyMakePhotoTick(form: form)
            ideasMenu
        }
    }
    
    private var addButton: some View {
        Button { isPickerPresented = true } label: {
            VStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 20))
                    .foregroundStyle(accent.text)
                // As high as a photo, which large text isn't.
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(UntranslatedL10n.screenWitlyCreateSheetAdd)
                        .font(WitlyTokens.Fonts.note.weight(.semibold))
                        .foregroundStyle(WitlyTokens.ink)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
            .frame(minWidth: 78)
            .frame(height: 78)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.quickButton))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyCreateAddPhoto)
    }
    
    private var ideasMenu: some View {
        Menu {
            ForEach(ideas) { idea in
                Button {
                    form.content.prompt = idea.prompt
                    form.content.kind = idea.kind
                } label: {
                    Text(idea.id)
                    if idea.kind == .video {
                        Text(UntranslatedL10n.screenWitlyCreateSheetTryVideo)
                    }
                    Image(systemName: idea.icon)
                }
            }
        } label: {
            Text(UntranslatedL10n.screenWitlyCreateSheetTryIdea)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(accent.text)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
    }
    
    @ViewBuilder
    private func shape(_ kind: WitlyMakeKind) -> some View {
        if form.shapes.isEmpty {
            if kind.hasShapeOfPhoto, !form.usedPhotos.isEmpty {
                footnote(UntranslatedL10n.screenWitlyCreateSheetShapeOfPhoto)
            }
        } else {
            heading(UntranslatedL10n.screenWitlyCreateShape)
            // Like the photo is only a choice when there is one.
            let shapes: [WitlyMakeShape?] = (form.usedPhotos.isEmpty ? [] : [nil]) + form.shapes.map(Optional.some)
            WitlyMakeChoices(choices: shapes.map { (value: $0, title: Self.name(of: $0)) }, selection: form.shape) {
                form.content.aspectRatio = $0?.rawValue
            }
        }
    }
    
    private func lengthRow(_ length: WitlyMakeKind.Length, seconds: Int) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(UntranslatedL10n.screenWitlyCreateLength)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.ink)
                Text(UntranslatedL10n.screenWitlyCreateLengthSeconds(seconds))
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
            Slider(value: .init { Double(seconds) } set: { form.content.seconds = Int($0.rounded()) },
                   in: Double(length.min)...Double(max(length.max, length.min + 1)), step: 1)
                .tint(accent.text)
                .frame(minHeight: WitlyTokens.tapSize)
                .containerRelativeFrame(.horizontal) { width, _ in width * (dynamicTypeSize.isAccessibilitySize ? 0.8 : 0.5) }
                .accessibilityLabel(UntranslatedL10n.screenWitlyCreateLength)
                .accessibilityValue(UntranslatedL10n.screenWitlyCreateLengthSeconds(seconds))
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 14)
        .background(WitlyTokens.soft, in: .rect(cornerRadius: 16))
    }
    
    private func heading(_ title: String) -> some View {
        Text(title)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.muted)
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }
    
    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
            .padding(.horizontal, 12)
    }
    
    private static func name(of shape: WitlyMakeShape?) -> String {
        switch shape {
        case .none: UntranslatedL10n.screenWitlyCreateShapeSame
        case .square: UntranslatedL10n.screenWitlyCreateShapeSquare
        case .tall: UntranslatedL10n.screenWitlyCreateSheetShapeTall
        case .wide: UntranslatedL10n.screenWitlyCreateSheetShapeWide
        }
    }
}

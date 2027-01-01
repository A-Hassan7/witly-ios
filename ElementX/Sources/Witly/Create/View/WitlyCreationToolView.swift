//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Where the user puts together what to make: the kind, the photos and a description.
struct WitlyCreationToolView: View {
    enum Style {
        /// In the Create sheet, with every setting.
        case sheet
        /// In a conversation, where the description came from what the user asked for.
        case conversation
    }
    
    @Bindable var draft: WitlyCreationDraft
    let assistant: WitlyAssistant
    let style: Style
    /// Shows a ✕ to put it away, where it isn't on a screen of its own.
    var onClose: (() -> Void)?
    let onMade: (WitlyCreation) -> Void
    
    @State private var isPickerPresented = false
    @State private var isEditingPrompt = false
    @FocusState private var isPromptFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var store: WitlyCreationStore {
        assistant.creations
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let onClose {
                HStack(spacing: 8) {
                    Text(UntranslatedL10n.screenWitlyCreateTitle)
                        .font(.compound.bodyMDSemibold)
                        .foregroundStyle(.compound.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    WitlySteadyButton(action: onClose) {
                        CompoundIcon(\.close, size: .small, relativeTo: .compound.bodyMDSemibold)
                            .foregroundStyle(.compound.iconSecondary)
                            .witlyTapArea()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.actionClose)
                }
            }
            kindPicker
            photos
            prompt
            if style == .sheet {
                settings
            }
            WitlyCreationProblemCard(draft: draft, assistant: assistant)
            VStack(spacing: 10) {
                WitlyPrimaryButton(title: makeTitle, isBusy: draft.isStarting, action: make)
                    .disabled(!draft.canMake || assistant.credits.isUsedUp)
                WitlyPhotoUseLine()
            }
        }
        .padding(style == .conversation ? 14 : 0)
        .overlay {
            if style == .conversation {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color.compound.borderInteractiveSecondary)
            }
        }
        .disabled(draft.isStarting)
        .witlyPhotoPicker(isPresented: $isPickerPresented, limit: draft.remainingPhotos) { data in
            if let data {
                await draft.addPhoto(data)
            } else {
                draft.photoCouldNotBeRead()
            }
        }
        .onAppear {
            isEditingPrompt = style == .sheet || draft.trimmedPrompt.isEmpty
            if !store.kinds.isEmpty, !store.kinds.contains(draft.kind) {
                draft.kind = store.kinds[0]
            }
        }
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private var kindPicker: some View {
        if store.kinds.count > 1 {
            Picker(UntranslatedL10n.screenWitlyCreateKind, selection: $draft.kind) {
                Text(UntranslatedL10n.screenWitlyCreateKindImage).tag(WitlyCreationKind.image)
                Text(UntranslatedL10n.screenWitlyCreateKindVideo).tag(WitlyCreationKind.video)
            }
            .pickerStyle(.segmented)
        }
    }
    
    private var photos: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(draft.usedPhotos) { photo in
                        thumbnail(photo)
                    }
                    if draft.canAddPhoto {
                        addPhotoButton
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            // The next one moves into the place of one that is taken out.
            .witlyRestsWhenRowsGo(draft.usedPhotos.map(\.id.uuidString))
            Text(draft.kind == .image ? UntranslatedL10n.screenWitlyCreatePhotosHintImage : UntranslatedL10n.screenWitlyCreatePhotosHintVideo)
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textSecondary)
        }
    }
    
    private func thumbnail(_ photo: WitlyCreationPhoto) -> some View {
        Image(uiImage: photo.image)
            .resizable()
            .scaledToFill()
            .frame(width: 76, height: 104)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel(L10n.commonImage)
            .overlay(alignment: .topTrailing) {
                WitlySteadyButton { draft.removePhoto(id: photo.id) } label: {
                    WitlyRemoveLabel()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(UntranslatedL10n.screenWitlyCreateRemovePhoto)
            }
    }
    
    private var addPhotoButton: some View {
        WitlySteadyButton { isPickerPresented = true } label: {
            VStack(spacing: 6) {
                CompoundIcon(\.plus, size: .small, relativeTo: .compound.bodySM)
                Text(UntranslatedL10n.screenWitlyCreateAddPhoto)
                    .font(.compound.bodyXSSemibold)
                    .multilineTextAlignment(.center)
            }
            // Larger ones don't fit next to a photo.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(WitlyBrand.colorScheme.accentText)
            .frame(width: 76, height: 104)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.compound.borderInteractiveSecondary, style: .init(lineWidth: 1, dash: [4, 4]))
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
    
    private var prompt: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(UntranslatedL10n.screenWitlyCreateDescription)
                    .font(.compound.bodySM)
                    .foregroundStyle(.compound.textSecondary)
                Spacer()
                if !isEditingPrompt {
                    WitlySteadyButton(UntranslatedL10n.screenWitlyCreateChange) {
                        isEditingPrompt = true
                        isPromptFocused = true
                    }
                    .font(.compound.bodySMSemibold)
                    .foregroundStyle(WitlyBrand.colorScheme.accentText)
                    .buttonStyle(.plain)
                }
            }
            if isEditingPrompt {
                TextField(UntranslatedL10n.screenWitlyCreateDescriptionPlaceholder, text: $draft.prompt, axis: .vertical)
                    .font(.compound.bodyLG)
                    .foregroundStyle(.compound.textPrimary)
                    // More lines of large text don't fit above the keyboard.
                    .lineLimit(3...(dynamicTypeSize.isAccessibilitySize ? 3 : 8))
                    .focused($isPromptFocused)
                    .accessibilityLabel(UntranslatedL10n.screenWitlyCreateDescription)
                    .padding(.vertical, 11)
                    .padding(.horizontal, 14)
                    .background(Color.compound.bgSubtleSecondary, in: RoundedRectangle(cornerRadius: 14))
                    .witlyKeepsAboveKeyboard(text: draft.prompt, isFocused: isPromptFocused)
            } else {
                Text(draft.prompt)
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    
    @ViewBuilder
    private var settings: some View {
        if !draft.shapes.isEmpty {
            setting(UntranslatedL10n.screenWitlyCreateShape, value: Self.shapeName(draft.shape)) {
                Picker(UntranslatedL10n.screenWitlyCreateShape, selection: .init { draft.shape } set: { draft.aspectRatio = $0 }) {
                    if !draft.usedPhotos.isEmpty {
                        Text(Self.shapeName(nil)).tag(String?.none)
                    }
                    ForEach(draft.shapes, id: \.self) { shape in
                        Text(Self.shapeName(shape)).tag(String?.some(shape))
                    }
                }
            }
        }
        if draft.kind == .video {
            let seconds = draft.seconds ?? WitlyCreationDraft.defaultLength
            setting(UntranslatedL10n.screenWitlyCreateLength, value: UntranslatedL10n.screenWitlyCreateLengthSeconds(seconds)) {
                Picker(UntranslatedL10n.screenWitlyCreateLength, selection: .init { seconds } set: { draft.seconds = $0 }) {
                    // What was asked for in words can be another length.
                    ForEach(Set(WitlyCreationDraft.lengths + [seconds]).sorted(), id: \.self) { length in
                        Text(UntranslatedL10n.screenWitlyCreateLengthSeconds(length)).tag(length)
                    }
                }
            }
        }
    }
    
    private func setting(_ title: String, value: String, @ViewBuilder options: () -> some View) -> some View {
        Menu(content: options) {
            HStack(spacing: 6) {
                // Below each other when large text doesn't fit on one line.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        settingTexts(title, value: value)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        settingTexts(title, value: value)
                    }
                }
                CompoundIcon(\.chevronDown, size: .xSmall, relativeTo: .compound.bodyLG)
                    .foregroundStyle(.compound.iconSecondary)
            }
            .font(.compound.bodyLG)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    
    @ViewBuilder
    private func settingTexts(_ title: String, value: String) -> some View {
        Text(title)
            .foregroundStyle(.compound.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
        Text(value)
            .foregroundStyle(.compound.textSecondary)
            .layoutPriority(1)
    }
    
    private var makeTitle: String {
        draft.kind == .image ? UntranslatedL10n.screenWitlyCreateMakeImage : UntranslatedL10n.screenWitlyCreateMakeVideo
    }
    
    private func make() {
        isPromptFocused = false
        Task {
            if let creation = await draft.make(in: store) {
                onMade(creation)
            }
        }
    }
    
    private static func shapeName(_ aspectRatio: String?) -> String {
        switch aspectRatio {
        case .none: UntranslatedL10n.screenWitlyCreateShapeSame
        case "1:1": UntranslatedL10n.screenWitlyCreateShapeSquare
        case .some(let ratio): ratio
        }
    }
}

/// Why nothing can be made now. The Make button below it is the way to try again.
struct WitlyCreationProblemCard: View {
    let draft: WitlyCreationDraft
    let assistant: WitlyAssistant
    
    var body: some View {
        Group {
            if assistant.credits.isUsedUp {
                WitlyCreditsUsedUpCard(credits: assistant.credits, action: showCredits)
            } else if draft.problem == .outOfCredits {
                WitlyNoticeCard(title: WitlyCreationProblem.outOfCredits.title, message: outOfCreditsMessage,
                                actionTitle: UntranslatedL10n.screenWitlyCreditsAction, action: showCredits)
            } else if let problem = draft.problem {
                WitlyNoticeCard(title: problem.title, message: problem.message)
            }
        }
        .onChange(of: draft.problem) {
            // Another kind may still be affordable, so this isn't a refusal of everything.
            guard draft.problem == .outOfCredits else { return }
            Task { await assistant.credits.refresh() }
        }
    }
    
    private var outOfCreditsMessage: String {
        let message = WitlyCreationProblem.outOfCredits.message(for: draft.kind)
        guard let date = assistant.credits.resetDateText else { return message }
        return "\(message) \(UntranslatedL10n.screenWitlyCreditsNearlyUsedUpMessage(date))"
    }
    
    private func showCredits() {
        assistant.actions.send(.showCredits)
    }
}

/// The ✕ on a photo.
struct WitlyRemoveLabel: View {
    var body: some View {
        Image(systemName: "xmark")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(.black.opacity(0.6), in: Circle())
            .padding(5)
            .contentShape(Rectangle().inset(by: -6))
    }
}

/// The Create sheet, opened from Ask Witly.
struct WitlyCreateScreen: View {
    private enum Page: Hashable {
        case creations
        case creation(WitlyCreation.ID)
    }
    
    let assistant: WitlyAssistant
    /// The name of the chat it was opened in.
    var recipientName: String?
    /// See `WitlyMakeSheet`. Today's sheet has no place for them.
    var ideas: [WitlyIdea] = []
    var onIdeaOver: (WitlyIdea.ID) -> Void = { _ in }
    let onMade: (WitlyCreation) -> Void
    
    @State var draft: WitlyCreationDraft
    @State private var path: [Page] = []
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        if WitlyRedesign.showsMakeSheet {
            WitlyMakeSheet(assistant: assistant, draft: draft, ideas: ideas, onIdeaOver: onIdeaOver, onMade: onMade)
        } else {
            tool
        }
    }
    
    private var tool: some View {
        // swiftlint:disable:next prefer_element_navigation_stack
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                WitlySheetHeader(title: UntranslatedL10n.screenWitlyCreateTitle) { dismiss() } trailing: {
                    WitlyRoundButton(icon: \.grid, accessibilityLabel: UntranslatedL10n.screenWitlyCreationsTitle) {
                        path.append(.creations)
                    }
                }
                WitlyFormScrollView {
                    WitlyCreationToolView(draft: draft, assistant: assistant, style: .sheet) { creation in
                        onMade(creation)
                        dismiss()
                    }
                    // A new draft is a new form.
                    .id(draft.id)
                    .padding(16)
                    .witlySteadyButtons(hasSwitch: true)
                }
            }
            .background(Color.compound.bgCanvasDefault)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .creations:
                    WitlyCreationsGrid(store: assistant.creations, roomID: draft.scope.roomID, isBack: true, onClose: { path.removeLast() },
                                       onOpen: { path.append(.creation($0)) }, onMakeOne: { path = [] })
                case .creation(let id):
                    WitlyCreationDetailView(id: id, assistant: assistant, roomID: draft.scope.roomID, recipientName: recipientName,
                                            onClose: { path.removeLast() }, onOpenTool: openTool)
                }
            }
        }
        .presentationDragIndicator(.visible)
    }
    
    private func openTool(_ draft: WitlyCreationDraft) {
        self.draft = draft
        path = []
    }
}

// MARK: - Previews

struct WitlyCreationToolView_Previews: PreviewProvider, TestablePreview {
    static let assistant = WitlyAssistant.preview()
    
    static var previews: some View {
        WitlyCreateScreen(assistant: assistant, onMade: { _ in }, draft: .init(scope: .inbox))
            .previewDisplayName("Empty")
        WitlyCreateScreen(assistant: assistant, onMade: { _ in },
                          draft: .init(scope: .inbox, prompt: "The two of us as astronauts on the moon", photos: [.preview(.systemTeal), .preview(.systemOrange)]))
            .previewDisplayName("Image")
        WitlyCreateScreen(assistant: assistant, onMade: { _ in },
                          draft: .init(scope: .inbox, kind: .video, prompt: "A green dragon asleep on a pile of books"))
            .previewDisplayName("Video without a photo")
        WitlyCreateScreen(assistant: assistant, onMade: { _ in },
                          draft: .init(scope: .inbox, kind: .video, prompt: "They laugh and wave at the camera", photos: [.preview(.systemTeal)]))
            .previewDisplayName("Video")
        WitlyCreationToolView(draft: .init(scope: .inbox, prompt: "Two friends as astronauts on the moon, Earth in the sky behind them"),
                              assistant: assistant, style: .conversation, onClose: { }) { _ in }
            .padding(16)
            .previewLayout(.sizeThatFits)
            .previewDisplayName("In a conversation")
    }
}

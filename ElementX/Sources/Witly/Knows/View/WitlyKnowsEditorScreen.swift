//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// One box with all of the user's own text in it. Witly can write a first draft of it.
struct WitlyKnowsEditorScreen: View {
    let model: WitlyKnowsCardModel
    @Bindable var editor: WitlyKnowsEditor
    let lock: WitlyKnowsLock
    
    @State private var isLeaving = false
    @FocusState private var isFocused: Bool
    @Environment(\.witlyShowsNewKnows) private var isNewLook
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        ElementNavigationStack {
            Group {
                if isNewLook {
                    WitlyKnowsEditorPage(editor: editor, isFocused: $isFocused, onCancel: leave,
                                         onSave: { Task { await model.save() } }, onGenerate: generate,
                                         draftNote: UntranslatedL10n.screenWitlyKnowsGenerateFooter(model.nameInSentence), problemText: text(for:))
                } else {
                    form
                }
            }
            .witlyKeepsCursorInSight { editor.text }
            // The field comes first here. In the new look it is 12 below the message, 6 of them its own.
            .witlyMakesRoomForConnectionNotice(on: isNewLook ? WitlyKnowsSurface.paper.page : .compound.bgSubtleSecondaryLevel0,
                                               space: isNewLook && !isLineHigh ? 6 : 0,
                                               isPaused: isLeaving || lock.isCovered)
            // Each time it is there again, as the cover takes it away.
            .onAppear { isFocused = true }
            // Today's can have the person's name in it.
            .witlyKnowsPrivacy(lock, title: isNewLook ? UntranslatedL10n.screenWitlyKnowsYourWords : UntranslatedL10n.screenWitlyKnowsTitle,
                               privateTitle: isNewLook ? nil : model.editorTitle(for: editor.note), isFirstPage: true)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Cancel goes with what the cover takes away.
                if lock.isCovered {
                    ToolbarItem(placement: .cancellationAction) {
                        ToolbarButton(role: .close, action: leave)
                            .disabled(editor.isSaving)
                    }
                }
            }
        }
        .interactiveDismissDisabled(editor.hasChanges)
        // Also above the cover, from its ×. From there it only leaves, without saving.
        .witlyQuestion(.init { isLeaving ? leavingQuestion : nil } set: { _ in isLeaving = false })
        .onChange(of: lock.isCovered) { _, isCovered in
            // It asks something else then.
            isLeaving = false
            // The keyboard's suggestions would show words of it in the app switcher.
            if isCovered {
                isFocused = false
            }
        }
    }
    
    /// On an iPhone on its side a line of very large text needs all that is left above the keyboard.
    private var isLineHigh: Bool {
        verticalSizeClass == .compact && dynamicTypeSize.isAccessibilitySize
    }
    
    private var leavingQuestion: WitlyQuestion {
        .leaving(editor, behind: lock) { Task { await model.save() } } onDiscard: { model.editor = nil }
    }
    
    /// Asks first if something was typed, or it would be gone without a word.
    private func leave() {
        if editor.hasChanges {
            isLeaving = true
        } else {
            model.editor = nil
        }
    }
    
    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TextField(model.placeholder(for: editor.note), text: $editor.text, axis: .vertical)
                    .font(.compound.bodyLG)
                    .foregroundStyle(.compound.textPrimary)
                    .lineLimit(6...)
                    .focused($isFocused)
                    .disabled(editor.isSaving)
                    .padding(16)
                    .background(Color.compound.bgCanvasDefaultLevel1, in: RoundedRectangle(cornerRadius: 20))
                WitlyKnowsLengthLabel(length: editor.length)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                saveNotice
                if editor.canGenerate || editor.draftProblem == .off {
                    draftControls
                }
            }
            .padding(16)
            .witlySteadyButtons()
        }
        .scrollDismissesKeyboard(.interactively)
        // Also behind the keyboard, which has see-through corners.
        .background { Color.compound.bgSubtleSecondaryLevel0.ignoresSafeArea() }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.actionCancel, action: leave)
                    .disabled(editor.isSaving)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(L10n.actionSave) { Task { await model.save() } }
                    .disabled(!editor.canSave)
            }
        }
    }
    
    @ViewBuilder
    private var saveNotice: some View {
        switch editor.saveProblem {
        case .none:
            EmptyView()
        case .failed:
            Text(UntranslatedL10n.screenWitlyKnowsSaveFailed)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textCriticalPrimary)
        case .addedElsewhere:
            Text(UntranslatedL10n.screenWitlyKnowsAddedElsewhere)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textPrimary)
        }
    }
    
    // MARK: - Draft
    
    @ViewBuilder
    private var draftControls: some View {
        if editor.hasDraft {
            Text(UntranslatedL10n.screenWitlyKnowsDraftNote)
                .font(.compound.bodyMD)
                .foregroundStyle(WitlyBrand.colorScheme.accentText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(WitlyBrand.colorScheme.accentTint, in: RoundedRectangle(cornerRadius: 16))
        }
        if let problem = editor.draftProblem {
            VStack(alignment: .leading, spacing: 12) {
                Text(text(for: problem))
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textPrimary)
                if problem.canRetry {
                    WitlyPillButton(title: L10n.actionTryAgain, action: generate)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.compound.bgCanvasDefaultLevel1, in: RoundedRectangle(cornerRadius: 16))
        }
        if editor.hasDraft {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { draftButtons }
                VStack(alignment: .leading, spacing: 8) { draftButtons }
            }
            .disabled(editor.isGenerating || editor.isSaving)
        } else if editor.draftProblem == nil {
            generateButton
        }
    }
    
    @ViewBuilder
    private var draftButtons: some View {
        if editor.isGenerating {
            WitlyPillButton(title: UntranslatedL10n.screenWitlyKnowsGenerating) { }
        } else if editor.draftProblem == nil {
            WitlyPillButton(title: L10n.actionTryAgain, action: generate)
        }
        WitlyPillButton(title: UntranslatedL10n.screenWitlyKnowsStartBlank) { editor.startBlank() }
    }
    
    private var generateButton: some View {
        VStack(spacing: 8) {
            WitlySteadyButton(action: generate) {
                HStack(spacing: 8) {
                    Text(editor.isGenerating ? UntranslatedL10n.screenWitlyKnowsGenerating : UntranslatedL10n.screenWitlyKnowsGenerate)
                        .font(.compound.bodyLGSemibold)
                    if editor.isGenerating {
                        ProgressView()
                            .tint(WitlyBrand.colorScheme.accentText)
                    } else {
                        Image(systemName: "sparkles")
                            .accessibilityHidden(true)
                    }
                }
                .foregroundStyle(WitlyBrand.colorScheme.accentText)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(WitlyBrand.colorScheme.accentTint, in: RoundedRectangle(cornerRadius: 20))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(editor.isGenerating || editor.isSaving)
            Text(UntranslatedL10n.screenWitlyKnowsGenerateFooter(model.nameInSentence))
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
    
    private func text(for problem: WitlyKnowsEditor.DraftProblem) -> String {
        switch problem {
        case .notEnoughKnown: UntranslatedL10n.screenWitlyKnowsDraftNotEnough(model.nameInSentence)
        case .nothingToAdd: UntranslatedL10n.screenWitlyKnowsDraftNothingToAdd
        case .unavailable: UntranslatedL10n.screenWitlyKnowsDraftUnavailable
        case .off: UntranslatedL10n.screenWitlyOffPageTitle
        case .outOfCredits: UntranslatedL10n.screenWitlyCreditsUsedUpTitle
        case .offline: UntranslatedL10n.screenWitlyKnowsOfflineTitle
        case .failed: UntranslatedL10n.screenWitlyKnowsDraftFailed
        }
    }
    
    private func generate() {
        // Makes room for the draft.
        isFocused = false
        Task { await editor.generate() }
    }
}

extension WitlyQuestion {
    /// Before a page closes on which the user changed one of their own texts. Above the cover nothing can be saved.
    static func leaving(_ editor: WitlyKnowsEditor, behind lock: WitlyKnowsLock, onSave: @escaping () -> Void,
                        onDiscard: @escaping () -> Void) -> Self {
        var answers = [Answer(title: L10n.actionDiscard, isDanger: true, action: onDiscard)]
        if editor.canSave(behind: lock) {
            answers.insert(.init(title: L10n.actionSave, action: onSave), at: 0)
        }
        return .init(id: "leaving",
                     title: lock.isCovered ? UntranslatedL10n.screenWitlySettingsRulesDiscardTitle : L10n.dialogUnsavedChangesTitle,
                     message: lock.isCovered ? UntranslatedL10n.screenWitlySettingsRulesDiscardMessage : L10n.dialogUnsavedChangesDescription,
                     answers: answers,
                     wayOut: .init(title: L10n.actionCancel))
    }
}

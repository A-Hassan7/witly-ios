//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What the user told Witly about how to reply for them, which it keeps to in every chat. Behind the lock of What Witly knows.
@Observable
final class WitlyRulesModel {
    private(set) var state = WitlyKnowsState<WitlyKnowsEditor>.loading
    
    @ObservationIgnored private let loader: WitlyKnowsLoader
    
    init(loader: WitlyKnowsLoader) {
        self.loader = loader
    }
    
    /// Only once: what the user is typing stays when the lock closes and opens again.
    func load() async {
        guard state.value == nil else { return }
        state = await state.updated {
            let note = WitlyKnowsNote(kind: .instructions)
            return try await WitlyKnowsEditor(note: note, saved: WitlyKnowsLoader.text(of: note, in: loader.service.notes()), loader: loader)
        }
    }
    
    func retry() async {
        state = .loading
        await load()
    }
}

struct WitlyRulesScreen: View {
    @State var model: WitlyRulesModel
    let lock: WitlyKnowsLock
    /// Gets what was saved.
    let onSaved: (String) -> Void
    
    @State private var isLeaving = false
    @Environment(\.dismiss) private var dismiss
    
    private var editor: WitlyKnowsEditor? {
        model.state.value
    }
    
    private var hasChanges: Bool {
        editor?.hasChanges == true
    }
    
    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { WitlyTokens.paper.ignoresSafeArea() }
            .witlyKnowsPrivacy(lock, title: UntranslatedL10n.screenWitlySettingsRulesTitle)
            .navigationBarTitleDisplayMode(.inline)
            // Also stops the swipe, which would lose what was typed.
            .navigationBarBackButtonHidden(hasChanges)
            .toolbar {
                if hasChanges {
                    ToolbarItem(placement: .navigation) {
                        Button { isLeaving = true } label: { WitlyPageBackIcon() }
                            .accessibilityLabel(L10n.actionBack)
                            .disabled(editor?.isSaving == true)
                    }
                }
            }
            // Back stays above the cover. From there it only leaves, without saving.
            .witlyQuestion(.init { isLeaving ? leavingQuestion : nil } set: { _ in isLeaving = false })
            // It asks something else then.
            .onChange(of: lock.isCovered) { isLeaving = false }
            // Nothing is asked for before the user has proved it's them.
            .task(id: lock.isOpen) {
                guard lock.isOpen else { return }
                await model.load()
            }
    }
    
    private var leavingQuestion: WitlyQuestion {
        var answers = [WitlyQuestion.Answer(title: L10n.actionDiscard, isDanger: true) { dismiss() }]
        if let editor, editor.canSave(behind: lock) {
            answers.insert(.init(title: L10n.actionSave) { save(editor) }, at: 0)
        }
        return .init(id: "leaving",
                     title: lock.isCovered ? UntranslatedL10n.screenWitlySettingsRulesDiscardTitle : L10n.dialogUnsavedChangesTitle,
                     message: lock.isCovered ? UntranslatedL10n.screenWitlySettingsRulesDiscardMessage : L10n.dialogUnsavedChangesDescription,
                     answers: answers,
                     wayOut: .init(title: L10n.actionCancel))
    }
    
    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView()
        case .offline:
            problem(.off, UntranslatedL10n.screenWitlyKnowsOfflineTitle, message: UntranslatedL10n.screenWitlyKnowsOfflineMessage)
        case .failed:
            problem(.none, UntranslatedL10n.screenWitlyKnowsFailedTitle)
        case .loaded(let editor):
            WitlyRulesForm(editor: editor, onCancel: cancel) { save(editor) }
        }
    }
    
    /// Asks as Back does, or what was typed would be gone without a word.
    private func cancel() {
        if hasChanges {
            isLeaving = true
        } else {
            dismiss()
        }
    }
    
    private func save(_ editor: WitlyKnowsEditor) {
        Task {
            guard let saved = await editor.save() else { return }
            onSaved(saved)
            dismiss()
        }
    }
    
    private func problem(_ mascot: WitlyMascotState, _ title: String, message: String? = nil) -> some View {
        ScrollView {
            WitlyBoardMessage(mascot: mascot, title: title, message: message, actionTitle: L10n.actionTryAgain) {
                Task { await model.retry() }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .witlySteadyButtons()
        }
    }
}

private struct WitlyRulesForm: View {
    @Bindable var editor: WitlyKnowsEditor
    let onCancel: () -> Void
    let onSave: () -> Void
    
    @FocusState private var isFocused: Bool
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                Text(UntranslatedL10n.screenWitlySettingsRulesSubtitle)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .multilineTextAlignment(.center)
                field
                VStack(alignment: .leading, spacing: 4) {
                    Text(UntranslatedL10n.screenWitlySettingsRulesFooter)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                    WitlyKnowsLengthLabel(length: editor.length)
                    saveProblem
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                VStack(spacing: 4) {
                    WitlyMainButton(title: L10n.actionSave) {
                        isFocused = false
                        onSave()
                    }
                    .disabled(!editor.canSave)
                    .accessibilityIdentifier(WitlyBoardA11yIdentifiers.saveRules)
                    WitlyTextButton(title: L10n.actionCancel, action: onCancel)
                        .disabled(editor.isSaving)
                }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.vertical, 6)
            // The page can be in a sheet, from "Why these replies?".
            .witlySteadyButtons()
        }
        .scrollDismissesKeyboard(.interactively)
    }
    
    private var field: some View {
        ZStack(alignment: .topLeading) {
            // A text field's own hint stays on one line and is cut there.
            if editor.text.isEmpty {
                Text(UntranslatedL10n.screenWitlySettingsRulesPlaceholder)
                    .foregroundStyle(WitlyTokens.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
            TextField(UntranslatedL10n.screenWitlySettingsRulesPlaceholder, text: $editor.text, prompt: Text(verbatim: ""), axis: .vertical)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityLabel(UntranslatedL10n.screenWitlySettingsRulesPlaceholder)
                .focused($isFocused)
                .disabled(editor.isSaving)
                .accessibilityIdentifier(WitlyBoardA11yIdentifiers.rulesText)
        }
        .font(WitlyTokens.Fonts.body)
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 156, alignment: .topLeading)
        .background(WitlyTokens.field, in: RoundedRectangle(cornerRadius: WitlyTokens.Radius.textBox))
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
    }
    
    @ViewBuilder
    private var saveProblem: some View {
        switch editor.saveProblem {
        case .none:
            EmptyView()
        case .failed:
            Text(UntranslatedL10n.screenWitlyKnowsSaveFailed)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.danger)
        case .addedElsewhere:
            Text(UntranslatedL10n.screenWitlyKnowsAddedElsewhere)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.ink)
        }
    }
}

// MARK: - Previews

#if DEBUG
struct WitlyRulesScreen_Previews: PreviewProvider {
    static let written = WitlyKnows.preview(service: WitlyMadeUp.rules)
    static let offline = WitlyKnows.preview(service: .init(error: URLError(.notConnectedToInternet)))
    
    static var previews: some View {
        view(written)
            .previewDisplayName("Written")
        view(offline)
            .previewDisplayName("Offline")
    }
    
    private static func view(_ knows: WitlyKnows) -> some View {
        ElementNavigationStack { WitlyRulesScreen(model: .init(loader: knows.loader), lock: knows.lock) { _ in } }
    }
}
#endif

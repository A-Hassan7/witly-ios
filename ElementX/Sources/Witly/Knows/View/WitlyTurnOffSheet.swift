//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Turn Witly off in this chat?" in the new look: what goes, to confirm. As high as its content, and with more than fits the text
/// scrolls above the buttons. At the accessibility sizes, and on an iPhone on its side where not all of it fits, the buttons scroll too, after the
/// last sentence: above fixed ones only the first would show, and somebody could delete without knowing that there is more to read.
/// Today's look is in `WitlyKnowsForgetScreen`; `WitlyKnowsForgetModel` does the same for both.
struct WitlyTurnOffSheet: View {
    let model: WitlyKnowsForgetModel
    /// Set on the pages of What Witly knows. A check from the chat or its info shows nothing from behind it.
    let lock: WitlyKnowsLock?
    
    @State private var textHeight: CGFloat = 200
    @State private var buttonsHeight: CGFloat = 100
    /// Nil until the sheet is in a window.
    @State private var room: WitlySheetRoom?
    @AccessibilityFocusState private var isTitleFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private static let fadeHeight: CGFloat = 30
    
    private var usedRoom: WitlySheetRoom {
        room ?? .current
    }
    
    /// Both heights are the same wherever the buttons stand, so this can't go back and forth.
    private var buttonsScroll: Bool {
        dynamicTypeSize.isAccessibilitySize || usedRoom.cutsOnItsSide(textHeight + buttonsHeight)
    }
    
    var body: some View {
        let words = WitlyTurnOffWords(phase: model.phase)
        // The buttons aren't in a `safeAreaInset`, and the scroll view keeps its usual bounce: both are suspected of stopping a high
        // sheet on an iPhone SE with iOS 27.3.
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    text(words)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textHeight = $0 }
                    if buttonsScroll {
                        steadyButtons(words)
                    }
                }
            }
            // On its side nothing else says that there is more: no button shows there.
            .witlyFadesWhereCut(height: usedRoom.isOnItsSide ? WitlyFadedEdges.maxHeight : Self.fadeHeight)
            if !buttonsScroll {
                steadyButtons(words)
                    .witlyTakesPulls()
            }
        }
        .modifier(Privacy(lock: lock, onClose: model.isForgetting ? nil : { dismiss() }))
        // The cover of the lock needs the room.
        .witlySheetHeight(lock?.isOpen == false ? nil : textHeight + buttonsHeight)
        .witlyReadsSheetRoom($room)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(28)
        .presentationBackground(WitlyTokens.input)
        .interactiveDismissDisabled(model.isForgetting)
        .task(id: lock?.isOpen) {
            guard lock?.isOpen != false else { return }
            await model.check()
        }
        .onChange(of: words.title) { isTitleFocused = true }
        .onChange(of: model.outcome) { dismiss() }
    }
    
    private func text(_ words: WitlyTurnOffWords) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(words.title)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)
            ForEach(words.before, id: \.self) { sentence($0) }
            if let learned = words.learned {
                important(learned)
            }
            if !words.goes.isEmpty {
                important(UntranslatedL10n.screenWitlyKnowsForgetThisGoes)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(words.goes, id: \.self) { row in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(verbatim: "•")
                                .accessibilityHidden(true)
                            Text(row)
                        }
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                    }
                }
                .padding(.leading, 6)
            }
            if let answers = words.answers {
                important(answers)
            }
            ForEach(words.after, id: \.self) { sentence($0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 13)
    }
    
    private func sentence(_ text: String) -> some View {
        Text(text)
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.muted)
    }
    
    /// What is deleted stands out.
    private func important(_ text: String) -> some View {
        Text(text)
            .font(WitlyTokens.Fonts.bodyStrong)
            .foregroundStyle(WitlyTokens.ink)
    }
    
    /// Also where they stay in place: the button stays under a finger that pulls there.
    private func steadyButtons(_ words: WitlyTurnOffWords) -> some View {
        buttons(words)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { buttonsHeight = $0 }
    }
    
    private func buttons(_ words: WitlyTurnOffWords) -> some View {
        VStack(spacing: 4) {
            switch words.button {
            case .tryAgain:
                WitlyMainButton(title: L10n.actionTryAgain) { Task { await model.tryAgain() } }
                    .accessibilityIdentifier("witly-off-try_again")
            case .turnOff(let deletes):
                WitlySteadyButton(role: deletes ? .destructive : nil) {
                    Task { await model.forget() }
                } label: {
                    WitlyMainButtonLabel(title: deletes ? UntranslatedL10n.screenWitlyOffConfirm : UntranslatedL10n.screenWitlyOffConfirmNothing,
                                         isBusy: model.isForgetting)
                }
                .buttonStyle(WitlyMainButtonStyle(isDestructive: deletes))
                .witlyWaitsUnderFirstTap(deletes)
                .disabled(model.isForgetting)
                .accessibilityIdentifier("witly-off-confirm")
            case nil:
                EmptyView()
            }
            WitlyTextButton(title: words.dismissTitle) { dismiss() }
                .disabled(model.isForgetting)
                .accessibilityIdentifier("witly-off-keep")
        }
        .witlyIsFoot(!buttonsScroll)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }
    
    private struct Privacy: ViewModifier {
        let lock: WitlyKnowsLock?
        let onClose: (() -> Void)?
        
        func body(content: Content) -> some View {
            if let lock {
                content.witlyKnowsPrivacy(lock, onClose: onClose)
            } else {
                content
            }
        }
    }
}

/// What the sheet says and offers in each phase.
struct WitlyTurnOffWords: Equatable {
    enum MainButton: Equatable {
        case turnOff(deletes: Bool)
        case tryAgain
    }
    
    let title: String
    /// The sentences before what is deleted.
    var before: [String] = []
    /// How much of what Witly learned is deleted.
    var learned: String?
    /// What is deleted when Witly has learned nothing, the saved answers of Ask Witly last.
    var goes: [String] = []
    /// How many saved answers of Ask Witly are deleted, where no list says it.
    var answers: String?
    var after: [String] = []
    /// Nil while nothing can be confirmed yet.
    var button: MainButton?
    var dismissTitle = UntranslatedL10n.screenWitlyOffKeep
    
    init(phase: WitlyKnowsForgetModel.Phase) {
        switch phase {
        case .checking:
            title = UntranslatedL10n.screenWitlyKnowsForgetChecking
        case .ready(let check), .forgetting(let check):
            title = UntranslatedL10n.screenWitlyOffTitle
            before = [UntranslatedL10n.screenWitlyOffStops]
            if check.things > 0 {
                learned = check.things == 1 ? UntranslatedL10n.screenWitlyOffLearnedOne : UntranslatedL10n.screenWitlyOffLearned(check.things)
            } else {
                goes = check.goesWithOff
            }
            answers = check.answersWithOff
            // Always: the check doesn't say whether there are any, and some can end though no saved answer goes.
            after = [UntranslatedL10n.screenWitlyOffConversations, UntranslatedL10n.screenWitlyKnowsForgetOldAnswers,
                     UntranslatedL10n.screenWitlyOffWordsStay, UntranslatedL10n.screenWitlyOffAgain]
            button = .turnOff(deletes: !check.goes(isWholeChat: true).isEmpty)
        case .failed(let reason, let confirmed):
            button = .tryAgain
            switch reason {
            case .offline:
                title = UntranslatedL10n.screenWitlyOffOffline
                before = [UntranslatedL10n.screenWitlyKnowsOfflineMessage]
            case .unconfirmed:
                title = UntranslatedL10n.screenWitlyKnowsForgetUnconfirmed
                before = [UntranslatedL10n.screenWitlyOffMaybeOff]
                // "Keep Witly on" would promise that nothing has happened.
                dismissTitle = L10n.actionClose
            case .nothingDone where confirmed == nil:
                title = UntranslatedL10n.screenWitlyKnowsForgetCheckFailed
                before = [UntranslatedL10n.screenWitlyKnowsForgetNothingForgotten]
            case .nothingDone:
                title = UntranslatedL10n.screenWitlyOffFailed
                before = [UntranslatedL10n.screenWitlyOffStillOn]
            }
        }
    }
}

// MARK: - Previews

struct WitlyTurnOffSheet_Previews: PreviewProvider, TestablePreview {
    private static let unavailable = AGChatAPIError(status: 503, detail: "")
    
    static var previews: some View {
        sheet().previewDisplayName("Several things")
        sheet().dynamicTypeSize(.accessibility3).previewDisplayName("Several things, large text")
        sheet(.init(offCheckResult: .init(code: "1", things: 1))).previewDisplayName("One thing")
        sheet(.init(offCheckResult: .init(code: "1", media: ["photo": 3], aboutYou: 2, askAnswers: 1))).previewDisplayName("Only other things")
        sheet(.init(offCheckResult: .init(code: "1"))).previewDisplayName("Nothing to delete")
        sheet(.init(isStuck: true)).previewDisplayName("Checking")
        sheet(.init(error: unavailable)).previewDisplayName("Check failed")
        sheet(.init(forgetError: unavailable)) { await $0.forget() }.previewDisplayName("Failed")
        sheet(.init(forgetError: URLError(.networkConnectionLost))) { await $0.forget() }.previewDisplayName("Unconfirmed")
        sheet(.init(error: URLError(.notConnectedToInternet))).previewDisplayName("Offline")
    }
    
    static func sheet(_ service: WitlyPreviewContextService = .samples,
                      then: @escaping (WitlyKnowsForgetModel) async -> Void = { _ in }) -> some View {
        let model = WitlyKnows.preview(service: service).loader.turnOffModel(roomID: "!sam:example.com")
        return WitlyTurnOffSheet(model: model, lock: nil)
            .background(WitlyTokens.input)
            .task {
                await model.check()
                await then(model)
            }
    }
}

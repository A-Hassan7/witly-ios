//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What a `WitlyChatSwitch` shows over the page: the question before it is switched off, and why switching on didn't work.
struct WitlyTurnOffPresenter: ViewModifier {
    @Bindable var chatSwitch: WitlyChatSwitch
    
    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $chatSwitch.check) { model in
                WitlyTurnOffDialog(model: model) { chatSwitch.check = nil }
                    .presentationBackground(.clear)
            }
            .alert(chatSwitch.problem?.turnOnTitle ?? "", isPresented: .init { chatSwitch.problem != nil } set: { _ in chatSwitch.problem = nil }) {
                Button(L10n.actionTryAgain) {
                    Task { await chatSwitch.turnOn() }
                }
                Button(L10n.actionClose, role: .cancel) { }
            } message: {
                Text(chatSwitch.problem?.turnOnMessage ?? "")
            }
    }
}

/// "Turn off Witly in this chat?" The server first says what would go, and only that is confirmed. There is no Undo.
struct WitlyTurnOffDialog: View {
    let model: WitlyKnowsForgetModel
    let onClose: () -> Void
    
    private var failure: WitlyKnowsForgetModel.Failure? {
        if case .failed(let failure, _) = model.phase {
            failure
        } else {
            nil
        }
    }
    
    var body: some View {
        ZStack {
            WitlyTokens.scrim
                .ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                // Only text that is too large for the screen scrolls. The buttons always show.
                ViewThatFits(in: .vertical) {
                    question
                    ScrollView { question.padding(.top, 12).padding(.bottom, 28) }
                        .scrollIndicatorsFlash(onAppear: true)
                        .mask { fade }
                        .padding(.top, -12)
                }
                buttons
            }
            .multilineTextAlignment(.center)
            .padding(EdgeInsets(top: 22, leading: 16, bottom: 12, trailing: 16))
            .background(WitlyTokens.paper, in: .rect(cornerRadius: WitlyTokens.Radius.dialog))
            .frame(maxWidth: 354)
            .padding(WitlyTokens.Space.screenEdge)
        }
        .task { await model.check() }
        .onChange(of: model.outcome) {
            // Without an answer it stays, to try again or close.
            if model.outcome == .turnedOff {
                onClose()
            }
        }
    }
    
    /// Shows that the text goes on.
    private var fade: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 12)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
        }
    }
    
    private var question: some View {
        VStack(spacing: 12) {
            Text(failure?.turnOffTitle ?? UntranslatedL10n.screenWitlyChatTurnOffTitle)
                .font(WitlyTokens.Fonts.dialogTitle)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            Text(failure?.turnOffMessage ?? UntranslatedL10n.screenWitlyChatTurnOffMessage)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
        }
        .frame(maxWidth: .infinity)
    }
    
    private var buttons: some View {
        VStack(spacing: 4) {
            if failure != nil {
                WitlyBigButton(title: L10n.actionTryAgain) { Task { await model.tryAgain() } }
                    .accessibilityIdentifier("witly-off-try_again")
            } else {
                WitlyBigButton(title: UntranslatedL10n.screenWitlyOffConfirmNothing, isDestructive: true, isBusy: !isReady) {
                    Task { await model.forget() }
                }
                .accessibilityIdentifier("witly-off-confirm")
            }
            // "Cancel" would promise that nothing has happened.
            WitlyTextButton(title: failure == .unconfirmed ? L10n.actionClose : L10n.actionCancel, action: onClose)
                .disabled(model.isForgetting)
                .accessibilityIdentifier("witly-off-keep")
        }
    }
    
    private var isReady: Bool {
        if case .ready = model.phase {
            true
        } else {
            false
        }
    }
}

private extension WitlyKnowsForgetModel.Failure {
    var turnOffTitle: String {
        switch self {
        case .offline: UntranslatedL10n.screenWitlyKnowsForgetOffline
        case .unconfirmed: UntranslatedL10n.screenWitlyKnowsForgetUnconfirmed
        case .nothingDone: UntranslatedL10n.screenWitlyOffFailed
        }
    }
    
    var turnOffMessage: String {
        switch self {
        case .offline: UntranslatedL10n.screenWitlyKnowsOfflineMessage
        case .unconfirmed: UntranslatedL10n.screenWitlyOffMaybeOff
        case .nothingDone: UntranslatedL10n.screenWitlyOffStillOn
        }
    }
    
    var turnOnTitle: String {
        self == .nothingDone ? UntranslatedL10n.screenWitlyOffTurnOnFailed : turnOffTitle
    }
    
    var turnOnMessage: String {
        switch self {
        case .offline: turnOffMessage
        case .unconfirmed: UntranslatedL10n.screenWitlyOffMaybeOn
        case .nothingDone: UntranslatedL10n.screenWitlyOffStillOff
        }
    }
}

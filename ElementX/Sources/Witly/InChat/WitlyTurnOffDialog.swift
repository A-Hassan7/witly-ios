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
                WitlyFadingScrollView { question }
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

/// As high as its content. Only when there is no room for that it scrolls, and fades where the content goes on.
private struct WitlyFadingScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    
    /// About a line and a half, so that it always lies on some text.
    @ScaledMetric(relativeTo: .body) private var fadeHeight: CGFloat = 32
    /// Where the content is in the visible part.
    @State private var frame = CGRect.zero
    @State private var visibleHeight = CGFloat.zero
    
    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView) } action: { frame = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: frame.height)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { visibleHeight = $0 }
        .mask {
            VStack(spacing: 0) {
                fade(from: .top, isShown: frame.minY < -1)
                Color.black
                fade(from: .bottom, isShown: frame.maxY > visibleHeight + 1)
            }
        }
    }
    
    private func fade(from edge: UnitPoint, isShown: Bool) -> some View {
        LinearGradient(colors: [isShown ? .clear : .black, .black], startPoint: edge, endPoint: edge == .top ? .bottom : .top)
            .frame(height: min(fadeHeight, visibleHeight / 3))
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

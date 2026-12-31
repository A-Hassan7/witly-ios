//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// Native alert offering to share one diagnostics report. Buttons own all changes of the report: closing
    /// the alert alone never discards the draft.
    func witlyDiagnosticsAlert(prompt: WitlyDiagnosticsPrompt?,
                               share: @escaping () -> Void,
                               dismiss: @escaping () -> Void) -> some View {
        modifier(WitlyDiagnosticsAlert(prompt: prompt, share: share, dismiss: dismiss))
    }
}

/// Which alert is open. SwiftUI only opens one when `isPresented` turns from `false` to `true`. A report can be on its way and
/// answered before SwiftUI draws again, so the answer needs its own way through `false`, or its alert never shows.
@Observable
final class WitlyDiagnosticsAlertState {
    var isPresented = false
    /// Stays until the next alert, so that the words don't change while an alert closes.
    private(set) var prompt: WitlyDiagnosticsPrompt?
    private let pause: Duration
    
    init(pause: Duration = .milliseconds(500)) {
        self.pause = pause
    }
    
    /// Runs once for every new prompt. A newer one cancels it.
    func show(_ prompt: WitlyDiagnosticsPrompt?) async {
        isPresented = false
        guard let prompt, prompt.phase != .sending else { return }
        
        if self.prompt != nil { // UIKit opens no alert while the last one closes.
            try? await Task.sleep(for: pause)
        }
        guard !Task.isCancelled else { return }
        self.prompt = prompt
        isPresented = true
    }
}

private struct WitlyDiagnosticsAlert: ViewModifier {
    let prompt: WitlyDiagnosticsPrompt?
    let share: () -> Void
    let dismiss: () -> Void
    
    @State private var alert = WitlyDiagnosticsAlertState()
    
    func body(content: Content) -> some View {
        content.alert(title, isPresented: $alert.isPresented) {
            switch alert.prompt?.phase {
            case .offer:
                Button(UntranslatedL10n.screenWitlyDiagnosticsShare, action: share)
                Button(L10n.actionNotNow, role: .cancel, action: dismiss)
            case .notSent:
                Button(L10n.actionTryAgain, action: share)
                Button(L10n.actionNotNow, role: .cancel, action: dismiss)
            default:
                Button(L10n.actionOk, role: .cancel, action: dismiss)
            }
        } message: {
            Text(message)
        }
        .task(id: prompt) { await alert.show(prompt) }
        // The task doesn't run on a page that was left, so an alert that opened during a back swipe would stay.
        .onDisappear { alert.isPresented = false }
    }
    
    private var title: String {
        switch alert.prompt?.phase {
        case .notSent: UntranslatedL10n.screenWitlyDiagnosticsNotSentTitle
        case .sent: UntranslatedL10n.screenWitlyDiagnosticsSentTitle
        default: UntranslatedL10n.screenWitlyDiagnosticsOfferTitle
        }
    }
    
    private var message: String {
        switch alert.prompt?.phase {
        case .notSent: UntranslatedL10n.screenWitlyDiagnosticsNotSentMessage
        case .sent: UntranslatedL10n.screenWitlyDiagnosticsSentMessage
        default: UntranslatedL10n.screenWitlyDiagnosticsOfferMessage
        }
    }
}

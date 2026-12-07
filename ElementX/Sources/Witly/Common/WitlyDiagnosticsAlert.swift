//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// Native alert offering to share one diagnostics report. Buttons own all state changes, so the
    /// presentation binding never writes back (which would otherwise discard the draft mid-send).
    func witlyDiagnosticsAlert(prompt: WitlyDiagnosticsPrompt?,
                               share: @escaping () -> Void,
                               dismiss: @escaping () -> Void) -> some View {
        modifier(WitlyDiagnosticsAlert(prompt: prompt, share: share, dismiss: dismiss))
    }
}

private struct WitlyDiagnosticsAlert: ViewModifier {
    let prompt: WitlyDiagnosticsPrompt?
    let share: () -> Void
    let dismiss: () -> Void
    
    private var isPresented: Binding<Bool> {
        Binding(get: { prompt != nil && prompt?.phase != .sending }, set: { _ in })
    }
    
    func body(content: Content) -> some View {
        content.alert(title, isPresented: isPresented) {
            switch prompt?.phase {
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
    }
    
    private var title: String {
        switch prompt?.phase {
        case .notSent: UntranslatedL10n.screenWitlyDiagnosticsNotSentTitle
        case .sent: UntranslatedL10n.screenWitlyDiagnosticsSentTitle
        default: UntranslatedL10n.screenWitlyDiagnosticsOfferTitle
        }
    }
    
    private var message: String {
        switch prompt?.phase {
        case .notSent: UntranslatedL10n.screenWitlyDiagnosticsNotSentMessage
        case .sent: UntranslatedL10n.screenWitlyDiagnosticsSentMessage
        default: UntranslatedL10n.screenWitlyDiagnosticsOfferMessage
        }
    }
}

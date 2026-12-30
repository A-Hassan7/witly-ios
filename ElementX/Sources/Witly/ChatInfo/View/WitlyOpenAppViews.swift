//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension View {
    /// Puts "Open WhatsApp" with its quiet line under the buttons of Element's page of a person. Nothing without the app.
    @ViewBuilder
    func witlyOpenApp(_ link: WitlyOtherAppLink?) -> some View {
        if let link, link.isInstalled {
            VStack(spacing: 8) {
                self
                WitlyOpenAppFormButton(link: link)
            }
        } else {
            self
        }
    }
}

/// Looks like the buttons above it, which are Element's.
private struct WitlyOpenAppFormButton: View {
    let link: WitlyOtherAppLink
    
    var body: some View {
        Button {
            Task { await link.open() }
        } label: {
            CompoundIcon(\.arrowUpRight)
        }
        .buttonStyle(FormActionButtonStyle(title: link.title))
        .accessibilityLabel(link.title)
        .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.openApp)
        
        Text(link.note)
            .font(.compound.bodySM)
            .foregroundStyle(.compound.textSecondary)
            .multilineTextAlignment(.center)
            .textCase(.none)
            .fixedSize(horizontal: false, vertical: true)
    }
}

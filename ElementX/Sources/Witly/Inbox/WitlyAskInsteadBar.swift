//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Ask Witly instead", below a search for a chat and above the keyboard. It is there whatever was found.
struct WitlyAskInsteadBar: View {
    @Environment(\.witlyAccent) private var accent
    
    /// As it stands in the field.
    let query: String
    /// Opens Ask Witly with these words in its field, see `WitlyAssistant.ask(_:)`.
    let onAskWitly: (_ question: String) -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            WitlyTokens.edge
                .frame(height: 1)
            Button { onAskWitly(query.trimmingCharacters(in: .whitespacesAndNewlines)) } label: {
                HStack(spacing: 11) {
                    WitlyMascotView(.idea, size: 28)
                        .accessibilityHidden(true)
                    Text(UntranslatedL10n.screenWitlyInboxNoHitsAsk)
                        .font(WitlyTokens.Fonts.heading)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    CompoundIcon(\.chevronRight, size: .xSmall, relativeTo: WitlyTokens.Fonts.heading)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(accent.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .frame(minHeight: 48)
                .background(WitlyTokens.soft, in: .rect(cornerRadius: 24))
                .contentShape(.rect(cornerRadius: 24))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(WitlyInboxA11yIdentifiers.askInstead)
            .padding(.vertical, 7)
            .padding(.horizontal, 14)
        }
        .background(WitlyTokens.paper, ignoresSafeAreaEdges: .bottom)
        .witlyIsFoot()
    }
}

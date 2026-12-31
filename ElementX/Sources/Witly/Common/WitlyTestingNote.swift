//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What Privacy policy and Terms open while Witly is tested, before there are any.
struct WitlyTestingNote: View {
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 340
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                Text(UntranslatedL10n.screenWitlySettingsTestingTitle)
                    .font(WitlyTokens.Fonts.dialogTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Group {
                    Text(UntranslatedL10n.screenWitlySettingsTestingVersion)
                    Text(UntranslatedL10n.screenWitlySettingsTestingReads)
                    Text(UntranslatedL10n.screenWitlySettingsTestingLock)
                }
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
                .fixedSize(horizontal: false, vertical: true)
                WitlyMainButton(title: L10n.actionDone) { dismiss() }
                    .padding(.top, 4)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22)
            .padding(.top, 28)
            .padding(.bottom, 8)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { WitlyTokens.paper.ignoresSafeArea() }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }
}

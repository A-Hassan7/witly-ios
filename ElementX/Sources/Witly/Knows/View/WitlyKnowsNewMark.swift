//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// On a line that the user hasn't seen before, together with `witlyKnowsNewTint`.
struct WitlyKnowsNewMark: View {
    var body: some View {
        Text(UntranslatedL10n.screenWitlyKnowsNew)
            .font(.compound.bodySMSemibold)
            .foregroundStyle(WitlyBrand.colorScheme.onAccent)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(WitlyBrand.colorScheme.accent, in: Capsule())
            .fixedSize()
    }
}

/// Beside a way in, when something behind the lock is new. It doesn't say what.
struct WitlyKnowsNewDot: View {
    @ScaledMetric private var size = 9.0
    
    var body: some View {
        Circle()
            .fill(WitlyBrand.colorScheme.accent)
            .frame(width: size, height: size)
            .accessibilityElement()
            .accessibilityLabel(UntranslatedL10n.screenWitlyKnowsNew)
    }
}

extension View {
    /// The soft fill of a row that is new.
    @ViewBuilder
    func witlyKnowsNewTint(_ isNew: Bool) -> some View {
        if isNew {
            // On the row's own content, as the row sets its background itself.
            background {
                WitlyBrand.colorScheme.accentTint
                    .overlay(alignment: .leading) {
                        WitlyBrand.colorScheme.accent.frame(width: 3)
                    }
            }
        } else {
            self
        }
    }
}

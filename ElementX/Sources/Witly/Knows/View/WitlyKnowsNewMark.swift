//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// On a line that the user hasn't seen before, together with `witlyKnowsNewTint`.
struct WitlyKnowsNewMark: View {
    @Environment(\.witlyKnowsLook) private var look
    
    var body: some View {
        Text(UntranslatedL10n.screenWitlyKnowsNew)
            .font(.compound.bodySMSemibold)
            .foregroundStyle(look.onFill)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(look.fill, in: Capsule())
            .fixedSize()
    }
}

/// Beside a way in, when something behind the lock is new. It doesn't say what.
/// The new look has it only there, and not on the pages themselves.
struct WitlyKnowsNewDot: View {
    @Environment(\.witlyKnowsLook) private var look
    @ScaledMetric private var size = 9.0
    @ScaledMetric private var newSize = 8.0
    
    var body: some View {
        Circle()
            .fill(look.isNew ? look.accentText : look.fill)
            .frame(width: look.isNew ? newSize : size, height: look.isNew ? newSize : size)
            .accessibilityElement()
            .accessibilityLabel(UntranslatedL10n.screenWitlyKnowsNew)
    }
}

extension View {
    /// The soft fill of a row that is new.
    func witlyKnowsNewTint(_ isNew: Bool) -> some View {
        modifier(WitlyKnowsNewTint(isNew: isNew))
    }
}

private struct WitlyKnowsNewTint: ViewModifier {
    let isNew: Bool
    
    @Environment(\.witlyKnowsLook) private var look
    
    func body(content: Content) -> some View {
        if isNew {
            // On the row's own content, as the row sets its background itself.
            content.background {
                look.tint
                    .overlay(alignment: .leading) {
                        (look.isNew ? look.accentText : look.fill).frame(width: 3)
                    }
            }
        } else {
            content
        }
    }
}

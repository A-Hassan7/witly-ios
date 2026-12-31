//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Back, on a page with a title of its own in place of a navigation bar.
struct WitlyBackButton: View {
    @Environment(\.witlyAccent) private var accent
    
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            CompoundIcon(\.chevronLeft)
                // As the buttons at the other end of the title. More leaves no room for it.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(accent.text)
                .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.actionBack)
        .accessibilityIdentifier("witly-back")
    }
}

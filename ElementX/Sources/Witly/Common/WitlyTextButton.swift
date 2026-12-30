//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A quiet button of the redesign that is only text, in the user's colour unless it deletes something. As wide as what it stands in, unless it is small.
struct WitlyTextButton: View {
    @Environment(\.witlyAccent) private var accent
    
    let title: String
    /// Among text, such as under an answer.
    var isSmall = false
    /// For what deletes something.
    var isDestructive = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(isSmall ? WitlyTokens.Fonts.note.weight(.semibold) : WitlyTokens.Fonts.bodyStrong)
                .multilineTextAlignment(isSmall ? .leading : .center)
                .foregroundStyle(isDestructive ? WitlyTokens.danger : accent.text)
                .padding(.vertical, isSmall ? 0 : 8)
                .frame(maxWidth: isSmall ? nil : .infinity, minHeight: WitlyTokens.tapSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

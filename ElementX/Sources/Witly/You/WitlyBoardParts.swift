//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Under the main button of a page, or alone. The main one is `WitlyMainButton`.
struct WitlyBoardQuietButton: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.isEnabled) private var isEnabled
    
    let title: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(isEnabled ? accent.text : WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .padding(.vertical, 9)
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(.capsule)
        }
        .buttonStyle(WitlyBoardPressedStyle())
    }
}

/// The mascot in the middle of a page with nothing else to show.
struct WitlyBoardMessage: View {
    let mascot: WitlyMascotState
    var size: CGFloat = 84
    let title: String
    var message: String?
    let actionTitle: String
    let action: () -> Void
    
    var body: some View {
        VStack(spacing: 10) {
            WitlyMascotView(mascot, size: size)
            VStack(spacing: 10) {
                Text(title)
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                if let message {
                    Text(message)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            WitlyBoardQuietButton(title: actionTitle, action: action)
        }
        .padding(.horizontal, 14)
        .padding(.top, 20)
        .frame(maxWidth: .infinity)
    }
}

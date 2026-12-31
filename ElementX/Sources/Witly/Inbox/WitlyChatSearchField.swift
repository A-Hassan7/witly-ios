//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The field for a chat's name, on Find a chat and, before iOS 26, in Chats.
struct WitlyChatSearchField: View {
    @Environment(\.witlyAccent) private var accent
    
    @Binding var text: String
    let prompt: String
    @FocusState.Binding var isFocused: Bool
    
    var body: some View {
        HStack(spacing: 8) {
            CompoundIcon(\.search, size: .small, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
                .accessibilityHidden(true)
            TextField(text: $text, prompt: Text(prompt).foregroundStyle(WitlyTokens.muted)) {
                Text(prompt)
            }
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .focused($isFocused)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .frame(minHeight: WitlyTokens.tapSize)
            .accessibilityIdentifier(WitlyInboxA11yIdentifiers.search)
            
            if !text.isEmpty {
                // The cursor stays.
                Button { text = "" } label: {
                    CompoundIcon(\.close, size: .custom(18), relativeTo: WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(UntranslatedL10n.screenWitlySettingsFindClear)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 0)
        .background(WitlyTokens.field, in: .capsule)
        .overlay {
            Capsule().strokeBorder(accent.text, lineWidth: isFocused ? 2 : 0)
        }
        .contentShape(.capsule)
        .onTapGesture { isFocused = true }
    }
}

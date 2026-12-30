//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Not for merging. Fields that hold a word, to see what a tap selects.
final class WitlyMadeUpTypingProbeScreen: WitlyMadeUpScreen {
    override class var name: String {
        "typing_probe"
    }
    
    override var view: AnyView {
        AnyView(WitlyTypingProbe())
    }
}

private struct WitlyTypingProbe: View {
    @State private var plain = "karokex"
    @State private var known = "karaoke"
    @State private var uncorrected = "karokex"
    @State private var focusing = "karokex"
    @State private var tall = "karokex"
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack(spacing: 24) {
            TextField("plain", text: $plain)
                .accessibilityIdentifier("probe-plain")
            TextField("known", text: $known)
                .accessibilityIdentifier("probe-known")
            TextField("uncorrected", text: $uncorrected)
                .autocorrectionDisabled()
                .accessibilityIdentifier("probe-uncorrected")
            // As the search field in Chats.
            HStack(spacing: 0) {
                TextField("focusing", text: $focusing)
                    .focused($isFocused)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("probe-focusing")
            }
            .contentShape(.rect)
            .onTapGesture { isFocused = true }
            // As the field in Ask Witly.
            TextField("tall", text: $tall, axis: .vertical)
                .accessibilityIdentifier("probe-tall")
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 80)
    }
}
#endif

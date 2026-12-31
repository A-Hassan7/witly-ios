//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Makes a `ShareLink` a `WitlySteadyButton` with Element's look of a second button. A tap gesture beside the `ShareLink`, which is how Element
/// notices the press, says nothing when the finger rested or slipped a little, though the page to share still opens. Here it is one press.
struct WitlySteadyShareStyle: PrimitiveButtonStyle {
    /// Together with the page to share, which can still be closed without sharing.
    let onPress: () -> Void
    
    func makeBody(configuration: Configuration) -> some View {
        WitlySteadyButton(role: configuration.role) {
            configuration.trigger()
            onPress()
        } label: {
            configuration.label
        }
        .buttonStyle(.compound(.secondary))
    }
}

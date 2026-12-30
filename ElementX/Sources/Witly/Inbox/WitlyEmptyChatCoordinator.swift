//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The side beside the chats while none is open, on an iPad with the bottom bar. In place of Element's `PlaceholderScreenCoordinator`.
final class WitlyEmptyChatCoordinator: CoordinatorProtocol {
    func toPresentable() -> AnyView {
        AnyView(WitlyEmptyChatView())
    }
}

private struct WitlyEmptyChatView: View {
    var body: some View {
        WitlyMascotView(.rest, size: 98)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.compound.bgCanvasDefault)
            .ignoresSafeArea(edges: .top) // Stays in the middle under a navigation bar, like Element's.
            .ignoresSafeArea(.keyboard)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Compound
import SwiftUI

/// Every state of every mascot, still, with the drawing's names, to compare with the drawing.
final class WitlyMadeUpMascotsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "mascots"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpMascotsView())
    }
}

private struct WitlyMadeUpMascotsView: View {
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(WitlyMascotState.allCases, id: \.self) { state in
                    row(state.rawValue) { WitlyMascotView(state, size: 64) }
                }
                row("welcome") { WitlyMascotView(.idea, size: 64, isOnAccent: true) }
                    .foregroundStyle(accent.onFill)
                    .background(accent.fill, in: .rect(cornerRadius: WitlyTokens.Radius.tile))
            }
            .padding(WitlyTokens.Space.screenEdge)
        }
        .foregroundStyle(WitlyTokens.ink)
        .background(WitlyTokens.paper)
    }
    
    private func row(_ name: String, @ViewBuilder mascot: @escaping () -> some View) -> some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.compound.bodyXS)
                .frame(width: 52)
            ForEach(WitlyMascot.allCases) { choice in
                mascot()
                    .environment(\.witlyMascot, choice)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
#endif

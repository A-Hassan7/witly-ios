//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The faces of the mascot, with the drawing's names.
nonisolated enum WitlyMascotState: String, CaseIterable, Sendable {
    /// Resting.
    case rest
    /// Got an idea.
    case idea
    /// Thinking.
    case think
    /// All read.
    case read
    /// Found nothing.
    case none
    /// No signal.
    case off
    /// Locked.
    case lock
    /// Taking the hint: Witly is off in this chat, or the credits are used up.
    case doze
}

/// The mascots to choose from under Look, in this order. The raw values are the drawing's names.
nonisolated enum WitlyMascot: String, CaseIterable, Identifiable, Sendable {
    case dub = "dubB"
    case bloom
    case kit = "dub1"
    case mochi = "mochi1"
    
    var id: String {
        rawValue
    }
    
    /// The same in every language.
    var name: String {
        switch self {
        case .dub: "Dub"
        case .bloom: "Bloom"
        case .kit: "Kit"
        case .mochi: "Mochi"
        }
    }
}

extension EnvironmentValues {
    /// The one the user chose.
    @Entry var witlyMascot: WitlyMascot = .dub
}

/// The mascot the user chose, in their colour. VoiceOver skips it: what it means has to be said in words beside it.
struct WitlyMascotView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyMascot) private var mascot
    
    let state: WitlyMascotState
    let size: CGFloat
    /// Whether it moves. Only one on a screen does, and none with Reduce Motion.
    let isAnimated: Bool
    /// On a page filled with the accent, as Welcome is, where the body is cream.
    let isOnAccent: Bool
    /// The mascot has the colours of this theme's main button. For the pages before the redesign's colours, which have another accent.
    let scheme: WitlyColorScheme?
    
    init(_ state: WitlyMascotState, size: CGFloat, isAnimated: Bool = false, isOnAccent: Bool = false, scheme: WitlyColorScheme? = nil) {
        self.state = state
        self.size = size
        self.isAnimated = isAnimated
        self.isOnAccent = isOnAccent
        self.scheme = scheme
    }
    
    var body: some View {
        content
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var content: some View {
        if isAnimated, !reduceMotion {
            // A new state or mascot starts its movement from the beginning.
            WitlyMovingMascot(drawing: drawing).id("\(mascot.rawValue) \(state.rawValue)")
        } else {
            Canvas { drawing(nil).draw(in: $0, size: $1) }
        }
    }
    
    private func drawing(_ time: TimeInterval?) -> WitlyMascotDrawing {
        .init(mascot: mascot, state: state,
              bodyColor: isOnAccent ? WitlyTokens.OnAccent.mascotBody : scheme?.accent ?? accent.fill,
              faceColor: isOnAccent ? WitlyTokens.OnAccent.mascotFace : scheme?.onAccent ?? accent.onFill,
              time: time)
    }
}

private struct WitlyMovingMascot: View {
    @State private var start = Date.now
    
    let drawing: (TimeInterval?) -> WitlyMascotDrawing
    
    var body: some View {
        // The movements are slow and small, so half of the usual rate is smooth enough and saves power.
        SwiftUI.TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            Canvas { drawing(max(0, timeline.date.timeIntervalSince(start))).draw(in: $0, size: $1) }
        }
    }
}

// MARK: - Previews

struct WitlyMascotView_Previews: PreviewProvider {
    static var previews: some View {
        Grid {
            ForEach(WitlyMascotState.allCases, id: \.self) { state in
                GridRow {
                    ForEach(WitlyMascot.allCases) { mascot in
                        WitlyMascotView(state, size: 64).environment(\.witlyMascot, mascot)
                    }
                }
            }
        }
    }
}

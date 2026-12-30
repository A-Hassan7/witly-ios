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
}

extension EnvironmentValues {
    /// The one the user chose.
    @Entry var witlyMascot: WitlyMascot = .dub
}

/// The mascot. A placeholder until the real faces come: every state and every mascot shows the same still outline.
struct WitlyMascotView: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyMascot) private var mascot
    
    let state: WitlyMascotState
    let size: CGFloat
    /// Whether it moves. Only one on a screen does, and none with Reduce Motion.
    let isAnimated: Bool
    /// On a page filled with the accent, as Welcome is, where the body is cream.
    let isOnAccent: Bool
    
    init(_ state: WitlyMascotState, size: CGFloat, isAnimated: Bool = false, isOnAccent: Bool = false) {
        self.state = state
        self.size = size
        self.isAnimated = isAnimated
        self.isOnAccent = isOnAccent
    }
    
    var body: some View {
        Image(asset: Asset.witlyDub)
            .resizable()
            .foregroundStyle(isOnAccent ? WitlyTokens.OnAccent.mascotBody : accent.fill)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

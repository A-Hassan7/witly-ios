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

/// Dub, or the mascot the user chose. A placeholder: every state shows the same outline until the real faces come.
/// Screens can place it now, as neither its size nor its parameters change then.
struct WitlyMascotView: View {
    @Environment(\.witlyAccent) private var accent
    
    let state: WitlyMascotState
    var size: CGFloat = 48
    /// Whether it moves, as the large ones do. It keeps still with Reduce Motion.
    var isAnimated = false
    
    init(_ state: WitlyMascotState, size: CGFloat = 48, isAnimated: Bool = false) {
        self.state = state
        self.size = size
        self.isAnimated = isAnimated
    }
    
    var body: some View {
        Image(asset: Asset.witlyDub)
            .resizable()
            .foregroundStyle(accent.fill)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

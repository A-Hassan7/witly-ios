//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The mascot with the logos of the three apps around it, each a little turned: `.welcomeApps` of the drawing. The logos have
/// the same size and the same distance from the mascot at every size of it. VoiceOver skips all of it.
struct WitlyAppsAroundMascot: View {
    /// What the logos take beside and above the mascot. The drawing is 196 by 150 around a mascot of 96.
    nonisolated static let room = CGSize(width: 100, height: 54)
    
    let state: WitlyMascotState
    let size: CGFloat
    /// The mascot in this theme's accent, see `WitlyMascotView`.
    var scheme: WitlyColorScheme?
    /// A thin ring around each logo in dark, where a dark disc is hard to see.
    var hasRingsInDark = false
    
    @Environment(\.colorScheme) private var colorScheme
    
    private var width: CGFloat {
        size + Self.room.width
    }
    
    private var height: CGFloat {
        size + Self.room.height
    }
    
    var body: some View {
        ZStack {
            logo(.whatsapp, angle: -12, x: 20, y: 44)
            WitlyMascotView(state, size: size, isAnimated: true, scheme: scheme)
                .position(x: width / 2, y: height / 2)
            logo(.instagram, angle: 11, x: width - 20, y: 28)
            logo(.slack, angle: -7, x: width - 36, y: height - 20)
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
    
    private func logo(_ app: WitlyPlatformIdentity, angle: Double, x: CGFloat, y: CGFloat) -> some View {
        WitlyAppLogo(platform: app, size: 40)
            .overlay {
                if hasRingsInDark, colorScheme == .dark {
                    Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1)
                }
            }
            .rotationEffect(.degrees(angle))
            .shadow(color: .black.opacity(0.07), radius: 6, y: 4)
            .position(x: x, y: y)
    }
}

/// Dub in the middle of Welcome, as large as the words and buttons leave room for, and gone if that is too little.
struct WitlyWelcomeMascot: View {
    var body: some View {
        GeometryReader { geometry in
            if let size = Self.size(in: geometry.size) {
                WitlyAppsAroundMascot(state: .idea, size: size, scheme: WitlyBrand.colorScheme, hasRingsInDark: true)
                    .environment(\.witlyMascot, .dub)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
    
    /// Nil if there is no room for the smallest.
    nonisolated static func size(in space: CGSize) -> CGFloat? {
        let room = WitlyAppsAroundMascot.room
        let size = min(184, space.width - room.width, space.height - room.height)
        return size < 96 ? nil : size
    }
}

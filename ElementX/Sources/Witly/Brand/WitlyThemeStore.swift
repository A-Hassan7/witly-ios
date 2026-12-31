//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import Foundation
import Observation
import SwiftUI
import UIKit

extension Notification.Name {
    /// Posted whenever the active theme changes, for UIKit consumers that can't rely on the
    /// Observation framework (e.g. `TimelineTableViewController`'s background view). SwiftUI code
    /// should read `WitlyBrand.colorScheme` (or `WitlyThemeStore.shared.current`) directly instead —
    /// that already updates reactively via `@Observable`.
    static let witlyThemeDidChange = Notification.Name("uk.agchat.witly.themeDidChange")
}

/// Owns the active `WitlyColorScheme` and persists the user's choice across launches.
///
/// `select(_:)` is the single entry point for changing the theme — it persists the choice, re-colors
/// Compound's tokens via `WitlyCompoundHook`, and notifies UIKit observers, so callers never need to
/// touch more than one of those three concerns by hand.
///
/// With the redesign's Look page switched on, the choice is made and kept in `WitlyLook`, and this only follows it.
/// While that page is off, `WitlyLook` follows the theme that is chosen here.
@MainActor
@Observable
final class WitlyThemeStore {
    static let shared = WitlyThemeStore()
    
    private(set) var current: WitlyColorScheme
    
    private static let storageKey = "witly.theme.id"
    
    @ObservationIgnored private let defaults: UserDefaults
    /// Follows today's themes. Nil with the Look page, where it is the other way round.
    @ObservationIgnored private let follower: WitlyLook?
    
    init(look: WitlyLook = .shared, showsLook: Bool = WitlyRedesign.showsLook, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        follower = showsLook ? nil : look
        let savedID = defaults.string(forKey: Self.storageKey)
        let initial = showsLook ? WitlyColorScheme(look.accent) : WitlyColorScheme.all.first { $0.id == savedID } ?? .violet
        current = initial
        follower?.follow(initial)
        WitlyCompoundHook.apply(initial, colors: Color.compound, uiColors: UIColor.compound)
        
        if showsLook {
            look.accentDidChange = { [weak self] accent in
                self?.show(WitlyColorScheme(accent))
                // Element gives its windows this colour only when it makes them.
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    scene.windows.forEach { $0.tintColor = .compound.textActionPrimary }
                }
            }
        }
    }
    
    /// Switches the active theme, persists the choice, and immediately re-colors the running UI.
    func select(_ scheme: WitlyColorScheme) {
        assert(current.redesign == nil, "The four colours are chosen with WitlyLook.select")
        defaults.set(scheme.id, forKey: Self.storageKey)
        show(scheme)
    }
    
    private func show(_ scheme: WitlyColorScheme) {
        current = scheme
        follower?.follow(scheme)
        WitlyCompoundHook.apply(scheme, colors: Color.compound, uiColors: UIColor.compound)
        NotificationCenter.default.post(name: .witlyThemeDidChange, object: scheme)
    }
}

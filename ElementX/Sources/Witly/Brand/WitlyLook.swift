//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The mascot and the colour that the user chose under Look. Kept on the phone, for whoever is signed in.
///
/// Light or dark isn't here: that is Element's `AppSettings.appAppearance`.
@Observable
final class WitlyLook {
    static let shared: WitlyLook = {
        #if DEBUG
        if ProcessInfo.isRunningUITests {
            return madeUp(mascot: ProcessInfo.witlySetting("WITLY_MASCOT"), colour: ProcessInfo.witlySetting("WITLY_COLOUR"))
        }
        #endif
        return WitlyLook(defaults: .standard)
    }()
    
    private(set) var mascot: WitlyMascot
    private(set) var accent: WitlyAccent
    
    /// Set by `WitlyThemeStore`, which gives the colour to everything that can't read it here.
    @ObservationIgnored var accentDidChange: ((WitlyAccent) -> Void)?
    
    @ObservationIgnored private let defaults: UserDefaults?
    
    private static let mascotKey = "witly.mascot"
    /// Where `WitlyThemeStore` keeps today's theme, so that a choice made there counts here.
    private static let accentKey = "witly.theme.id"
    
    /// Nothing is kept without `defaults`, as for a preview.
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        mascot = defaults?.string(forKey: Self.mascotKey).flatMap(WitlyMascot.init) ?? .dub
        accent = Self.accent(saved: defaults?.string(forKey: Self.accentKey))
    }
    
    func select(_ mascot: WitlyMascot) {
        self.mascot = mascot
        defaults?.set(mascot.rawValue, forKey: Self.mascotKey)
    }
    
    func select(_ accent: WitlyAccent) {
        self.accent = accent
        defaults?.set(accent.rawValue, forKey: Self.accentKey)
        accentDidChange?(accent)
    }
    
    #if DEBUG
    /// For made-up screens: always the same, unless it is started with `WITLY_MASCOT=mochi1` or `WITLY_COLOUR=blue`.
    static func madeUp(mascot: String?, colour: String?) -> WitlyLook {
        let look = WitlyLook(defaults: nil)
        look.select(mascot.flatMap(WitlyMascot.init) ?? .dub)
        look.select(colour.flatMap(WitlyAccent.init) ?? .coral)
        return look
    }
    #endif
    
    private static func accent(saved: String?) -> WitlyAccent {
        // Midnight, the other theme of today, became mint.
        saved == WitlyColorScheme.midnight.id ? .mint : saved.flatMap(WitlyAccent.init) ?? .coral
    }
}

extension View {
    /// Gives everything inside the mascot and the colour the user chose, and changes them at once.
    func witlyLook(_ look: WitlyLook = .shared) -> some View {
        modifier(WitlyLookModifier(look: look))
    }
}

private struct WitlyLookModifier: ViewModifier {
    let look: WitlyLook
    
    func body(content: Content) -> some View {
        content
            .environment(\.witlyMascot, look.mascot)
            .environment(\.witlyAccent, look.accent)
    }
}

extension WitlyRedesign {
    /// The Look page in place of Appearance, and its four colours on every screen in place of Violet and Midnight. Off in every
    /// build. A debug build can be started with `WITLY_LOOK=1` and `WITLY_IDEA_CARD=1`: it counts only together with the idea card,
    /// as a chat in the new look would else have Element's message field below it.
    nonisolated static let showsLook = isOn("WITLY_LOOK") && showsIdeaCard
}

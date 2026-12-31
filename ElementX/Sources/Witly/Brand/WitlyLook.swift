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
    /// Not for a made-up screen that was asked for in a colour.
    @ObservationIgnored private var followsTheme = true
    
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
    
    /// While the Look page is off, the parts of the redesign that show have the colour of today's theme, and not one of their own beside
    /// it. This isn't kept, so what was chosen under Look is there again once that page is.
    func follow(_ theme: WitlyColorScheme) {
        guard followsTheme else { return }
        accent = theme.id == WitlyColorScheme.midnight.id ? .mint : .violet
    }
    
    #if DEBUG
    /// For made-up screens: always the same, unless it is started with `WITLY_MASCOT=mochi1` or `WITLY_COLOUR=blue`.
    static func madeUp(mascot: String?, colour: String?) -> WitlyLook {
        let look = WitlyLook(defaults: nil)
        look.select(mascot.flatMap(WitlyMascot.init) ?? .dub)
        let accent = colour.flatMap(WitlyAccent.init)
        look.select(accent ?? .coral)
        look.followsTheme = accent == nil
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
    /// The Look page in place of Appearance, and its four colours on every screen in place of Violet and Midnight. Off in the normal
    /// app. A debug build can be started with `WITLY_LOOK=1`. An open chat has its new look only together with the idea card, see `chatAccent`.
    nonisolated static let showsLook = isOn("WITLY_LOOK")
}

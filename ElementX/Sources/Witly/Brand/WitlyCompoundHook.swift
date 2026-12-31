//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI
import UIKit

/// Recolors Compound's action/accent tokens with the Witly brand before any UI is built, via the app's own
/// `AppCoordinatorHookProtocol` extension point — no core edit required. Registered by
/// `WitlyAppHooks.install(into:)`.
struct WitlyCompoundHook: AppCoordinatorHookProtocol {
    @MainActor
    func configure() {
        Self.apply(WitlyBrand.colorScheme, colors: Color.compound, uiColors: UIColor.compound)
        
        // An alert takes its colour from the window, and SwiftUI can't give it another. From iOS 26 on only the button for Return is filled
        // with it, which is Cancel beside a red button. Before that it is the colour of every button's word, so it stays.
        if #available(iOS 26, *) {
            UIView.appearance(whenContainedInInstancesOf: [UIAlertController.self]).tintColor = UIColor(WitlyTokens.quietFill)
        }
    }
    
    /// Applies a specific scheme directly rather than reading `WitlyBrand.colorScheme` (which reads
    /// `WitlyThemeStore.shared`) — used by `WitlyThemeStore` itself during its own initialization and
    /// on every theme switch, where going through `.shared` would reenter the store it's inside of.
    @MainActor
    static func apply(_ scheme: WitlyColorScheme, colors: CompoundColors, uiColors: CompoundUIColors) {
        // In the redesign `accent` is for fills only: icons and switches take the text colour.
        let icon = scheme.redesign?.text ?? scheme.accent
        colors.override(\.bgActionPrimaryRest, with: scheme.accent)
        colors.override(\.bgActionPrimaryPressed, with: scheme.accentPressed)
        colors.override(\.bgAccentRest, with: scheme.accent)
        colors.override(\.textActionPrimary, with: scheme.accentText)
        colors.override(\.iconAccentPrimary, with: icon)
        colors.override(\.iconAccentTertiary, with: icon)
        colors.override(\.gradientActionStop1, with: scheme.gradientStops[0])
        colors.override(\.gradientActionStop2, with: scheme.gradientStops[1])
        colors.override(\.gradientActionStop3, with: scheme.gradientStops[2])
        colors.override(\.gradientActionStop4, with: scheme.gradientStops[3])
        
        // Placeholder tokens (seam: compound-ios/Sources/Compound/Colors/CompoundColors.swift) — not
        // part of the keyPath-based override dictionary above, so set directly.
        colors._bgBubbleIncoming = scheme.bubbleIncoming
        colors._bgBubbleOutgoing = scheme.bubbleOutgoing
        // Also not a generated token (seam #56): what Compound's main button writes on the accent.
        colors._textOnActionPrimary = scheme.onAccent
        
        let uiAccent = UIColor(scheme.accent)
        uiColors.override(\.bgActionPrimaryRest, with: uiAccent)
        uiColors.override(\.bgActionPrimaryPressed, with: UIColor(scheme.accentPressed))
        uiColors.override(\.bgAccentRest, with: uiAccent)
        uiColors.override(\.textActionPrimary, with: UIColor(scheme.accentText))
        uiColors.override(\.iconAccentPrimary, with: UIColor(icon))
        uiColors.override(\.iconAccentTertiary, with: UIColor(icon))
        
        applyRedesign(scheme.redesign, colors: colors, uiColors: uiColors)
    }
    
    /// The same colour in SwiftUI and in UIKit.
    private typealias Token = (KeyPath<CompoundColorTokens, Color>, KeyPath<CompoundUIColorTokens, UIColor> & Sendable)
    
    /// Gives Element's screens the page colours of the redesign, each of Compound's the nearest of ours, and what else takes
    /// the accent there. Avatars, and what says that something worked or is only for information, keep Compound's colours.
    /// Without an accent all of these are Compound's own again.
    @MainActor
    private static func applyRedesign(_ accent: WitlyAccent?, colors: CompoundColors, uiColors: CompoundUIColors) {
        func set(_ color: Color?, _ tokens: [Token]) {
            let override = accent == nil ? nil : color
            for (token, uiToken) in tokens {
                colors.override(token, with: override)
                uiColors.override(uiToken, with: override.map { UIColor($0) })
            }
        }
        
        // In a chat the drawing's page is a little darker. That comes with the chat's own parts, `WitlyTokens.Chat`.
        set(WitlyTokens.paper, [(\.bgCanvasDefault, \.bgCanvasDefault),
                                (\.bgSubtleSecondaryLevel0, \.bgSubtleSecondaryLevel0),
                                (\.bgBadgeDefault, \.bgBadgeDefault),
                                (\.textOnSolidPrimary, \.textOnSolidPrimary),
                                (\.iconOnSolidPrimary, \.iconOnSolidPrimary)])
        set(WitlyTokens.soft, [(\.bgCanvasDefaultLevel1, \.bgCanvasDefaultLevel1),
                               (\.bgSubtleSecondary, \.bgSubtleSecondary)])
        set(WitlyTokens.field, [(\.bgSubtlePrimary, \.bgSubtlePrimary),
                                (\.bgActionPrimaryDisabled, \.bgActionPrimaryDisabled)])
        set(WitlyTokens.ink, [(\.textPrimary, \.textPrimary),
                              (\.iconPrimary, \.iconPrimary),
                              (\.bgBadgePrimary, \.bgBadgePrimary)])
        // Nothing is fainter than this, also what is switched off. The border is that of an empty tick box or text box, which
        // is recognised by nothing else.
        set(WitlyTokens.muted, [(\.textSecondary, \.textSecondary),
                                (\.textDisabled, \.textDisabled),
                                (\.iconSecondary, \.iconSecondary),
                                (\.iconSecondaryAlpha, \.iconSecondaryAlpha),
                                (\.iconTertiary, \.iconTertiary),
                                (\.iconTertiaryAlpha, \.iconTertiaryAlpha),
                                (\.iconQuaternary, \.iconQuaternary),
                                (\.iconQuaternaryAlpha, \.iconQuaternaryAlpha),
                                (\.iconDisabled, \.iconDisabled),
                                (\.borderInteractivePrimary, \.borderInteractivePrimary)])
        // Lines, and the outline of a button, which its label carries.
        set(WitlyTokens.edge, [(\.separatorPrimary, \.separatorPrimary),
                               (\.separatorSecondary, \.separatorSecondary),
                               (\.borderInteractiveSecondary, \.borderInteractiveSecondary),
                               (\.borderDisabled, \.borderDisabled)])
        set(WitlyTokens.danger, [(\.textCriticalPrimary, \.textCriticalPrimary),
                                 (\.iconCriticalPrimary, \.iconCriticalPrimary),
                                 (\.borderCriticalPrimary, \.borderCriticalPrimary)])
        // The fill of a button that deletes, large or small.
        set(WitlyTokens.destroy, [(\.bgCriticalPrimary, \.bgCriticalPrimary)])
        
        set(accent?.text, [(\.textActionAccent, \.textActionAccent),
                           (\.textBadgeAccent, \.textBadgeAccent),
                           (\.textLinkExternal, \.textLinkExternal),
                           (\.borderAccentPrimary, \.borderAccentPrimary),
                           (\.borderAccentSubtle, \.borderAccentSubtle)])
        set(accent?.tint, [(\.bgAccentSelected, \.bgAccentSelected),
                           (\.bgBadgeAccent, \.bgBadgeAccent)])
        set(accent?.fill.opacity(0.68), [(\.bgAccentPressed, \.bgAccentPressed)])
        // From the tint to nothing, behind a message that was opened from elsewhere.
        set(accent?.tint, [(\.gradientSubtleStop1, \.gradientSubtleStop1)])
        set(accent?.tint.opacity(0.8), [(\.gradientSubtleStop2, \.gradientSubtleStop2)])
        set(accent?.tint.opacity(0.6), [(\.gradientSubtleStop3, \.gradientSubtleStop3)])
        set(accent?.tint.opacity(0.4), [(\.gradientSubtleStop4, \.gradientSubtleStop4)])
        set(accent?.tint.opacity(0.2), [(\.gradientSubtleStop5, \.gradientSubtleStop5)])
        set(.clear, [(\.gradientSubtleStop6, \.gradientSubtleStop6)])
        
        colors._fillColors = accent.map { .init(onAccent: $0.onFill, onCritical: .white, onDisabled: WitlyTokens.muted) }
    }
}

extension UITabBarAppearance {
    /// With a colour of the redesign, the number on a tab is written on the accent as everywhere else. Element fills it with
    /// `iconAccentPrimary`, which is pale in dark then, and leaves the number white.
    func witlyColourBadges() {
        guard let accent = WitlyBrand.colorScheme.redesign else { return }
        for layout in [stackedLayoutAppearance, compactInlineLayoutAppearance, inlineLayoutAppearance] {
            layout.normal.badgeBackgroundColor = UIColor(accent.fill)
            layout.normal.badgeTextAttributes = [.foregroundColor: UIColor(accent.onFill)]
        }
    }
}

extension UIImage {
    /// An icon for a button that iOS fills with the accent. With a colour of the redesign it has the colour that can be read
    /// there; else iOS chooses one.
    var witlyOnAccent: UIImage {
        guard let accent = WitlyBrand.colorScheme.redesign else { return withRenderingMode(.alwaysTemplate) }
        return withTintColor(UIColor(accent.onFill), renderingMode: .alwaysOriginal)
    }
}

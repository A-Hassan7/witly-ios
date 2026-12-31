//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
@testable import ElementX
import SwiftUI
import Testing

@MainActor
struct WitlyAppearanceScreenViewModelTests {
    @Test
    func startsFromTheStoredAppearanceAndTheActiveTheme() {
        let appSettings = AppSettings.volatile()
        appSettings.appAppearance = .dark
        let viewModel = WitlyAppearanceScreenViewModel(appSettings: appSettings)
        
        #expect(viewModel.context.viewState.appearance == .dark)
        #expect(viewModel.context.viewState.theme == WitlyThemeStore.shared.current)
    }
    
    @Test
    func selectingAnAppearanceIsPersistedImmediately() {
        let appSettings = AppSettings.volatile()
        let viewModel = WitlyAppearanceScreenViewModel(appSettings: appSettings)
        
        for appearance in [AppAppearance.light, .dark, .system] {
            viewModel.context.send(viewAction: .selectAppearance(appearance))
            #expect(appSettings.appAppearance == appearance)
            #expect(viewModel.context.viewState.appearance == appearance)
        }
    }
    
    @Test
    func selectingAThemeUsesTheThemeStoreAndLeavesAppearanceAlone() {
        let themeStore = WitlyThemeStore.shared
        let original = themeStore.current
        defer { themeStore.select(original) }
        
        let appSettings = AppSettings.volatile()
        appSettings.appAppearance = .light
        let viewModel = WitlyAppearanceScreenViewModel(appSettings: appSettings)
        
        viewModel.context.send(viewAction: .selectTheme(.midnight))
        #expect(themeStore.current.id == WitlyColorScheme.midnight.id)
        #expect(viewModel.context.viewState.theme.id == WitlyColorScheme.midnight.id)
        #expect(appSettings.appAppearance == .light)
        
        viewModel.context.send(viewAction: .selectTheme(.violet))
        #expect(themeStore.current.id == WitlyColorScheme.violet.id)
    }
}

/// SwiftUI may ask for a colour on a background thread, and the app stops if what gives it belongs to the main thread.
@MainActor
struct WitlyBackgroundColorTests {
    @Test
    func coloursCanBeReadOnABackgroundThread() async {
        var colors = [Color.witlyWarningText]
        for scheme in WitlyColorScheme.all {
            colors += [scheme.accentTint, scheme.accentText, scheme.bubbleIncoming, scheme.bubbleOutgoing]
        }
        let light = await Self.read(colors, .light)
        let dark = await Self.read(colors, .dark)
        
        #expect(light.count == colors.count)
        #expect(zip(light, dark).allSatisfy { $0 != $1 })
    }
    
    @Test
    func theTintIsStrongerInTheDark() async {
        for scheme in WitlyColorScheme.all {
            #expect(await Self.read([scheme.accentTint], .light).first?.cgColor.alpha == 0.12)
            #expect(await Self.read([scheme.accentTint], .dark).first?.cgColor.alpha == 0.2)
        }
    }
    
    @concurrent
    private static func read(_ colors: [Color], _ style: UIUserInterfaceStyle) async -> [UIColor] {
        dispatchPrecondition(condition: .notOnQueue(.main))
        return colors.map { UIColor($0).resolvedColor(with: UITraitCollection(userInterfaceStyle: style)) }
    }
}

/// Text on buttons and links stays readable (4.5 to 1) in every theme, in light and dark. Disabled controls are exempt, and so is
/// the dimming of a button while it is held, except that of the main button in today's themes.
@MainActor
struct WitlyThemeContrastTests {
    private static let minimum = 4.5
    private static let styles: [UIUserInterfaceStyle] = [.light, .dark]
    
    @Test
    func textOnTheMainButton() {
        for scheme in WitlyColorScheme.all {
            for style in Self.styles {
                for fill in [scheme.accent, scheme.accentPressed] {
                    let ratio = contrast(rgb(scheme.onAccent, style), rgb(fill, style))
                    #expect(ratio >= Self.minimum, "\(scheme.name) \(style.rawValue)")
                }
            }
        }
    }
    
    @Test
    func linksAndTintedButtons() {
        for scheme in WitlyColorScheme.all {
            WitlyCompoundHook.apply(scheme, colors: Color.compound, uiColors: UIColor.compound)
            defer { WitlyCompoundHook.apply(WitlyBrand.colorScheme, colors: Color.compound, uiColors: UIColor.compound) }
            let pages = [Color.compound.bgCanvasDefault, Color.compound.bgCanvasDefaultLevel1,
                         Color.compound.bgSubtleSecondary, Color.compound.bgSubtleSecondaryLevel0]
            
            for style in Self.styles {
                let text = rgb(scheme.accentText, style)
                // What Compound writes links and outlined buttons with, and what the hook gives UIKit.
                #expect(rgb(Color.compound.textActionPrimary, style) == text)
                #expect(rgb(Color(uiColor: UIColor.compound.textActionPrimary), style) == text)
                
                for page in pages {
                    let background = rgb(page, style)
                    #expect(contrast(text, background) >= Self.minimum, "link, \(scheme.name) \(style.rawValue)")
                    // The tints of `WitlyPillButtonStyle` (rest, pressed) and of `accentTint`.
                    for alpha in [0.12, 0.2] {
                        let tint = blend(rgb(scheme.accent, style), over: background, alpha: alpha)
                        #expect(contrast(text, tint) >= Self.minimum, "pill \(alpha), \(scheme.name) \(style.rawValue)")
                    }
                }
            }
        }
    }
    
    @Test
    func theMainButtonOfCompoundWritesTheOnAccentColour() {
        for scheme in WitlyColorScheme.all {
            WitlyCompoundHook.apply(scheme, colors: Color.compound, uiColors: UIColor.compound)
            defer { WitlyCompoundHook.apply(WitlyBrand.colorScheme, colors: Color.compound, uiColors: UIColor.compound) }
            #expect(Color.compound._textOnActionPrimary == scheme.onAccent)
        }
    }
    
    // MARK: - The four colours of the redesign
    
    /// Every pair of the design's contrast table, with the table's own numbers for light and dark: text on the accent, the text
    /// colour on the page of a chat, the text colour on the tint, and text in the user's own bubble.
    @Test(arguments: [(WitlyAccent.coral, [[6.3, 6.8, 5.7, 13.5], [6.3, 9.3, 6.5, 9.0]]),
                      (.violet, [[5.5, 7.1, 6.0, 13.8], [5.5, 8.6, 6.0, 9.5]]),
                      (.blue, [[5.1, 7.4, 6.2, 14.1], [5.1, 9.8, 6.8, 9.4]]),
                      (.mint, [[8.0, 7.1, 6.2, 15.1], [8.0, 12.9, 8.5, 8.5]])])
    func theDesignsContrastTable(accent: WitlyAccent, table: [[Double]]) {
        let pairs = [(accent.onFill, accent.fill), (accent.text, WitlyTokens.Chat.paper), (accent.text, accent.tint), (accent.onBubble, accent.bubble)]
        for (style, numbers) in zip(Self.styles, table) {
            for ((text, background), number) in zip(pairs, numbers) {
                let ratio = contrast(rgb(text, style), rgb(background, style))
                #expect(ratio >= Self.minimum)
                #expect(abs(ratio - number) < 0.07, "\(accent) \(style.rawValue): \(ratio), not \(number)")
            }
        }
    }
    
    /// What the Make sheet writes, and a main button that waits for something.
    @Test
    func theMakeSheetCanBeRead() {
        var pairs = [(WitlyTokens.onInactive, WitlyTokens.inactive), (WitlyTokens.ink, WitlyTokens.Make.quote)]
        for background in [WitlyTokens.input, WitlyTokens.Make.note] {
            pairs += [WitlyTokens.ink, WitlyTokens.Make.quiet, WitlyTokens.danger].map { ($0, background) }
            pairs += WitlyAccent.allCases.map { ($0.text, background) }
        }
        for style in Self.styles {
            for (index, (text, background)) in pairs.enumerated() {
                #expect(contrast(rgb(text, style), rgb(background, style)) >= Self.minimum, "pair \(index), \(style.rawValue)")
            }
        }
    }
    
    @Test
    func theQuietButtonsOfASmallCardCanBeRead() {
        for style in Self.styles {
            for text in [WitlyTokens.ink, WitlyTokens.danger] {
                #expect(contrast(rgb(text, style), rgb(WitlyTokens.quietButton, style)) >= Self.minimum, "\(style.rawValue)")
            }
            #expect(contrast(rgb(WitlyTokens.muted, style), rgb(WitlyTokens.input, style)) >= Self.minimum)
        }
    }
    
    /// What Element's screens write, on what they write it on.
    @Test(arguments: WitlyAccent.allCases)
    func everyScreenCanBeReadInTheFourColours(accent: WitlyAccent) {
        let compound = Color.compound
        WitlyCompoundHook.apply(WitlyColorScheme(accent), colors: compound, uiColors: UIColor.compound)
        defer { WitlyCompoundHook.apply(WitlyBrand.colorScheme, colors: compound, uiColors: UIColor.compound) }
        
        let texts = [compound.textPrimary, compound.textSecondary, compound.textDisabled, compound.textActionPrimary,
                     compound.textActionAccent, compound.textLinkExternal, compound.textCriticalPrimary,
                     // A chosen tick and a row that does something, and the clock beside a chat's name.
                     compound._iconMultiSelected, compound._textRowAction, compound._iconRowAction, compound._iconSharedHistory]
        let pages = [compound.bgCanvasDefault, compound.bgCanvasDefaultLevel1, compound.bgSubtleSecondary,
                     compound.bgSubtleSecondaryLevel0, compound.bgSubtlePrimary, compound._bgBubbleIncoming, WitlyTokens.Chat.wall]
        var pairs = texts.flatMap { text in pages.map { (text, $0) } }
        pairs += [(compound._onAccentFill, compound.bgActionPrimaryRest),
                  (compound._onAccentFill, compound.bgAccentRest),
                  (compound._onDisabledFill, compound.bgActionPrimaryDisabled),
                  (compound._onCriticalFill, compound.bgCriticalPrimary),
                  (compound.textOnSolidPrimary, compound.bgBadgePrimary),
                  (compound.textBadgeAccent, compound.bgBadgeAccent),
                  (compound.textPrimary, compound._bgBubbleOutgoing)]
        for style in Self.styles {
            for (index, (text, background)) in pairs.enumerated() {
                #expect(contrast(rgb(text, style), rgb(background, style)) >= Self.minimum, "pair \(index), \(accent) \(style.rawValue)")
            }
            // An empty tick box is nothing but its outline, which needs 3 to 1.
            for page in pages {
                #expect(contrast(rgb(compound.borderInteractivePrimary, style), rgb(page, style)) >= 3)
            }
            // A button that deletes looks the same in every size, in light and dark.
            #expect(rgb(compound.bgCriticalPrimary, style) == rgb(WitlyTokens.destroy, style))
            #expect(rgb(compound._onCriticalFill, style) == rgb(.white, style))
            // The lines between the rows of a group.
            #expect(rgb(ListRowColor.separatorTint, style) == rgb(WitlyTokens.edge, style))
            #expect(rgb(ListRowColor.separatorTint, style) != rgb(compound.bgCanvasDefaultLevel1, style))
            // What is chosen, and what a row does, has the text shade of the colour. The clock beside a chat's name is grey.
            #expect(rgb(compound._iconMultiSelected, style) == rgb(accent.text, style))
            #expect(rgb(compound._textRowAction, style) == rgb(accent.text, style))
            #expect(rgb(compound._iconRowAction, style) == rgb(accent.text, style))
            #expect(rgb(compound._iconSharedHistory, style) == rgb(WitlyTokens.muted, style))
            // UIKit has the same colours.
            #expect(rgb(Color(uiColor: UIColor.compound.bgCanvasDefault), style) == rgb(compound.bgCanvasDefault, style))
            #expect(rgb(Color(uiColor: UIColor.compound.textLinkExternal), style) == rgb(accent.text, style))
        }
    }
    
    @Test
    func todaysThemesKeepCompoundsOwnPageColours() {
        let compound = Color.compound
        defer { WitlyCompoundHook.apply(WitlyBrand.colorScheme, colors: compound, uiColors: UIColor.compound) }
        for scheme in WitlyColorScheme.all {
            WitlyCompoundHook.apply(scheme, colors: compound, uiColors: UIColor.compound)
            let before = [compound.bgCanvasDefault, compound.textPrimary, compound.textActionAccent, compound.bgCriticalPrimary]
            
            WitlyCompoundHook.apply(WitlyColorScheme(.mint), colors: compound, uiColors: UIColor.compound)
            #expect(compound.bgCanvasDefault != before[0])
            
            WitlyCompoundHook.apply(scheme, colors: compound, uiColors: UIColor.compound)
            #expect([compound.bgCanvasDefault, compound.textPrimary, compound.textActionAccent, compound.bgCriticalPrimary] == before)
            #expect(compound._onAccentFill == compound.iconOnSolidPrimary)
            #expect(compound._onCriticalFill == compound.iconOnSolidPrimary)
            // A chosen tick is green, a row that does something is black and the clock beside a name blue, as Compound has them.
            #expect(compound._iconMultiSelected == compound.iconSuccessPrimary)
            #expect(compound._textRowAction == compound.textPrimary)
            #expect(compound._iconRowAction == compound.iconTertiaryAlpha)
            #expect(compound._iconSharedHistory == compound.iconInfoPrimary)
        }
    }
    
    // MARK: - Helpers
    
    private func rgb(_ color: Color, _ style: UIUserInterfaceStyle) -> [Double] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue].map { (Double($0) * 1000).rounded() / 1000 }
    }
    
    private func blend(_ color: [Double], over background: [Double], alpha: Double) -> [Double] {
        zip(color, background).map { $0 * alpha + $1 * (1 - alpha) }
    }
    
    private func contrast(_ first: [Double], _ second: [Double]) -> Double {
        let luminances = [first, second].map { color in
            zip(color, [0.2126, 0.7152, 0.0722]).reduce(0) { sum, part in
                sum + part.1 * (part.0 <= 0.04045 ? part.0 / 12.92 : pow((part.0 + 0.055) / 1.055, 2.4))
            }
        }
        return (luminances.max()! + 0.05) / (luminances.min()! + 0.05)
    }
}

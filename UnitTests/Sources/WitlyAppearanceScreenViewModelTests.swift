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
/// the dimming Compound puts on an outlined or text button while it is held.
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

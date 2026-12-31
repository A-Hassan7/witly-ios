//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
@testable import ElementX
import SwiftUI
import Testing

/// The Look page: what the user chose, and that it is kept on the phone.
@MainActor
final class WitlyLookTests {
    private let suiteName = "witly.tests.look.\(UUID().uuidString)"
    private let defaults: UserDefaults
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }
    
    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }
    
    @Test
    func itStartsWithDubInCoral() {
        let look = WitlyLook(defaults: defaults)
        #expect(look.mascot == .dub)
        #expect(look.accent == .coral)
    }
    
    @Test
    func theChoicesAreThereAfterARestart() {
        for (mascot, accent) in zip(WitlyMascot.allCases, WitlyAccent.allCases) {
            let look = WitlyLook(defaults: defaults)
            look.select(mascot)
            look.select(accent)
            
            let restarted = WitlyLook(defaults: defaults)
            #expect(restarted.mascot == mascot)
            #expect(restarted.accent == accent)
        }
    }
    
    /// The themes of today, by the names they are kept under, and one that this build doesn't know.
    @Test(arguments: [("violet", WitlyAccent.violet), ("midnight", .mint), ("brand_new", .coral)])
    func aThemeChosenBeforeCounts(saved: String, accent: WitlyAccent) {
        defaults.set(saved, forKey: "witly.theme.id")
        #expect(WitlyLook(defaults: defaults).accent == accent)
    }
    
    /// Element's screens take the colour from the theme store.
    @Test
    func theWholeAppFollowsTheChosenColour() {
        defer { WitlyCompoundHook.apply(WitlyBrand.colorScheme, colors: Color.compound, uiColors: UIColor.compound) }
        defaults.set("midnight", forKey: "witly.theme.id")
        let look = WitlyLook(defaults: defaults)
        let themeStore = WitlyThemeStore(look: look, showsLook: true, defaults: defaults)
        #expect(themeStore.current.redesign == .mint)
        #expect(UIColor(Color.compound.bgActionPrimaryRest) == UIColor(WitlyAccent.mint.fill))
        
        var changes = 0
        let cancellable = NotificationCenter.default.publisher(for: .witlyThemeDidChange).sink { _ in changes += 1 }
        defer { cancellable.cancel() }
        look.select(.blue)
        #expect(themeStore.current.redesign == .blue)
        #expect(UIColor(Color.compound.bgActionPrimaryRest) == UIColor(WitlyAccent.blue.fill))
        #expect(changes == 1, "An open chat draws its background again")
        #expect(defaults.string(forKey: "witly.theme.id") == "blue")
    }
    
    /// Parts of the redesign can be on without it, as in Witly Dev. They have the colour of the theme, whatever was chosen under Look.
    @Test(arguments: [(nil, WitlyAccent.violet), ("violet", .violet), ("midnight", .mint), ("coral", .violet), ("blue", .violet)] as [(String?, WitlyAccent)])
    func withoutTheLookPageEverythingHasTheColourOfTodaysTheme(saved: String?, accent: WitlyAccent) {
        defer { WitlyCompoundHook.apply(WitlyBrand.colorScheme, colors: Color.compound, uiColors: UIColor.compound) }
        defaults.set(saved, forKey: "witly.theme.id")
        let look = WitlyLook(defaults: defaults)
        let themeStore = WitlyThemeStore(look: look, showsLook: false, defaults: defaults)
        #expect(look.accent == accent)
        #expect(defaults.string(forKey: "witly.theme.id") == saved, "It is there again with the Look page")
        
        themeStore.select(.midnight)
        #expect(look.accent == .mint)
        themeStore.select(.violet)
        #expect(look.accent == .violet)
    }
    
    /// Until then a colour chosen there changes only the screens of the redesign.
    @Test
    func todaysThemesStayUntilLookIsSwitchedOn() {
        defer { WitlyCompoundHook.apply(WitlyBrand.colorScheme, colors: Color.compound, uiColors: UIColor.compound) }
        for (saved, theme) in [("violet", WitlyColorScheme.violet), ("midnight", .midnight), ("mint", .violet)] {
            defaults.set(saved, forKey: "witly.theme.id")
            let look = WitlyLook(defaults: defaults)
            let themeStore = WitlyThemeStore(look: look, showsLook: false, defaults: defaults)
            #expect(themeStore.current == theme)
            look.select(.blue)
            #expect(themeStore.current == theme)
        }
    }
    
    /// Today's Appearance page stays for everyone until the switch is on.
    @Test
    func theAppearanceRowOpensLookOnlyWhenItIsSwitchedOn() {
        let parameters = WitlyAppearanceScreenCoordinatorParameters(appSettings: .volatile())
        #expect(!WitlyRedesign.showsLook)
        #expect(WitlyAppearanceScreenCoordinator(parameters: parameters).look == nil)
        #expect(WitlyAppearanceScreenCoordinator(parameters: parameters, showsLook: true).look != nil)
    }
    
    @Test
    func everyChoiceOnThePageCountsAtOnce() {
        let look = WitlyLook(defaults: defaults)
        let appSettings = AppSettings.volatile()
        // The context alone doesn't keep it.
        let viewModel = WitlyLookScreenViewModel(appSettings: appSettings, look: look)
        let context = viewModel.context
        #expect(context.viewState.mascot == .dub && context.viewState.accent == .coral)
        
        context.send(viewAction: .selectMascot(.kit))
        context.send(viewAction: .selectAccent(.blue))
        context.send(viewAction: .selectAppearance(.dark))
        #expect(look.mascot == .kit && context.viewState.mascot == .kit)
        #expect(look.accent == .blue && context.viewState.accent == .blue)
        #expect(appSettings.appAppearance == .dark && context.viewState.appearance == .dark)
    }
    
    #if DEBUG
    @Test
    func aMadeUpScreenStartsInWhatItIsAskedFor() {
        let look = WitlyLook.madeUp(mascot: "mochi1", colour: "blue")
        #expect(look.mascot == .mochi && look.accent == .blue)
        let usual = WitlyLook.madeUp(mascot: nil, colour: "brand_new")
        #expect(usual.mascot == .dub && usual.accent == .coral)
        
        look.follow(.violet)
        #expect(look.accent == .blue)
        usual.follow(.violet)
        #expect(usual.accent == .violet)
    }
    #endif
    
    @Test
    func thePageIsOff() {
        #expect(!WitlyRedesign.showsLook)
    }
}

@MainActor
struct WitlyMascotTests {
    @Test
    func everyFormIsDifferent() throws {
        var pictures = Set<Data>()
        for mascot in WitlyMascot.allCases {
            for state in WitlyMascotState.allCases {
                try pictures.insert(picture(mascot, state))
            }
        }
        #expect(pictures.count == 32)
    }
    
    /// After the wink it looks as when it is still, so that Reduce Motion shows the same mascot.
    @Test(arguments: WitlyMascot.allCases)
    func aWinkEndsInTheStillPicture(mascot: WitlyMascot) throws {
        let still = try picture(mascot, .idea)
        #expect(try picture(mascot, .idea, time: 0) != still)
        #expect(try picture(mascot, .idea, time: 1) == still)
        #expect(try picture(mascot, .idea, time: 3.5) != still, "It breathes")
    }
    
    @Test(arguments: WitlyMascot.allCases)
    func theBodyBreathesInALoop(mascot: WitlyMascot) {
        let breath = mascot.breath
        #expect(breath.pose(at: 0) == .init())
        #expect(breath.pose(at: breath.duration * 0.62) != .init())
        #expect(breath.pose(at: breath.duration * 1.2) == .init())
        #expect(mascot.jump.pose(at: 60) == .init(), "Only once")
    }
    
    @Test
    func theDotsJumpOneAfterTheOther() {
        let highest = 0.23 * WitlyTokens.Motion.thinkingDot
        for index in 0..<3 {
            let dot = WitlyMascotMovement.dot(index)
            #expect(abs(dot.pose(at: highest + Double(index) * WitlyTokens.Motion.thinkingDotDelay).drop + 7) < 0.001)
            #expect(dot.pose(at: 0).drop == 0)
        }
    }
    
    private func picture(_ mascot: WitlyMascot, _ state: WitlyMascotState, time: TimeInterval? = nil) throws -> Data {
        let drawing = WitlyMascotDrawing(mascot: mascot, state: state, bodyColor: .orange, faceColor: .black, time: time)
        let renderer = ImageRenderer(content: Canvas { drawing.draw(in: $0, size: $1) }.frame(width: 100, height: 100))
        return try #require(renderer.uiImage?.pngData())
    }
}

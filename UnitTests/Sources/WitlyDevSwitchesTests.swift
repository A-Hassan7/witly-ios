//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

struct WitlyDevSwitchesTests {
    private let defaults: UserDefaults
    private let switches: WitlyDevSwitches
    
    init() throws {
        defaults = try #require(UserDefaults(suiteName: "dev-switches-\(UUID().uuidString)"))
        switches = .init(defaults: defaults, bundleID: "uk.agchat.witly.dev")
    }
    
    @Test
    func theRedesignIsOffUntilATesterSwitchesItOn() {
        #expect(switches.variables.isEmpty)
    }
    
    @Test
    func everythingIsAllButChatInfo() {
        switches.setEverything(isOn: true)
        #expect(switches.variables == ["WITLY_BAR", "WITLY_LOOK", "WITLY_INBOX", "WITLY_BOARD", "WITLY_IDEA_CARD", "WITLY_MAKE", "WITLY_ASK",
                                       "WITLY_KNOWS", "WITLY_IN_CHAT", "WITLY_CREATIONS", "WITLY_PLUS", "WITLY_MESSAGE_MENU"])
        
        switches.setEverything(isOn: false)
        #expect(switches.variables.isEmpty)
    }
    
    @Test
    func aPartIsSwitchedAsAWhole() {
        switches.setEverything(isOn: true)
        switches.set(.app, isOn: false)
        #expect(switches.variables.isDisjoint(with: WitlyDevPart.app.variables))
        #expect(switches.isOn(.chat))
        
        switches.set(.chatInfo, isOn: true)
        #expect(switches.variables.contains("WITLY_CHAT_INFO"))
        
        // Also for the next start.
        #expect(WitlyDevSwitches(defaults: defaults, bundleID: "uk.agchat.witly.dev").variables == switches.variables)
    }
    
    @Test
    func theyGoBackToHowTheyCame() {
        let before = switches.variables
        WitlyDevPart.allCases.forEach { switches.set($0, isOn: !$0.isOnByDefault) }
        #expect(switches.variables != before)
        
        switches.reset()
        
        #expect(switches.variables == before)
    }
    
    /// What `WitlyAppHooks` registers in Witly Dev. `WitlyDevSwitchesUITests` goes the whole way there.
    @Test
    func somebodySignedInHasTheRow() {
        let hooks = WitlyDevUserSessionHook().makeUserHooks(for: ClientProxyMock(.init()))
        #expect(hooks.developerOptionsScreenHook.generalSectionRows() != nil)
    }
    
    /// Neither before signing in nor after it.
    @Test
    func theNormalAppHasNoRow() {
        let appHooks = AppHooks()
        WitlyAppHooks.install(into: appHooks)
        #expect(appHooks.developerOptionsScreenHook.generalSectionRows() == nil)
        #expect(appHooks.userSessionHook.makeUserHooks(for: ClientProxyMock(.init())).developerOptionsScreenHook.generalSectionRows() == nil)
    }
    
    /// Whatever is saved.
    @Test(arguments: ["uk.agchat.witly", "uk.agchat.witly.dev.nse", nil])
    func noOtherAppHasThem(bundleID: String?) {
        WitlyDevPart.allCases.forEach { switches.set($0, isOn: true) }
        #expect(WitlyDevSwitches(defaults: defaults, bundleID: bundleID).variables.isEmpty)
    }
    
    /// The tests run in the normal app, without `WITLY_DEV`.
    @Test
    func theNormalAppHasTheRedesignOff() {
        for variable in WitlyDevPart.allCases.flatMap(\.variables) {
            #expect(!WitlyRedesign.isOn(variable))
        }
    }
    
    @Test
    func noSwitchBelongsToTwoParts() {
        let variables = WitlyDevPart.allCases.flatMap(\.variables)
        #expect(variables.count == Set(variables).count)
    }
}

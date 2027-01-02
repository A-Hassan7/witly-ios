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
    func theRedesignIsOnFromTheStartButNotWhoCanReadAChat() {
        #expect(switches.variables == Self.redesign)
    }
    
    @Test
    func everythingOffIsTodaysLookUntilItIsOnAgain() {
        switches.setEverything(isOn: false)
        #expect(switches.variables.isEmpty)
        // Also for the next start, and in every version after it.
        #expect(WitlyDevSwitches(defaults: defaults, bundleID: "uk.agchat.witly.dev").variables.isEmpty)
        
        switches.setEverything(isOn: true)
        #expect(switches.variables == Self.redesign)
    }
    
    @Test
    func aPartIsSwitchedAsAWhole() {
        switches.set(.app, isOn: false)
        #expect(switches.variables.isDisjoint(with: WitlyDevPart.app.variables))
        #expect(switches.isOn(.chat))
        
        switches.setEverything(isOn: false)
        switches.set(.chat, isOn: true)
        #expect(switches.variables == WitlyDevPart.chat.variables)
    }
    
    @Test
    func whoCanReadAChatIsSwitchedOnlyByItself() {
        switches.set(.chatReaders, isOn: true)
        #expect(switches.variables == Self.redesign.union(["WITLY_CHAT_READERS"]))
        
        switches.setEverything(isOn: false)
        #expect(switches.variables == ["WITLY_CHAT_READERS"])
    }
    
    /// It blocks real people in other apps.
    @Test
    func blockingInOtherAppsIsSwitchedOnlyByItself() {
        #expect(!switches.isOn(.block))
        switches.setEverything(isOn: false)
        switches.setEverything(isOn: true)
        #expect(!switches.isOn(.block))
        switches.set(.block, isOn: true)
        #expect(switches.variables == Self.redesign.union(["WITLY_BLOCK"]))
    }
    
    /// Today's look keeps today's chat info.
    @Test
    func chatInfoIsAPartLikeTheOthers() {
        #expect(switches.isOn(.chatInfo))
        switches.setEverything(isOn: false)
        #expect(!switches.isOn(.chatInfo))
        switches.setEverything(isOn: true)
        #expect(switches.isOn(.chatInfo))
        #expect(!switches.isOn(.chatReaders))
    }
    
    @Test
    func theyGoBackToHowTheyCame() {
        switches.setEverything(isOn: false)
        switches.set(.chatReaders, isOn: true)
        
        switches.reset()
        
        #expect(switches.variables == Self.redesign)
    }
    
    // MARK: - Launch settings of a debug build
    
    @Test
    func oneSettingStartsEitherLook() {
        let variables = WitlyDevPart.allCases.flatMap(\.variables)
        #expect(Set(variables.filter { WitlyRedesign.setting(for: $0) { $0 == "WITLY_REDESIGN" ? "1" : nil } == true }) == Self.redesign)
        #expect(variables.allSatisfy { WitlyRedesign.setting(for: $0) { $0 == "WITLY_REDESIGN" ? "0" : nil } == false })
        #expect(variables.allSatisfy { WitlyRedesign.setting(for: $0) { _ in nil } == nil })
    }
    
    @Test
    func aSettingOfItsOwnGoesFirst() {
        let bar = ["WITLY_REDESIGN": "0", "WITLY_BAR": "1"]
        #expect(WitlyRedesign.setting(for: "WITLY_BAR") { bar[$0] } == true)
        #expect(WitlyRedesign.setting(for: "WITLY_LOOK") { bar[$0] } == false)
        
        let noBar = ["WITLY_REDESIGN": "1", "WITLY_BAR": "0", "WITLY_CHAT_READERS": "1"]
        #expect(WitlyRedesign.setting(for: "WITLY_BAR") { noBar[$0] } == false)
        #expect(WitlyRedesign.setting(for: "WITLY_CHAT_READERS") { noBar[$0] } == true)
        #expect(WitlyRedesign.setting(for: "WITLY_END") { noBar[$0] } == nil, "It isn't a part of the redesign.")
    }
    
    // MARK: - Which app has them
    
    /// What `WitlyAppHooks` registers in Witly Dev. `WitlyDevSwitchesUITests` goes the whole way there.
    @Test
    func somebodySignedInHasTheRow() {
        let hooks = WitlyUserSessionHook(developerOptionsScreenHook: WitlyDevOptionsHook()).makeUserHooks(for: ClientProxyMock(.init()))
        #expect(hooks.developerOptionsScreenHook.generalSectionRows() != nil)
        #expect(hooks.createRoomScreenHook is WitlyCreateRoomScreenHook, "A new group is private there too.")
    }
    
    /// Neither with somebody signed in nor without.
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
    
    // MARK: - Helpers
    
    /// All but who can read a chat, whose texts aren't approved, and blocking in other apps, which wasn't tried with a real account.
    private static let redesign: Set = ["WITLY_BAR", "WITLY_LOOK", "WITLY_INBOX", "WITLY_BOARD", "WITLY_IDEA_CARD", "WITLY_MAKE", "WITLY_ASK",
                                        "WITLY_KNOWS", "WITLY_IN_CHAT", "WITLY_CREATIONS", "WITLY_PLUS", "WITLY_MESSAGE_MENU", "WITLY_HELD_MESSAGE",
                                        "WITLY_POPULAR", "WITLY_CHAT_INFO"]
}

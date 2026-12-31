//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

// Only Witly Dev has `WITLY_DEV`, from `Components/Variants/WitlyDev/witly-dev.yml`. So the normal app that users get has nothing of
// this file. A debug build has it for the tests, but doesn't read the switches either: see `WitlyRedesign.isOn`.
#if DEBUG || WITLY_DEV
import MatrixRustSDK
import SwiftUI

/// The parts of the redesign that a tester can switch in Witly Dev. What only works together is one part.
nonisolated enum WitlyDevPart: String, CaseIterable, Identifiable {
    case app
    case chat
    case popular
    case ask
    case knows
    case inChat = "in-chat"
    case creations
    case plus
    case messageMenu = "message-menu"
    case chatInfo = "chat-info"
    
    var id: String {
        rawValue
    }
    
    /// The switches of `WitlyRedesign` that belong to it.
    var variables: Set<String> {
        switch self {
        // Without the bar and the look, the Board can't be closed, and the version with the way to these switches isn't reached.
        case .app: ["WITLY_BAR", "WITLY_LOOK", "WITLY_INBOX", "WITLY_BOARD"]
        // With the idea card alone, ideas for pictures are asked for and shown nowhere.
        case .chat: ["WITLY_IDEA_CARD", "WITLY_MAKE"]
        case .popular: ["WITLY_POPULAR"]
        case .ask: ["WITLY_ASK"]
        case .knows: ["WITLY_KNOWS"]
        case .inChat: ["WITLY_IN_CHAT"]
        case .creations: ["WITLY_CREATIONS"]
        case .plus: ["WITLY_PLUS"]
        case .messageMenu: ["WITLY_MESSAGE_MENU"]
        case .chatInfo: ["WITLY_CHAT_INFO"]
        }
    }
    
    /// Whether testers have the redesign before they switch anything. What they switched themselves stays as it is.
    static let isRedesignOnByDefault = true
    
    /// Its texts about who can read a chat aren't approved, so it is only on when somebody switches on that part itself.
    var isHeldBack: Bool {
        self == .chatInfo
    }
    
    var isOnByDefault: Bool {
        Self.isRedesignOnByDefault && !isHeldBack
    }
    
    var title: String {
        switch self {
        case .app: "Bottom bar, inbox, You and colours"
        case .chat: "Idea card and Make sheet"
        case .popular: "Popular memes and GIFs"
        case .ask: "Ask Witly"
        case .knows: "What Witly knows"
        case .inChat: "Witly in this chat"
        case .creations: "Your creations"
        case .plus: "+ menu and voice messages"
        case .messageMenu: "Menu of a held message"
        case .chatInfo: "Chat info (texts not approved)"
        }
    }
    
    /// What a tester has to know to see it at all.
    var note: String? {
        switch self {
        case .ask: "Shows only with the bottom bar."
        case .popular: "Shows only with the idea card and Make sheet."
        default: nil
        }
    }
}

/// What a tester has switched, kept on the phone.
nonisolated struct WitlyDevSwitches {
    /// The switches that are on since the app was started. Many screens rely on them staying as they are.
    static let atStart = WitlyDevSwitches(defaults: .standard, bundleID: Bundle.main.bundleIdentifier).variables
    
    private let defaults: UserDefaults
    /// The second lock, beside `WITLY_DEV`.
    private let isWitlyDev: Bool
    private let everythingKey = "witly.dev.redesign.everything"
    
    init(defaults: UserDefaults, bundleID: String?) {
        self.defaults = defaults
        isWitlyDev = bundleID == "uk.agchat.witly.dev"
    }
    
    func isOn(_ part: WitlyDevPart) -> Bool {
        isWitlyDev && (saved(key(part)) ?? (part.isHeldBack ? nil : saved(everythingKey)) ?? part.isOnByDefault)
    }
    
    func set(_ part: WitlyDevPart, isOn: Bool) {
        defaults.set(isOn, forKey: key(part))
    }
    
    /// All but what is held back, which stays as it is. Also counts for a part that only a later version has.
    func setEverything(isOn: Bool) {
        WitlyDevPart.allCases.filter { !$0.isHeldBack }.forEach { defaults.removeObject(forKey: key($0)) }
        defaults.set(isOn, forKey: everythingKey)
    }
    
    /// Back to how it came, also for what a later version switches on or off.
    func reset() {
        WitlyDevPart.allCases.forEach { defaults.removeObject(forKey: key($0)) }
        defaults.removeObject(forKey: everythingKey)
    }
    
    var variables: Set<String> {
        WitlyDevPart.allCases.filter(isOn).reduce(into: []) { $0.formUnion($1.variables) }
    }
    
    private func saved(_ key: String) -> Bool? {
        defaults.object(forKey: key) as? Bool
    }
    
    private func key(_ part: WitlyDevPart) -> String {
        "witly.dev.redesign.\(part.rawValue)"
    }
}

// MARK: - In the developer options

/// For somebody who is signed in. Before that, Developer options ask `AppHooks` itself.
nonisolated struct WitlyDevUserSessionHook: UserSessionHookProtocol {
    @MainActor func makeUserHooks(for clientProxy: ClientProxyProtocol) -> UserHooks {
        UserHooks(developerOptionsScreenHook: WitlyDevOptionsHook())
    }
    
    func updateRestoredClient(_ client: ClientProtocol) async { }
    
    func configure(_ userSettings: UserSettings, forHomeserver homeserver: String) -> UserSettings {
        userSettings
    }
}

struct WitlyDevOptionsHook: DeveloperOptionsScreenHookProtocol {
    func generalSectionRows() -> AnyView? {
        AnyView(WitlyDevSwitchesRow())
    }
}

private struct WitlyDevSwitchesRow: View {
    @State private var isPresented = false
    
    nonisolated init() { } // The hook isn't tied to the main actor.
    
    var body: some View {
        Button("Redesign") { isPresented = true }
            .accessibilityIdentifier("witly-dev-redesign")
            .sheet(isPresented: $isPresented) {
                WitlyDevSwitchesScreen(switches: .init(defaults: .standard, bundleID: Bundle.main.bundleIdentifier))
            }
    }
}

struct WitlyDevSwitchesScreen: View {
    let switches: WitlyDevSwitches
    
    @Environment(\.dismiss) private var dismiss
    @State private var isOn: [WitlyDevPart: Bool]
    
    /// Whether each part is on that "Everything" switches.
    private var parts: [Bool] {
        WitlyDevPart.allCases.filter { !$0.isHeldBack }.map { isOn[$0] == true }
    }
    
    init(switches: WitlyDevSwitches) {
        self.switches = switches
        isOn = Self.read(switches)
    }
    
    var body: some View {
        ElementNavigationStack {
            Form {
                Section {
                    // Both while only some are on.
                    if parts.contains(false) {
                        everythingButton("Everything on", isOn: true)
                    }
                    if parts.contains(true) {
                        everythingButton("Everything off", isOn: false)
                    }
                } footer: {
                    Text("All but chat info, whose texts aren't approved.")
                }
                
                Section {
                    ForEach(WitlyDevPart.allCases) { part in
                        Toggle(isOn: binding(part)) {
                            Text(part.title)
                            if let note = part.note {
                                Text(note)
                            }
                        }
                        .accessibilityIdentifier("witly-dev-\(part.rawValue)")
                    }
                } footer: {
                    Text("A change counts after you close the app and open it again.")
                }
                
                Button("Back to how it came") {
                    switches.reset()
                    isOn = Self.read(switches)
                }
                .accessibilityIdentifier("witly-dev-reset")
            }
            .navigationTitle("Redesign")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.actionDone) { dismiss() }
                }
            }
        }
    }
    
    private func everythingButton(_ title: String, isOn newValue: Bool) -> some View {
        Button(title) {
            switches.setEverything(isOn: newValue)
            isOn = Self.read(switches)
        }
        .accessibilityIdentifier("witly-dev-everything-\(newValue ? "on" : "off")")
    }
    
    private func binding(_ part: WitlyDevPart) -> Binding<Bool> {
        .init { isOn[part] == true } set: { newValue in
            switches.set(part, isOn: newValue)
            isOn[part] = newValue
        }
    }
    
    private static func read(_ switches: WitlyDevSwitches) -> [WitlyDevPart: Bool] {
        .init(uniqueKeysWithValues: WitlyDevPart.allCases.map { ($0, switches.isOn($0)) })
    }
}
#endif

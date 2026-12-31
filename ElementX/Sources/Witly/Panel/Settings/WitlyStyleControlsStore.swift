//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// How Witly's replies sound: what the user set for all chats, and for single ones. Kept in Matrix account data, so it follows
/// them to their other devices and goes with the account.
///
/// Content shape (`witly.style_controls` global account data event):
/// ```json
/// { "global": { "boldness": "high" }, "rooms": { "!roomid:server": { "flirt": "on" } }, "revision": "<UUID>" }
/// ```
///
/// The redesign has switches only, such as Flirting. They belong to one chat, so there `global` doesn't count. In the panel of
/// today a room with no entry in `rooms` inherits `global`.
@MainActor
final class WitlyStyleControlsStore: ObservableObject {
    static let accountDataEventType = "witly.style_controls"
    static let flirtID = "flirt"
    
    private struct Content: Codable, Equatable {
        var global: [String: String] = [:]
        var rooms: [String: [String: String]] = [:]
        /// New with every save, so that a change back on another device isn't taken for what was here before.
        var revision: String?
        
        init() { }
        
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            global = try container.decodeIfPresent([String: String].self, forKey: .global) ?? [:]
            rooms = try container.decodeIfPresent([String: [String: String]].self, forKey: .rooms) ?? [:]
            revision = try container.decodeIfPresent(String.self, forKey: .revision)
        }
    }
    
    /// Nil keeps it in memory only.
    private let clientProxy: ClientProxyProtocol?
    /// What shows, with the changes that are still being saved.
    @Published private var content = Content()
    /// The switches that the server listed last, in its order. Kept while the app runs, so a page has them right away.
    @Published private var listedSwitches: [WitlyStyleControl] = []
    /// "Flirting" in Developer options. While it is off Flirting shows nowhere, but what is saved stays and still goes with a request.
    @Published private(set) var showsFlirting = false
    
    /// What was read or saved last.
    private var saved = Content()
    /// What was there before something was saved here. Account data still returns these until the next sync.
    private var outdated: [Content] = []
    private var lastSave: Task<Bool, Never>?
    private var savesUnderWay = 0
    
    var global: [String: String] {
        content.global
    }
    
    var rooms: [String: [String: String]] {
        content.rooms
    }
    
    /// The switches to show.
    var switches: [WitlyStyleControl] {
        shown(listedSwitches)
    }
    
    init(clientProxy: ClientProxyProtocol? = nil, showsFlirting: AnyPublisher<Bool, Never> = Just(false).eraseToAnyPublisher()) {
        self.clientProxy = clientProxy
        showsFlirting.assign(to: &$showsFlirting)
    }
    
    /// Without Flirting while that is hidden.
    func shown(_ controls: [WitlyStyleControl]) -> [WitlyStyleControl] {
        controls.filter { showsFlirting || $0.id != Self.flirtID }
    }
    
    /// Reads what is saved, also what another device changed. This doesn't go to the server, so do it before every use.
    /// False when it couldn't be read, which keeps what was read before.
    @discardableResult
    func load() async -> Bool {
        guard let clientProxy else { return true }
        switch await clientProxy.witlyAccountDataEvent(eventType: Self.accountDataEventType) {
        case .success(let json):
            guard let read = Self.content(from: json) else {
                WitlyLog.warning("style controls: the account data is in another shape")
                return false
            }
            if read == saved {
                outdated = []
            } else if !outdated.contains(read) {
                outdated = []
                saved = read
                showSaved()
            }
            return true
        case .failure(let error):
            WitlyLog.warning("style controls: failed reading account data: \(error)")
            return false
        }
    }
    
    /// Nil when there is something that this build can't read. Then it must not be replaced either.
    private static func content(from json: String?) -> Content? {
        guard let json else { return .init() }
        return try? JSONDecoder().decode(Content.self, from: Data(json.utf8))
    }
    
    /// The same for something that must not be held up: after this long it goes on with what was read before.
    func load(within limit: Duration) async {
        let (ended, end) = AsyncStream<Void>.makeStream()
        Task {
            await load()
            end.finish()
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            end.finish()
        }
        for await _ in ended { }
        timer.cancel()
    }
    
    // MARK: - Switches
    
    /// Asks the server which switches there are. Without an answer the last ones stay.
    func loadSwitches(from apiClient: AGChatAPIClient) async {
        do {
            let controls = try await apiClient.getCatalog().replies?.styleControls ?? []
            listedSwitches = controls.filter(\.isSwitch)
        } catch {
            WitlyLog.warning("style controls: failed loading the switches: \(type(of: error))")
        }
    }
    
    func isOn(_ control: WitlyStyleControl, inRoom roomID: String) -> Bool {
        control.value(saved: rooms[roomID]?[control.id]) == "on"
    }
    
    /// What to send for a chat when there are only switches. The server uses its default for one that isn't set.
    func switchValues(inRoom roomID: String) -> [String: String] {
        (rooms[roomID] ?? [:]).filter { ["on", "off"].contains($0.value) }
    }
    
    // MARK: - The panel of today
    
    /// The effective selections for `roomID`: the per-room override merged on top of the global
    /// default (a room with no override inherits the global value for every control).
    func effectiveValues(forRoom roomID: String) -> [String: String] {
        global.merging(rooms[roomID] ?? [:]) { _, roomValue in roomValue }
    }
    
    func hasOverride(forRoom roomID: String) -> Bool {
        rooms[roomID] != nil
    }
    
    /// Turns on per-chat customization for `roomID` without changing any values yet — an explicit
    /// step so the Settings toggle has something concrete to flip on before the user edits a
    /// control. A no-op if the room already has an override.
    func enableOverride(forRoom roomID: String) async {
        guard rooms[roomID] == nil else { return }
        await save { $0.rooms[roomID] = $0.rooms[roomID] ?? [:] }
    }
    
    /// Sets one control's global default value.
    func setGlobal(controlID: String, optionID: String) async {
        await save { $0.global[controlID] = optionID }
    }
    
    /// Clears every per-room override for `roomID`, so it goes back to inheriting the global default.
    func resetRoom(_ roomID: String) async {
        guard rooms[roomID] != nil else { return }
        await save { $0.rooms[roomID] = nil }
    }
    
    // MARK: - Saving
    
    /// Sets one control's value for `roomID` only, without touching the global default or other rooms.
    /// False when it couldn't be saved, and then it shows as it was.
    @discardableResult
    func setRoomOverride(roomID: String, controlID: String, optionID: String) async -> Bool {
        await save { $0.rooms[roomID, default: [:]][controlID] = optionID }
    }
    
    /// Shows a change at once and saves it, one after the other so that the last one wins.
    @discardableResult
    private func save(_ change: @escaping (inout Content) -> Void) async -> Bool {
        change(&content)
        savesUnderWay += 1
        let earlier = lastSave
        let task = Task {
            _ = await earlier?.value
            let isSaved = await write(change)
            savesUnderWay -= 1
            showSaved()
            return isSaved
        }
        lastSave = task
        return await task.value
    }
    
    private func write(_ change: (inout Content) -> Void) async -> Bool {
        // One event holds every chat, so what couldn't be read must not be replaced.
        guard await load() else { return false }
        var new = saved
        change(&new)
        guard new != saved else { return true }
        new.revision = UUID().uuidString
        
        if let clientProxy {
            guard let data = try? JSONEncoder().encode(new) else { return false }
            let result = await clientProxy.setWitlyAccountDataEvent(eventType: Self.accountDataEventType, content: String(decoding: data, as: UTF8.self))
            if case .failure(let error) = result {
                WitlyLog.warning("style controls: failed writing account data: \(error)")
                return false
            }
            outdated.append(saved)
        }
        saved = new
        return true
    }
    
    private func showSaved() {
        if savesUnderWay == 0, content != saved {
            content = saved
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

extension WitlyRedesign {
    /// ⋯ in a chat, with the page "Witly in this chat", which replaces the panel's Settings. Then only switches such as Flirting
    /// go with a request, as nothing else can be set any more. A debug build can be started with `WITLY_IN_CHAT=1`.
    static let showsWitlyInChat = isOn("WITLY_IN_CHAT")
}

/// "Witly in this chat": whether it is on, the switches that the server lists, and the ways to what belongs to the chat.
@Observable
final class WitlyInChatModel {
    let roomID: String
    /// Empty when the chat has none.
    let chatName: String
    let chatSwitch: WitlyChatSwitch
    /// Whether the user can write there. Without that a reply idea has nowhere to go, ever.
    private(set) var hasField: Bool
    private var hasNews = false
    /// A switch couldn't be saved and is back where it was.
    var saveFailed = false
    
    @ObservationIgnored let styleControls: WitlyStyleControlsStore
    @ObservationIgnored private let assistant: WitlyAssistant
    @ObservationIgnored private let apiClient: AGChatAPIClient
    /// Nil once it has.
    @ObservationIgnored private var findField: ((String) async -> Bool)?
    
    /// Whether What Witly knows has something new. It doesn't say what. Turning Witly off deletes that too.
    var showsNews: Bool {
        hasNews && chatSwitch.isOn
    }
    
    /// - Parameters:
    ///   - hasField: Whether the user can write in the chat.
    ///   - findField: Finds that out, where it isn't known yet.
    init(roomID: String, assistant: WitlyAssistant, apiClient: AGChatAPIClient, hasField: Bool = true, findField: ((String) async -> Bool)? = nil) {
        self.roomID = roomID
        self.hasField = hasField
        self.findField = findField
        self.assistant = assistant
        self.apiClient = apiClient
        styleControls = assistant.styleControls
        chatName = assistant.knows.loader.chat(roomID: roomID)?.name ?? ""
        chatSwitch = .init(roomID: roomID, loader: assistant.knows.loader)
    }
    
    /// Every time the page appears, so that the dot goes once the user has looked.
    func load() async {
        async let field: Void = loadField()
        async let switches: Void = styleControls.loadSwitches(from: apiClient)
        async let values = styleControls.load()
        // The dot doesn't wait for the others.
        hasNews = await assistant.knows.hasNews(in: roomID)
        _ = await (field, switches, values)
    }
    
    private func loadField() async {
        guard let findField else { return }
        let isThere = await findField(roomID)
        guard !Task.isCancelled else { return }
        hasField = isThere
        self.findField = nil
    }
    
    func set(_ control: WitlyStyleControl, isOn: Bool) async {
        // One that worked must not take away the alert about one that didn't.
        if await !styleControls.setRoomOverride(roomID: roomID, controlID: control.id, optionID: isOn ? "on" : "off") {
            saveFailed = true
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension WitlyRedesign {
    /// The new + menu, and the bar for a voice message. Off in the normal app. A debug build can be started with `WITLY_PLUS=1`.
    static let showsPlusMenu = isOn("WITLY_PLUS")
}

extension EnvironmentValues {
    /// Only made-up screens and tests change it.
    @Entry var witlyShowsPlusMenu = WitlyRedesign.showsPlusMenu
    /// The chat that the message field belongs to, read when the + menu opens. Nil in previews.
    @Entry var witlyPlusChat: (@MainActor () -> WitlyPlusChat)?
}

/// Element's own identifiers stay on the choices that its menu has too.
enum WitlyPlusA11yIdentifiers {
    static let photo = "witly-plus-photo"
    static let photosOff = "witly-plus-photos_off"
    static let openSettings = "witly-plus-open_settings"
    static let discardVoice = "witly-voice-discard"
    static let stopVoice = "witly-voice-stop"
    static let playVoice = "witly-voice-play"
    static let sendVoice = "witly-voice-send"
}

/// What the + menu has to know about a chat.
nonisolated struct WitlyPlusChat: Equatable {
    /// Nil if it has none yet. The menu then has no title.
    var name: String?
    var platform = WitlyPlatformIdentity.unknown
    /// A bridge's bot gives another app away while it isn't known which one, or if this version of Witly doesn't know that app.
    var hasBridgeBot = false
    
    var isFromAnotherApp: Bool {
        platform != .unknown || hasBridgeBot
    }
}

@MainActor extension WitlyPlusChat {
    init(roomProxy: JoinedRoomProxyProtocol, clientProxy: ClientProxyProtocol) {
        let info = roomProxy.infoPublisher.value
        name = info.displayName
        platform = clientProxy.roomSummaryForIdentifier(roomProxy.id)?.platform ?? .unknown
        let server = WitlyPlatformIdentity.server(of: roomProxy.ownUserID)
        // The members may not be loaded yet, but a bridge's bot has made the chat.
        let isMadeByBot: Bool = info.creators.contains { Self.isBridgeBot($0, server: server) }
        hasBridgeBot = isMadeByBot || roomProxy.membersPublisher.value.contains { (member: RoomMemberProxyProtocol) -> Bool in
            guard member.membership == .join else { return false }
            return member.isServiceMember || Self.isBridgeBot(member.userID, server: server)
        }
    }
    
    /// Also the bot of an app that this version of Witly doesn't know, by the shape of its name: `telegrambot-1a2b3c4d`. That counts
    /// only on the user's own homeserver, where nobody else picks a name.
    private static func isBridgeBot(_ userID: String, server: String?) -> Bool {
        if WitlyBridgeIdentity.isBridgeBot(userID: userID) {
            return true
        }
        guard let server, WitlyPlatformIdentity.server(of: userID) == server else { return false }
        return userID.prefix { $0 != ":" }.wholeMatch(of: #/@[a-z]+bot(-[0-9a-f]{8})?/#) != nil
    }
}

/// What the + menu offers below the recent photos, in this order.
nonisolated enum WitlyPlusChoice: CaseIterable, Identifiable {
    case photos
    case file
    case location
    case poll
    case sticker
    case formatting
    
    var id: Self {
        self
    }
    
    /// Only what arrives in the other app. Read from the bridges that Witly runs; `AGENTS.md` §7.10 has the table.
    static func offered(in chat: WitlyPlusChat, takesLocation: Bool, hasStickers: Bool) -> [Self] {
        let isWhatsAppOrOwn = chat.platform == .whatsapp || !chat.isFromAnotherApp
        return allCases.filter { choice in
            switch choice {
            case .photos, .formatting: true
            case .file: isWhatsAppOrOwn || chat.platform == .slack
            case .location: isWhatsAppOrOwn && takesLocation
            case .poll: isWhatsAppOrOwn
            case .sticker: hasStickers && (isWhatsAppOrOwn || chat.platform == .instagram)
            }
        }
    }
}

/// What was tapped in the + menu.
enum WitlyPlusPick {
    case camera
    case photo(NSItemProvider)
    case choice(WitlyPlusChoice)
    
    /// Each does what it does in Element's menu. A photo goes the way of a pasted one: to the page where it is looked at before
    /// it is sent.
    var viewAction: ComposerToolbarViewAction {
        switch self {
        case .camera: .attach(.camera)
        case .photo(let provider): .handlePasteOrDrop(providers: [provider])
        case .choice(.photos): .attach(.photoLibrary)
        case .choice(.file): .attach(.file)
        case .choice(.location): .attach(.location)
        case .choice(.poll): .attach(.poll)
        case .choice(.sticker): .attach(.sticker)
        case .choice(.formatting): .enableTextFormatting
        }
    }
}

/// The + menu, open or closed.
@Observable
final class WitlyPlusMenu {
    var isOpen = false
    private(set) var chat = WitlyPlusChat()
    @ObservationIgnored private var pick: WitlyPlusPick?
    
    func open(in chat: WitlyPlusChat) {
        self.chat = chat
        pick = nil
        isOpen = true
    }
    
    /// Only the first tap counts, so that a quick second one opens nothing more.
    func choose(_ pick: WitlyPlusPick) {
        guard isOpen, self.pick == nil else { return }
        self.pick = pick
        isOpen = false
    }
    
    /// What was chosen, to be done once the menu is gone, as it opens a page or a sheet itself.
    func closed() -> WitlyPlusPick? {
        defer { pick = nil }
        return pick
    }
}

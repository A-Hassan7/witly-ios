//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension WitlyRedesign {
    /// The new + menu, and the bar for a voice message. Off in every build. A debug build can be started with `WITLY_PLUS=1`.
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
    /// A bridge's bot gives another app away while it isn't known which one.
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
        // The members may not be loaded yet, but a bridge's bot has made the chat.
        hasBridgeBot = info.creators.contains { WitlyBridgeIdentity.isBridgeBot(userID: $0) }
            || roomProxy.membersPublisher.value.contains { $0.membership == .join && WitlyBridgeIdentity.isBridgeBot(userID: $0.userID) }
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
            case .sticker: hasStickers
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

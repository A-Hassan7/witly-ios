//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension WitlyRedesign {
    /// The menu of a held message, "Seen by" and "Forward" of the redesign, in place of Element's. Off in the normal app.
    static let showsMessageMenu = isOn("WITLY_MESSAGE_MENU")
    
    /// A held message stays in the chat, with its reactions above it and a card below, in place of that menu where there is room.
    static let showsHeldMessage = showsMessageMenu && isOn("WITLY_HELD_MESSAGE")
    
    /// Whether holding a link or code opens that card too, in place of the menu that iOS has for it. Only in a chat, as the words under
    /// a photo that is open have no card.
    static func opensHeldMessage(in timeline: TimelineViewModel.Context?) -> Bool {
        showsHeldMessage && timeline != nil
    }
    
    /// Whether "Make something" opens the Make sheet with the message above it, also for words. Otherwise it is only for a photo,
    /// and opens today's page.
    static let makesFromMessages = showsMessageMenu && showsMakeSheet
}

extension View {
    /// `contextMenu`, or none at all: an empty one would still take the finger.
    @ViewBuilder
    func witlyContextMenu(isOn: Bool, @ViewBuilder items: () -> some View) -> some View {
        if isOn {
            contextMenu(menuItems: items)
        } else {
            self
        }
    }
}

nonisolated extension EventBasedTimelineItemProtocol {
    /// What stands for the message where it is quoted: its words, else what it is. Never the name of a file that the phone made up.
    var witlyQuote: String {
        guard let message = self as? EventBasedMessageTimelineItemProtocol else { return timelineMenuDescription }
        if let caption = message.mediaCaption?.trimmingCharacters(in: .whitespacesAndNewlines), !caption.isEmpty {
            return caption
        }
        return switch message.contentType {
        case .image: UntranslatedL10n.screenWitlyMessagePhoto
        case .video: L10n.commonVideo
        case .audio: L10n.commonAudio
        case .voice: L10n.commonVoiceMessage
        case .location: L10n.commonSharedLocation
        case .text, .emote, .notice, .file, .gallery: timelineMenuDescription
        }
    }
    
    /// Whether it reached the other app, as far as the phone knows. Not while it is on its way, nor when it failed.
    var witlyWasSent: Bool {
        isRemoteMessage && !hasFailedToSend && properties.witlyUndelivered?.what != .message
    }
    
    /// Whether something can be made from it: a photo, or words if those count too.
    func witlyCanMakeSomething(fromWords: Bool) -> Bool {
        self is ImageRoomTimelineItem || fromWords && isRemoteMessage && isCopyable && !body.isBlank
    }
}

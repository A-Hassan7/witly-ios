//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The held message that a popular meme or GIF is sent as a reply to. KLIPY hears nothing of it.
nonisolated struct WitlyPopularReply: Equatable {
    let roomID: String
    let eventID: String
    /// What its quote shows, as for any reply.
    let details: TimelineItemReplyDetails
    
    /// Nil for a message that can't be answered: not sent yet, or deleted.
    init?(to item: any EventBasedTimelineItemProtocol, in roomID: String) {
        guard let eventID = item.id.eventID, item.canBeRepliedTo, !item.isRedacted else { return nil }
        // As `TimelineInteractionHandler` does for the message field.
        let content: TimelineEventContent = switch item {
        case let message as EventBasedMessageTimelineItemProtocol: .message(message.contentType)
        case let poll as PollRoomTimelineItem: .poll(question: poll.poll.question)
        default: .message(.text(.init(body: item.body)))
        }
        self.roomID = roomID
        self.eventID = eventID
        details = .loaded(sender: item.sender, eventID: eventID, eventContent: content)
    }
}

extension WitlyRoomSuggestionsViewModel {
    /// Whether the menu of a held message has "GIFs & memes". Not while an edit or a voice message has the field, as the card can't open then.
    func canOpenPopular(replyingTo item: any EventBasedTimelineItemProtocol) -> Bool {
        hasPopularPill && !isOff && ideaCard?.canTakeIdea == true && item.witlyWasSent && WitlyPopularReply(to: item, in: roomID) != nil
    }
    
    /// "GIFs & memes" in the menu of a held message: the card, with the message as the quote above it. What is chosen there goes as a reply to it.
    func openPopular(replyingTo item: any EventBasedTimelineItemProtocol) {
        // As it is now: it can have been deleted or edited while the menu was open.
        let message = item.id.eventID.flatMap(loadedMessage) ?? item
        guard canOpenPopular(replyingTo: message), let reply = WitlyPopularReply(to: message, in: roomID) else { return }
        openPopular(for: reply)
    }
    
    /// The × of the quote. The card stays, and what is chosen goes without a reply.
    func removePopularReply() {
        movePopular { popularReply = nil }
    }
}

/// The message above the card with popular memes and GIFs, as Element shows the one that the message field replies to.
struct WitlyPopularQuote: View {
    let reply: WitlyPopularReply
    let onRemove: () -> Void
    
    @Environment(\.timelineContext) private var timelineContext
    
    var body: some View {
        if let timelineContext {
            MessageComposerReplyHeader(replyDetails: reply.details, action: onRemove)
                // That one reaches 4 over its edges, for the message field.
                .padding(.horizontal, 4)
                .environmentObject(timelineContext)
                .environment(\.shouldAutomaticallyLoadImages, !timelineContext.viewState.hideTimelineMedia)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("witly-popular-quote")
        }
    }
}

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

/// What is sent from the card and the page replies to: the message in the quote, or none.
@Observable
final class WitlyPopularTarget {
    private(set) var reply: WitlyPopularReply?
    /// From the tap on Send until it is in the chat or failed. It goes as what it was at the tap, so the quote can't be changed meanwhile.
    private(set) var isSending = false
    /// The message of the quote was deleted, and the user wasn't told yet.
    @ObservationIgnored private var isReplyDeleted = false
    
    init(reply: WitlyPopularReply? = nil) {
        self.reply = reply
    }
    
    /// Each opening sets it, so that the one from before never stays.
    /// - Returns: false while something is sent with another quote than this.
    func open(for reply: WitlyPopularReply?) -> Bool {
        guard !isSending || (self.reply == nil && reply == nil) else { return false }
        self.reply = reply
        isReplyDeleted = false
        return true
    }
    
    /// The × of the quote.
    func removeReply() {
        guard !isSending else { return }
        reply = nil
    }
    
    /// The quote goes when its message is deleted, and shows the new words of one that was edited.
    func update(from items: [RoomTimelineItemProtocol]) {
        guard let reply, let item = items.last(where: { $0.id.eventID == reply.eventID }) as? EventBasedTimelineItemProtocol else { return }
        let new = WitlyPopularReply(to: item, in: reply.roomID)
        if new != reply {
            self.reply = new
            isReplyDeleted = new == nil
        }
    }
    
    /// Fails once if the message was deleted, also during the download: the user chose it for that message, and has to see that it has gone.
    /// - Parameter send: gets the message, and what it has to ask right before the chat gets the picture.
    func send(_ send: @MainActor (_ reply: WitlyPopularReply?, _ check: @MainActor () throws -> Void) async throws -> Void) async throws {
        try check()
        isSending = true
        defer {
            isSending = false
            isReplyDeleted = false
        }
        try await send(reply, check)
    }
    
    private func check() throws {
        guard isReplyDeleted else { return }
        isReplyDeleted = false
        throw WitlyKlipyError.failed
    }
}

extension WitlyRoomSuggestionsViewModel {
    var popularReply: WitlyPopularReply? {
        popularTarget.reply
    }
    
    /// Never two quotes at once. The message field keeps the reply that it has, and shows it again as soon as the other quote has gone.
    var hidesQuoteInField: Bool {
        popularReply != nil && (isPopularUp || isPopularPresented)
    }
    
    /// Whether the menu of a held message has "GIFs & memes". Not while an edit or a voice message has the field or one is
    /// being sent, as the card can't open then.
    func canOpenPopular(replyingTo item: any EventBasedTimelineItemProtocol) -> Bool {
        hasPopularPill && !isOff && !popularTarget.isSending && ideaCard?.canTakeIdea == true && item.witlyWasSent && WitlyPopularReply(to: item, in: roomID) != nil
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
        movePopular { popularTarget.removeReply() }
    }
}

/// The message above the card with popular memes and GIFs, as Element shows the one that the message field replies to.
struct WitlyPopularQuote: View {
    let reply: WitlyPopularReply
    let onRemove: () -> Void
    
    @Environment(\.timelineContext) private var timelineContext
    
    var body: some View {
        if let timelineContext {
            MessageComposerReplyHeader(replyDetails: reply.details, witlyCloseTitle: UntranslatedL10n.screenWitlyPopularRemoveReply, action: onRemove)
                // That one reaches 4 over its edges, for the message field.
                .padding(.horizontal, 4)
                .environmentObject(timelineContext)
                .environment(\.shouldAutomaticallyLoadImages, !timelineContext.viewState.hideTimelineMedia)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("witly-popular-quote")
        }
    }
}

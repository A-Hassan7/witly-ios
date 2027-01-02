//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The card below a held message. Every person and message is invented.
struct WitlyHeldMessagePlanTests {
    private static let reply = TimelineItemMenuAction.reply(isThread: false)
    private static let delete = TimelineItemMenuAction.redact(isMedia: false)
    
    // MARK: - What stands where
    
    @Test("Somebody's message has the tiles, the four usual rows, and the rest behind More")
    func theirs() throws {
        let item = text()
        let plan = try plan(for: item, [.copyPermalink, .pin, .suggestReply, .makeSomething, .forward(itemID: item.id), .translate, .copy, Self.reply],
                            secondary: [.report])
        #expect(plan.tiles == [.suggest, .make])
        #expect(plan.rows == [Self.reply, .copy, .forward(itemID: item.id)])
        #expect(plan.more == [.translate, .pin, .copyPermalink, .report])
    }
    
    @Test("The user's own message has Edit after Reply, and what deletes as the last row, not behind More")
    func own() throws {
        let item = text(isOutgoing: true)
        let plan = try plan(for: item, [.suggestReply, .edit, .copy, .pin, .forward(itemID: item.id), Self.reply], secondary: [Self.delete])
        #expect(plan.rows == [Self.reply, .edit, .copy, .forward(itemID: item.id), Self.delete])
        #expect(plan.more == [.pin])
    }
    
    @Test("Once the app doesn't allow them any more, Edit and Delete are gone")
    func tooLate() throws {
        let plan = try plan(for: text(isOutgoing: true), [.edit, .copy, .pin, Self.reply], secondary: [Self.delete], canEdit: false, canDelete: false)
        #expect(plan.rows == [Self.reply, .copy])
        #expect(plan.more == [.pin])
    }
    
    @Test("What a group's admin deletes of somebody else is the last behind More")
    func admin() throws {
        let plan = try plan(for: text(), [.pin, Self.reply], secondary: [.report, Self.delete])
        #expect(plan.rows == [Self.reply])
        #expect(plan.more == [.pin, .report, Self.delete])
    }
    
    @Test("A message that wasn't sent has all its rows at once")
    func failed() throws {
        var item = text(id: .transactionID("1"), isOutgoing: true)
        item.properties.deliveryStatus = .sendingFailed(.unknown(reason: nil))
        let plan = try plan(for: item, [.edit, .copy, .viewSource], secondary: [Self.delete])
        #expect(plan.tiles.isEmpty)
        #expect(plan.rows == [.copy, .edit, .viewSource, Self.delete])
        #expect(plan.more.isEmpty)
    }
    
    @Test("A message that can't be read has no More with everything in it")
    func unreadable() throws {
        let plan = try plan(for: text(), [.copyPermalink])
        #expect(plan.rows == [.copyPermalink])
        #expect(plan.more.isEmpty)
    }
    
    @Test("GIFs & memes comes third, and only where Witly is on")
    func popular() throws {
        #expect(try plan(for: text(), [.suggestReply, .makeSomething, Self.reply], hasPopular: true).tiles == [.suggest, .make, .popular])
        #expect(try plan(for: text(), [Self.reply], hasPopular: true).tiles.isEmpty)
    }
    
    // MARK: - Sizes
    
    @Test("The card is as high as in the drawing")
    func height() {
        let metrics = WitlyHeldMessageCardMetrics(windowWidth: 393)
        #expect(abs(metrics.height(tiles: 3, rows: 4) - 277) < 0.5, "Somebody's words")
        #expect(abs(metrics.height(tiles: 3, rows: 6) - 369) < 0.5, "The user's own")
        #expect(abs(metrics.height(tiles: 2, rows: 3) - 231) < 0.5, "A voice message")
        #expect(abs(metrics.height(tiles: 0, rows: 5) - 244) < 0.5, "More")
    }
    
    @Test("On the narrowest iPhone it is lower, and a tile alone is as high as a row")
    func otherHeights() {
        #expect(abs(WitlyHeldMessageCardMetrics(windowWidth: 320).height(tiles: 3, rows: 6) - 349) < 0.5)
        #expect(abs(WitlyHeldMessageCardMetrics(windowWidth: 393).height(tiles: 1, rows: 3) - 203) < 0.5)
    }
    
    // MARK: - Which menu
    
    @Test("The largest text, an iPhone on its side and a message out of sight get the menu at the bottom")
    func route() {
        let context = TimelineViewModel.mock(timelineKind: .live).context
        let upright = TimelineItemActionMenuInfo(item: text(), witlyHeld: held(window: .init(width: 393, height: 852)))
        let onItsSide = TimelineItemActionMenuInfo(item: text(), witlyHeld: held(window: .init(width: 852, height: 393)))
        #expect(WitlyHeldMessageRoute.opensOverChat(upright, in: context, at: .xxxLarge))
        #expect(!WitlyHeldMessageRoute.opensOverChat(upright, in: context, at: .accessibility1))
        #expect(!WitlyHeldMessageRoute.opensOverChat(onItsSide, in: context, at: .large))
        #expect(!WitlyHeldMessageRoute.opensOverChat(.init(item: text()), in: context, at: .large))
    }
    
    @Test("Only one of the two menus opens")
    func sheet() {
        let context = TimelineViewModel.mock(timelineKind: .live).context
        context.actionMenuInfo = .init(item: text(), witlyHeld: held(window: .init(width: 393, height: 852)))
        #expect(WitlyHeldMessageRoute.sheet(in: context, at: .large).wrappedValue == nil)
        // A sheet that isn't there doesn't close the other menu.
        WitlyHeldMessageRoute.sheet(in: context, at: .large).wrappedValue = nil
        #expect(context.actionMenuInfo != nil)
        
        #expect(WitlyHeldMessageRoute.sheet(in: context, at: .accessibility1).wrappedValue != nil)
        WitlyHeldMessageRoute.sheet(in: context, at: .accessibility1).wrappedValue = nil
        #expect(context.actionMenuInfo == nil)
    }
    
    // MARK: - Helpers
    
    private func text(id: TimelineItemIdentifier.EventOrTransactionID = .eventID("$1"), isOutgoing: Bool = false) -> TextRoomTimelineItem {
        .init(id: .event(uniqueID: .init("1"), eventOrTransactionID: id), timestamp: .mock, isOutgoing: isOutgoing, isEditable: isOutgoing, canBeRepliedTo: true,
              sender: .init(id: isOutgoing ? "@sam:example.com" : "@priya:example.com"), content: .init(body: "ok but who's telling him"))
    }
    
    private func plan(for item: EventBasedTimelineItemProtocol, _ actions: [TimelineItemMenuAction], secondary: [TimelineItemMenuAction] = [],
                      canEdit: Bool = true, canDelete: Bool = true, hasPopular: Bool = false) throws -> WitlyHeldMessagePlan {
        let offered = TimelineItemMenuActions(isReactable: true, actions: actions, secondaryActions: secondary, emojiProvider: EmojiProvider(userSettings: .mock()))
        return try .init(actions: #require(offered), item: item, canEdit: canEdit, canDelete: canDelete, hasPopular: hasPopular)
    }
    
    private func held(window: CGSize) -> WitlyHeldMessage {
        .init(frame: .init(x: 20, y: 200, width: 120, height: 40), picture: UIImage(), background: nil, window: .init(size: window))
    }
}

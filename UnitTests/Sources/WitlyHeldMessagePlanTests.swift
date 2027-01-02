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
    
    @Test("Beside Edit stand the minutes, or that it is the last edit, never both")
    func note() {
        #expect(WitlyHeldMessageLayer.note(.init(minutes: 12, edits: nil)) == "12 min left")
        #expect(WitlyHeldMessageLayer.note(.init(minutes: 12, edits: 4)) == "12 min left")
        #expect(WitlyHeldMessageLayer.note(.init(minutes: 12, edits: 1)) == "1 edit left")
    }
    
    @Test("A caption can be removed only as long as it can be edited")
    func removeCaption() throws {
        let item = text(isOutgoing: true)
        #expect(try plan(for: item, [.editCaption, .removeCaption, Self.reply]).more == [.editCaption, .removeCaption])
        #expect(try plan(for: item, [.editCaption, .removeCaption, Self.reply], canEdit: false).more.isEmpty)
    }
    
    @Test("Ending a poll asks first, and Cancel does nothing")
    func endPoll() {
        var hasEnded = false
        let question = AlertInfo<Int>.witlyEndPoll(id: 1) { hasEnded = true }
        #expect(question.title == "End this poll?")
        #expect(question.message == "Nobody can vote after that.")
        #expect(question.primaryButton.action == nil)
        #expect(question.secondaryButton?.role == .destructive)
        question.secondaryButton?.action?()
        #expect(hasEnded)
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
    
    @Test("The chat behind shows the message no more once it moves or is cut, and still does while it stays")
    func moves() throws {
        let held = held(window: .init(width: 393, height: 852))
        let staying = try #require(place(of: held, cardHeight: 277))
        let moving = try #require(place(of: held, cardHeight: 620))
        #expect(!held.moves(to: staying))
        #expect(held.moves(to: moving))
    }
    
    @Test("Without the held message the picture of a cell shows only what is behind it")
    func behindCell() async throws {
        let places = WitlyMenuPlaces()
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = .init(x: 0, y: 0, width: 300, height: 400)
        let list = UITableView(frame: window.bounds)
        list.backgroundColor = .green
        list.contentInsetAdjustmentBehavior = .never
        let cell = UITableViewCell(frame: .init(x: 0, y: 100, width: 300, height: 80))
        cell.backgroundColor = .clear
        cell.contentConfiguration = UIHostingConfiguration {
            Color.red.background { WitlyMenuPlace(id: "held", places: places) }
        }
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(list)
        list.addSubview(cell)
        window.isHidden = false
        defer { window.isHidden = true }
        
        try await waitUntil { places.frame(of: "held")?.isEmpty == false }
        let ground = try #require(places.pictureBehindCell(of: "held"))
        #expect(abs(ground.frame.minY - 100) < 0.5)
        let pixel = try #require(ground.picture.cgImage?.cropping(to: .init(x: 150, y: 40, width: 1, height: 1)))
        #expect(try isGreen(pixel))
        // It is there again.
        #expect(cell.contentView.alpha == 1)
    }
    
    // MARK: - Helpers
    
    private func place(of held: WitlyHeldMessage, cardHeight: CGFloat) -> WitlyHeldMessagePlace? {
        held.place(cardHeight: cardHeight, hasReactions: true, isOutgoing: false, isRightToLeft: false, isLargestText: false)
    }
    
    private func isGreen(_ image: CGImage) throws -> Bool {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: .init(x: 0, y: 0, width: 1, height: 1))
        return pixel[1] > 200 && pixel[0] < 60
    }
    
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
        .init(frame: .init(x: 20, y: 200, width: 120, height: 40), picture: UIImage(), background: nil, ground: nil, window: .init(size: window))
    }
}

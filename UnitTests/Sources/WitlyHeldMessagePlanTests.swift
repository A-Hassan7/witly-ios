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
    
    @Test("GIFs & memes comes third, for every message that can be answered with one, also where Suggest is missing")
    func popular() throws {
        #expect(try plan(for: text(), [.suggestReply, .makeSomething, Self.reply], hasPopular: true).tiles == [.suggest, .make, .popular])
        #expect(try plan(for: text(), [Self.reply], hasPopular: true).tiles == [.popular])
        #expect(try plan(for: text(), [.suggestReply, .makeSomething, Self.reply], hasPopular: false).tiles == [.suggest, .make])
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
    
    @Test("The largest text and an iPhone on its side get the menu at the bottom")
    func route() {
        let state = TimelineViewModel.mock(timelineKind: .live).state
        let upright = held(window: .init(width: 393, height: 852))
        let onItsSide = held(window: .init(width: 852, height: 393))
        #expect(WitlyHeldMessageRoute.opensOverChat(upright, for: text(), isLargestText: false, in: state))
        #expect(!WitlyHeldMessageRoute.opensOverChat(upright, for: text(), isLargestText: true, in: state))
        #expect(!WitlyHeldMessageRoute.opensOverChat(onItsSide, for: text(), isLargestText: false, in: state))
    }
    
    @Test("Only one of the two menus opens, and closing one doesn't close the other")
    func sheet() {
        let context = TimelineViewModel.mock(timelineKind: .live).context
        context.actionMenuInfo = .init(item: text(), witlyHeld: held(window: .init(width: 393, height: 852)))
        #expect(WitlyHeldMessageRoute.sheet(in: context).wrappedValue == nil)
        WitlyHeldMessageRoute.sheet(in: context).wrappedValue = nil
        #expect(context.actionMenuInfo != nil)
        
        // A message that isn't on the screen has no picture.
        context.actionMenuInfo = .init(item: text())
        #expect(WitlyHeldMessageRoute.sheet(in: context).wrappedValue != nil)
        WitlyHeldMessageRoute.sheet(in: context).wrappedValue = nil
        #expect(context.actionMenuInfo == nil)
    }
    
    @Test("Every page that opens counts, also a call and one that was small, so the menu closes")
    func openedPages() {
        let root = NavigationRootCoordinator()
        var count = WitlyOpenedPages.shared.count
        func hasCounted() -> Bool {
            defer { count = WitlyOpenedPages.shared.count }
            return WitlyOpenedPages.shared.count > count
        }
        root.setOverlayCoordinator(BlankFormCoordinator())
        #expect(hasCounted())
        root.setOverlayPresentationMode(.minimized)
        #expect(!hasCounted())
        root.setOverlayPresentationMode(.fullScreen)
        #expect(hasCounted())
        root.setOverlayCoordinator(nil)
        #expect(!hasCounted())
        root.setSheetCoordinator(BlankFormCoordinator())
        #expect(hasCounted())
    }
    
    @Test("The chat behind shows the message no more once it moves or is cut, and still does while it stays")
    func moves() throws {
        let held = held(window: .init(width: 393, height: 852))
        let staying = try #require(place(of: held, cardHeight: 277))
        let moving = try #require(place(of: held, cardHeight: 620))
        #expect(!held.moves(to: staying))
        #expect(held.moves(to: moving))
    }
    
    @Test("The card keeps its upper edge for the rows behind More if they have room, and else moves up with the message just enough for them")
    func moreRows() throws {
        let held = held(window: .init(width: 393, height: 852), y: 500)
        let main = try #require(place(of: held, cardHeight: 277))
        #expect(place(of: held, cardHeight: 277, moreHeight: 290) == main)
        
        let more = try #require(place(of: held, cardHeight: 277, moreHeight: 336))
        #expect(more.card.height == 336)
        #expect(more.card.maxY == 844)
        #expect(more.card.minY == main.card.minY - 40)
        #expect(more.message.minY == main.message.minY - 40)
        
        // More than there is room for: they scroll.
        let most = try #require(place(of: held, cardHeight: 277, moreHeight: 2000))
        #expect(most.reactions?.minY == 8)
        #expect(most.card.maxY == 844)
    }
    
    @Test("A long message fades out below the reactions, with a gap between them and without their shadow")
    func longMessage() async throws {
        let size = CGSize(width: 393, height: 852)
        let held = WitlyHeldMessage(frame: .init(x: 20, y: -500, width: 120, height: 1200), picture: picture(of: .white, size: .init(width: 120, height: 852)),
                                    background: picture(of: .gray, size: size), ground: nil, window: .init(size: size))
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.overrideUserInterfaceStyle = .light
        defer { window.isHidden = true }
        try show(held, slide: WitlyMenuSlide(), in: window)
        
        // The row ends at 58 and the message begins at 66. Both are white.
        try await waitUntil { brightness(at: .init(x: 150, y: 12), in: window) > 240 && brightness(at: .init(x: 80, y: 96), in: window) > 240 }
        // Until everything stands.
        try await Task.sleep(for: .milliseconds(700))
        let behind = brightness(at: .init(x: 385, y: 62), in: window)
        try #require(behind < 150)
        #expect(abs(brightness(at: .init(x: 80, y: 62), in: window) - behind) < 5, "The gap has no shadow")
        let fade = [67, 78, 88].map { brightness(at: .init(x: 80, y: $0), in: window) }
        #expect(fade[0] >= behind - 5)
        #expect(fade[0] < behind + 30)
        #expect(fade[1] > fade[0] + 20)
        #expect(fade[2] > fade[1] + 20)
    }
    
    @Test("Without the held message the picture of a cell shows only what is behind it")
    func behindCell() async throws {
        let places = WitlyMenuPlaces()
        let (window, rows) = try list(with: places, rows: 1)
        defer { window.isHidden = true }
        
        try await waitUntil { places.frame(of: "held")?.isEmpty == false }
        let ground = try #require(places.pictureBehindCell(of: "held"))
        #expect(abs(ground.frame.minY - 100) < 0.5, "It is at \(ground.frame)")
        let pixel = try #require(ground.picture.cgImage?.cropping(to: .init(x: 150, y: 40, width: 1, height: 1)))
        #expect(try isGreen(pixel))
        // It is there again.
        #expect(try rows.cell(0).contentView.alpha == 1)
    }
    
    @Test("A row that was scrolled away is hidden and can still have the message, which is in another one by now")
    func hiddenRow() async throws {
        let places = WitlyMenuPlaces()
        let (window, rows) = try list(with: places, rows: 2)
        defer { window.isHidden = true }
        
        let cells = try [rows.cell(0), rows.cell(1)]
        // Both have the message before one of them is hidden. Otherwise only one could be found anyway.
        try await waitUntil { cells.allSatisfy { hasMessage($0) } }
        // Both ways, as they are found in no order.
        for (shown, place) in [(1, 180), (0, 100)] as [(Int, CGFloat)] {
            cells[1 - shown].isHidden = true
            cells[shown].isHidden = false
            try await waitUntil { places.frame(of: "held").map { abs($0.minY - place) < 0.5 } == true }
        }
        cells.forEach { $0.isHidden = true }
        #expect(places.frame(of: "held") == nil)
    }
    
    @Test("The pictures of the chat go with the menu, although the finger's slide stays")
    func picturesGo() async throws {
        let slide = WitlyMenuSlide()
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        defer { window.isHidden = true }
        weak let picture = try show(slide, in: window)
        try await waitUntil { slide.onChoose != nil }
        #expect(picture != nil)
        
        window.rootViewController = UIViewController()
        try await waitUntil { slide.onChoose == nil && picture == nil }
    }
    
    @Test("Only on a link the menu of a message waits for the one of iOS")
    func link() throws {
        let text = MessageTextView(usingTextLayoutManager: false)
        text.textContainerInset = .zero
        text.textContainer.lineFragmentPadding = 0
        text.frame = .init(x: 0, y: 0, width: 350, height: 100)
        let words = NSMutableAttributedString(string: "the place from before is example.com", attributes: [.font: UIFont.systemFont(ofSize: 17)])
        let link = (words.string as NSString).range(of: "example.com")
        try words.addAttribute(.link, value: #require(URL(string: "https://example.com")), range: link)
        text.attributedText = words
        text.layoutManager.ensureLayout(for: text.textContainer)
        
        let place = text.layoutManager.boundingRect(forGlyphRange: link, in: text.textContainer)
        #expect(text.witlyHasLink(at: .init(x: place.midX, y: place.midY)))
        #expect(!text.witlyHasLink(at: .init(x: 5, y: 10)))
        #expect(!text.witlyHasLink(at: .init(x: place.midX, y: 90)), "Below the text")
    }
    
    @Test("A message that is many screens long has a picture of its end")
    func veryLongMessage() async throws {
        let places = WitlyMenuPlaces()
        let (window, rows) = try list(with: places, rows: 1, rowHeight: 6000)
        defer { window.isHidden = true }
        
        try await waitUntil { places.frame(of: "held")?.height == 6000 }
        let picture = try #require(places.pictureOfEnd(of: "held", maxHeight: 400))
        #expect(picture.size == .init(width: 300, height: 400))
        let middle = CGPoint(x: 150 * picture.scale, y: 200 * picture.scale)
        let pixel = try #require(picture.cgImage?.cropping(to: .init(origin: middle, size: .init(width: 1, height: 1))))
        #expect(try isRed(pixel))
        _ = rows
    }
    
    // MARK: - Helpers
    
    /// The menu over an invented chat. Nothing here keeps the picture that it returns.
    private func show(_ slide: WitlyMenuSlide, in window: UIWindow) throws -> UIImage {
        let picture = UIGraphicsImageRenderer(size: .init(width: 120, height: 40)).image { _ in }
        let held = WitlyHeldMessage(frame: .init(x: 20, y: 200, width: 120, height: 40), picture: picture, background: nil, ground: nil,
                                    window: .init(size: .init(width: 393, height: 852)))
        try show(held, slide: slide, in: window)
        return picture
    }
    
    private func show(_ held: WitlyHeldMessage, slide: WitlyMenuSlide, in window: UIWindow) throws {
        let actions = try #require(TimelineItemMenuActions(isReactable: true, actions: [Self.reply, .copy], secondaryActions: [],
                                                           emojiProvider: EmojiProvider(userSettings: .mock())))
        let layer = WitlyHeldMessageLayer(item: text(), actions: actions, held: held, hasPopular: true, slide: slide) { _ in } onClose: { }
        window.rootViewController = UIHostingController(rootView: layer.environmentObject(TimelineViewModel.mock(timelineKind: .live).context))
        window.isHidden = false
    }
    
    private func picture(of color: UIColor, size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { renderer in
            color.setFill()
            renderer.fill(.init(origin: .zero, size: size))
        }
    }
    
    /// Up to 255.
    private func brightness(at point: CGPoint, in window: UIWindow) -> CGFloat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let shown = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        var pixel: UInt8 = 0
        guard let cut = shown.cgImage?.cropping(to: .init(origin: point, size: .init(width: 1, height: 1))),
              let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return 0 }
        context.draw(cut, in: .init(x: 0, y: 0, width: 1, height: 1))
        return CGFloat(pixel)
    }
    
    /// A green list with red rows from 100 down, all with the same message. `rows` has to stay as long as the list does.
    private func list(with places: WitlyMenuPlaces, rows count: Int, rowHeight: CGFloat = 80) throws -> (window: UIWindow, rows: Rows) {
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = .init(x: 0, y: 0, width: 300, height: 400)
        let rows = Rows(count: count, places: places)
        let list = rows.list
        list.frame = window.bounds
        list.backgroundColor = .green
        list.contentInsetAdjustmentBehavior = .never
        list.separatorStyle = .none
        list.rowHeight = rowHeight
        list.tableHeaderView = UIView(frame: .init(x: 0, y: 0, width: 300, height: 100))
        list.dataSource = rows
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(list)
        window.isHidden = false
        list.layoutIfNeeded()
        return (window, rows)
    }
    
    private final class Rows: NSObject, UITableViewDataSource {
        let list = UITableView()
        private let count: Int
        private let places: WitlyMenuPlaces
        
        init(count: Int, places: WitlyMenuPlaces) {
            self.count = count
            self.places = places
        }
        
        func cell(_ row: Int) throws -> UITableViewCell {
            try #require(list.cellForRow(at: .init(row: row, section: 0)))
        }
        
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
            count
        }
        
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            let cell = UITableViewCell()
            cell.backgroundColor = .clear
            cell.contentConfiguration = UIHostingConfiguration {
                Color.red.background { WitlyMenuPlace(id: "held", places: places) }
            }
            .margins(.all, 0)
            return cell
        }
    }
    
    private func hasMessage(_ view: UIView) -> Bool {
        if let place = view as? WitlyMenuPlace.PlaceView {
            return place.id == AnyHashable("held") && place.window != nil && !place.bounds.isEmpty
        }
        return view.subviews.contains { hasMessage($0) }
    }
    
    private func place(of held: WitlyHeldMessage, cardHeight: CGFloat, moreHeight: CGFloat? = nil) -> WitlyHeldMessagePlace? {
        held.place(cardHeight: cardHeight, moreHeight: moreHeight, hasReactions: true, isOutgoing: false, isRightToLeft: false, isLargestText: false)
    }
    
    private func isGreen(_ image: CGImage) throws -> Bool {
        let pixel = try pixel(of: image)
        return pixel[1] > 200 && pixel[0] < 60
    }
    
    private func isRed(_ image: CGImage) throws -> Bool {
        let pixel = try pixel(of: image)
        return pixel[0] > 200 && pixel[1] < 90 && pixel[3] == 255
    }
    
    private func pixel(of image: CGImage) throws -> [UInt8] {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: .init(x: 0, y: 0, width: 1, height: 1))
        return pixel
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
    
    private func held(window: CGSize, y: CGFloat = 200) -> WitlyHeldMessage {
        .init(frame: .init(x: 20, y: y, width: 120, height: 40), picture: UIImage(), background: nil, ground: nil, window: .init(size: window))
    }
}

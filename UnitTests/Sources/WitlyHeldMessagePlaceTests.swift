//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreGraphics
@testable import ElementX
import Testing

struct WitlyHeldMessagePlaceTests {
    /// Made up. The fewest rows are three.
    private static let usualCard = WitlyHeldMessagePlace.Card(width: 250, height: 340, leastHeight: 138)
    /// From 67 to 802 can be used.
    private static let usualWindow = WitlyHeldMessagePlace.Window(size: .init(width: 390, height: 844), top: 59, bottom: 34)
    /// From 28 to 659.
    private static let smallWindow = WitlyHeldMessagePlace.Window(size: .init(width: 375, height: 667), top: 20)
    /// From 28 to 560.
    private static let smallestWindow = WitlyHeldMessagePlace.Window(size: .init(width: 320, height: 568), top: 20)
    
    // MARK: - Up and down
    
    @Test("With room around it the message stays where it is, with the reactions above and the card below")
    func middle() throws {
        let place = try #require(place(y: 200))
        let reactions = try #require(place.reactions)
        #expect(isClose(reactions, .init(x: 20, y: 142, width: 290, height: 50)))
        #expect(isClose(place.message, .init(x: 20, y: 200, width: 120, height: 40)))
        #expect(!place.isMessageCut)
        #expect(isClose(place.card, .init(x: 20, y: 248, width: 250, height: 340)))
    }
    
    @Test("Near the top the message moves down just enough for the reactions", arguments: [-30, 60, 124] as [CGFloat])
    func nearTop(y: CGFloat) throws {
        let place = try #require(place(y: y))
        let reactions = try #require(place.reactions)
        #expect(isClose(reactions.minY, 67))
        #expect(isClose(place.message.minY, 125))
    }
    
    @Test("Near the bottom the message moves up just enough for the whole card", arguments: [416, 600, 830] as [CGFloat])
    func nearBottom(y: CGFloat) throws {
        let place = try #require(place(y: y))
        #expect(isClose(place.message.minY, 414))
        #expect(isClose(place.card.height, 340))
        #expect(isClose(place.card.maxY, 802))
    }
    
    @Test("A message that takes no reactions can stay higher")
    func noReactions() throws {
        let place = try #require(place(y: 70, reactionsWidth: nil))
        #expect(place.reactions == nil)
        #expect(isClose(place.message.minY, 70))
    }
    
    // MARK: - Too much for the screen
    
    @Test("A message that is too long is cut, so that the whole card shows", arguments: [-900, -400, 100, 700] as [CGFloat])
    func longMessage(y: CGFloat) throws {
        let place = try #require(place(y: y, height: 1200))
        #expect(place.isMessageCut)
        #expect(isClose(place.message.minY, 125))
        #expect(isClose(place.message.height, 329))
        #expect(isClose(place.card.height, 340))
        #expect(isClose(place.card.maxY, 802))
    }
    
    @Test("The rows scroll only once the least of the message is left")
    func highCard() throws {
        let card = WitlyHeldMessagePlace.Card(width: 250, height: 450, leastHeight: 132)
        let long = try #require(place(y: 100, height: 300, card: card, window: Self.smallestWindow))
        #expect(long.isMessageCut)
        #expect(isClose(long.message.height, 60))
        #expect(isClose(long.card.height, 414))
        
        let short = try #require(place(y: 100, height: 40, card: card, window: Self.smallestWindow))
        #expect(!short.isMessageCut)
        #expect(isClose(short.card.height, 434))
    }
    
    @Test("Wherever it is held, all of it is on the screen, in order, and nothing covers anything",
          arguments: [-900, -40, 0, 66, 125, 300, 420, 650, 900] as [CGFloat], [20, 40, 240, 470, 700, 2000] as [CGFloat])
    func inside(y: CGFloat, height: CGFloat) throws {
        for window in [Self.usualWindow, Self.smallWindow, Self.smallestWindow] {
            let gap = WitlyHeldMessagePlace.Measures.fitting(windowWidth: window.size.width).gap
            let place = try #require(place(y: y, height: height, window: window))
            let reactions = try #require(place.reactions)
            #expect(reactions.minY >= window.top + 7.5)
            #expect(isClose(place.message.minY - reactions.maxY, gap))
            #expect(isClose(place.card.minY - place.message.maxY, gap))
            #expect(place.card.maxY <= window.size.height - window.bottom - 7.5)
            #expect(isClose(place.card.height, 340))
            #expect(place.message.height >= min(height, 60) - 0.5)
        }
    }
    
    // MARK: - Sides
    
    @Test("The reactions and the card stand on the side of the message, also where the text goes from right to left",
          arguments: [(false, false), (true, false), (false, true), (true, true)])
    func side(isOutgoing: Bool, isRightToLeft: Bool) throws {
        let isOnRight = isOutgoing != isRightToLeft
        let place = try #require(place(x: isOnRight ? 250 : 20, y: 200, isOutgoing: isOutgoing, isRightToLeft: isRightToLeft))
        let reactions = try #require(place.reactions)
        if isOnRight {
            #expect(isClose(reactions.maxX, 370))
            #expect(isClose(place.card.maxX, 370))
        } else {
            #expect(isClose(reactions.minX, 20))
            #expect(isClose(place.card.minX, 20))
        }
    }
    
    @Test("What is wider than the room beside the message stays on the screen")
    func wideReactions() throws {
        let theirs = try #require(place(x: 50, y: 200, window: Self.smallestWindow))
        let theirReactions = try #require(theirs.reactions)
        #expect(isClose(theirReactions.minX, 20))
        #expect(isClose(theirs.card.minX, 50))
        
        let own = try #require(place(x: 150, y: 200, isOutgoing: true, window: Self.smallestWindow))
        let ownReactions = try #require(own.reactions)
        #expect(isClose(ownReactions.minX, 10))
        #expect(isClose(own.card.maxX, 270))
    }
    
    @Test("On the narrowest iPhone everything is a little smaller")
    func narrowMeasures() {
        #expect(WitlyHeldMessagePlace.Measures.fitting(windowWidth: 375) == .init())
        #expect(WitlyHeldMessagePlace.Measures.fitting(windowWidth: 320) == .init(reactionsHeight: 46, rowHeight: 44, gap: 6, sideMargin: 10))
    }
    
    // MARK: - No room
    
    @Test("The largest text has no room")
    func largestText() {
        #expect(place(y: 200) != nil)
        #expect(place(y: 200, isLargestText: true) == nil)
    }
    
    @Test("An iPhone on its side has no room", arguments: [375, 393, 440] as [CGFloat])
    func onItsSide(height: CGFloat) {
        let window = WitlyHeldMessagePlace.Window(size: .init(width: 850, height: height), left: 59, bottom: 21, right: 59)
        #expect(place(y: 100, window: window) == nil)
    }
    
    @Test("Without room for the fewest rows and the least of the message there is none, but a short message needs less")
    func highRows() {
        // They leave 50 for the message.
        let card = WitlyHeldMessagePlace.Card(width: 250, height: 900, leastHeight: 619)
        #expect(place(y: 200, height: 300, card: card) == nil)
        #expect(place(y: 200, height: 40, card: card) != nil)
    }
    
    @Test("Reactions or a card wider than the screen have no room")
    func tooWide() {
        #expect(place(y: 200, reactionsWidth: 370) == nil)
        #expect(place(y: 200, card: .init(width: 370, height: 340, leastHeight: 138)) == nil)
    }
    
    @Test("A message without a size has no place")
    func noMessage() {
        #expect(place(y: 200, height: 0) == nil)
    }
    
    // MARK: - Helpers
    
    private func place(x: CGFloat = 20, y: CGFloat, height: CGFloat = 40, reactionsWidth: CGFloat? = 290,
                       card: WitlyHeldMessagePlace.Card = usualCard, isOutgoing: Bool = false, isRightToLeft: Bool = false,
                       isLargestText: Bool = false, window: WitlyHeldMessagePlace.Window = usualWindow) -> WitlyHeldMessagePlace? {
        .init(message: .init(x: x, y: y, width: 120, height: height), reactionsWidth: reactionsWidth, card: card, isOutgoing: isOutgoing,
              isRightToLeft: isRightToLeft, isLargestText: isLargestText, measures: .fitting(windowWidth: window.size.width), window: window)
    }
    
    private func isClose(_ one: CGFloat, _ other: CGFloat) -> Bool {
        abs(one - other) < 0.5
    }
    
    private func isClose(_ one: CGRect, _ other: CGRect) -> Bool {
        isClose(one.minX, other.minX) && isClose(one.minY, other.minY) && isClose(one.width, other.width) && isClose(one.height, other.height)
    }
}

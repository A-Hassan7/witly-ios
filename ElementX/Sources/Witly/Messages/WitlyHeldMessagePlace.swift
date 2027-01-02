//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreGraphics

/// Where a held message, its reactions and the card with its actions stand, in the coordinates of the window: always the reactions, the message
/// and then the card. The message stays where it is, and moves only as far as the others need it to. Nothing uses it yet.
nonisolated struct WitlyHeldMessagePlace: Equatable {
    /// The sizes of the drawing.
    nonisolated struct Measures: Equatable {
        var reactionsHeight: CGFloat = 50
        var rowHeight: CGFloat = 46
        /// Between the message and what is above and below it.
        var gap: CGFloat = 8
        /// To the left and right, beside what the screen itself keeps free.
        var sideMargin: CGFloat = 12
        /// The same at the top and the bottom.
        var endMargin: CGFloat = 8
        /// A longer message is never cut to less.
        var leastMessageHeight: CGFloat = 60
        /// How much of a cut message fades, at its top.
        var fadeHeight: CGFloat = 24
        /// A lower window has no room, such as that of an iPhone on its side.
        var leastWindowHeight: CGFloat = 480
        
        static func fitting(windowWidth: CGFloat) -> Measures {
            windowWidth > 320 ? .init() : .init(reactionsHeight: 46, rowHeight: 44, gap: 6, sideMargin: 10)
        }
    }
    
    nonisolated struct Card: Equatable {
        var width: CGFloat
        /// With all its rows.
        var height: CGFloat
        /// With as few rows as may be seen at once. The others scroll.
        var leastHeight: CGFloat
    }
    
    nonisolated struct Window: Equatable {
        var size: CGSize
        /// What is not to be used at each side, such as under the clock. Left and right, also where the text goes from right to left.
        var top: CGFloat = 0
        var left: CGFloat = 0
        var bottom: CGFloat = 0
        var right: CGFloat = 0
    }
    
    /// Nil if the message takes none.
    let reactions: CGRect?
    /// The part of the message that shows. Of a cut one that is its end, beside the card.
    let message: CGRect
    let isMessageCut: Bool
    /// Lower than all its rows where they have to scroll.
    let card: CGRect
    
    /// Nil if there is no room, for the menu at the bottom to open instead.
    /// - Parameters:
    ///   - message: where the whole message is, also what is out of sight.
    ///   - reactionsWidth: nil for a message that takes no reactions.
    ///   - isOutgoing: whether the user wrote it, which decides the side.
    ///   - isLargestText: whether the text has one of the accessibility sizes, which never have room.
    init?(message: CGRect, reactionsWidth: CGFloat?, card: Card, isOutgoing: Bool, isRightToLeft: Bool, isLargestText: Bool, measures: Measures, window: Window) {
        let left = window.left + measures.sideMargin
        let right = window.size.width - window.right - measures.sideMargin
        let top = window.top + measures.endMargin
        let bottom = window.size.height - window.bottom - measures.endMargin
        
        let aboveMessage = reactionsWidth == nil ? 0 : measures.reactionsHeight + measures.gap
        /// For the message and the card together.
        let room = bottom - top - aboveMessage - measures.gap
        let leastMessageHeight = min(message.height, measures.leastMessageHeight)
        guard !isLargestText, !message.isEmpty, window.size.height >= measures.leastWindowHeight,
              max(reactionsWidth ?? 0, card.width) <= right - left,
              leastMessageHeight + min(card.height, card.leastHeight) <= room else { return nil }
        
        // The message gives way first, and the rows scroll only once the least of it is left.
        let messageHeight = min(message.height, max(leastMessageHeight, room - card.height))
        let cardHeight = min(card.height, room - messageHeight)
        let messageY = max(top + aboveMessage, min(bottom - cardHeight - measures.gap - messageHeight, message.maxY - messageHeight))
        
        let isOnRight = isOutgoing != isRightToLeft
        func x(width: CGFloat) -> CGFloat {
            max(left, min(right - width, isOnRight ? message.maxX - width : message.minX))
        }
        
        reactions = reactionsWidth.map { width in
            CGRect(x: x(width: width), y: messageY - aboveMessage, width: width, height: measures.reactionsHeight)
        }
        self.message = CGRect(x: message.minX, y: messageY, width: message.width, height: messageHeight)
        isMessageCut = messageHeight < message.height
        self.card = CGRect(x: x(width: card.width), y: messageY + messageHeight + measures.gap, width: card.width, height: cardHeight)
    }
}

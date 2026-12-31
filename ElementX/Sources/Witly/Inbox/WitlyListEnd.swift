//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Brings the list back to where it was once a chat is closed.
///
/// The bottom bar goes while a chat is open, so the list ends lower on the screen and can't be scrolled as far. If it was at its
/// end, iOS moves it, and leaves it there when the bar is back.
final class WitlyListEnd {
    struct Extent: Equatable {
        /// How far the list is scrolled. Counted from its top, as the bar of a page that goes can push the list down for a moment.
        let offset: CGFloat
        /// The same at the end of the list.
        let furthest: CGFloat
        /// The height of the screen that the list has, without what the bar covers.
        let room: CGFloat
    }
    
    private var last: Extent?
    /// Where the list was before it got more room, and how much it had then.
    private var place: (offset: CGFloat, room: CGFloat)?
    
    /// Call it whenever the list or the room for it may have changed.
    func look(at scrollView: UIScrollView, isUserScrolling: Bool) {
        let inset = scrollView.adjustedContentInset
        let room = scrollView.bounds.height - inset.bottom
        let extent = Extent(offset: scrollView.contentOffset.y + inset.top,
                            furthest: max(0, scrollView.contentSize.height - room + inset.top),
                            room: room)
        if let offset = changed(to: extent, isUserScrolling: isUserScrolling) {
            scrollView.setContentOffset(.init(x: scrollView.contentOffset.x, y: offset - inset.top), animated: false)
        }
    }
    
    /// - Returns: where the list has to go, if it has to. Only when the bar comes back, never for a chat that comes or goes.
    func changed(to new: Extent, isUserScrolling: Bool) -> CGFloat? {
        defer { last = new }
        guard !isUserScrolling else {
            place = nil
            return nil
        }
        guard let last else { return nil }
        
        if let place {
            if new.room < last.room - 0.5 {
                // The list may be shorter than before, so its old place may never be there again.
                if new.room < place.room + 0.5 {
                    self.place = nil
                }
                let offset = min(place.offset, new.furthest)
                return offset > new.offset + 0.5 ? offset : nil
            } else if abs(new.offset - last.offset) > 1.5, new.offset < new.furthest - 1 {
                // Something else has moved it, such as a tap on the clock. Not `nudge()`, which moves it by a point.
                self.place = nil
            }
        } else if new.room > last.room + 0.5, last.offset > new.furthest + 0.5 {
            place = (min(last.offset, last.furthest), last.room)
        }
        return nil
    }
}

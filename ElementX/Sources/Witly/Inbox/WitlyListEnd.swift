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
        let offset: CGFloat
        /// The offset at the end of the list.
        let furthest: CGFloat
        let contentHeight: CGFloat
    }
    
    private var last: Extent?
    /// Where the list was before its end came closer.
    private var place: CGFloat?
    
    /// Call it whenever the list or the room for it may have changed.
    func look(at scrollView: UIScrollView, isUserScrolling: Bool) {
        let inset = scrollView.adjustedContentInset
        let extent = Extent(offset: scrollView.contentOffset.y,
                            furthest: max(-inset.top, scrollView.contentSize.height - scrollView.bounds.height + inset.bottom),
                            contentHeight: scrollView.contentSize.height)
        if let offset = changed(to: extent, isUserScrolling: isUserScrolling) {
            scrollView.setContentOffset(.init(x: scrollView.contentOffset.x, y: offset), animated: false)
        }
    }
    
    /// - Returns: where the list has to go, if it has to.
    func changed(to new: Extent, isUserScrolling: Bool) -> CGFloat? {
        defer { last = new }
        guard !isUserScrolling else {
            place = nil
            return nil
        }
        guard let last else { return nil }
        
        if let place {
            if new.furthest > last.furthest + 0.5 {
                if new.furthest > place - 0.5 {
                    self.place = nil
                }
                let offset = min(place, new.furthest)
                return offset > new.offset + 0.5 ? offset : nil
            } else if new.offset < new.furthest - 1 {
                // Something else has moved it, such as a tap on the clock.
                self.place = nil
            }
        } else if new.contentHeight == last.contentHeight, new.furthest < last.furthest - 0.5, last.offset > new.furthest + 0.5 {
            place = min(last.offset, last.furthest)
        }
        return nil
    }
}

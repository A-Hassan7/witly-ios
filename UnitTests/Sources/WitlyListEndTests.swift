//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The list of chats is where it was once a chat is closed, although the bottom bar was gone meanwhile.
@MainActor
struct WitlyListEndTests {
    private let end = WitlyListEnd()
    
    @Test
    func atItsEndTheListComesBackToItsPlace() {
        #expect(changed(offset: 900, furthest: 900, isUserScrolling: true) == nil)
        #expect(changed(offset: 900, furthest: 900) == nil)
        // The bar goes, and iOS moves the list.
        #expect(changed(offset: 900, furthest: 872) == nil)
        #expect(changed(offset: 872, furthest: 872) == nil)
        // The bar comes back.
        #expect(changed(offset: 872, furthest: 900) == 900)
        #expect(changed(offset: 900, furthest: 900) == nil)
    }
    
    @Test
    func aListThatIsNotAtItsEndStays() {
        #expect(changed(offset: 300, furthest: 900) == nil)
        #expect(changed(offset: 300, furthest: 851) == nil)
        #expect(changed(offset: 300, furthest: 900) == nil)
    }
    
    /// Reading the chat took its number away, so the list is a little shorter.
    @Test
    func aShorterListGoesBackAsFarAsItCan() {
        #expect(changed(offset: 900, furthest: 900) == nil)
        #expect(changed(offset: 851, furthest: 851) == nil)
        #expect(changed(offset: 841, furthest: 841, contentHeight: 1690) == nil)
        #expect(changed(offset: 841, furthest: 890, contentHeight: 1690) == 890)
    }
    
    @Test
    func aListThatWasMovedSinceStays() {
        #expect(changed(offset: 900, furthest: 900) == nil)
        #expect(changed(offset: 851, furthest: 851) == nil)
        #expect(changed(offset: 700, furthest: 851, isUserScrolling: true) == nil)
        #expect(changed(offset: 700, furthest: 900) == nil)
        
        // By a tap on the clock, which no finger scrolls for.
        #expect(changed(offset: 900, furthest: 900, isUserScrolling: true) == nil)
        #expect(changed(offset: 851, furthest: 851) == nil)
        #expect(changed(offset: 0, furthest: 851) == nil)
        #expect(changed(offset: 0, furthest: 900) == nil)
    }
    
    /// Fewer chats, such as with a filter, and more again.
    @Test
    func chatsThatComeAndGoDoNotMoveTheList() {
        #expect(changed(offset: 900, furthest: 900) == nil)
        #expect(changed(offset: 200, furthest: 200, contentHeight: 1000) == nil)
        #expect(changed(offset: 200, furthest: 900) == nil)
    }
    
    @Test
    func itReadsAndMovesTheRealList() {
        let scrollView = UIScrollView(frame: .init(x: 0, y: 0, width: 390, height: 800))
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.contentSize = .init(width: 390, height: 1700)
        scrollView.contentInset.bottom = 83
        scrollView.contentOffset.y = 983
        end.look(at: scrollView, isUserScrolling: false)
        
        scrollView.contentInset.bottom = 34
        scrollView.contentOffset.y = 934
        end.look(at: scrollView, isUserScrolling: false)
        #expect(scrollView.contentOffset.y == 934)
        
        scrollView.contentInset.bottom = 83
        end.look(at: scrollView, isUserScrolling: false)
        #expect(scrollView.contentOffset.y == 983)
    }
    
    private func changed(offset: CGFloat, furthest: CGFloat, contentHeight: CGFloat = 1700, isUserScrolling: Bool = false) -> CGFloat? {
        end.changed(to: .init(offset: offset, furthest: furthest, contentHeight: contentHeight), isUserScrolling: isUserScrolling)
    }
}

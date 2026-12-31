//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The list of chats is where it was once a chat is closed, although the bottom bar was gone meanwhile.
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
        #expect(changed(offset: 890, furthest: 890, contentHeight: 1690) == nil)
        // A chat comes in later, and there would be room for the old place again.
        #expect(changed(offset: 890, furthest: 966, contentHeight: 1766) == nil)
        #expect(changed(offset: 890, furthest: 966, contentHeight: 1766) == nil)
    }
    
    @Test
    func aChatThatComesInMeanwhileDoesNotChangeThePlace() {
        #expect(changed(offset: 900, furthest: 900) == nil)
        #expect(changed(offset: 851, furthest: 851) == nil)
        #expect(changed(offset: 851, furthest: 927, contentHeight: 1776) == nil)
        // The list moves itself by a point for it, and back.
        #expect(changed(offset: 852, furthest: 927, contentHeight: 1776) == nil)
        #expect(changed(offset: 851, furthest: 927, contentHeight: 1776) == nil)
        #expect(changed(offset: 851, furthest: 976, contentHeight: 1776) == 900)
    }
    
    /// Such as once the keyboard is closed.
    @Test
    func aListThatKeepsTheRoomDoesNotMoveForAChatThatComesIn() {
        #expect(changed(offset: 900, furthest: 900) == nil)
        #expect(changed(offset: 600, furthest: 600) == nil)
        #expect(changed(offset: 600, furthest: 676, contentHeight: 1776) == nil)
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
    
    /// A long list on an iPhone without and with a home button, where the bar takes 49 and 83 points with it, and one that is
    /// only 28 points too long, so without the bar all of it fits.
    @Test(arguments: [(1700.0, 34.0), (1700, 0), (745, 34)])
    func itReadsAndMovesTheRealList(contentHeight: Double, insetWithoutBar: Double) {
        let scrollView = UIScrollView(frame: .init(x: 0, y: 0, width: 390, height: 800))
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.contentSize = .init(width: 390, height: contentHeight)
        scrollView.contentInset.bottom = 83
        scrollView.contentOffset.y = contentHeight - 717
        end.look(at: scrollView, isUserScrolling: false)
        
        scrollView.contentInset.bottom = insetWithoutBar
        let moved = max(0, contentHeight - 800 + insetWithoutBar)
        scrollView.contentOffset.y = moved
        end.look(at: scrollView, isUserScrolling: false)
        #expect(scrollView.contentOffset.y == CGFloat(moved))
        
        scrollView.contentInset.bottom = 83
        end.look(at: scrollView, isUserScrolling: false)
        #expect(scrollView.contentOffset.y == CGFloat(contentHeight - 717))
    }
    
    /// As measured on an iPhone SE: during Back the list gets 10 points more at its top for a moment, and only then the bar is there.
    @Test
    func aGapAtTheTopForAMomentDoesNotChangeThePlace() {
        let scrollView = UIScrollView(frame: .init(x: 0, y: 0, width: 375, height: 667))
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.contentSize = .init(width: 375, height: 694)
        for (top, bottom, offset) in [(0.0, 83.0, 110.0), (0, 0, 27), (10, 0, 17), (0, 0, 27)] {
            scrollView.contentInset = .init(top: top, left: 0, bottom: bottom, right: 0)
            scrollView.contentOffset.y = offset
            end.look(at: scrollView, isUserScrolling: false)
            #expect(scrollView.contentOffset.y == CGFloat(offset))
        }
        
        scrollView.contentInset.bottom = 83
        end.look(at: scrollView, isUserScrolling: false)
        #expect(scrollView.contentOffset.y == 110)
    }
    
    /// The bar may also be back while the gap is still there. Without it iOS moves the list by itself.
    @Test
    func theGapAtTheTopCountsForThePlace() {
        let scrollView = UIScrollView(frame: .init(x: 0, y: 0, width: 375, height: 667))
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.contentSize = .init(width: 375, height: 694)
        for (top, bottom, offset) in [(0.0, 83.0, 110.0), (0, 0, 27), (10, 0, 17)] {
            scrollView.contentInset = .init(top: top, left: 0, bottom: bottom, right: 0)
            scrollView.contentOffset.y = offset
            end.look(at: scrollView, isUserScrolling: false)
        }
        
        scrollView.contentInset.bottom = 83
        end.look(at: scrollView, isUserScrolling: false)
        #expect(scrollView.contentOffset.y == 100)
    }
    
    private func changed(offset: CGFloat, furthest: CGFloat, contentHeight: CGFloat = 1700, isUserScrolling: Bool = false) -> CGFloat? {
        end.changed(to: .init(offset: offset, furthest: furthest, room: contentHeight - furthest), isUserScrolling: isUserScrolling)
    }
}

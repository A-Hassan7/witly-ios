//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// How high a sheet is that takes its height from its content. `WitlySheetHeightUITests` tries it on a small iPhone.
struct WitlySheetHeightTests {
    /// An iPhone SE, which keeps 20 free at the top.
    private let small = WitlySheetRoom(windowHeight: 667, topInset: 20)
    private let smallOnItsSide = WitlySheetRoom(windowHeight: 375, isOnItsSide: true)
    private let usual = WitlySheetRoom(windowHeight: 874, topInset: 62, bottomInset: 34)
    
    @Test
    func aSheetThatFitsIsAsHighAsItsContent() {
        #expect(small.detents(for: 400, or: [], standsLowOnItsSide: true) == [.height(400)])
        #expect(small.detents(for: 607, or: [], standsLowOnItsSide: true) == [.height(607)])
        #expect(usual.detents(for: 700, or: [], standsLowOnItsSide: true) == [.height(700)])
        #expect(usual.detents(for: 569, or: [.large], standsLowOnItsSide: false) == [.height(569), .large])
    }
    
    /// Or a line could be cut by less than a point.
    @Test
    func itIsAWholeNumber() {
        #expect(small.detents(for: 400.2, or: [], standsLowOnItsSide: true) == [.height(401)])
        #expect(smallOnItsSide.detents(for: 200.2, or: [], standsLowOnItsSide: true) == [.height(201)])
        #expect(small.detents(for: 607.5, or: [], standsLowOnItsSide: true) == [.large])
    }
    
    @Test(arguments: [608, 700, 1400] as [CGFloat])
    func aSheetThatNeedsNearlyAllOfASmallScreenIsALargeOne(height: CGFloat) {
        #expect(small.detents(for: height, or: [], standsLowOnItsSide: true) == [.large])
        #expect(small.detents(for: height, or: [.medium], standsLowOnItsSide: false) == [.large])
    }
    
    /// What the bottom keeps free comes on top of the height of a sheet.
    @Test
    func theEdgesOfTheScreenCount() {
        #expect(usual.fits(738))
        #expect(!usual.fits(739))
    }
    
    @Test
    func aSheetWithHeightsOfItsOwnKeepsThem() {
        #expect(usual.detents(for: nil, or: [.medium, .large], standsLowOnItsSide: true) == [.medium, .large])
        #expect(usual.detents(for: nil, or: [], standsLowOnItsSide: true) == [.large])
    }
    
    @Test
    func onItsSideAStripStaysFreeAbove() {
        #expect(smallOnItsSide.detents(for: 200, or: [], standsLowOnItsSide: true) == [.height(200)])
        #expect(smallOnItsSide.detents(for: 900, or: [], standsLowOnItsSide: true) == [.height(331)])
        #expect(smallOnItsSide.detents(for: nil, or: [.medium, .large], standsLowOnItsSide: true) == [.height(331)])
        let withoutButton = WitlySheetRoom(windowHeight: 402, bottomInset: 20, isOnItsSide: true)
        #expect(withoutButton.detents(for: 900, or: [], standsLowOnItsSide: true) == [.height(338)])
    }
    
    /// It is a page there, whatever the heights are.
    @Test
    func onItsSideASheetWithACloseButtonStaysAPage() {
        #expect(smallOnItsSide.detents(for: 900, or: [], standsLowOnItsSide: false) == [.large])
    }
}

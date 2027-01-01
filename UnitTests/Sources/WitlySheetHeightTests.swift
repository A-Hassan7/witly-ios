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
    
    /// Then the buttons of Turn off and Forget scroll with the text. As high as the sheet is at most: a low one, or a page.
    @Test
    func onItsSideNotAllOfASheetMayFit() {
        #expect(!smallOnItsSide.cutsOnItsSide(331))
        #expect(smallOnItsSide.cutsOnItsSide(331.2))
        #expect(!smallOnItsSide.cutsOnItsSide(375, isPage: true))
        #expect(smallOnItsSide.cutsOnItsSide(376, isPage: true))
        let withoutButton = WitlySheetRoom(windowHeight: 402, bottomInset: 20, isOnItsSide: true)
        #expect(!withoutButton.cutsOnItsSide(338))
        #expect(withoutButton.cutsOnItsSide(339))
        #expect(!withoutButton.cutsOnItsSide(382, isPage: true))
        #expect(withoutButton.cutsOnItsSide(383, isPage: true))
        #expect(!small.cutsOnItsSide(1400), "Upright they stay as they are")
        #expect(!usual.cutsOnItsSide(1400, isPage: true))
    }
    
    // MARK: - The bar at the top
    
    /// A pull lifts the sheet over the status bar, which comes on top of the bar.
    @Test
    func aPullDoesNotChangeTheBar() {
        var bar = WitlySheetBar()
        #expect(bar.height == 0)
        bar.read(.init(height: 0))
        bar.read(.init(height: 54))
        for _ in 0..<100 {
            bar.read(.init(height: 64))
            #expect(bar.height == 54)
            bar.read(.init(height: 54))
            #expect(bar.height == 54)
        }
    }
    
    @Test
    func theBarIsAnotherOneOnItsSide() {
        var bar = WitlySheetBar()
        bar.read(.init(height: 54))
        bar.read(.init(height: 44, isOnItsSide: true))
        #expect(bar.height == 44)
        bar.read(.init(height: 54))
        #expect(bar.height == 54)
        // Hidden, it is no bar.
        bar.read(.init(height: 0, isOnItsSide: true))
        #expect(bar.height == 54)
    }
    
    // MARK: - Low and large in turn
    
    /// The low sheet is narrower, so the same words need a line more in it.
    @Test
    func aSheetAtTheLimitComesToRest() {
        var limit = WitlySheetLimit()
        var isLarge = false
        var changes = 0
        for _ in 0..<100 {
            let wasLarge = isLarge
            isLarge = limit.settled(isLarge ? 590 : 620, in: small) == .infinity
            changes += isLarge == wasLarge ? 0 : 1
        }
        #expect(isLarge)
        #expect(changes == 1)
    }
    
    @Test
    func aLargeSheetIsLowAgainWithMuchLessInIt() {
        var limit = WitlySheetLimit()
        #expect(limit.settled(607, in: small) == 607)
        #expect(limit.settled(607.5, in: small) == .infinity)
        #expect(limit.settled(500, in: small) == .infinity)
        #expect(limit.settled(400, in: small) == 400)
        #expect(limit.settled(600, in: small) == 600)
    }
    
    @Test
    func aTurnedIPhoneStartsAnew() {
        var limit = WitlySheetLimit()
        #expect(limit.settled(620, in: small) == .infinity)
        #expect(limit.settled(300, in: smallOnItsSide) == 300)
        #expect(limit.settled(590, in: small) == 590)
    }
    
    @Test
    func aLargeSheetOnItsSideIsAsHighAsItCanBe() {
        #expect(small.detents(for: .infinity, or: [], standsLowOnItsSide: true) == [.large])
        #expect(smallOnItsSide.detents(for: .infinity, or: [], standsLowOnItsSide: true) == [.height(331)])
    }
}

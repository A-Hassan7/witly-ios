//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// How high a sheet is that takes its height from its content. `WitlySheetHeightUITests` tries it on a small iPhone.
struct WitlySheetHeightTests {
    private let start = ContinuousClock.now
    
    /// An iPhone SE, which keeps 20 free at the top.
    private let small = WitlySheetRoom(windowHeight: 667, topInset: 20)
    private let smallOnItsSide = WitlySheetRoom(windowHeight: 375, isOnItsSide: true)
    private let usual = WitlySheetRoom(windowHeight: 874, topInset: 62, bottomInset: 34)
    
    // MARK: - The height of the content
    
    @Test
    func itIsAWholeNumber() {
        var height = WitlySheetHeight()
        height.want(400.2, at: start)
        #expect(height.value == 401)
        height.want(400.6, at: start)
        #expect(height.value == 401)
        // A point less is only another rounding.
        height.want(399.9, at: start)
        #expect(height.value == 401)
    }
    
    @Test
    func itFollowsTheContent() {
        var height = WitlySheetHeight()
        height.want(560, at: start)
        height.want(900, at: start)
        #expect(height.value == 900)
        height.want(320, at: start)
        #expect(height.value == 320)
        height.want(380, at: start)
        #expect(height.value == 380)
    }
    
    @Test
    func twoHeightsThatTakeTurnsEndAtTheHigherOne() {
        var height = WitlySheetHeight()
        var seen = [CGFloat]()
        for turn in 0..<100 {
            height.want(turn.isMultiple(of: 2) ? 580 : 612, at: start)
            seen.append(height.value ?? 0)
        }
        #expect(seen.first == 580)
        #expect(seen.dropFirst().allSatisfy { $0 == 612 })
    }
    
    @Test
    func threeHeightsThatTakeTurnsEndAtTheHighestOne() {
        var height = WitlySheetHeight()
        for turn in 0..<99 {
            height.want([580, 640, 612][turn % 3], at: start)
        }
        let settled = height.value
        #expect(settled == 640)
        for turn in 0..<99 {
            height.want([580, 640, 612][turn % 3], at: start)
            #expect(height.value == settled)
        }
    }
    
    /// Such as an error that goes again.
    @Test
    func itGoesBackAfterAWhile() {
        var height = WitlySheetHeight()
        height.want(300, at: start)
        height.want(340, at: start + .seconds(1))
        height.want(300, at: start + .seconds(3))
        #expect(height.value == 300)
    }
    
    /// A low sheet is narrower, so its lines break sooner and it needs more height, which makes it wide again.
    @Test
    func aSheetWhoseWidthDependsOnItsHeightComesToRest() {
        func needed(by sheet: CGFloat) -> CGFloat {
            sheet < 600 ? 612 : 580
        }
        var height = WitlySheetHeight()
        height.want(580, at: start)
        var changes = 0
        for _ in 0..<100 {
            let before = height.value ?? 0
            height.want(needed(by: before), at: start)
            changes += height.value == before ? 0 : 1
        }
        #expect(changes == 1)
        #expect(height.value == 612)
    }
    
    // MARK: - The room for it
    
    @Test
    func aSheetThatFitsIsAsHighAsItsContent() {
        #expect(small.detents(for: 400, or: [], standsLowOnItsSide: true) == [.height(400)])
        #expect(small.detents(for: 607, or: [], standsLowOnItsSide: true) == [.height(607)])
        #expect(usual.detents(for: 700, or: [], standsLowOnItsSide: true) == [.height(700)])
        #expect(usual.detents(for: 569, or: [.large], standsLowOnItsSide: false) == [.height(569), .large])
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

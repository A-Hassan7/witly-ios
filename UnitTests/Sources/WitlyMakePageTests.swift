//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreGraphics
@testable import ElementX
import Testing

/// Where the question about "Stop making" stands.
struct WitlyMakePageTests {
    private let page: CGFloat = 700
    
    @Test
    func theQuestionStandsBelowTheButton() {
        let place = WitlyBesideButton.place(of: 130, beside: button(at: 440), in: page)
        #expect(place == .init(top: 494, arrow: 494))
        // The last place with enough room below it.
        #expect(WitlyBesideButton.place(of: 130, beside: button(at: 504), in: page).top == 558)
    }
    
    @Test
    func withoutRoomBelowItStandsAbove() {
        let place = WitlyBesideButton.place(of: 130, beside: button(at: 505), in: page)
        #expect(place == .init(top: 369, arrow: 499))
        #expect(place.top + 130 == 505 - WitlyBesideButton.gap)
    }
    
    @Test("With large text it can be too high for both. It stays on the page and points at nothing")
    func withoutRoomAnywhereItCoversTheButton() {
        #expect(WitlyBesideButton.place(of: 500, beside: button(at: 300), in: page) == .init(top: 100, arrow: nil))
        #expect(WitlyBesideButton.place(of: 684, beside: button(at: 300), in: page) == .init(top: 8, arrow: nil))
    }
    
    private func button(at y: CGFloat) -> CGRect {
        .init(x: 16, y: y, width: 361, height: 48)
    }
}

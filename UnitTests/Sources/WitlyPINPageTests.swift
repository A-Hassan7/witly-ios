//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// `WitlyPINPageUITests` tries the page itself on an iPhone SE.
struct WitlyPINPageTests {
    @Test("Only the page with the X has less space, and only on a small iPhone")
    func space() {
        let usual = WitlyPINPageSpace(hasClose: false, isSmallPhone: false)
        #expect(WitlyPINPageSpace(hasClose: false, isSmallPhone: true) == usual)
        #expect(WitlyPINPageSpace(hasClose: true, isSmallPhone: false) == usual)
        
        let small = WitlyPINPageSpace(hasClose: true, isSmallPhone: true)
        #expect(usual.height - small.height > 52.0, "What the row with the 0 was short of")
    }
}

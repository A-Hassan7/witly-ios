//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CoreGraphics
@testable import ElementX
import SwiftUI
import Testing

/// How large Dub is on the coral pages, of which Welcome is the first.
struct WitlyWelcomeMascotTests {
    @Test("Smaller on a small iPhone and with large text, but never gone")
    func size() {
        #expect(size(isWelcome: true) == 184)
        #expect(size(isWelcome: false) == 140)
        #expect(size(isWelcome: true, isTight: true) == 120)
        #expect(size(isWelcome: false, isTight: true) == 108)
        #expect(size(isWelcome: true, textSize: .xxxLarge) == 184)
        #expect(size(isWelcome: true, isTight: true, textSize: .xxLarge) == 96)
        #expect(size(isWelcome: true, textSize: .accessibility1) == 96)
        #expect(size(isWelcome: false, isTight: true, textSize: .accessibility5) == 96)
    }
    
    @Test
    func anSEAndDisplayZoomAreTight() {
        #expect(WitlyWayIn.isTight(CGSize(width: 375, height: 667), isPhone: true))
        #expect(WitlyWayIn.isTight(CGSize(width: 320, height: 693), isPhone: true))
        #expect(WitlyWayIn.isTight(CGSize(width: 667, height: 375), isPhone: true))
        #expect(!WitlyWayIn.isTight(CGSize(width: 375, height: 812), isPhone: true))
        #expect(!WitlyWayIn.isTight(CGSize(width: 320, height: 640), isPhone: false))
    }
    
    private func size(isWelcome: Bool, isTight: Bool = false, textSize: DynamicTypeSize = .large) -> CGFloat {
        WitlyWayIn.coralMascot(isWelcome: isWelcome, isTight: isTight, textSize: textSize)
    }
}

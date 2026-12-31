//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// `WitlySheetHeightUITests` tries the pages themselves on an iPhone SE.
struct WitlyDialogButtonsTests {
    @Test(arguments: [.xLarge, .xxLarge, .xxxLarge, .accessibility1, .accessibility5] as [DynamicTypeSize])
    func theyScrollWithLargeText(size: DynamicTypeSize) {
        #expect(WitlyDialogButtons.scroll(at: size, isSmallPhone: false))
        #expect(WitlyDialogButtons.scroll(at: size, isSmallPhone: true))
    }
    
    @Test(arguments: [.xSmall, .medium, .large] as [DynamicTypeSize])
    func otherwiseOnlyOnASmallPhone(size: DynamicTypeSize) {
        #expect(!WitlyDialogButtons.scroll(at: size, isSmallPhone: false))
        #expect(WitlyDialogButtons.scroll(at: size, isSmallPhone: true))
    }
    
    @Test
    func aSmallPhoneIsOneOnItsSideToo() {
        #expect(WitlyDialogButtons.isSmallPhone(.init(width: 375, height: 667), isPhone: true))
        #expect(WitlyDialogButtons.isSmallPhone(.init(width: 667, height: 375), isPhone: true))
        #expect(!WitlyDialogButtons.isSmallPhone(.init(width: 375, height: 812), isPhone: true))
        #expect(!WitlyDialogButtons.isSmallPhone(.init(width: 375, height: 667), isPhone: false))
    }
    
    @Test
    func lessAboveTheIconOnlyWithLargeTextOnASmallPhone() {
        #expect(WitlyDialogButtons.topPadding(32, at: .xxxLarge, isSmallPhone: true) == 8)
        #expect(WitlyDialogButtons.topPadding(32, at: .large, isSmallPhone: true) == 32)
        #expect(WitlyDialogButtons.topPadding(32, at: .xxxLarge, isSmallPhone: false) == 32)
        #expect(WitlyDialogButtons.topPadding(20, at: .xLarge, isSmallPhone: true) == 0)
    }
}

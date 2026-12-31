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
        for isSmallPhone in [false, true] {
            #expect(WitlyDialogButtons.scrollWithLargeText.scroll(at: size, isSmallPhone: isSmallPhone))
            #expect(WitlyDialogButtons.scrollOnSmallPhone.scroll(at: size, isSmallPhone: isSmallPhone))
            #expect(!WitlyDialogButtons.stay.scroll(at: size, isSmallPhone: isSmallPhone))
        }
    }
    
    @Test(arguments: [.xSmall, .medium, .large] as [DynamicTypeSize])
    func otherwiseOnlyOnASmallPhoneAndWhereThePageSaysSo(size: DynamicTypeSize) {
        #expect(WitlyDialogButtons.scrollOnSmallPhone.scroll(at: size, isSmallPhone: true))
        #expect(!WitlyDialogButtons.scrollOnSmallPhone.scroll(at: size, isSmallPhone: false))
        #expect(!WitlyDialogButtons.scrollWithLargeText.scroll(at: size, isSmallPhone: true))
        #expect(!WitlyDialogButtons.stay.scroll(at: size, isSmallPhone: true))
    }
    
    @Test(arguments: [.xSmall, .large, .xLarge, .accessibility5] as [DynamicTypeSize])
    func atEverySizeWhereThePageSaysSo(size: DynamicTypeSize) {
        #expect(WitlyDialogButtons.scroll.scroll(at: size, isSmallPhone: true))
        #expect(WitlyDialogButtons.scroll.scroll(at: size, isSmallPhone: false))
    }
    
    @Test("Buttons that stay in place take a pull on a small phone, but not on the lock page")
    func theyTakePulls() {
        for buttons in [WitlyDialogButtons.scroll, .scrollWithLargeText, .scrollOnSmallPhone] {
            #expect(buttons.takePulls(isSmallPhone: true))
            #expect(!buttons.takePulls(isSmallPhone: false))
        }
        #expect(!WitlyDialogButtons.stay.takePulls(isSmallPhone: true))
    }
    
    /// The text field and all below it are to show, or the field goes to the upper edge.
    @Test
    func theFieldAndTheButtonsFitAboveTheKeyboard() {
        #expect(WitlyDialogFieldPlace(top: 300, contentHeight: 560, height: 300).fitsWithButtons)
        #expect(WitlyDialogFieldPlace(top: 300, contentHeight: 600, height: 300).fitsWithButtons)
        #expect(!WitlyDialogFieldPlace(top: 300, contentHeight: 601, height: 300).fitsWithButtons)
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

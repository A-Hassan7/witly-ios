//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// A number that breaks in the middle reads as another one: "−1,00" over "0".
@MainActor
struct WitlyNumberTextTests {
    /// What a page has on an iPhone SE.
    private let narrow: CGFloat = 335
    
    @Test
    func numbersKeepTheirSignAndCommas() {
        #expect(WitlyNumberText.numbers(in: "−1,981,816") == ["−1,981,816"])
        #expect(WitlyNumberText.numbers(in: "1,000 credits\n1,980,816 left") == ["1,000", "1,980,816"])
        #expect(WitlyNumberText.numbers(in: "5 seconds ×\u{A0}3,000 credits") == ["5", "×\u{A0}3,000"])
        #expect(WitlyNumberText.numbers(in: "Large share").isEmpty)
    }
    
    @Test
    func itOnlyGetsSmaller() {
        #expect(WitlyNumberText.sizes(from: .medium) == [.medium, .small, .xSmall])
        #expect(WitlyNumberText.sizes(from: .accessibility5).first == .accessibility5)
    }
    
    @Test("On one line and inside the place, also where it has to get smaller", arguments: [335, 250, 120] as [CGFloat],
          [.large, .xxxLarge, .accessibility1, .accessibility5] as [DynamicTypeSize])
    func aNumberNeverBreaks(width: CGFloat, textSize: DynamicTypeSize) {
        let number = size(of: WitlyNumberText(text: "−10,981,816"), in: width, textSize)
        #expect(number.height <= size(of: Text("1"), in: width, textSize).height + 1)
        #expect(number.width <= width + 0.5)
    }
    
    @Test("Words around it go on to the next line, in the same size as long as the number fits", arguments: [.large, .accessibility5] as [DynamicTypeSize])
    func wordsStillBreak(textSize: DynamicTypeSize) {
        let text = "The price changed to 1,000 credits. Nothing was used."
        let shown = size(of: WitlyNumberText(text: text), in: narrow, textSize)
        #expect(shown.height > size(of: Text("1"), in: narrow, textSize).height * 1.5)
        #expect(abs(shown.height - size(of: Text(text), in: narrow, textSize).height) < 1)
    }
    
    @Test("With very large text the credits stand 2 below what they are for, each on a line of its own", arguments: ["−1,000", "1,981,816"])
    func rowsOfTheBill(credits: String) {
        let row = WitlyMakeBillRow(title: "One meme", credits: credits)
        func line(_ textSize: DynamicTypeSize) -> CGFloat {
            size(of: Text("1"), in: narrow, textSize).height
        }
        #expect(abs(size(of: row, in: narrow, .accessibility5).height - (line(.accessibility5) * 2 + 2 + 16)) < 2)
        #expect(abs(size(of: row, in: narrow, .large).height - (line(.large) + 24)) < 2)
    }
    
    private func size(of view: some View, in width: CGFloat, _ textSize: DynamicTypeSize) -> CGSize {
        UIHostingController(rootView: view.font(WitlyTokens.Fonts.body).dynamicTypeSize(textSize))
            .sizeThatFits(in: .init(width: width, height: 10000))
    }
}

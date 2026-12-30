//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Not for a merge. Prints why "Photos are off" needs more height on iOS 27.3 than on 27.0, each line with "MEASURE".
struct WitlyPhotosOffMeasureTests {
    private static let message = UntranslatedL10n.screenWitlyChatPhotosOffMessage
    
    @Test
    func measure() {
        let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        let device = UIDevice.current
        say("iOS \(device.systemVersion), idiom \(device.userInterfaceIdiom.rawValue), scale \(UITraitCollection.current.displayScale)")
        say("languages \(Locale.preferredLanguages), bold text \(UIAccessibility.isBoldTextEnabled), text size \(UIApplication.shared.preferredContentSizeCategory.rawValue)")
        for style in [UIFont.TextStyle.body, .title2, .subheadline] {
            let font = UIFont.preferredFont(forTextStyle: style, compatibleWith: traits)
            let width = (Self.message as NSString).size(withAttributes: [.font: font]).width
            say("font \(style.rawValue): size \(font.pointSize), line \(font.lineHeight), leading \(font.leading), the message on one line \(width)")
        }
        say("one line: body \(height(Text("A").font(.body))), title2 \(height(Text("A").font(.title2.bold()))), subheadline \(height(Text("A").font(.subheadline)))")
        for width in [667, 750] as [CGFloat] {
            let inside = width - 28
            let text = Text(Self.message).fixedSize(horizontal: false, vertical: true)
            say("width \(width): header \(height(WitlySheetHeader(title: UntranslatedL10n.screenWitlyChatPhotosTitle) { }, width))")
            say("width \(width): words \(height(WitlyPhotosOffWords(isOnItsSide: true), width))")
            say("width \(width): button \(height(WitlyPhotosOffButton(isOnItsSide: true, bottomInset: 20) { }, width))")
            say("width \(width): title \(height(Text(UntranslatedL10n.screenWitlyChatPhotosOffTitle).font(WitlyTokens.Fonts.message), inside))")
            say("width \(width): message \(height(text.font(WitlyTokens.Fonts.preview), inside))")
            say("width \(width): message, fixed size 49 \(height(text.font(.system(size: 49)), inside))")
            say("width \(width): message, English \(height(text.font(.subheadline).typesettingLanguage(.init(languageCode: .english)), inside))")
            say("width \(width): message, weight not bold \(height(text.font(.subheadline).environment(\.legibilityWeight, .regular), inside))")
        }
    }
    
    private func height(_ view: some View, _ width: CGFloat = 2000) -> CGFloat {
        let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, .accessibility5))
        host.safeAreaRegions = []
        return host.sizeThatFits(in: .init(width: width, height: 2000)).height
    }
    
    private func say(_ words: String) {
        // swiftlint:disable:next print_deprecation
        print("MEASURE \(words)")
    }
}

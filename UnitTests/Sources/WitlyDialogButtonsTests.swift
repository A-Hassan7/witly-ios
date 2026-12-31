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
        #expect(WitlyDialogFieldPlace(top: 300, bottom: 350, contentHeight: 560, height: 300).target == .buttons)
        #expect(WitlyDialogFieldPlace(top: 300, bottom: 350, contentHeight: 600, height: 300).target == .buttons)
        #expect(WitlyDialogFieldPlace(top: 300, bottom: 350, contentHeight: 601, height: 300).target == .fieldAtTheTop)
    }
    
    @Test("Where the buttons stay in place, the page scrolls only if they or the keyboard would cover the field")
    func theFieldAboveButtonsThatStay() {
        #expect(WitlyDialogFieldPlace(top: 250, bottom: 300, contentHeight: 316, height: 380, buttonsHeight: 80).target == nil)
        #expect(WitlyDialogFieldPlace(top: 251, bottom: 301, contentHeight: 317, height: 380, buttonsHeight: 80).target == .fieldAboveTheButtons)
        // More than the room there is.
        #expect(WitlyDialogFieldPlace(top: 0, bottom: 301, contentHeight: 317, height: 380, buttonsHeight: 80).target == .fieldAtTheTop)
    }
    
    /// The keyboard of an iPhone SE, and the same with the bar for passwords above the keys.
    @Test("The field in use is in view above the keyboard and the buttons, as low as an iPhone SE is",
          arguments: [216, 276] as [CGFloat], [.large, .xxxLarge] as [DynamicTypeSize])
    func theFieldInUseShows(keyboard: CGFloat, size: DynamicTypeSize) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = .init(x: 0, y: 0, width: 375, height: 667)
        let host = UIHostingController(rootView: PageWithAField().dynamicTypeSize(size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await waitUntil { textField(in: host.view) != nil }
        let field = try #require(textField(in: host.view))
        // In place of the keyboard, whose height a test can't choose.
        field.inputView = UIView()
        try #require(field.becomeFirstResponder())
        defer { field.resignFirstResponder() }
        host.additionalSafeAreaInsets.bottom = keyboard - window.safeAreaInsets.bottom
        
        let scrollView = try #require(sequence(first: field as UIView, next: \.superview).first { $0 is UIScrollView } as? UIScrollView)
        try await waitUntil {
            // All of its background, 16 points around the text.
            let whole = field.convert(field.bounds, to: window).insetBy(dx: 0, dy: -16)
            let room = scrollView.convert(scrollView.bounds, to: window).inset(by: scrollView.adjustedContentInset)
            return room.maxY <= window.bounds.maxY - keyboard + 0.5 && whole.minY >= room.minY - 0.5 && whole.maxY <= room.maxY + 0.5
        }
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
    
    // MARK: - Helpers
    
    /// As high as the page for the password of "Reset identity".
    private struct PageWithAField: View {
        @State private var text = ""
        
        var body: some View {
            FullscreenDialog {
                VStack(spacing: 16) {
                    Color.red.frame(height: 240)
                    TextField("", text: $text)
                        .padding()
                        .background(Color.yellow)
                        .witlyDialogField()
                }
                .padding(16)
            } bottomContent: {
                Color.blue.frame(height: 48)
            }
        }
    }
    
    private func textField(in view: UIView) -> UITextField? {
        view as? UITextField ?? view.subviews.lazy.compactMap { textField(in: $0) }.first
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

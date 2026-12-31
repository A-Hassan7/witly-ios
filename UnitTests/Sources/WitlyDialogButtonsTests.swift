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
        let fits = WitlyDialogFieldPlace(top: 300, bottom: 350, end: 600, height: 300)
        #expect(fits.target(scrolled: 300) == nil)
        #expect(fits.target(scrolled: 200) == .buttons, "The button is behind the keyboard")
        #expect(fits.target(scrolled: 340) == .buttons, "The field is above what shows")
        let tooHigh = WitlyDialogFieldPlace(top: 300, bottom: 350, end: 601, height: 300)
        #expect(tooHigh.target(scrolled: 200) == .fieldAtTheTop)
        #expect(tooHigh.target(scrolled: 300) == nil)
        // Nothing has to scroll.
        #expect(WitlyDialogFieldPlace(top: 100, bottom: 150, end: 300, height: 300).target(scrolled: 0) == nil)
    }
    
    @Test("Where the buttons stay in place, the page scrolls only if they or the keyboard would cover the field")
    func theFieldAboveButtonsThatStay() {
        #expect(WitlyDialogFieldPlace(top: 250, bottom: 300, end: 316, height: 380, buttonsHeight: 80).target(scrolled: 0) == nil)
        let covered = WitlyDialogFieldPlace(top: 260, bottom: 310, end: 326, height: 380, buttonsHeight: 80)
        #expect(covered.target(scrolled: 0) == .fieldAboveTheButtons)
        #expect(covered.target(scrolled: 10) == nil)
        #expect(covered.target(scrolled: 270) == .fieldAboveTheButtons, "The field is above what shows")
        // More than the room there is.
        #expect(WitlyDialogFieldPlace(top: 20, bottom: 321, end: 337, height: 380, buttonsHeight: 80).target(scrolled: 0) == .fieldAtTheTop)
    }
    
    @Test("Each time something else has moved the page away from the field it goes back, but not once somebody scrolls")
    func thePageGoesBackToTheField() async throws {
        let scroll = WitlyDialogScroll()
        let field = UUID()
        let place = WitlyDialogFieldPlace(top: 300, bottom: 350, end: 600, height: 300)
        var asked = 0
        scroll.placed(field, at: place) { _ in asked += 1 }
        try await waitUntil { asked == 1 }
        // It scrolls there.
        scroll.changed(isResting: false, isByHand: false)
        scroll.moved(to: 150)
        #expect(asked == 1, "Not while it moves")
        scroll.moved(to: 300)
        scroll.changed(isResting: true, isByHand: false)
        #expect(asked == 1)
        // SwiftUI scrolls to the cursor, later.
        scroll.keyboardStands()
        scroll.moved(to: 160)
        #expect(asked == 2)
        scroll.moved(to: 300)
        
        scroll.changed(isResting: false, isByHand: true)
        scroll.moved(to: 100)
        scroll.changed(isResting: true, isByHand: false)
        scroll.keyboardStands()
        #expect(asked == 2)
        
        // A higher keyboard.
        scroll.placed(field, at: .init(top: 300, bottom: 350, end: 600, height: 310)) { _ in asked += 1 }
        try await waitUntil { asked == 3 }
        scroll.left(field)
        scroll.moved(to: 0)
        #expect(asked == 3)
    }
    
    @Test("A layout that changes from frame to frame makes the page scroll once, when it stays as it is")
    func aLayoutThatKeepsChanging() async throws {
        let scroll = WitlyDialogScroll()
        let field = UUID()
        var heights: [CGFloat] = []
        for step in 1...200 {
            let height = CGFloat(300 - step)
            scroll.placed(field, at: .init(top: 300, bottom: 350, end: 700, height: height)) { _ in heights.append(height) }
            // Nor by any of what else happens meanwhile.
            scroll.moved(to: CGFloat(step))
            scroll.keyboardStands()
        }
        #expect(heights.isEmpty)
        try await waitUntil { !heights.isEmpty }
        // Long enough for all the others.
        try await Task.sleep(for: WitlyDialogScroll.settleTime * 3)
        #expect(heights == [100])
    }
    
    @Test("A layout that changes under a scrolling finger doesn't take the page away from it")
    func aLayoutThatChangesUnderAFinger() async throws {
        let scroll = WitlyDialogScroll()
        let field = UUID()
        var asked = 0
        scroll.changed(isResting: false, isByHand: true)
        scroll.placed(field, at: .init(top: 300, bottom: 350, end: 600, height: 300)) { _ in asked += 1 }
        try await Task.sleep(for: WitlyDialogScroll.settleTime * 3)
        // It rolls on, and rests.
        scroll.changed(isResting: false, isByHand: false)
        scroll.changed(isResting: true, isByHand: false)
        scroll.moved(to: 100)
        #expect(asked == 0)
        scroll.placed(field, at: .init(top: 300, bottom: 350, end: 600, height: 310)) { _ in asked += 1 }
        try await waitUntil { asked == 1 }
    }
    
    @Test("What moves the page later is left alone, such as VoiceOver on its way to the text above the field")
    func whatMovesThePageLater() async throws {
        let scroll = WitlyDialogScroll()
        var asked = 0
        scroll.placed(UUID(), at: .init(top: 300, bottom: 350, end: 600, height: 300)) { _ in asked += 1 }
        try await waitUntil { asked == 1 }
        scroll.moved(to: 300)
        let later = ContinuousClock.now + WitlyDialogScroll.watchTime + .milliseconds(1)
        scroll.moved(to: 100, at: later)
        scroll.changed(isResting: true, isByHand: false, at: later)
        #expect(asked == 1)
    }
    
    @Test("If something always moves the page away it stops trying, until the keyboard stands")
    func itGivesUp() async throws {
        let scroll = WitlyDialogScroll()
        var asked = 0
        scroll.placed(UUID(), at: .init(top: 300, bottom: 350, end: 600, height: 300)) { _ in asked += 1 }
        try await waitUntil { asked == 1 }
        scroll.keyboardStands()
        #expect(asked == 2)
        for step in 1...20 {
            scroll.moved(to: CGFloat(step))
        }
        #expect(asked == 1 + WitlyDialogScroll.mostTries)
        scroll.keyboardStands()
        #expect(asked == 2 + WitlyDialogScroll.mostTries)
    }
    
    /// iOS puts the same part of the field and of the room it reckons with on each other. That room can be another than ours.
    @Test("Where iOS stops above the upper edge the page asks for the field lower, until it is there, and where it stops right it doesn't",
          arguments: [(20, 380), (20, 400), (20, 440), (64, 400), (0, 380)] as [(CGFloat, CGFloat)])
    func theFieldBelowTheClock(tooFarUp: CGFloat, room: CGFloat) async throws {
        let scroll = WitlyDialogScroll()
        let place = WitlyDialogFieldPlace(top: 300, bottom: 380, end: 900, height: 380)
        let inset = max(tooFarUp, 20)
        var asked = 0
        var scrolled: CGFloat = 0
        scroll.placed(UUID(), at: place) { target in
            #expect(target == .fieldAtTheTop)
            asked += 1
            scrolled = (place.top + tooFarUp - place.anchorAtTheTop(lower: scroll.lower).y * (room - 80)).rounded()
        }
        try await waitUntil { asked == 1 }
        // It may take longer than the page is watched.
        let later = ContinuousClock.now + WitlyDialogScroll.watchTime + .milliseconds(1)
        for _ in 0..<WitlyDialogScroll.mostTries {
            scroll.changed(isResting: false, isByHand: false, at: later)
            scroll.moved(to: scrolled, below: inset, at: later)
            scroll.changed(isResting: true, isByHand: false, at: later)
        }
        #expect(place.target(scrolled: scrolled) == nil)
        #expect(asked <= WitlyDialogScroll.mostTries)
        #expect((asked == 1) == (tooFarUp == 0))
        
        // Later the page is left where it is, such as by VoiceOver.
        let before = asked
        scroll.changed(isResting: false, isByHand: false, at: later)
        scroll.moved(to: 310, below: inset, at: later)
        scroll.changed(isResting: true, isByHand: false, at: later)
        #expect(asked == before)
    }
    
    @Test("If something else has moved the page far away, that says nothing about where iOS stops")
    func farFromTheUpperEdge() async throws {
        let scroll = WitlyDialogScroll()
        var asked = 0
        scroll.placed(UUID(), at: .init(top: 300, bottom: 380, end: 900, height: 380)) { _ in asked += 1 }
        try await waitUntil { asked == 1 }
        scroll.changed(isResting: false, isByHand: false)
        scroll.moved(to: 200, below: 20)
        scroll.changed(isResting: true, isByHand: false)
        #expect(asked == 2)
        #expect(scroll.lower == 0)
    }
    
    /// The keyboard of an iPhone SE, and the same with the bar for passwords above the keys.
    @Test("The field in use is in view above the keyboard and the buttons, as low as an iPhone SE is",
          arguments: [216, 276] as [CGFloat], [.large, .xxxLarge, .accessibility3, .accessibility5] as [DynamicTypeSize])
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
        let shows = {
            // All of its background, 16 points around the text.
            let whole = field.convert(field.bounds, to: window).insetBy(dx: 0, dy: -16)
            let room = scrollView.convert(scrollView.bounds, to: window).inset(by: scrollView.adjustedContentInset)
            // The buttons are the end of what scrolls, or below the room if they stay in place. Here there is always enough for them too.
            let end = scrollView.contentSize.height - scrollView.contentOffset.y - scrollView.bounds.height + scrollView.adjustedContentInset.bottom
            let showsButtons = size < .xLarge || end <= 1.5
            return room.maxY <= window.bounds.maxY - keyboard + 0.5 && whole.minY >= room.minY - 1.5 && whole.maxY <= room.maxY + 1.5 && showsButtons
        }
        try await waitUntil(shows)
        // As SwiftUI does for the cursor once the keyboard stands: the lower edge of the field and the buttons are behind it again.
        NotificationCenter.default.post(name: UIResponder.keyboardDidShowNotification, object: nil)
        scrollView.contentOffset.y -= 60
        try #require(!shows())
        try await waitUntil(shows)
    }
    
    @Test("Without room for the buttons too, the field is at the upper edge but not under the clock")
    func theFieldAtTheUpperEdge() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = .init(x: 0, y: 0, width: 375, height: 667)
        let host = UIHostingController(rootView: PageWithAField(buttonsHeight: 500).dynamicTypeSize(.accessibility5))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await waitUntil { textField(in: host.view) != nil }
        let field = try #require(textField(in: host.view))
        field.inputView = UIView()
        try #require(field.becomeFirstResponder())
        defer { field.resignFirstResponder() }
        // As high as the clock row at least, also on an iPhone without one.
        host.additionalSafeAreaInsets = .init(top: 20, left: 0, bottom: 216 - window.safeAreaInsets.bottom, right: 0)
        
        let isAtTheEdge = {
            let whole = field.convert(field.bounds, to: window).insetBy(dx: 0, dy: -16)
            return abs(whole.minY - host.view.safeAreaInsets.top) <= 2
        }
        try await waitUntil(isAtTheEdge)
        // And it stays there.
        try await Task.sleep(for: .milliseconds(500))
        #expect(isAtTheEdge())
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
        var buttonsHeight: CGFloat = 48
        
        @State private var text = ""
        
        var body: some View {
            FullscreenDialog {
                VStack(spacing: 16) {
                    // At every text size higher than the room, so that the page has to scroll.
                    Color.red.frame(height: 400)
                    TextField("", text: $text)
                        .padding()
                        .background(Color.yellow)
                        .witlyDialogField()
                }
                .padding(16)
            } bottomContent: {
                Color.blue.frame(height: buttonsHeight)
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

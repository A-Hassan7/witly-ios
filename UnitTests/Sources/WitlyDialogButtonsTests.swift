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
    
    /// Without a bar, with one, on a larger iPhone, and with a field that takes most of the room.
    @Test("Where iOS goes on to the top of the screen, one more scroll puts the field below the clock",
          arguments: [Room(inset: 20, height: 380), .init(inset: 64, height: 380), .init(inset: 106, height: 432),
                      .init(inset: 64, height: 380, field: 300)])
    func theFieldBelowTheClock(room: Room) async throws {
        // iOS reckons with the room up to the top of the screen.
        let rests = try await rests(in: room, tooFarUp: room.inset, height: room.height + room.inset)
        #expect(rests == [300 + room.inset, 300])
    }
    
    @Test("If iOS reckons with less room, the field gets closer to its place but never below it")
    func theFieldGetsCloserFromOneSide() async throws {
        let rests = try await rests(in: .init(inset: 64, height: 380), tooFarUp: 64, height: 380)
        #expect(rests == rests.sorted(by: >))
        #expect(try abs(#require(rests.last) - 300) <= WitlyDialogFieldPlace.slack)
        #expect(rests.count <= WitlyDialogScroll.mostTries)
    }
    
    @Test("Where iOS stops at the right place the page scrolls once")
    func iOSStopsBelowTheClock() async throws {
        #expect(try await rests(in: .init(inset: 20, height: 380), tooFarUp: 0, height: 380) == [300])
    }
    
    @Test("What was measured doesn't count any more once the clock or the bar has another height, such as after turning the iPhone")
    func anotherHeightOfTheClock() async throws {
        let scroll = WitlyDialogScroll()
        try await learn(scroll)
        scroll.moved(to: 300, below: 20)
        #expect(scroll.lower == 20)
        scroll.moved(to: 300, below: 0)
        #expect(scroll.lower == 0)
    }
    
    @Test("If the layout changes while the page moves, where the page then rests still counts", arguments: [true, false])
    func aLayoutThatChangesWhileThePageMoves(restsFirst: Bool) async throws {
        let scroll = WitlyDialogScroll()
        let field = UUID()
        var asked = 0
        scroll.placed(field, at: .init(top: 300, bottom: 380, end: 900, height: 380)) { _ in asked += 1 }
        try await waitUntil { asked == 1 }
        scroll.changed(isResting: false, isByHand: false)
        // The bar for passwords comes late.
        scroll.placed(field, at: .init(top: 300, bottom: 380, end: 900, height: 336)) { _ in asked += 1 }
        if !restsFirst {
            try await Task.sleep(for: WitlyDialogScroll.settleTime * 3)
        }
        scroll.moved(to: 320, below: 20)
        scroll.changed(isResting: true, isByHand: false)
        try await waitUntil { asked == 2 }
        #expect(scroll.lower == 20)
    }
    
    @Test("What was measured stays, also if VoiceOver later moves the page a little")
    func aLittleWayLater() async throws {
        let scroll = WitlyDialogScroll()
        try await learn(scroll)
        let later = ContinuousClock.now + WitlyDialogScroll.watchTime + .milliseconds(1)
        for place in [300, 310] as [CGFloat] {
            scroll.changed(isResting: false, isByHand: false, at: later)
            scroll.moved(to: place, below: 20, at: later)
            scroll.changed(isResting: true, isByHand: false, at: later)
        }
        #expect(scroll.lower == 20)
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
    
    nonisolated struct Room {
        /// What the clock or a bar covers.
        let inset: CGFloat
        /// Between that and the keyboard.
        let height: CGFloat
        var field: CGFloat = 80
    }
    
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
    
    /// Where a page rests after each scroll that puts the field at the upper edge, until it leaves the field there. The right place is 300.
    /// - Parameters:
    ///   - tooFarUp: how far iOS goes on with `.top`.
    ///   - height: of the room that iOS reckons with. It puts the same part of the field and of this room on each other.
    private func rests(in room: Room, tooFarUp: CGFloat, height: CGFloat) async throws -> [CGFloat] {
        let scroll = WitlyDialogScroll()
        let place = WitlyDialogFieldPlace(top: 300, bottom: 300 + room.field, end: 900, height: room.height)
        var rests: [CGFloat] = []
        scroll.placed(UUID(), at: place) { target in
            #expect(target == .fieldAtTheTop)
            rests.append((300 + tooFarUp - place.anchorAtTheTop(lower: scroll.lower, inset: scroll.inset).y * (height - room.field)).rounded())
        }
        try await waitUntil { rests.count == 1 }
        // It may take longer than the page is watched.
        let later = ContinuousClock.now + WitlyDialogScroll.watchTime + .milliseconds(1)
        for _ in 0...WitlyDialogScroll.mostTries {
            scroll.changed(isResting: false, isByHand: false, at: later)
            scroll.moved(to: rests[rests.count - 1], below: room.inset, at: later)
            scroll.changed(isResting: true, isByHand: false, at: later)
        }
        return rests
    }
    
    /// The page goes 20 points too far up, once.
    private func learn(_ scroll: WitlyDialogScroll) async throws {
        var asked = 0
        scroll.placed(UUID(), at: .init(top: 300, bottom: 380, end: 900, height: 380)) { _ in asked += 1 }
        try await waitUntil { asked == 1 }
        scroll.changed(isResting: false, isByHand: false)
        scroll.moved(to: 320, below: 20)
        scroll.changed(isResting: true, isByHand: false)
        try #require(asked == 2)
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

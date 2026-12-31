//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// What reacts to a finger around something drawn smaller than 44 by 44.
@MainActor
struct WitlyTapAreaTests {
    @Test
    func aSmallSignReactsOn44AroundItsMiddle() {
        let area = WitlyTapArea().area(around: CGRect(x: 0, y: 0, width: 24, height: 30))
        #expect(area == CGRect(x: -10, y: -7, width: 44, height: 44))
    }
    
    @Test
    func aLargeOneKeepsItsArea() {
        let rect = CGRect(x: 5, y: 5, width: 90, height: 44)
        #expect(WitlyTapArea().area(around: rect) == rect)
    }
    
    @Test
    func whatOneSideCannotTakeGoesToTheOther() {
        // Play in the message field: 30 by 30.
        let play = WitlyTapArea(trailing: 4).area(around: CGRect(x: 0, y: 0, width: 30, height: 30))
        #expect(play == CGRect(x: -10, y: -7, width: 44, height: 44))
        // The speed of a voice message, under which there is nothing to tap.
        let speed = WitlyTapArea(leading: 4, trailing: 4, top: 4).area(around: CGRect(x: 0, y: 0, width: 38, height: 18))
        #expect(speed == CGRect(x: -3, y: -4, width: 44, height: 44))
    }
    
    @Test("Two areas side by side end in the middle of the gap, also where one of them stays under 44")
    func neighboursMeetInTheMiddle() {
        let play = WitlyTapArea(trailing: 4).area(around: CGRect(x: 0, y: 0, width: 36, height: 36))
        let speed = WitlyTapArea(leading: 4, trailing: 4, top: 4).area(around: CGRect(x: 44, y: 0, width: 30, height: 18))
        #expect(play.maxX == 40)
        #expect(speed.minX == 40)
        #expect(speed.width == 38)
    }
    
    @Test
    func besideAViewInABarOnlyWhatIsMissingReacts() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let view = UIView(frame: CGRect(x: 50, y: 50, width: 24, height: 24))
        let area = WitlyBarTapArea(around: view) { }
        #expect(!area.isBeside(CGPoint(x: -5, y: 12)), "It isn't on the screen")
        
        window.addSubview(view)
        #expect(area.isBeside(CGPoint(x: -5, y: 12)))
        #expect(area.isBeside(CGPoint(x: 33, y: 33)))
        #expect(!area.isBeside(CGPoint(x: 12, y: 12)), "The button itself takes it")
        #expect(!area.isBeside(CGPoint(x: -11, y: 12)))
    }
    
    @Test
    func theAreaMovesToANewBar() {
        let area = WitlyBarTapArea(around: UIView()) { }
        let (first, second) = (UIView(), UIView())
        area.add(to: first)
        area.add(to: first)
        #expect(first.gestureRecognizers?.count == 1)
        area.add(to: nil)
        area.add(to: second)
        #expect(first.gestureRecognizers?.isEmpty != false)
        #expect(second.gestureRecognizers?.count == 1)
    }
    
    @Test
    func aSearchFieldIsNamedByItsPlaceholder() {
        let bar = UIView()
        let field = UISearchTextField()
        field.placeholder = UntranslatedL10n.screenWitlyInboxFindPrompt
        field.text = "Priya"
        bar.addSubview(field)
        
        let page = UIView()
        page.addSubview(bar)
        page.witlyNameSearchFields()
        #expect(field.accessibilityLabel == UntranslatedL10n.screenWitlyInboxFindPrompt)
    }
}

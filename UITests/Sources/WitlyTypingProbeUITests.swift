//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Not for merging. Finds out what replaces a word when somebody goes on typing: the cursor that comes back, or a tap.
/// It checks nothing. Each step leaves a picture before typing, and a line that starts with "PROBE".
@MainActor
final class WitlyTypingProbeUITests: XCTestCase {
    /// The first tap brings the cursor, the second one finds it there.
    func testWhatATapSelects() {
        for name in ["plain", "known", "uncorrected", "focusing", "tall"] {
            let app = launch("typing_probe")
            let field = app.descendants(matching: .any)["probe-\(name)"].firstMatch
            guard field.waitForExistence(timeout: 20) else {
                note("\(name): no field")
                continue
            }
            field.tap()
            type("a", in: field, of: app, step: "\(name)-first_tap")
            field.tap()
            type("b", in: field, of: app, step: "\(name)-second_tap")
        }
    }
    
    /// The way of `testAskWitlyInsteadBringsTheWords`, with and without the cursor in Ask Witly's field, and with and without
    /// a tap after coming back.
    func testWhatComingBackSelects() {
        for usesAskField in [false, true] {
            for hasTap in [false, true] {
                for waits in [false, true] {
                    comeBack(usesAskField: usesAskField, hasTap: hasTap, waits: waits)
                }
            }
        }
    }
    
    private func comeBack(usesAskField: Bool, hasTap: Bool, waits: Bool) {
        let step = "back\(usesAskField ? "-ask_used" : "")\(hasTap ? "-tap" : "")\(waits ? "-waits" : "")"
        let app = launch("app")
        let field = app.textFields["witly-inbox-search"].firstMatch
        guard field.waitForExistence(timeout: 20) else { return note("\(step): no field") }
        field.tap()
        field.typeText("karokex")
        let instead = app.buttons["witly-inbox-ask_instead"].firstMatch
        guard instead.waitForExistence(timeout: 10) else { return note("\(step): no way to Ask Witly") }
        instead.tap()
        let close = app.buttons["Close"].firstMatch
        guard close.waitForExistence(timeout: 10) else { return note("\(step): Ask Witly isn't open") }
        if usesAskField {
            let isField = NSPredicate(format: "(elementType == %d OR elementType == %d) AND identifier != %@",
                                      XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue, "witly-inbox-search")
            let askField = app.descendants(matching: .any).matching(isField).firstMatch
            guard askField.waitForExistence(timeout: 10) else { return note("\(step): no field in Ask Witly") }
            askField.tap()
            type("!", in: askField, of: app, step: "\(step)-in_ask")
        }
        close.tap()
        _ = field.waitForExistence(timeout: 5)
        if waits {
            Thread.sleep(forTimeInterval: 2)
        }
        if hasTap {
            field.tap()
        }
        // Without the cursor there is nothing to type into.
        let hasCursor = XCTNSPredicateExpectation(predicate: .init(format: "hasKeyboardFocus == true"), object: field)
        guard XCTWaiter.wait(for: [hasCursor], timeout: 5) == .completed else {
            attach(app, step)
            return note("\(step): the cursor isn't back")
        }
        type("y", in: field, of: app, step: step)
    }
    
    // MARK: - Helpers
    
    private func type(_ text: String, in field: XCUIElement, of app: XCUIApplication, step: String) {
        Thread.sleep(forTimeInterval: 1)
        attach(app, step)
        let before = field.value as? String ?? "nil"
        field.typeText(text)
        note("\(step): \"\(before)\" and \"\(text)\" typed gives \"\(field.value as? String ?? "nil")\"")
    }
    
    private func note(_ text: String) {
        print("PROBE \(text)")
        let attachment = XCTAttachment(string: "PROBE \(text)")
        attachment.name = "PROBE"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Probe-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    
    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": screen,
                                 "WITLY_INBOX": "1", "WITLY_BAR": "0"]
        app.launch()
        return app
    }
}

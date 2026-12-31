//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// Buttons of Element's that are only an icon have a name for VoiceOver. An icon without one is read as the name of its file.
@MainActor
final class WitlyIconNamesUITests: XCTestCase {
    func testTheBannerOfRequestsToJoin() {
        check("Close", in: "banner")
    }
    
    func testTheMap() {
        check("Move the map to my location", in: "map")
    }
    
    func testTheViewerForPhotos() {
        check("Info", in: "photo")
    }
    
    private func check(_ name: String, in place: String) {
        let app = XCUIApplication()
        app.launchEnvironment = ["UI_TESTS_SCREEN": UITestsScreenIdentifier.witlyMadeUp.rawValue, "WITLY_SCREEN": "iconNames", "WITLY_ICON": place]
        app.launch()
        
        let button = app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        let isThere = button.waitForExistence(timeout: 20)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = place
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(isThere, "No button is named \(name). There are: \(app.buttons.allElementsBoundByIndex.map(\.label))")
    }
}

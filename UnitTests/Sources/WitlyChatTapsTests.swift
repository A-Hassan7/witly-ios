//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Where a tap in an open chat puts the keyboard away, and what copying says. `WitlyChatTapsUITests` does it with a finger.
@MainActor
struct WitlyChatTapsTests {
    private final class Rows: NSObject, UITableViewDataSource {
        func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
            2
        }
        
        func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
            UITableViewCell()
        }
    }
    
    @Test("No row and an empty row are background. In a row with a message the row itself knows")
    func background() {
        let rows = Rows()
        let table = UITableView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        table.rowHeight = 50
        table.dataSource = rows
        table.reloadData()
        table.layoutIfNeeded()
        let tap = WitlyChatBackgroundTap(on: table) { $0.row == 0 }
        #expect(tap.isBackground(CGPoint(x: 150, y: 25)))
        #expect(!tap.isBackground(CGPoint(x: 150, y: 75)))
        #expect(tap.isBackground(CGPoint(x: 150, y: 300)))
    }
    
    @Test
    func theKeyboardGoesAndTheDraftStays() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.isHidden = false
        let table = UITableView(frame: window.bounds)
        let field = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        window.addSubview(table)
        window.addSubview(field)
        field.text = "not yet"
        try #require(field.becomeFirstResponder())
        WitlyChatBackgroundTap(on: table) { _ in false }.putKeyboardAway()
        #expect(!field.isFirstResponder)
        #expect(field.text == "not yet")
    }
    
    // MARK: - Copied
    
    @Test
    func copiedStaysAsLongAsOurOtherShortMessages() {
        let copied = UserIndicator.witlyCopied
        #expect(copied.title == "Copied")
        #expect(copied.witlyStay == .seconds(2.2))
        #expect(!copied.persistent)
        #expect(UserIndicator.witlyCopied == copied, "Copying again doesn't put a second one behind it.")
    }
    
    @Test
    func copiedGoesAfterItsOwnTime() async throws {
        let controller = UserIndicatorController()
        controller.minimumDisplayDuration = 0
        controller.nonPersistentDisplayDuration = 600
        var copied = UserIndicator.witlyCopied
        copied.witlyStay = .milliseconds(50)
        controller.submitIndicator(copied)
        #expect(controller.activeIndicator?.title == "Copied")
        let deferred = deferFulfillment(controller.$activeIndicator) { $0 == nil }
        try await deferred.fulfill()
    }
    
    // MARK: - The arrow of a hint
    
    @Test
    func theArrowIsFullOnlyWhileTheFieldIsInUse() {
        #expect(WitlyHintArrow(isReady: false, isInUse: false) == .quiet)
        #expect(WitlyHintArrow(isReady: false, isInUse: true) == .quiet)
        #expect(WitlyHintArrow(isReady: true, isInUse: false) == .soft)
        #expect(WitlyHintArrow(isReady: true, isInUse: true) == .full)
    }
}

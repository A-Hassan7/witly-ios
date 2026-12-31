//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing
import UIKit

/// Turns on what XCUITest turns on as well, so that SwiftUI tells of its buttons. Only Apple's own library can do that.
struct WitlyTestAutomation {
    private let set: @convention(c) (Int32) -> Void
    private let wasOn: Int32
    
    init() throws {
        let root = ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? ""
        let library = try #require(dlopen(root + "/usr/lib/libAccessibility.dylib", RTLD_NOW))
        let get = try unsafeBitCast(#require(dlsym(library, "_AXSAutomationEnabled")), to: (@convention(c) () -> Int32).self)
        set = try unsafeBitCast(#require(dlsym(library, "_AXSSetAutomationEnabled")), to: (@convention(c) (Int32) -> Void).self)
        wasOn = get()
        set(1)
    }
    
    func end() {
        set(wasOn)
    }
}

extension UIWindow {
    /// The one that the buttons of a sheet ask, once `WitlyFingerMoveWatch` is on the screen.
    var watchedFinger: WitlyFinger? {
        gestureRecognizers?.lazy.compactMap { ($0 as? WitlyFingerMoveWatch.Recognizer)?.finger }.first
    }
}

extension NSObject {
    /// The first button in here whose label starts so, as VoiceOver finds it.
    func accessibleButton(_ label: String) -> NSObject? {
        if accessibilityTraits.contains(.button), accessibilityLabel?.hasPrefix(label) == true {
            return self
        }
        let count = accessibilityElementCount()
        let elements = count == NSNotFound ? [] : (0..<count).compactMap { accessibilityElement(at: $0) as? NSObject }
        let views = (self as? UIView)?.subviews ?? []
        return (elements + views).lazy.compactMap { $0.accessibleButton(label) }.first
    }
}

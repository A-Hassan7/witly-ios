//
// Copyright 2025 Element Creations Ltd.
// Copyright 2022-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Foundation

nonisolated extension ProcessInfo {
    /// Flag indicating whether the app is running the unit tests.
    static var isRunningUnitTests: Bool {
        #if DEBUG
        processInfo.environment["IS_RUNNING_UNIT_TESTS"] == "1"
        #else
        false
        #endif
    }
    
    /// Flag indicating whether the app is running the UI tests.
    static var isRunningUITests: Bool {
        #if DEBUG
        witlySetting("UI_TESTS_SCREEN") != nil // WITLY SEAM (made-up data)
        #else
        false
        #endif
    }
    
    static var isRunningIntegrationTests: Bool {
        #if DEBUG
        processInfo.environment["IS_RUNNING_INTEGRATION_TESTS"] == "1"
        #else
        false
        #endif
    }
    
    static var isRunningAccessibilityTests: Bool {
        #if DEBUG
        processInfo.environment["ACCESSIBILITY_VIEW"] != nil
        #else
        false
        #endif
    }
    
    /// Flag indicating whether the app is running the UI tests or unit tests.
    static var isRunningTests: Bool {
        isRunningUITests || isRunningUnitTests || isRunningIntegrationTests || isRunningAccessibilityTests
    }
    
    /// The identifier of the screen to be loaded when running UI tests.
    static var testScreenID: UITestsScreenIdentifier? {
        #if DEBUG
        witlySetting("UI_TESTS_SCREEN").flatMap(UITestsScreenIdentifier.init) // WITLY SEAM (made-up data)
        #else
        nil
        #endif
    }
    
    /// The identifier of the preview that will be accessibility tested
    static var accessibilityViewID: String? {
        #if DEBUG
        processInfo.environment["ACCESSIBILITY_VIEW"]
        #else
        nil
        #endif
    }
    
    static var shouldDisableTimelineAccessibility: Bool {
        guard isRunningUITests else {
            return false
        }
        
        #if DEBUG
        return processInfo.environment["UI_TESTS_DISABLE_TIMELINE_ACCESSIBILITY"] != nil
        #else
        return false
        #endif
    }
    
    // WITLY SEAM (made-up data)
    /// Whether the app shows made-up chats, whose people are its own and not those of Element's previews.
    static var showsWitlyMadeUp: Bool {
        #if DEBUG
        testScreenID == .witlyMadeUp
        #else
        false
        #endif
    }
    
    #if DEBUG
    /// A setting for made-up data, from the environment. In a simulator also from a launch argument `NAME=value`, because
    /// a simulator in the cloud takes no environment. Arguments count only together with `UI_TESTS_SCREEN=witlyMadeUp`,
    /// so none of them can change the app of somebody who is signed in.
    ///
    /// Keep this in `#if DEBUG`: a use of it that reaches a release build then fails to compile.
    static func witlySetting(_ name: String,
                             environment: [String: String] = processInfo.environment,
                             arguments: [String] = processInfo.arguments) -> String? {
        if let value = environment[name] {
            return value
        }
        #if targetEnvironment(simulator)
        guard arguments.contains("UI_TESTS_SCREEN=witlyMadeUp") else { return nil }
        return arguments.first { $0.hasPrefix("\(name)=") }.map { String($0.dropFirst(name.count + 1)) }
        #else
        return nil
        #endif
    }
    #endif
    
    static var isXcodePreview: Bool {
        #if DEBUG
        processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        #else
        false
        #endif
    }
    
    var platform: String {
        if #available(iOS 26.1, *), ProcessInfo.processInfo.isiOSAppOnVision {
            "visionOS"
        } else if ProcessInfo.processInfo.isiOSAppOnMac {
            "macOS"
        } else {
            "iOS"
        }
    }
}

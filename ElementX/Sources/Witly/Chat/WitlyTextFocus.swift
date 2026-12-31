//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import UIKit

/// The text of a message can be selected, as iOS opens no link otherwise. So a tap on it takes the focus, and the keyboard would close while
/// somebody writes. Only then it doesn't get the focus. Without a field in use, and on a Mac, where the text can really be selected, all is as
/// iOS has it.
extension MessageTextView {
    var witlyLeavesFocus: Bool {
        guard !ProcessInfo.processInfo.isiOSAppOnMac, let window else { return false }
        return Self.isWriting(in: window)
    }
    
    private static func isWriting(in view: UIView) -> Bool {
        if view.isFirstResponder {
            return view is UITextField || (view as? UITextView)?.isEditable == true
        }
        return view.subviews.contains { isWriting(in: $0) }
    }
}

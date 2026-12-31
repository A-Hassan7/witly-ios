//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension UITextView {
    /// Moves the cursor from the start of a draft to its end. Call it as the field gets the focus: what a finger points at comes later.
    func witlyStartAfterDraft() {
        guard selectedRange == NSRange(location: 0, length: 0), textStorage.length > 0 else { return }
        selectedRange = NSRange(location: textStorage.length, length: 0)
    }
}

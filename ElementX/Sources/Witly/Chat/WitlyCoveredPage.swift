//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A page with a message field, whose keyboard goes before another page opens over it.
protocol WitlyCoveredPage: CoordinatorProtocol {
    var witlyComposer: ComposerToolbarViewModelProtocol { get }
}

extension WitlyCoveredPage {
    /// Takes the cursor out of the message field. What the user has typed stays.
    func witlyPutKeyboardAway() {
        // The view model gives the field its focus back when the page appears again.
        witlyComposer.process(timelineAction: .removeFocus)
        // SwiftUI follows a moment later. By then the new page is on its way, and iOS may bring back a keyboard that was open at its start.
        // This is also for the field for a hint.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

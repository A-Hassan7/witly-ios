//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What both looks of Ask Witly share when a conversation takes no more questions. Each look draws the line and the button itself.
enum WitlyAskEnding {
    /// The pen at the top has the same name.
    static let buttonID = "witlyAskEndedNewQuestion"
}

extension View {
    /// The field goes while the user may be somewhere else on the page, which nothing else tells VoiceOver.
    func witlySaysItEnded(_ conversation: WitlyAskConversation) -> some View {
        onChange(of: conversation.isEnded) { _, isEnded in
            guard isEnded else { return }
            AccessibilityNotification.Announcement(UntranslatedL10n.screenWitlyAskEnded).post()
        }
    }
}

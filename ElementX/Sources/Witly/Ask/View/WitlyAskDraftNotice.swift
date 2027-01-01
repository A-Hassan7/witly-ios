//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Above the field, after words from a search took the place of what the user was writing.
struct WitlyAskDraftNotice: View {
    let conversation: WitlyAskConversation
    /// Of the stack that it stands in, with what is below it.
    let spacing: CGFloat
    
    var body: some View {
        if conversation.replacedDraft != nil {
            WitlyUndoNotice(text: UntranslatedL10n.screenWitlyAskDraftReplaced, onUndo: conversation.bringBackDraft)
                .frame(maxWidth: .infinity)
                .padding(.bottom, WitlyFoot.room - spacing)
                .task(id: conversation.text) { await conversation.forgetReplacedDraft(after: WitlyTokens.Stay.messageWithUndo) }
        }
    }
}

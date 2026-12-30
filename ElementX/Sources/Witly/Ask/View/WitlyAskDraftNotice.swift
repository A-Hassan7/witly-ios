//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Above the field, after words from a search took the place of what the user was writing.
struct WitlyAskDraftNotice: View {
    let conversation: WitlyAskConversation
    
    var body: some View {
        if conversation.replacedDraft != nil {
            WitlyUndoNotice(text: UntranslatedL10n.screenWitlyAskDraftReplaced, onUndo: conversation.bringBackDraft)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)
                .task(id: conversation.text) {
                    try? await Task.sleep(for: WitlyTokens.Stay.messageWithUndo)
                    if !Task.isCancelled {
                        conversation.forgetReplacedDraft()
                    }
                }
        }
    }
}

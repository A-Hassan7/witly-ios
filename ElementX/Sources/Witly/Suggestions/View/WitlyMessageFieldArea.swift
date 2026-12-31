//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Witly's part of the message field: everything between the chat and Element's own composer, which follows below it.
/// `RoomScreen` stacks it.
struct WitlyMessageFieldArea: View {
    let viewModel: WitlyRoomSuggestionsViewModel
    let isRoomEncrypted: Bool
    
    var body: some View {
        Group {
            WitlyIdeasRoom(viewModel: viewModel)
            
            if WitlyRedesign.showsCreations {
                WitlyDeliveryContainer(viewModel: viewModel)
            }
            
            // Up here and not in the composer, so that it doesn't separate the suggestions from the composer beneath them.
            if !isRoomEncrypted {
                notEncryptedNotice
                    .witlyIdeasEdge()
            }
        }
        .witlyRowAboveCard(.notices, viewModel.ideaCard)
        
        WitlySuggestionsBarContainer(viewModel: viewModel)
            .witlyIdeasEdge()
    }
    
    /// Element's own notice, which `ComposerToolbar` used to show.
    private var notEncryptedNotice: some View {
        Label {
            Text(L10n.commonNotEncrypted)
                .font(.compound.bodySM)
                .foregroundStyle(.compound.textSecondary)
        } icon: {
            CompoundIcon(\.lockOff, size: .xSmall, relativeTo: .compound.bodyMD)
                .foregroundStyle(.compound.iconInfoPrimary)
        }
        .padding(4.0)
    }
}

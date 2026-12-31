//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Blocked people, by name.
struct WitlyBlockedPeopleScreen: View {
    @Bindable var context: BlockedUsersScreenViewModel.Context
    
    /// The view model has them in the order in which their profiles arrived.
    private var people: [UserProfile] {
        context.viewState.blockedUsers.sorted {
            (WitlyPersonName.known($0.displayName, of: $0.id) ?? "\u{10FFFF}", $0.id) < (WitlyPersonName.known($1.displayName, of: $1.id) ?? "\u{10FFFF}", $1.id)
        }
    }
    
    var body: some View {
        WitlyPage(title: WitlySetting.blocked.title) {
            if context.viewState.blockedUsers.isEmpty {
                WitlyPageHero(title: UntranslatedL10n.screenWitlySettingsBlockedNobody, message: UntranslatedL10n.screenWitlySettingsBlockedNobodyMessage) {
                    WitlyMascotView(.rest, size: 88, isAnimated: true)
                }
            } else {
                WitlyBoardGroup {
                    ForEach(people, id: \.id) { person in
                        WitlyBoardRow(icon: WitlySetting.blocked.icon, title: person.witlyName,
                                      note: UntranslatedL10n.screenWitlySettingsUnblockNote, value: L10n.screenBlockedUsersUnblockAlertAction,
                                      needsYou: true, leads: false) {
                            context.send(viewAction: .unblockUser(person))
                        }
                    }
                }
            }
        }
        .alert(item: $context.alertInfo)
        .disabled(context.viewState.processingUserID != nil)
    }
}

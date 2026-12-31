//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Blocked people, by name, and where each one is blocked. Somebody who is only blocked in WhatsApp is one of them.
struct WitlyBlockedPeopleScreen: View {
    @Bindable var context: BlockedUsersScreenViewModel.Context
    /// Whether blocking also concerns the other apps.
    var isOn = WitlyRedesign.blocksInOtherApps
    
    /// The view model has them in the order in which their profiles arrived.
    private var people: [UserProfile] {
        let blockedInWitly = context.viewState.blockedUsers
        let others = context.viewState.witly.inOtherApps.filter { other in !blockedInWitly.contains { $0.id == other.id } }
        return (blockedInWitly + others).sorted {
            (WitlyPersonName.known($0.displayName, of: $0.id) ?? "\u{10FFFF}", $0.id) < (WitlyPersonName.known($1.displayName, of: $1.id) ?? "\u{10FFFF}", $1.id)
        }
    }
    
    var body: some View {
        WitlyPage(title: WitlySetting.blocked.title) {
            if people.isEmpty {
                empty
            } else {
                WitlyBoardGroup(foot: foot) {
                    ForEach(people, id: \.id) { person in
                        WitlyBoardRow(icon: WitlySetting.blocked.icon, title: person.witlyName,
                                      note: note(for: person), value: L10n.screenBlockedUsersUnblockAlertAction,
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
    
    /// Nil until the bridges have answered.
    private func note(for person: UserProfile) -> String? {
        guard isOn else { return UntranslatedL10n.screenWitlySettingsUnblockNote }
        return context.viewState.witly.places[person.id]?.text
    }
    
    /// Also says if somebody may be missing.
    private var foot: String? {
        let people = context.viewState.witly
        var lines = people.hasInstagram ? [UntranslatedL10n.screenWitlySettingsBlockedInstagram] : []
        if let unchecked = WitlyBlockWords.unchecked(people.uncheckedApps) {
            lines += [unchecked, UntranslatedL10n.screenWitlySettingsBlockedUncheckedNote]
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
    
    /// Says that nobody is blocked only once that is known.
    @ViewBuilder
    private var empty: some View {
        if let unchecked = WitlyBlockWords.unchecked(context.viewState.witly.uncheckedApps) {
            WitlyPageHero(title: unchecked, message: UntranslatedL10n.screenWitlySettingsBlockedUncheckedNote) {
                WitlyMascotView(.rest, size: 88, isAnimated: true)
            }
        } else if !isOn || context.viewState.witly.isRead {
            WitlyPageHero(title: UntranslatedL10n.screenWitlySettingsBlockedNobody, message: UntranslatedL10n.screenWitlySettingsBlockedNobodyMessage) {
                WitlyMascotView(.rest, size: 88, isAnimated: true)
            }
        }
    }
}

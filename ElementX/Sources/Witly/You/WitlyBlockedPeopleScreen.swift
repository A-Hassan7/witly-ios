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
            (Self.name(of: $0) ?? "\u{10FFFF}", $0.id) < (Self.name(of: $1) ?? "\u{10FFFF}", $1.id)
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
                        WitlyBoardRow(icon: WitlySetting.blocked.icon, title: Self.name(of: person) ?? UntranslatedL10n.screenWitlySettingsBlockedUnknown,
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
    
    /// The name, else the phone number, else nil: never an ID.
    static func name(of person: UserProfile) -> String? {
        let localpart = person.id.dropFirst().prefix { $0 != ":" }
        if let name = WitlyBridgeIdentity.knownName(person.displayName, of: person.id)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty, name != person.id, name != localpart {
            // The bridge may also have put the number there.
            return name.hasPrefix("+") ? WitlyContactText.phone(name) : name
        }
        // Only a bridge puts the first part of the ID there for want of a name. On Matrix itself "sam" is the name of @sam:example.com.
        let isFromAnotherApp = WitlyBridgeIdentity.isBridgeIdentity(userID: person.id) || localpart.hasPrefix("messenger_")
        if !isFromAnotherApp, !localpart.isEmpty, person.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) == String(localpart) {
            return String(localpart)
        }
        // WhatsApp's bridge names a person after the number, unless WhatsApp hides that.
        let whatsApp = "whatsapp_"
        let number = localpart.dropFirst(whatsApp.count)
        guard localpart.hasPrefix(whatsApp), number.count >= 7, number.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return WitlyContactText.phone("+\(number)")
    }
}

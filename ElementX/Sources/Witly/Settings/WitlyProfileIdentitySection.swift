//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Read-only sign-up identity for the Profile destination: the verified Supabase email/phone and
/// provider. Never a Matrix ID, and nothing is guessed when the data is absent.
struct WitlyProfileIdentitySection: View {
    let accountService: WitlyAccountServiceProtocol
    
    @State private var identity: WitlyAccountIdentity?
    @State private var hasLoaded = false
    
    init(accountService: WitlyAccountServiceProtocol = WitlyAccountService(session: WitlySession())) {
        self.accountService = accountService
    }
    
    var body: some View {
        Group {
            if hasLoaded, let identity, identity.provider != nil || identity.primaryContact != nil {
                Section {
                    if let provider = identity.provider {
                        ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountIdentityProvider),
                                details: .title(provider.displayName),
                                kind: .label)
                    }
                    if let email = identity.verifiedEmail {
                        ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountIdentityEmail),
                                details: .title(email),
                                kind: .label)
                    }
                    if let phone = identity.verifiedPhone {
                        ListRow(label: .plain(title: UntranslatedL10n.screenWitlyAccountIdentityPhone),
                                details: .title(phone),
                                kind: .label)
                    }
                } header: {
                    Text(UntranslatedL10n.screenWitlyAccountIdentitySectionTitle)
                        .compoundListSectionHeader()
                }
            }
        }
        .task {
            identity = try? await accountService.identity()
            hasLoaded = true
        }
    }
}

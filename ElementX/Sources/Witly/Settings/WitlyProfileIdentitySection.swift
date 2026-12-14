//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What the Profile identity section shows. Only verified details are `available`; a failed lookup or an
/// identity without a provider or verified contact is `unavailable`, never a guess.
nonisolated enum WitlyProfileIdentityState: Equatable, Sendable {
    case loading
    case unavailable
    case available(WitlyAccountIdentity)
    
    init(identity: WitlyAccountIdentity?) {
        guard let identity, identity.provider != nil || identity.primaryContact != nil else {
            self = .unavailable
            return
        }
        self = .available(identity)
    }
}

/// Read-only verified sign-in identifier and method for the Profile destination. Never a Matrix ID.
struct WitlyProfileIdentitySection: View {
    let accountService: WitlyAccountServiceProtocol
    
    @State private var state = WitlyProfileIdentityState.loading
    
    init(accountService: WitlyAccountServiceProtocol = WitlyAccountService(session: WitlySession())) {
        self.accountService = accountService
    }
    
    var body: some View {
        Section {
            switch state {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            case .unavailable:
                Text(UntranslatedL10n.screenWitlyAccountIdentityUnavailable)
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .padding(.horizontal, ListRowPadding.horizontal)
                    .padding(.vertical, 12)
            case .available(let identity):
                if let provider = identity.provider {
                    ListRow(label: .plain(title: UntranslatedL10n.screenWitlyProfileIdentityMethod),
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
            }
        } header: {
            Text(UntranslatedL10n.screenWitlyProfileIdentityTitle)
                .compoundListSectionHeader()
        } footer: {
            Text(UntranslatedL10n.screenWitlyProfileIdentityHelper)
                .compoundListSectionFooter()
        }
        .task {
            let identity = try? await accountService.identity()
            state = WitlyProfileIdentityState(identity: identity)
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

enum WitlyAccountManagementA11yIdentifiers {
    static let settingsRow = "witly-settings-account_management"
    static let creditsProgress = "witly-account-credits_progress"
    static let logout = "witly-account-logout"
}

struct WitlyAccountManagementScreen: View {
    @Bindable var context: WitlyAccountManagementScreenViewModel.Context
    
    var body: some View {
        Form {
            identitySection
            creditsSection
            sessionSection
            if context.viewState.canDeleteAccount {
                deletionSection
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlyAccountTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private var identitySection: some View {
        Section {
            switch context.viewState.identity {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            case .unavailable:
                unavailableRow(UntranslatedL10n.screenWitlyAccountIdentityUnavailable)
            case .available(let identity):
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
                if identity.provider == nil, identity.primaryContact == nil {
                    unavailableRow(UntranslatedL10n.screenWitlyAccountIdentityUnavailable)
                }
            }
        } header: {
            Text(UntranslatedL10n.screenWitlyAccountIdentitySectionTitle)
                .compoundListSectionHeader()
        }
    }
    
    private var sessionSection: some View {
        Section {
            ListRow(label: .action(title: L10n.screenSignoutPreferenceItem, icon: \.close, role: .destructive),
                    kind: .button { context.send(viewAction: .logout) })
                .accessibilityIdentifier(WitlyAccountManagementA11yIdentifiers.logout)
        }
    }
    
    private var deletionSection: some View {
        Section {
            ListRow(label: .action(title: L10n.actionDeleteAccount, icon: \.delete, role: .destructive),
                    kind: .button { context.send(viewAction: .deleteAccount) })
                .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.settingsRow)
        }
    }
    
    private var creditsSection: some View {
        Section {
            switch context.viewState.credits {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            case .unavailable:
                unavailableRow(UntranslatedL10n.screenWitlyAccountCreditsUnavailable)
                ListRow(label: .action(title: L10n.actionTryAgain, icon: \.restart),
                        kind: .button { context.send(viewAction: .reload) })
            case .available(let remaining, let allocated):
                creditsRow(remaining: remaining, allocated: allocated)
            }
        } header: {
            Text(UntranslatedL10n.screenWitlyAccountCreditsSectionTitle)
                .compoundListSectionHeader()
        }
    }
    
    private func creditsRow(remaining: Int, allocated: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(context.viewState.credits.isExhausted
                ? UntranslatedL10n.screenWitlyAccountCreditsExhausted
                : UntranslatedL10n.screenWitlyAccountCreditsRemaining(remaining.formatted(), allocated.formatted()))
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textPrimary)
            
            ProgressView(value: context.viewState.credits.fraction)
                .accessibilityIdentifier(WitlyAccountManagementA11yIdentifiers.creditsProgress)
        }
        .padding(.horizontal, ListRowPadding.horizontal)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
    
    private func unavailableRow(_ text: String) -> some View {
        Text(text)
            .font(.compound.bodyMD)
            .foregroundColor(.compound.textSecondary)
            .padding(.horizontal, ListRowPadding.horizontal)
            .padding(.vertical, 12)
    }
}

// MARK: - Previews

struct WitlyAccountManagementScreen_Previews: PreviewProvider {
    private struct PreviewService: WitlyAccountServiceProtocol {
        let credits: WitlyCreditsState
        
        func identity() async throws -> WitlyAccountIdentity {
            WitlyAccountIdentity(user: SupabaseUser(id: "preview",
                                                    email: "alex@example.com",
                                                    phone: nil,
                                                    emailConfirmedAt: "2026-01-01T00:00:00Z",
                                                    appMetadata: SupabaseAppMetadata(provider: "google", providers: ["google"])))
        }
        
        func credits() async throws -> WitlyCreditsState {
            credits
        }
    }
    
    static let viewModel = WitlyAccountManagementScreenViewModel(accountService: PreviewService(credits: .available(remaining: 1200, allocated: 5000)))
    static let exhaustedViewModel = WitlyAccountManagementScreenViewModel(accountService: PreviewService(credits: .available(remaining: 0, allocated: 5000)))
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyAccountManagementScreen(context: viewModel.context)
        }
        .previewDisplayName("Available")
        
        ElementNavigationStack {
            WitlyAccountManagementScreen(context: exhaustedViewModel.context)
        }
        .previewDisplayName("Exhausted")
    }
}

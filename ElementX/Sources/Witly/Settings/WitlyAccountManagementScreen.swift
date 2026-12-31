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
    static let signInMethod = "witly-account-sign_in_method"
    static let email = "witly-account-email"
}

struct WitlyAccountManagementScreen: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var context: WitlyAccountManagementScreenViewModel.Context
    
    var body: some View {
        Form {
            creditsSection
            sessionSection
            if context.viewState.canDeleteAccount {
                deletionSection
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlyAccountTitle)
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .large)
    }
    
    private var creditsSection: some View {
        Section {
            switch context.viewState.credits {
            case .loading:
                creditsCard {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            case .unavailable:
                creditsCard { message(UntranslatedL10n.screenWitlyAccountCreditsUnavailable) }
                ListRow(label: .action(title: L10n.actionTryAgain, icon: \.restart),
                        kind: .button { context.send(viewAction: .reload) })
            case .noAllocation:
                creditsCard { message(UntranslatedL10n.screenWitlyAccountCreditsNoAllocation) }
            case .available(let remaining, let allocated, let resetDate):
                availableRow(remaining: remaining, allocated: allocated, resetDate: resetDate)
            }
        } footer: {
            Text(UntranslatedL10n.screenWitlyAccountCreditsFooter)
                .compoundListSectionFooter()
        }
    }
    
    private var sessionSection: some View {
        Section {
            ListRow(kind: .custom {
                Button {
                    context.send(viewAction: .logout)
                } label: {
                    Text(UntranslatedL10n.screenWitlyAccountLogoutTitle)
                        .font(.compound.bodyLG)
                        .foregroundColor(.compound.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(WitlyAccountManagementA11yIdentifiers.logout)
            })
        } footer: {
            Text(UntranslatedL10n.screenWitlyAccountLogoutFooter)
                .compoundListSectionFooter()
        }
    }
    
    private var deletionSection: some View {
        Section {
            ListRow(label: .plain(title: L10n.actionDeleteAccount, role: .destructive),
                    kind: .navigationLink { context.send(viewAction: .deleteAccount) })
                .accessibilityIdentifier(WitlyAccountDeletionA11yIdentifiers.settingsRow)
        }
    }
    
    private func creditsCard(trailing: String? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                Text(UntranslatedL10n.screenWitlyAccountCreditsSectionTitle)
                    .font(.compound.bodyLGSemibold)
                    .foregroundColor(.compound.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer()
                }
                if let trailing {
                    Text(trailing)
                        .font(.compound.bodyMD)
                        .foregroundColor(.compound.textSecondary)
                }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, ListRowPadding.horizontal)
        .padding(.vertical, 16)
    }
    
    private func availableRow(remaining: Int, allocated: Int, resetDate: Date?) -> some View {
        let credits = context.viewState.credits
        let percentage = UntranslatedL10n.screenWitlyAccountCreditsPercentRemaining(credits.remainingPercentage ?? 0)
        return creditsCard(trailing: percentage) {
            ProgressView(value: credits.fraction)
                .tint(credits.isExhausted
                    ? .compound.iconCriticalPrimary : .compound.iconAccentPrimary)
                .accessibilityIdentifier(WitlyAccountManagementA11yIdentifiers.creditsProgress)
                .accessibilityLabel(UntranslatedL10n.screenWitlyAccountCreditsSectionTitle)
                .accessibilityValue(percentage)
            
            Text(credits.isExhausted
                ? UntranslatedL10n.screenWitlyAccountCreditsExhausted
                : UntranslatedL10n.screenWitlyAccountCreditsRemaining(remaining.formatted(), allocated.formatted()))
                .font(.compound.bodyMD)
                .foregroundColor(credits.isExhausted ? .compound.textCriticalPrimary : .compound.textPrimary)
            
            if credits.isExhausted, let resetDate {
                message(UntranslatedL10n.screenWitlyCreditsNearlyUsedUpMessage(WitlyCredits.text(for: resetDate)))
            }
        }
        .accessibilityElement(children: .combine)
    }
    
    private func message(_ text: String) -> some View {
        Text(text)
            .font(.compound.bodyMD)
            .foregroundColor(.compound.textSecondary)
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
    static let noAllocationViewModel = WitlyAccountManagementScreenViewModel(accountService: PreviewService(credits: .noAllocation))
    static let unavailableViewModel = WitlyAccountManagementScreenViewModel(accountService: PreviewService(credits: .unavailable))
    static let exhaustedViewModel = WitlyAccountManagementScreenViewModel(accountService: PreviewService(credits: .available(remaining: 0, allocated: 5000, resetDate: Date(timeIntervalSince1970: 1_798_761_600))))
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyAccountManagementScreen(context: viewModel.context)
        }
        .previewDisplayName("Available")
        
        ElementNavigationStack {
            WitlyAccountManagementScreen(context: exhaustedViewModel.context)
        }
        .previewDisplayName("Exhausted")
        
        ElementNavigationStack {
            WitlyAccountManagementScreen(context: noAllocationViewModel.context)
        }
        .previewDisplayName("No allocation")
        
        ElementNavigationStack {
            WitlyAccountManagementScreen(context: unavailableViewModel.context)
        }
        .previewDisplayName("Unavailable")
    }
}

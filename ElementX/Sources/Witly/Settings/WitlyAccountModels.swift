//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Read-only sign-up identity derived from the authenticated Supabase user. Only verified contact
/// details are surfaced and the provider is never guessed.
nonisolated struct WitlyAccountIdentity: Equatable, Sendable {
    enum Provider: Equatable, Sendable {
        case google
        case apple
        case email
        case phone
        case other(String)
        
        @MainActor var displayName: String {
            switch self {
            case .google: UntranslatedL10n.screenWitlyAccountProviderGoogle
            case .apple: UntranslatedL10n.screenWitlyAccountProviderApple
            case .email: UntranslatedL10n.screenWitlyAccountProviderEmail
            case .phone: UntranslatedL10n.screenWitlyAccountProviderPhone
            case .other(let rawValue): rawValue.capitalized
            }
        }
    }
    
    let verifiedEmail: String?
    let verifiedPhone: String?
    let provider: Provider?
    /// There is more than one way to sign in to the account.
    let hasSeveralProviders: Bool
    
    init(user: SupabaseUser) {
        verifiedEmail = user.emailConfirmedAt != nil ? user.email.flatMap(Self.nonEmpty) : nil
        verifiedPhone = user.phoneConfirmedAt != nil ? user.phone.flatMap(Self.nonEmpty) : nil
        provider = user.appMetadata?.provider.flatMap(Self.nonEmpty).map(Self.provider(for:))
        hasSeveralProviders = Set(user.appMetadata?.providers ?? []).count > 1
    }
    
    /// The single line shown under the profile name: email first, then phone.
    var primaryContact: String? {
        verifiedEmail ?? verifiedPhone
    }
    
    private static func nonEmpty(_ value: String) -> String? {
        value.isEmpty ? nil : value
    }
    
    private static func provider(for rawValue: String) -> Provider {
        switch rawValue.lowercased() {
        case "google": .google
        case "apple": .apple
        case "email": .email
        case "phone": .phone
        default: .other(rawValue)
        }
    }
}

/// AI token balance for the account screen. Values are backend-authoritative: missing or failed is
/// `unavailable` (never zero) and an allowance of zero is `noAllocation` (never "exhausted").
nonisolated enum WitlyCreditsState: Equatable, Sendable {
    case loading
    case unavailable
    case noAllocation
    /// `resetDate` is the day the allowance is refilled, if the backend said so.
    case available(remaining: Int, allocated: Int, resetDate: Date? = nil)
    
    init(response: WitlyCreditsResponse) {
        guard let remaining = response.tokensRemaining, let allocated = response.tokensAllocated else {
            self = .unavailable
            return
        }
        let resetDate = response.lastResetAt.flatMap { WitlyCredits.nextReset(after: $0, period: response.resetPeriod) }
        self = allocated > 0 ? .available(remaining: max(remaining, 0), allocated: allocated, resetDate: resetDate) : .noAllocation
    }
    
    /// 0...1 progress of the remaining allowance; 0 unless there is a positive allowance.
    var fraction: Double {
        guard case let .available(remaining, allocated, _) = self else { return 0 }
        return min(Double(remaining) / Double(allocated), 1)
    }
    
    /// Whole-number percentage remaining. Rounded down, but never 0% while credits remain.
    var remainingPercentage: Int? {
        guard case let .available(remaining, _, _) = self else { return nil }
        let percentage = Int((fraction * 100).rounded(.down))
        return remaining > 0 ? max(percentage, 1) : 0
    }
    
    var isExhausted: Bool {
        guard case let .available(remaining, _, _) = self else { return false }
        return remaining == 0
    }
}

nonisolated protocol WitlyAccountServiceProtocol: Sendable {
    func identity() async throws -> WitlyAccountIdentity
    func credits() async throws -> WitlyCreditsState
}

nonisolated struct WitlyAccountService: WitlyAccountServiceProtocol {
    private let session: WitlySession
    private let apiClient: AGChatAPIClient
    
    init(session: WitlySession) {
        self.session = session
        apiClient = AGChatAPIClient(session: session)
    }
    
    func identity() async throws -> WitlyAccountIdentity {
        try await WitlyAccountIdentity(user: session.authenticatedUser())
    }
    
    func credits() async throws -> WitlyCreditsState {
        try await WitlyCreditsState(response: apiClient.getCredits())
    }
}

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
    
    init(user: SupabaseUser) {
        verifiedEmail = user.emailConfirmedAt != nil ? user.email.flatMap(Self.nonEmpty) : nil
        verifiedPhone = user.phoneConfirmedAt != nil ? user.phone.flatMap(Self.nonEmpty) : nil
        provider = user.appMetadata?.provider.flatMap(Self.nonEmpty).map(Self.provider(for:))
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

/// AI token balance for the account screen. Anything missing or failed is `unavailable`, never zero.
nonisolated enum WitlyCreditsState: Equatable, Sendable {
    case loading
    case unavailable
    case available(remaining: Int, allocated: Int)
    
    init(response: WitlyCreditsResponse) {
        guard let remaining = response.tokensRemaining, let allocated = response.tokensAllocated else {
            self = .unavailable
            return
        }
        self = .available(remaining: max(remaining, 0), allocated: max(allocated, 0))
    }
    
    /// 0...1 progress of the remaining allowance; 0 when nothing is allocated.
    var fraction: Double {
        guard case let .available(remaining, allocated) = self, allocated > 0 else { return 0 }
        return min(Double(remaining) / Double(allocated), 1)
    }
    
    var isExhausted: Bool {
        guard case let .available(remaining, _) = self else { return false }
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

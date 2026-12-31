//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

@MainActor
struct WitlyAccountManagementTests {
    // MARK: Identity
    
    @Test
    func onlyVerifiedContactsAreShown() {
        let verified = WitlyAccountIdentity(user: user(email: "a@example.com", emailConfirmedAt: "2026-01-01"))
        #expect(verified.verifiedEmail == "a@example.com")
        #expect(verified.primaryContact == "a@example.com")
        
        let unverified = WitlyAccountIdentity(user: user(email: "a@example.com", phone: "+15550100"))
        #expect(unverified.verifiedEmail == nil)
        #expect(unverified.verifiedPhone == nil)
        #expect(unverified.primaryContact == nil)
    }
    
    @Test
    func phoneIsUsedWhenThereIsNoVerifiedEmail() {
        let identity = WitlyAccountIdentity(user: user(phone: "+15550100", phoneConfirmedAt: "2026-01-01"))
        #expect(identity.primaryContact == "+15550100")
    }
    
    @Test
    func providerComesFromAppMetadataAndIsNeverGuessed() {
        #expect(WitlyAccountIdentity(user: user(provider: "google")).provider == .google)
        #expect(WitlyAccountIdentity(user: user(provider: "Apple")).provider == .apple)
        #expect(WitlyAccountIdentity(user: user(provider: "github")).provider == .other("github"))
        #expect(WitlyAccountIdentity(user: user(provider: nil)).provider == nil)
        #expect(WitlyAccountIdentity(user: user(provider: "")).provider == nil)
    }
    
    @Test
    func supabaseUserDecodesProviderAndConfirmations() throws {
        let json = """
        {"id":"u1","email":"a@example.com","email_confirmed_at":"2026-01-01T00:00:00Z",
         "app_metadata":{"provider":"google","providers":["google"]}}
        """
        let decoded = try JSONDecoder().decode(SupabaseUser.self, from: Data(json.utf8))
        let identity = WitlyAccountIdentity(user: decoded)
        #expect(identity.verifiedEmail == "a@example.com")
        #expect(identity.provider == .google)
        #expect(identity.verifiedPhone == nil)
        
        let bare = try JSONDecoder().decode(SupabaseUser.self, from: Data(#"{"id":"u2"}"#.utf8))
        #expect(WitlyAccountIdentity(user: bare).primaryContact == nil)
    }
    
    // MARK: Credits
    
    @Test
    func creditsDecodeFromTheBackendKeys() throws {
        let json = #"{"tokens_remaining":40,"tokens_allocated":100}"#
        let response = try JSONDecoder().decode(WitlyCreditsResponse.self, from: Data(json.utf8))
        let state = WitlyCreditsState(response: response)
        #expect(state == .available(remaining: 40, allocated: 100))
        #expect(state.fraction == 0.4)
        #expect(!state.isExhausted)
    }
    
    @Test
    func missingCreditFieldsAreUnavailableNotZero() {
        #expect(WitlyCreditsState(response: .init(tokensRemaining: nil, tokensAllocated: 100)) == .unavailable)
        #expect(WitlyCreditsState(response: .init(tokensRemaining: 5, tokensAllocated: nil)) == .unavailable)
    }
    
    @Test
    func zeroAndOutOfRangeCreditsAreHandled() {
        let exhausted = WitlyCreditsState(response: .init(tokensRemaining: 0, tokensAllocated: 100))
        #expect(exhausted.isExhausted)
        #expect(exhausted.fraction == 0)
        
        #expect(exhausted == .available(remaining: 0, allocated: 100))
        #expect(exhausted.remainingPercentage == 0)
        
        let over = WitlyCreditsState(response: .init(tokensRemaining: 150, tokensAllocated: 100))
        #expect(over.fraction == 1)
        
        let negative = WitlyCreditsState(response: .init(tokensRemaining: -3, tokensAllocated: 100))
        #expect(negative == .available(remaining: 0, allocated: 100))
    }
    
    // MARK: Profile identity
    
    @Test
    func nonDefaultAllowanceIsShownAsReported() {
        let state = WitlyCreditsState(response: .init(tokensRemaining: 1234, tokensAllocated: 20000))
        #expect(state == .available(remaining: 1234, allocated: 20000))
        #expect(state.remainingPercentage == 6)
        #expect(state.fraction == 0.0617)
    }
    
    @Test
    func percentageNeverReadsZeroWhileCreditsRemain() {
        #expect(WitlyCreditsState.available(remaining: 1, allocated: 1000).remainingPercentage == 1)
        #expect(WitlyCreditsState.available(remaining: 999, allocated: 1000).remainingPercentage == 99)
        #expect(WitlyCreditsState.available(remaining: 5, allocated: 5).remainingPercentage == 100)
        #expect(WitlyCreditsState.unavailable.remainingPercentage == nil)
    }
    
    @Test
    func zeroAllocationIsNeitherExhaustedNorUnavailable() {
        let state = WitlyCreditsState(response: .init(tokensRemaining: 0, tokensAllocated: 0))
        #expect(state == .noAllocation)
        #expect(!state.isExhausted)
        #expect(state.fraction == 0)
        #expect(state.remainingPercentage == nil)
    }
    
    @Test
    func noAllocationIsLoadedIntoViewState() async {
        let viewModel = WitlyAccountManagementScreenViewModel(accountService: StubAccountService(identityResult: .failure(StubError()),
                                                                                                 creditsResult: .success(.noAllocation)))
        await viewModel.load()
        #expect(viewModel.context.viewState.credits == .noAllocation)
    }
    
    @Test
    func profileIdentityShowsOnlyVerifiedDetails() {
        let verified = WitlyAccountIdentity(user: user(email: "a@example.com", emailConfirmedAt: "x", provider: "google"))
        #expect(WitlyProfileIdentityState(identity: verified) == .available(verified))
        
        let providerOnly = WitlyAccountIdentity(user: user(provider: "apple"))
        #expect(WitlyProfileIdentityState(identity: providerOnly) == .available(providerOnly))
    }
    
    @Test
    func profileIdentityIsUnavailableWhenMissingOrUnverified() {
        #expect(WitlyProfileIdentityState(identity: nil) == .unavailable)
        
        let unverified = WitlyAccountIdentity(user: user(email: "a@example.com", phone: "+15550100"))
        #expect(WitlyProfileIdentityState(identity: unverified) == .unavailable)
    }
    
    // MARK: View model
    
    @Test
    func loadsCredits() async {
        let identity = WitlyAccountIdentity(user: user(email: "a@example.com", emailConfirmedAt: "x", provider: "email"))
        let service = StubAccountService(identityResult: .success(identity),
                                         creditsResult: .success(.available(remaining: 10, allocated: 20)))
        let viewModel = WitlyAccountManagementScreenViewModel(accountService: service)
        await viewModel.load()
        
        #expect(viewModel.context.viewState.credits == .available(remaining: 10, allocated: 20))
    }
    
    @Test
    func failuresBecomeUnavailable() async {
        let service = StubAccountService(identityResult: .failure(StubError()),
                                         creditsResult: .failure(StubError()))
        let viewModel = WitlyAccountManagementScreenViewModel(accountService: service)
        await viewModel.load()
        
        #expect(viewModel.context.viewState.credits == .unavailable)
    }
    
    @Test
    func logoutIsForwardedToTheCoordinatorFlow() {
        let service = StubAccountService(identityResult: .failure(StubError()),
                                         creditsResult: .failure(StubError()))
        let viewModel = WitlyAccountManagementScreenViewModel(accountService: service)
        var received: [WitlyAccountManagementScreenViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { received.append($0) }
        
        viewModel.context.send(viewAction: .logout)
        
        #expect(received == [.logout])
        cancellable.cancel()
    }
    
    /// Also on a page that is opened while the check already runs.
    @Test
    func thePageKnowsThatTheCheckBeforeALogoutRuns() {
        let isChecking = CurrentValueSubject<Bool, Never>(true)
        let viewModel = WitlyAccountManagementScreenViewModel(accountService: StubAccountService(identityResult: .failure(StubError()),
                                                                                                 creditsResult: .failure(StubError())),
                                                              isCheckingLogout: isChecking.asCurrentValuePublisher())
        #expect(viewModel.context.viewState.isCheckingLogout)
        isChecking.send(false)
        #expect(!viewModel.context.viewState.isCheckingLogout)
    }
    
    @Test
    func aCheckBeforeALogoutThatFailsDoesNotBlockTheNext() async throws {
        let run = WitlyLogoutRun()
        run.start { throw StubError() }
        #expect(run.isRunning.value)
        for _ in 0..<500 where run.isRunning.value {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!run.isRunning.value)
        
        await confirmation { ran in
            await withCheckedContinuation { continuation in
                run.start {
                    ran()
                    continuation.resume()
                }
            }
        }
    }
    
    // MARK: Helpers
    
    private func user(email: String? = nil, phone: String? = nil,
                      emailConfirmedAt: String? = nil, phoneConfirmedAt: String? = nil,
                      provider: String? = nil) -> SupabaseUser {
        SupabaseUser(id: "u", email: email, phone: phone,
                     emailConfirmedAt: emailConfirmedAt, phoneConfirmedAt: phoneConfirmedAt,
                     appMetadata: provider.map { SupabaseAppMetadata(provider: $0, providers: nil) })
    }
    
    private struct StubError: Error { }
    
    private struct StubAccountService: WitlyAccountServiceProtocol {
        let identityResult: Result<WitlyAccountIdentity, Error>
        let creditsResult: Result<WitlyCreditsState, Error>
        
        func identity() async throws -> WitlyAccountIdentity {
            try identityResult.get()
        }
        
        func credits() async throws -> WitlyCreditsState {
            try creditsResult.get()
        }
    }
}

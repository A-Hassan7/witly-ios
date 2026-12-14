//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

@MainActor
struct WitlyAccountDeletionTests {
    private let referenceDate = Date(timeIntervalSince1970: 1_800_000_000)
    
    // MARK: Method mapping
    
    @Test
    func reauthMethodFollowsTheLinkedProvider() {
        func methods(_ provider: String?, email: String? = nil, phone: String? = nil,
                     apple: Bool = true, microsoft: Bool = true) -> [WitlyReauthMethod] {
            WitlyReauthMethod.methods(for: identity(provider: provider, email: email, phone: phone),
                                      isAppleEnabled: apple, isMicrosoftEnabled: microsoft)
        }
        
        #expect(methods("google") == [.google])
        #expect(methods("apple") == [.apple])
        #expect(methods("apple", apple: false).isEmpty)
        #expect(methods("azure") == [.microsoft])
        #expect(methods("azure", microsoft: false).isEmpty)
        #expect(methods("email", email: "a@example.com") == [.password(email: "a@example.com"), .emailCode(email: "a@example.com")])
        #expect(methods("email").isEmpty)
        #expect(methods("phone", phone: "+15550100") == [.phoneCode(phone: "+15550100")])
        #expect(methods("github").isEmpty)
        #expect(methods(nil, email: "a@example.com").isEmpty)
    }
    
    // MARK: Response parsing
    
    @Test
    func challengeDecodesWithAndWithoutFractionalSeconds() throws {
        let now = referenceDate.addingTimeInterval(-60)
        let body = #"{"challenge_id":"c1","expires_at":"2027-01-15T08:00:00.500Z","ttl_seconds":300,"max_auth_age_seconds":120}"#
        let challenge = try WitlyAccountDeletionResponses.challenge(status: 200, data: Data(body.utf8), now: now)
        #expect(challenge.challengeID == "c1")
        #expect(challenge.ttlSeconds == 300)
        #expect(challenge.maxAuthAgeSeconds == 120)
        
        let plain = #"{"challenge_id":"c1","expires_at":"2027-01-15T08:00:00Z","ttl_seconds":300,"max_auth_age_seconds":120}"#
        let plainChallenge = try WitlyAccountDeletionResponses.challenge(status: 201, data: Data(plain.utf8), now: now)
        #expect(plainChallenge.expiresAt == challenge.expiresAt.addingTimeInterval(-0.5))
    }
    
    @Test
    func challengeAcceptsTheCanonicalIntegerWirePayload() throws {
        let now = referenceDate
        let expiry = Int(now.timeIntervalSince1970) + 300
        let body = #"{"challenge_id":"c1","expires_at":\#(expiry),"ttl_seconds":300,"max_auth_age_seconds":120}"#
        let challenge = try WitlyAccountDeletionResponses.challenge(status: 200, data: Data(body.utf8), now: now)
        #expect(challenge.expiresAt == now.addingTimeInterval(300))
        #expect(challenge.challengeID == "c1")
    }
    
    @Test
    func challengeNeverSilentlyAcceptsPastOrInvalidExpiry() {
        func decode(_ expiry: String) throws -> WitlyDeletionChallenge {
            let body = #"{"challenge_id":"c1","expires_at":\#(expiry),"ttl_seconds":300,"max_auth_age_seconds":120}"#
            return try WitlyAccountDeletionResponses.challenge(status: 200, data: Data(body.utf8), now: referenceDate)
        }
        let past = Int(referenceDate.timeIntervalSince1970) - 1
        #expect(throws: WitlyAccountDeletionError.challengeExpired) { try decode("\(past)") }
        #expect(throws: WitlyAccountDeletionError.challengeExpired) { try decode("\"2020-01-01T00:00:00Z\"") }
        #expect(throws: WitlyAccountDeletionError.unavailable) { try decode("-5") }
        #expect(throws: WitlyAccountDeletionError.unavailable) { try decode("0") }
        #expect(throws: WitlyAccountDeletionError.unavailable) { try decode("\"not a date\"") }
        #expect(throws: WitlyAccountDeletionError.unavailable) { try decode("true") }
        #expect(throws: WitlyAccountDeletionError.unavailable) { try decode("1e999") }
    }
    
    @Test
    func challengeServiceOutcomesAreDistinct() {
        let pending = Data(#"{"detail":{"code":"deletion_pending"}}"#.utf8)
        #expect(throws: WitlyAccountDeletionError.deletionPending) {
            try WitlyAccountDeletionResponses.challenge(status: 503, data: pending, now: referenceDate)
        }
        #expect(throws: WitlyAccountDeletionError.challengeUnavailable) {
            try WitlyAccountDeletionResponses.challenge(status: 503, data: Data(), now: referenceDate)
        }
        #expect(throws: WitlyAccountDeletionError.networkUnavailable) {
            try WitlyAccountDeletionResponses.challenge(status: 502, data: Data(), now: referenceDate)
        }
    }
    
    @Test
    func incompleteOrUnexpectedChallengeResponsesAreUnavailable() {
        #expect(throws: WitlyAccountDeletionError.unavailable) {
            try WitlyAccountDeletionResponses.challenge(status: 200, data: Data(#"{"challenge_id":"c1"}"#.utf8), now: referenceDate)
        }
        #expect(throws: WitlyAccountDeletionError.unavailable) {
            try WitlyAccountDeletionResponses.challenge(status: 404, data: Data(), now: referenceDate)
        }
        #expect(throws: WitlyAccountDeletionError.notSignedIn) {
            try WitlyAccountDeletionResponses.challenge(status: 401, data: Data(), now: referenceDate)
        }
        #expect(throws: WitlyAccountDeletionError.challengeUnavailable) {
            try WitlyAccountDeletionResponses.challenge(status: 503, data: Data(), now: referenceDate)
        }
    }
    
    @Test
    func deletionResponsesMapToTruthfulErrors() {
        func failure(_ status: Int, _ body: String = "") -> WitlyAccountDeletionError? {
            WitlyAccountDeletionResponses.deletionFailure(status: status, data: Data(body.utf8))
        }
        
        #expect(failure(204) == nil)
        #expect(failure(400, #"{"code":"challenge_required"}"#) == .challengeRequired)
        #expect(failure(400, #"{"code":"challenge_invalid"}"#) == .challengeInvalid)
        #expect(failure(401, #"{"detail":{"code":"fresh_auth_required"}}"#) == .freshAuthRequired)
        #expect(failure(401, #"{"code":"invalid_session_claims"}"#) == .invalidSessionClaims)
        #expect(failure(403, #"{"code":"reauth_unavailable"}"#) == .reauthUnavailable)
        #expect(failure(403, #"{"code":"something_else"}"#) == .rejected)
        #expect(failure(404) == .unavailable)
        #expect(failure(405) == .unavailable)
        #expect(failure(408) == .outcomeUnknown)
        #expect(failure(500) == .outcomeUnknown)
        #expect(failure(200) == .outcomeUnknown)
        #expect(failure(202) == .outcomeUnknown)
        #expect(failure(503, #"{"detail":{"code":"deletion_pending"}}"#) == .deletionPending)
        #expect(failure(503) == .outcomeUnknown)
        #expect(failure(500, #"{"detail":{"code":"deletion_pending"}}"#) == .outcomeUnknown)
        #expect(failure(401) == .rejected)
        #expect(failure(403) == .rejected)
    }
    
    @Test
    func pendingDeletionKeepsTheSessionAndNeverSendsAgain() async {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.deletionPending
        let viewModel = makeViewModel(service: service)
        var emitted = [WitlyAccountDeletionScreenViewModelAction]()
        let subscription = viewModel.actionsPublisher.sink { emitted.append($0) }
        defer { subscription.cancel() }
        
        await viewModel.begin()
        await viewModel.submitReauthentication()
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        
        #expect(viewModel.context.viewState.step == .deletionPending)
        #expect(viewModel.context.viewState.failure == .deletionPending)
        #expect(viewModel.context.confirmation.isEmpty)
        #expect(viewModel.context.secret.isEmpty)
        #expect(emitted.isEmpty)
        
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        #expect(service.deleteCalls == 1)
        #expect(emitted.isEmpty)
    }
    
    @Test
    func authorizationFailuresNeverEmitAccountDeleted() async {
        for status in [401, 403] {
            let service = MockDeletionService(now: referenceDate)
            service.deleteError = WitlyAccountDeletionResponses.deletionFailure(status: status, data: Data())
            let viewModel = makeViewModel(service: service)
            var emitted = 0
            let subscription = viewModel.actionsPublisher.sink { _ in emitted += 1 }
            
            await viewModel.begin()
            await viewModel.submitReauthentication()
            viewModel.context.confirmation = "DELETE"
            await viewModel.submitDeletion()
            
            #expect(emitted == 0)
            #expect(viewModel.context.viewState.failure == .rejected)
            subscription.cancel()
        }
    }
    
    @Test
    func credentialDescriptionNeverRevealsTheToken() {
        let credential = WitlyFreshCredential(accessToken: "secret-token", userID: "u", obtainedAt: referenceDate)
        #expect(!"\(credential)".contains("secret-token"))
    }
    
    // MARK: View model
    
    @Test
    func happyPathDeletesOnlyAfterExactConfirmationAndReportsSuccess() async {
        let service = MockDeletionService(now: referenceDate)
        let viewModel = makeViewModel(service: service)
        var emitted = [WitlyAccountDeletionScreenViewModelAction]()
        let subscription = viewModel.actionsPublisher.sink { emitted.append($0) }
        defer { subscription.cancel() }
        
        await viewModel.begin()
        #expect(viewModel.context.viewState.step == .reauthenticate)
        #expect(viewModel.context.viewState.selectedMethod == .google)
        
        await viewModel.submitReauthentication()
        #expect(viewModel.context.viewState.step == .confirm)
        #expect(service.deleteCalls == 0)
        
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        #expect(service.deleteCalls == 1)
        #expect(service.lastDeletedChallengeID == "challenge-1")
        #expect(emitted.count == 1)
        if case .accountDeleted = emitted.first {
            // Expected.
        } else {
            Issue.record("Expected accountDeleted")
        }
    }
    
    @Test
    func wrongOrDifferentlyCasedConfirmationSendsNothing() async {
        let service = MockDeletionService(now: referenceDate)
        let viewModel = makeViewModel(service: service)
        await viewModel.begin()
        await viewModel.submitReauthentication()
        
        for attempt in ["delete", "Delete", "DELETE ", " DELETE", "DELET", ""] {
            viewModel.context.confirmation = attempt
            #expect(!viewModel.context.viewState.canSubmitDeletion)
            await viewModel.submitDeletion()
        }
        #expect(service.deleteCalls == 0)
        #expect(viewModel.context.viewState.step == .confirm)
    }
    
    @Test
    func differentIdentityNeverReachesConfirmation() async {
        let service = MockDeletionService(now: referenceDate)
        service.reauthResult = .failure(.differentAccount)
        let viewModel = makeViewModel(service: service)
        await viewModel.begin()
        await viewModel.submitReauthentication()
        
        #expect(viewModel.context.viewState.step == .reauthenticate)
        #expect(viewModel.context.viewState.failure == .differentAccount)
        
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        #expect(service.deleteCalls == 0)
    }
    
    @Test
    func cancelledReauthenticationIsSilent() async {
        let service = MockDeletionService(now: referenceDate)
        service.reauthResult = .failure(.reauthCancelled)
        let viewModel = makeViewModel(service: service)
        await viewModel.begin()
        await viewModel.submitReauthentication()
        
        #expect(viewModel.context.viewState.step == .reauthenticate)
        #expect(viewModel.context.viewState.failure == nil)
    }
    
    @Test
    func unavailableChallengeFailsSafely() async {
        let service = MockDeletionService(now: referenceDate)
        service.challengeResult = .failure(.unavailable)
        let viewModel = makeViewModel(service: service)
        await viewModel.begin()
        
        #expect(viewModel.context.viewState.step == .unavailable)
        #expect(viewModel.context.viewState.failure == .unavailable)
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        #expect(service.deleteCalls == 0)
    }
    
    @Test
    func noUsableReauthMethodIsUnavailableWithoutRequestingAChallenge() async {
        let service = MockDeletionService(now: referenceDate)
        let viewModel = makeViewModel(service: service, provider: "github")
        await viewModel.begin()
        
        #expect(viewModel.context.viewState.step == .unavailable)
        #expect(viewModel.context.viewState.failure == .reauthUnavailable)
        #expect(service.challengeCalls == 0)
    }
    
    @Test
    func cancellationDuringChallengeReturnsToTheStart() async {
        let service = MockDeletionService(now: referenceDate)
        service.challengeError = CancellationError()
        let viewModel = makeViewModel(service: service)
        await viewModel.begin()
        
        #expect(viewModel.context.viewState.step == .explain)
        #expect(viewModel.context.viewState.failure == nil)
    }
    
    @Test
    func uncertainDeletionIsNeverRetried() async {
        let errors: [Error] = [CancellationError(), URLError(.networkConnectionLost), WitlyAccountDeletionError.outcomeUnknown]
        for error in errors {
            let service = MockDeletionService(now: referenceDate)
            service.deleteError = error
            let viewModel = makeViewModel(service: service)
            var emitted = 0
            let subscription = viewModel.actionsPublisher.sink { _ in emitted += 1 }
            
            await viewModel.begin()
            await viewModel.submitReauthentication()
            viewModel.context.confirmation = "DELETE"
            await viewModel.submitDeletion()
            
            #expect(viewModel.context.viewState.step == .outcomeUnknown)
            #expect(service.deleteCalls == 1)
            #expect(emitted == 0)
            
            viewModel.context.confirmation = "DELETE"
            await viewModel.submitDeletion()
            #expect(service.deleteCalls == 1)
            subscription.cancel()
        }
    }
    
    @Test
    func serverRejectionKeepsTheAccountAndRestarts() async {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.rejected
        let viewModel = makeViewModel(service: service)
        var emitted = 0
        let subscription = viewModel.actionsPublisher.sink { _ in emitted += 1 }
        defer { subscription.cancel() }
        
        await viewModel.begin()
        await viewModel.submitReauthentication()
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        
        #expect(viewModel.context.viewState.step == .explain)
        #expect(viewModel.context.viewState.failure == .rejected)
        #expect(emitted == 0)
    }
    
    @Test
    func freshAuthRequiredReturnsToReauthentication() async {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.freshAuthRequired
        let viewModel = makeViewModel(service: service)
        await viewModel.begin()
        await viewModel.submitReauthentication()
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        
        #expect(viewModel.context.viewState.step == .reauthenticate)
        #expect(viewModel.context.viewState.failure == .freshAuthRequired)
        #expect(viewModel.context.confirmation.isEmpty)
    }
    
    @Test
    func invalidChallengeRestartsFromTheBeginning() async {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.challengeInvalid
        let viewModel = makeViewModel(service: service)
        await viewModel.begin()
        await viewModel.submitReauthentication()
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        
        #expect(viewModel.context.viewState.step == .explain)
        #expect(viewModel.context.viewState.failure == .challengeInvalid)
    }
    
    @Test
    func expiredChallengeSendsNoDeleteRequest() async {
        let service = MockDeletionService(now: referenceDate)
        var clock = referenceDate
        let viewModel = makeViewModel(service: service, now: { clock })
        await viewModel.begin()
        await viewModel.submitReauthentication()
        
        clock = referenceDate.addingTimeInterval(301)
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        
        #expect(service.deleteCalls == 0)
        #expect(viewModel.context.viewState.step == .explain)
        #expect(viewModel.context.viewState.failure == .challengeExpired)
    }
    
    @Test
    func staleCredentialRequiresReauthentication() async {
        let service = MockDeletionService(now: referenceDate)
        var clock = referenceDate
        let viewModel = makeViewModel(service: service, now: { clock })
        await viewModel.begin()
        await viewModel.submitReauthentication()
        
        clock = referenceDate.addingTimeInterval(121) // Past max_auth_age_seconds, within the challenge TTL.
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        
        #expect(service.deleteCalls == 0)
        #expect(viewModel.context.viewState.step == .reauthenticate)
        #expect(viewModel.context.viewState.failure == .freshAuthRequired)
    }
    
    @Test
    func closeEmitsCloseWhenIdle() {
        let viewModel = makeViewModel(service: MockDeletionService(now: referenceDate))
        var emitted = 0
        let subscription = viewModel.actionsPublisher.sink { _ in emitted += 1 }
        defer { subscription.cancel() }
        
        viewModel.context.send(viewAction: .close)
        #expect(emitted == 1)
    }
    
    // MARK: Helpers
    
    private func identity(provider: String?, email: String? = nil, phone: String? = nil) -> WitlyAccountIdentity {
        WitlyAccountIdentity(user: SupabaseUser(id: "u", email: email, phone: phone,
                                                emailConfirmedAt: email == nil ? nil : "x",
                                                phoneConfirmedAt: phone == nil ? nil : "x",
                                                appMetadata: provider.map { SupabaseAppMetadata(provider: $0, providers: nil) }))
    }
    
    private func makeViewModel(service: MockDeletionService,
                               provider: String? = "google",
                               now: (() -> Date)? = nil) -> WitlyAccountDeletionScreenViewModel {
        WitlyAccountDeletionScreenViewModel(accountService: StubIdentityService(identity: identity(provider: provider)),
                                            deletionService: service,
                                            isAppleEnabled: true,
                                            isMicrosoftEnabled: true,
                                            now: now ?? { referenceDate })
    }
}

private struct StubIdentityService: WitlyAccountServiceProtocol {
    let identity: WitlyAccountIdentity
    
    func identity() async throws -> WitlyAccountIdentity {
        identity
    }
    
    func credits() async throws -> WitlyCreditsState {
        .unavailable
    }
}

private final class MockDeletionService: WitlyAccountDeletionServiceProtocol {
    let now: Date
    var challengeResult: Result<WitlyDeletionChallenge, WitlyAccountDeletionError>
    var challengeError: Error?
    var reauthResult: Result<WitlyFreshCredential, WitlyAccountDeletionError>
    var deleteError: Error?
    
    private(set) var challengeCalls = 0
    private(set) var deleteCalls = 0
    private(set) var lastDeletedChallengeID: String?
    
    init(now: Date) {
        self.now = now
        challengeResult = .success(WitlyDeletionChallenge(challengeID: "challenge-1",
                                                          expiresAt: now.addingTimeInterval(300),
                                                          ttlSeconds: 300,
                                                          maxAuthAgeSeconds: 120))
        reauthResult = .success(WitlyFreshCredential(accessToken: "fresh", userID: "u", obtainedAt: now))
    }
    
    func requestChallenge() async throws -> WitlyDeletionChallenge {
        challengeCalls += 1
        if let challengeError {
            throw challengeError
        }
        return try challengeResult.get()
    }
    
    func startReauthentication(_ method: WitlyReauthMethod) async throws { }
    
    func completeReauthentication(_ method: WitlyReauthMethod, secret: String) async throws -> WitlyFreshCredential {
        try reauthResult.get()
    }
    
    func deleteAccount(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge) async throws {
        deleteCalls += 1
        lastDeletedChallengeID = challenge.challengeID
        if let deleteError {
            throw deleteError
        }
    }
}

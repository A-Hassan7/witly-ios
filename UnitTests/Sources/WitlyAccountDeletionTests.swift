//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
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
        #expect(throws: WitlyAccountDeletionError.homeserverOutdated) {
            try WitlyAccountDeletionResponses.challenge(status: 409, data: Data(#"{"detail":{"code":"homeserver_outdated"}}"#.utf8), now: referenceDate)
        }
        #expect(throws: WitlyAccountDeletionError.unavailable) {
            try WitlyAccountDeletionResponses.challenge(status: 409, data: Data(), now: referenceDate)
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
        for code in ["device_signed_out", "sign_in_required"] {
            #expect(throws: WitlyAccountDeletionError.notSignedIn) {
                try WitlyAccountDeletionResponses.challenge(status: 403, data: Data(#"{"detail":{"code":"\#(code)"}}"#.utf8), now: referenceDate)
            }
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
    func progressIsReadFromTheAnswer() {
        func progress(_ status: Int, _ body: String = "") -> WitlyDeletionProgress {
            WitlyAccountDeletionResponses.progress(status: status, data: Data(body.utf8))
        }
        
        #expect(progress(200, #"{"deletion_id":"d","status":"PENDING","complete":false}"#) == .running)
        #expect(progress(200, #"{"deletion_id":"d","status":"PARTIAL_FAILURE","complete":false}"#) == .failed)
        #expect(progress(200, #"{"deletion_id":"d","status":"COMPLETE","complete":true}"#) == .done)
        #expect(progress(401) == .done)
        #expect(progress(403) == .done)
        #expect(progress(404, #"{"detail":"No account deletion requested"}"#) == .notRequested)
        // Nothing that says the deletion is over, or that there is none.
        for status in [408, 429, 500, 502, 503, 504] {
            #expect(progress(status) == .unknown)
        }
        #expect(progress(200, "?") == .unknown)
        #expect(progress(404, "404 page not found") == .unknown)
        #expect(progress(403, #"{"detail":{"code":"device_signed_out","message":"m"}}"#) == .unknown)
        #expect(progress(403, #"{"detail":{"code":"sign_in_required","message":"m"}}"#) == .unknown)
        #expect(progress(403, #"{"detail":"Account has been deleted"}"#) == .done)
    }
    
    // MARK: After an accepted deletion
    
    @Test
    func aRefusedStatusAfterAcceptanceIsTheEnd() async {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.deletionPending
        service.progress = [.running, .running, .done]
        let log = StepLog()
        let viewModel = makeViewModel(service: service, sleep: { _ in log.record() })
        log.viewModel = viewModel
        var emitted = [WitlyAccountDeletionScreenViewModelAction]()
        let subscription = viewModel.actionsPublisher.sink { emitted.append($0) }
        defer { subscription.cancel() }
        
        await submitDeletion(viewModel)
        
        #expect(log.steps == [.deleting, .deleting], "the same screen all the way")
        #expect(viewModel.context.viewState.step == .deleted)
        #expect(viewModel.context.viewState.failure == nil)
        #expect(viewModel.context.confirmation.isEmpty)
        #expect(viewModel.context.secret.isEmpty)
        #expect(viewModel.isDeletingSubject.value)
        #expect(service.deleteCalls == 1)
        #expect(emitted.isEmpty, "nobody is signed out before they have read it")
        
        viewModel.context.send(viewAction: .close)
        #expect(emitted.isEmpty, "there is nothing to go back to")
        
        viewModel.context.send(viewAction: .finish)
        #expect(emitted.count == 1)
        guard case .accountDeleted = emitted.first else {
            Issue.record("Expected accountDeleted")
            return
        }
    }
    
    @Test
    func aServerThatStopsAnsweringIsNeverTheEnd() async {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.deletionPending
        service.progress = Array(repeating: .unknown, count: 60) + [.done]
        var clock = referenceDate
        let log = StepLog()
        let viewModel = makeViewModel(service: service, now: { clock }, sleep: { _ in
            log.record()
            clock += 3
        })
        log.viewModel = viewModel
        
        await submitDeletion(viewModel)
        
        // 2 minutes of waiting, then "taking longer", and only the server's word ends it.
        #expect(log.steps == Array(repeating: .deleting, count: 40) + Array(repeating: .deletionPending, count: 20))
        #expect(viewModel.context.viewState.step == .deleted)
    }
    
    // MARK: Opening the page
    
    @Test
    func openingThePageDuringADeletionShowsHowFarItIs() async {
        for (answer, step) in [(WitlyDeletionProgress.running, WitlyAccountDeletionStep.deleting), (.failed, .deletionPending)] {
            let service = MockDeletionService(now: referenceDate)
            service.progress = [answer, answer, .done]
            let log = StepLog()
            let accepted = remembered(nil)
            let viewModel = makeViewModel(service: service, accepted: accepted, sleep: { _ in log.record() })
            log.viewModel = viewModel
            
            await viewModel.open()
            
            #expect(log.steps == [step])
            #expect(viewModel.context.viewState.step == .deleted)
            #expect(accepted.date == referenceDate)
            #expect(service.challengeCalls == 0)
            #expect(service.deleteCalls == 0)
        }
    }
    
    @Test
    func openingThePageWithoutADeletionExplainsIt() async {
        // A refusal is no proof of a deletion nobody on this phone knows of.
        for answer in [WitlyDeletionProgress.notRequested, .unknown, .done] {
            let service = MockDeletionService(now: referenceDate)
            service.progress = [answer]
            let accepted = remembered(nil)
            let viewModel = makeViewModel(service: service, accepted: accepted)
            
            await viewModel.open()
            
            #expect(viewModel.context.viewState.step == .explain)
            #expect(!viewModel.isDeletingSubject.value)
            #expect(service.progressCalls == 1)
            #expect(accepted.date == nil)
        }
    }
    
    // MARK: After the app was closed
    
    @Test
    func anAcceptedDeletionIsRemembered() async {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.deletionPending
        let accepted = remembered(nil)
        await submitDeletion(makeViewModel(service: service, accepted: accepted))
        
        #expect(accepted.date == referenceDate)
        #expect(WitlyAcceptedDeletion(userID: "@other:example.com", defaults: accepted.defaults).date == nil)
        WitlyAcceptedDeletion(userID: "@other:example.com", defaults: accepted.defaults).forget()
        #expect(accepted.date == referenceDate)
        
        accepted.forget()
        #expect(accepted.date == nil)
    }
    
    @Test
    func aFailedRequestIsNotRemembered() async {
        for error in [WitlyAccountDeletionError.outcomeUnknown, .rejected] {
            let service = MockDeletionService(now: referenceDate)
            service.deleteError = error
            let accepted = remembered(nil)
            await submitDeletion(makeViewModel(service: service, accepted: accepted))
            #expect(accepted.date == nil)
        }
    }
    
    @Test
    func aRememberedDeletionGoesOnAtOnce() async {
        let service = MockDeletionService(now: referenceDate)
        service.progress = [.unknown, .unknown, .done]
        var clock = referenceDate
        let log = StepLog()
        // Accepted 100 seconds ago: the 2 minutes don't start again.
        let accepted = remembered(referenceDate.addingTimeInterval(-100))
        let viewModel = makeViewModel(service: service, accepted: accepted, now: { clock }, sleep: { _ in
            log.record()
            clock += 30
        })
        log.viewModel = viewModel
        
        viewModel.start()
        #expect(viewModel.context.viewState.step == .deleting, "before anybody was asked")
        viewModel.stop()
        
        await viewModel.open()
        
        #expect(log.steps == [.deleting, .deletionPending])
        #expect(viewModel.context.viewState.step == .deleted)
        #expect(accepted.date == referenceDate.addingTimeInterval(-100), "until the sign-out")
    }
    
    @Test
    func aRememberedDeletionTheServerKnowsNothingOfIsForgotten() async {
        let service = MockDeletionService(now: referenceDate)
        service.progress = [.notRequested]
        let accepted = remembered(referenceDate)
        let viewModel = makeViewModel(service: service, accepted: accepted)
        var emitted = [WitlyAccountDeletionScreenViewModelAction]()
        let subscription = viewModel.actionsPublisher.sink { emitted.append($0) }
        defer { subscription.cancel() }
        
        await viewModel.open()
        
        #expect(accepted.date == nil)
        #expect(viewModel.context.viewState.step == .explain)
        #expect(!viewModel.isDeletingSubject.value)
        guard case .notDeleting = emitted.first, emitted.count == 1 else {
            Issue.record("Expected notDeleting")
            return
        }
    }
    
    @Test
    func aSlowDeletionSaysToCheckBackAndStillEnds() async {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.deletionPending
        service.progress = [.running, .running, .running, .running, .done]
        var clock = referenceDate
        let log = StepLog()
        let viewModel = makeViewModel(service: service, now: { clock }, sleep: { _ in
            log.record()
            clock += 50
        })
        log.viewModel = viewModel
        
        await submitDeletion(viewModel)
        
        #expect(log.steps == [.deleting, .deleting, .deleting, .deletionPending])
        #expect(viewModel.context.viewState.step == .deleted)
    }
    
    @Test
    func aFailedDeletionSaysToCheckBackAndCanBeClosed() async throws {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.deletionPending
        // The server tries again by itself, which doesn't bring the progress back.
        service.progress = [.running, .failed, .running]
        let log = StepLog()
        let viewModel = makeViewModel(service: service, sleep: { _ in
            log.record()
            if log.steps.count == 3 {
                try await Task.sleep(for: .seconds(60))
            }
        })
        log.viewModel = viewModel
        var emitted = [WitlyAccountDeletionScreenViewModelAction]()
        let subscription = viewModel.actionsPublisher.sink { emitted.append($0) }
        defer { subscription.cancel() }
        
        await viewModel.begin()
        await viewModel.submitReauthentication()
        viewModel.context.confirmation = "DELETE"
        viewModel.context.send(viewAction: .submitDeletion)
        for _ in 0..<200 where log.steps.count < 3 {
            try await Task.sleep(for: .milliseconds(10))
        }
        
        #expect(log.steps == [.deleting, .deletionPending, .deletionPending])
        #expect(emitted.isEmpty)
        
        viewModel.context.send(viewAction: .close)
        guard case .close = emitted.first else {
            Issue.record("Expected close")
            return
        }
        viewModel.stop()
        #expect(!viewModel.isDeletingSubject.value)
        #expect(service.deleteCalls == 1)
    }
    
    @Test
    func aFailedRequestIsNotADeletion() async {
        let service = MockDeletionService(now: referenceDate)
        service.deleteError = WitlyAccountDeletionError.rejected
        let viewModel = makeViewModel(service: service)
        
        await submitDeletion(viewModel)
        
        #expect(!viewModel.isDeletingSubject.value)
        #expect(service.progressCalls == 0)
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
        #expect(viewModel.context.viewState.step == .deleted)
        #expect(emitted.isEmpty)
        
        viewModel.context.send(viewAction: .finish)
        #expect(emitted.count == 1)
        if case .accountDeleted = emitted.first {
            // Expected.
        } else {
            Issue.record("Expected accountDeleted")
        }
    }
    
    // MARK: The pages of the redesign
    
    /// What is sent, and when, is that of today's page.
    @Test
    func theNewPagesSendNothingOfTheirOwn() async {
        let service = MockDeletionService(now: referenceDate)
        let viewModel = makeViewModel(service: service)
        service.progress = [.notRequested]
        await viewModel.open()
        var pages = WitlyDeletionPages(step: viewModel.state.step)
        #expect(pages.shown(at: viewModel.state.step) == .whatChanges)
        #expect(service.calls == ["progress"])
        
        pages.goOn()
        #expect(pages.shown(at: viewModel.state.step) == .check)
        #expect(service.calls == ["progress"], "Continue only shows the next page")
        
        await viewModel.begin()
        pages.follow(viewModel.state.step, hasFailed: false)
        #expect(pages.shown(at: viewModel.state.step) == .check)
        #expect(service.calls == ["progress", "challenge"])
        
        await viewModel.submitReauthentication()
        pages.follow(viewModel.state.step, hasFailed: false)
        #expect(pages.shown(at: viewModel.state.step) == .confirm)
        #expect(service.calls == ["progress", "challenge", "sign-in"])
        
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
        #expect(service.calls == ["progress", "challenge", "sign-in", "delete"])
    }
    
    @Test
    func afterGoingBackTheUserHasToProveAgainWhoTheyAre() async {
        let service = MockDeletionService(now: referenceDate)
        let viewModel = makeViewModel(service: service)
        await viewModel.begin()
        await viewModel.submitReauthentication()
        var pages = WitlyDeletionPages(step: .confirm)
        
        pages.goBack(from: .confirm)
        #expect(pages.shown(at: viewModel.state.step) == .check)
        pages.goBack(from: .check)
        #expect(pages.shown(at: viewModel.state.step) == .whatChanges)
        pages.goOn()
        #expect(pages.shown(at: viewModel.state.step) == .check)
        #expect(!viewModel.state.canSubmitDeletion)
        #expect(service.calls == ["challenge", "sign-in"], "Back sends nothing")
        
        await viewModel.begin()
        pages.follow(viewModel.state.step, hasFailed: false)
        #expect(viewModel.state.step == .reauthenticate)
        #expect(pages.shown(at: viewModel.state.step) == .check)
        #expect(service.calls == ["challenge", "sign-in", "challenge"])
        #expect(service.deleteCalls == 0)
    }
    
    @Test
    func anAnswerThatComesAfterGoingBackMovesNoPage() {
        var pages = WitlyDeletionPages(step: .reauthenticate)
        pages.goBack(from: .check)
        pages.follow(.confirm, hasFailed: false)
        #expect(pages.shown(at: .confirm) == .whatChanges)
    }
    
    @Test
    func theLastPageNeverShowsWithoutTheCheck() {
        let pages = WitlyDeletionPages(step: .confirm)
        #expect(pages.shown(at: .confirm) == .confirm)
        #expect(pages.shown(at: .explain) == .check)
        #expect(pages.shown(at: .reauthenticate) == .check)
    }
    
    /// The words for it show there, with "Verify identity" to start again.
    @Test(arguments: [(WitlyAccountDeletionStep.explain, true, WitlyDeletionPages.Page.check), (.reauthenticate, true, .check), (.explain, false, .whatChanges)])
    func aDeletionThatFailedLeadsBackToTheCheck(step: WitlyAccountDeletionStep, hasFailed: Bool, page: WitlyDeletionPages.Page) {
        var pages = WitlyDeletionPages(step: .confirm)
        pages.follow(.deleting, hasFailed: false)
        pages.follow(step, hasFailed: hasFailed)
        #expect(pages.shown(at: step) == page)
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
                               accepted: WitlyAcceptedDeletion? = nil,
                               now: (() -> Date)? = nil,
                               sleep: @escaping (Duration) async throws -> Void = { _ in }) -> WitlyAccountDeletionScreenViewModel {
        WitlyAccountDeletionScreenViewModel(accountService: StubIdentityService(identity: identity(provider: provider)),
                                            deletionService: service,
                                            acceptedDeletion: accepted ?? remembered(nil),
                                            isAppleEnabled: true,
                                            isMicrosoftEnabled: true,
                                            now: now ?? { referenceDate },
                                            sleep: sleep)
    }
    
    /// In a store of its own, which is empty at first.
    private func remembered(_ date: Date?) -> WitlyAcceptedDeletion {
        let accepted = WitlyAcceptedDeletion(userID: "@user:example.com", defaults: UserDefaults(suiteName: "deletion-\(UUID().uuidString)"))
        if let date {
            accepted.remember(date)
        }
        return accepted
    }
    
    private func submitDeletion(_ viewModel: WitlyAccountDeletionScreenViewModel) async {
        await viewModel.begin()
        await viewModel.submitReauthentication()
        viewModel.context.confirmation = "DELETE"
        await viewModel.submitDeletion()
    }
}

/// The real service against a stand-in server.
@MainActor
@Suite(.serialized)
struct WitlyDeletionProgressServiceTests {
    @Test
    func asksWithTheAppsOwnSession() async throws {
        ProgressURLProtocol.answer.withLock { $0 = .success((200, #"{"status":"PENDING","complete":false}"#)) }
        #expect(await makeService().deletionProgress() == .running)
        
        let request = try #require(ProgressURLProtocol.lastRequest.withLock { $0 })
        #expect(request.httpMethod == "GET")
        #expect(request.url?.path == "/account/deletion")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer app-token")
    }
    
    @Test
    func aRefusalIsTheEndAndNoAnswerIsNot() async {
        ProgressURLProtocol.answer.withLock { $0 = .success((401, "{}")) }
        #expect(await makeService().deletionProgress() == .done)
        
        ProgressURLProtocol.answer.withLock { $0 = .success((502, "")) }
        #expect(await makeService().deletionProgress() == .unknown)
        for code in [URLError.Code.timedOut, .cannotConnectToHost, .notConnectedToInternet, .networkConnectionLost] {
            ProgressURLProtocol.answer.withLock { $0 = .failure(URLError(code)) }
            #expect(await makeService().deletionProgress() == .unknown)
        }
    }
    
    @Test
    func aSessionThatIsGoneIsARefusal() async {
        #expect(await makeService(signedIn: false).deletionProgress() == .done)
        
        // The token has run out: Supabase refuses a new one, or can't be reached.
        ProgressURLProtocol.answer.withLock { $0 = .success((400, #"{"error_code":"refresh_token_not_found"}"#)) }
        #expect(await makeService(expiresIn: 0).deletionProgress() == .done)
        ProgressURLProtocol.answer.withLock { $0 = .failure(URLError(.timedOut)) }
        #expect(await makeService(expiresIn: 0).deletionProgress() == .unknown)
    }
    
    private func makeService(signedIn: Bool = true, expiresIn: TimeInterval = 3600) -> WitlyAccountDeletionService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ProgressURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let data = WitlySessionData(supabaseToken: "app-token", supabaseRefreshToken: "refresh",
                                    supabaseTokenExpiresAt: Date().timeIntervalSince1970 + expiresIn, userId: "u", email: nil)
        let session = WitlySession(authService: SupabaseAuthService(urlSession: urlSession, baseURL: "https://supabase.test", apiKey: "k"),
                                   persistence: MemoryPersistence(signedIn ? data : nil))
        return WitlyAccountDeletionService(session: session, urlSession: urlSession) { _ in .failure(.init(message: "", status: 0)) }
    }
}

private final nonisolated class MemoryPersistence: WitlySessionPersisting {
    let identifier = UUID().uuidString
    private let data: OSAllocatedUnfairLock<WitlySessionData?>
    
    init(_ data: WitlySessionData?) {
        self.data = .init(initialState: data)
    }
    
    func load() -> WitlySessionData? {
        data.withLock { $0 }
    }
    
    func save(_ data: WitlySessionData) throws {
        self.data.withLock { $0 = data }
    }
    
    func remove() throws {
        data.withLock { $0 = nil }
    }
}

private final nonisolated class ProgressURLProtocol: URLProtocol, @unchecked Sendable {
    static let answer = OSAllocatedUnfairLock<Result<(Int, String), URLError>>(initialState: .success((200, "{}")))
    static let lastRequest = OSAllocatedUnfairLock<URLRequest?>(initialState: nil)
    
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        Self.lastRequest.withLock { [request] in $0 = request }
        switch Self.answer.withLock({ $0 }) {
        case .success((let status, let body)):
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    
    override func stopLoading() { }
}

/// What the screen showed each time it waited.
@MainActor
private final class StepLog {
    weak var viewModel: WitlyAccountDeletionScreenViewModel?
    private(set) var steps = [WitlyAccountDeletionStep]()
    
    func record() {
        if let viewModel {
            steps.append(viewModel.context.viewState.step)
        }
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
    /// The answers in turn, then `done`.
    var progress = [WitlyDeletionProgress]()
    
    /// All of them, in their order.
    private(set) var calls = [String]()
    private(set) var progressCalls = 0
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
        calls.append("challenge")
        if let challengeError {
            throw challengeError
        }
        return try challengeResult.get()
    }
    
    func startReauthentication(_ method: WitlyReauthMethod) async throws {
        calls.append("code")
    }
    
    func completeReauthentication(_ method: WitlyReauthMethod, secret: String) async throws -> WitlyFreshCredential {
        calls.append("sign-in")
        return try reauthResult.get()
    }
    
    func deletionProgress() async -> WitlyDeletionProgress {
        progressCalls += 1
        calls.append("progress")
        return progress.isEmpty ? .done : progress.removeFirst()
    }
    
    func deleteAccount(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge) async throws {
        deleteCalls += 1
        calls.append("delete")
        lastDeletedChallengeID = challenge.challengeID
        if let deleteError {
            throw deleteError
        }
    }
}

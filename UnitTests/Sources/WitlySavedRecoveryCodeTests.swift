//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

/// Invented codes in Keychain services of their own; the confirming itself is a stand-in for the homeserver.
@MainActor
final class WitlySavedRecoveryCodeTests {
    private let account = WitlyCanonicalAccount(userID: "@user:one.example.com", homeserverURL: "https://one.example.com")
    private let otherAccount = WitlyCanonicalAccount(userID: "@user:two.example.com", homeserverURL: "https://two.example.com")
    private let codes = WitlyRecoveryCodeStore(service: "tests.\(UUID().uuidString)")
    private let staged = WitlyRecoveryPassphraseStagingStore(service: "tests.\(UUID().uuidString)")
    
    /// The code the homeserver accepts, and what was tried.
    private var rightCode: String? = "right-code"
    private var tried = [String]()
    
    deinit {
        for account in [account, otherAccount] {
            codes.removeCode(for: account)
            for deviceID in (try? staged.deviceIDs(for: account)) ?? [] {
                try? staged.clear(for: account, deviceID: deviceID)
            }
        }
    }
    
    // MARK: Which codes are tried
    
    @Test
    func aKeptCodeConfirmsTheNewDevice() async throws {
        try codes.saveCode(.init(rawValue: "right-code"), for: account)
        #expect(await savedCode().confirmDevice() == .confirmed)
        #expect(tried == ["right-code"])
        #expect(try codes.loadCode(for: account)?.rawValue == "right-code", "it is needed at the next sign-in too")
    }
    
    @Test
    func aWrongCodeFailsAndStays() async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        #expect(await savedCode().confirmDevice() == .failed)
        #expect(tried == ["old-code"])
        #expect(try codes.loadCode(for: account)?.rawValue == "old-code")
    }
    
    @Test
    func aCodeOfAnotherAccountIsNeverTried() async throws {
        try codes.saveCode(.init(rawValue: "right-code"), for: otherAccount)
        try stage("right-code", for: otherAccount, deviceID: "OLD")
        // The same user ID on another homeserver, and an ID that only begins like this one.
        for (userID, homeserver) in [(account.userID, "https://three.example.com"), (account.userID + "x", account.homeserverURL)] {
            try stage("right-code", for: .init(userID: userID, homeserverURL: homeserver), deviceID: "OLD")
        }
        #expect(await savedCode().confirmDevice() == .notSaved)
        #expect(tried.isEmpty)
    }
    
    @Test
    func withoutACodeNothingIsTried() async {
        #expect(await savedCode().confirmDevice() == .notSaved)
        #expect(tried.isEmpty)
    }
    
    @Test
    func aKeptPassphraseOfTheOldDeviceConfirmsTheNewOne() async throws {
        try stage("right-code", for: account, deviceID: "OLD")
        #expect(await savedCode().confirmDevice() == .confirmed)
        #expect(tried == ["right-code"])
        #expect(try staged.stagedPassphrase(for: account, deviceID: "OLD") == "right-code")
    }
    
    @Test
    func aKeptPassphraseIsTriedAfterTheCode() async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        try stage("old-code", for: account, deviceID: "OLDER")
        try stage("right-code", for: account, deviceID: "OLD")
        #expect(await savedCode().confirmDevice() == .confirmed)
        #expect(tried == ["old-code", "right-code"], "each only once")
    }
    
    @Test
    func aPassphraseThatWasNeverUsedIsNotTried() async throws {
        _ = try staged.stagePassphraseIfNeeded("right-code", for: account, deviceID: "OLD")
        #expect(await savedCode().confirmDevice() == .notSaved)
        #expect(tried.isEmpty)
    }
    
    // MARK: The page
    
    @Test
    func thePageTriesTheCodeByItselfOnce() async throws {
        try codes.saveCode(.init(rawValue: "right-code"), for: account)
        let (viewModel, security) = makeViewModel()
        let context = viewModel.context
        #expect(context.viewState.witlySavedCode == .untried)
        
        let deferred = deferFulfillment(context.observe(\.viewState.availableActions)) { $0 != nil }
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await deferred.fulfill()
        
        // Until the session is verified and the flow moves on, there is nothing to choose.
        #expect(tried == ["right-code"])
        #expect(context.viewState.witlySavedCode == .trying)
    }
    
    @Test
    func thePageOffersAWrongCodeAgainNextToTheOtherWays() async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        let (viewModel, security) = makeViewModel()
        let context = viewModel.context
        
        let failed = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .failed }
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await failed.fulfill()
        #expect(context.viewState.availableActions?.contains(.recovery) == true)
        
        // A new state doesn't try it again, only the user does.
        security.send(.init(verificationState: .unverified, recoveryState: .enabled))
        try await Task.sleep(for: .milliseconds(50))
        #expect(tried == ["old-code"])
        
        rightCode = "old-code"
        context.send(viewAction: .witlyRetrySavedCode)
        #expect(context.viewState.witlySavedCode == .trying)
        try await Task.sleep(for: .milliseconds(50))
        #expect(tried == ["old-code", "old-code"])
        #expect(context.viewState.witlySavedCode == .trying)
    }
    
    @Test
    func thePageAsksAsBeforeWithoutACode() async throws {
        let (viewModel, security) = makeViewModel()
        let context = viewModel.context
        
        let deferred = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .notSaved }
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await deferred.fulfill()
        try await Task.sleep(for: .milliseconds(50))
        #expect(context.viewState.availableActions?.contains(.recovery) == true)
    }
    
    @Test
    func thePageTriesNothingWithoutRecovery() async throws {
        try codes.saveCode(.init(rawValue: "right-code"), for: account)
        let (viewModel, security) = makeViewModel()
        let context = viewModel.context
        
        let deferred = deferFulfillment(context.observe(\.viewState.availableActions)) { $0 != nil }
        security.send(.init(verificationState: .unverified, recoveryState: .disabled))
        try await deferred.fulfill()
        #expect(tried.isEmpty)
        #expect(context.viewState.witlySavedCode == .untried)
    }
    
    @Test
    func aServerThatDoesNotAnswerGivesTheChoiceBack() async throws {
        try codes.saveCode(.init(rawValue: "right-code"), for: account)
        let (viewModel, security) = makeViewModel(timeout: .milliseconds(50)) { _ in
            try? await Task.sleep(for: .seconds(60))
            return false
        }
        let context = viewModel.context
        
        let deferred = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .failed }
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await deferred.fulfill()
    }
    
    // MARK: - Private
    
    private func stage(_ passphrase: String, for account: WitlyCanonicalAccount, deviceID: String) throws {
        _ = try staged.stagePassphraseIfNeeded(passphrase, for: account, deviceID: deviceID)
        _ = try staged.claimAttemptedMarker(for: account, deviceID: deviceID)
    }
    
    private func savedCode(confirm: ((WitlyRecoveryCode) async -> Bool)? = nil) -> WitlySavedRecoveryCode {
        WitlySavedRecoveryCode(account: account, recoveryCodes: codes, stagedPassphrases: staged, confirm: confirm ?? { [unowned self] code in
            tried.append(code.rawValue)
            return code.rawValue == rightCode
        })
    }
    
    private func makeViewModel(timeout: Duration = .seconds(30), confirm: ((WitlyRecoveryCode) async -> Bool)? = nil)
        -> (IdentityConfirmationScreenViewModel, CurrentValueSubject<SessionSecurityState, Never>) {
        let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .unknown))
        let clientProxy = ClientProxyMock(.init())
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = security.asCurrentValuePublisher()
        return (IdentityConfirmationScreenViewModel(userSession: userSession, appSettings: .volatile(),
                                                    userIndicatorController: UserIndicatorControllerMock(),
                                                    witlySavedCode: savedCode(confirm: confirm), witlySavedCodeTimeout: timeout),
                security)
    }
}

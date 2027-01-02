//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing
import UIKit

/// Invented codes in Keychain services of their own; the confirming itself is a stand-in for the homeserver.
@MainActor
final class WitlySavedRecoveryCodeTests {
    private let account = WitlyCanonicalAccount(userID: "@user:one.example.com", homeserverURL: "https://one.example.com")
    private let otherAccount = WitlyCanonicalAccount(userID: "@user:two.example.com", homeserverURL: "https://two.example.com")
    private let codes = WitlyRecoveryCodeStore(service: "tests.\(UUID().uuidString)")
    private let staged = WitlyRecoveryPassphraseStagingStore(service: "tests.\(UUID().uuidString)")
    
    /// The code the homeserver accepts, and what was tried.
    private var rightCode: String? = "right-code"
    private let lockedCodes = LockableCodeStore()
    private let notificationCenter = NotificationCenter()
    private var tried = [String]()
    /// Nil when nobody can tell.
    private var isOfAnotherIdentity: Bool? = false
    /// Its context doesn't hold it.
    private var shownPage: IdentityConfirmationScreenViewModel?
    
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
    
    @Test
    func aCodeThatCannotBeReadIsNotTakenForNoCode() async throws {
        lockedCodes.code = .init(rawValue: "right-code")
        lockedCodes.isLocked = true
        let savedCode = savedCode(codes: lockedCodes)
        #expect(await savedCode.confirmDevice() == .unreadable)
        #expect(tried.isEmpty)
        
        // Another code that can be read still gets its chance.
        try stage("right-code", for: account, deviceID: "OLD")
        #expect(await savedCode.confirmDevice() == .confirmed)
    }
    
    @Test
    func onlyACodeThatWasNotTriedCountsAsNew() async throws {
        let savedCode = savedCode()
        #expect(!savedCode.hasUntriedCode)
        
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        #expect(savedCode.hasUntriedCode)
        #expect(await savedCode.confirmDevice() == .failed)
        #expect(!savedCode.hasUntriedCode)
        
        try stage("right-code", for: account, deviceID: "OLD")
        #expect(savedCode.hasUntriedCode)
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
    
    @Test("\"I can’t find my code\" leads to deleting the account, so it only shows once the saved code surely opens nothing",
          arguments: [(WitlyRecoveryCodeCheck.Result.outdated, true), (.unknown, false), (.works, false)])
    func lostCodeWithASavedOne(check: WitlyRecoveryCodeCheck.Result, isOffered: Bool) async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        let (viewModel, security) = makeViewModel(check: check)
        let context = viewModel.context
        
        let failed = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .failed }
        let shown = deferFulfillment(context.observe(\.viewState.availableActions)) { $0 != nil }
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await failed.fulfill()
        try await shown.fulfill()
        #expect(context.viewState.witlyLostCode == (isOffered ? .code : nil))
    }
    
    @Test("A saved code that failed and is of an identity that the account doesn't have any more leaves the other ways open, and the page doesn't say that there is a newer one",
          arguments: [(WitlyRecoveryCodeCheck.Result.works, true), (.unknown, false), (.notConnected, false)])
    func codeOfAnotherIdentity(check: WitlyRecoveryCodeCheck.Result, isOffered: Bool) async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        isOfAnotherIdentity = true
        let context = try await failedPage(check: check)
        #expect(context.viewState.witlyLostCode == (isOffered ? .code : nil))
        #expect(!context.viewState.witlySaysCodeHasChanged)
        
        // It can be tried again, and looked at again.
        isOfAnotherIdentity = false
        context.send(viewAction: .witlyRetrySavedCode)
        #expect(context.viewState.witlySavedCode == .trying)
        try await waitUntil { context.viewState.witlySavedCode == .failed }
        #expect(context.viewState.witlyLostCode == nil)
    }
    
    @Test("If nobody can tell whose recovery the saved code opens, the page stays as it is after any failure")
    func codeOfAnUnclearIdentity() async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        isOfAnotherIdentity = nil
        let context = try await failedPage(check: .works)
        #expect(context.viewState.witlyLostCode == nil)
        #expect(!context.viewState.witlySaysCodeHasChanged)
    }
    
    @Test("Such a code is still the one to show, and only no way to confirm this phone")
    func copyOfAnotherIdentity() async throws {
        #expect(await savedCode(check: .works).copyToConfirm() == .missing, "There is none")
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        #expect(await savedCode(check: .works).copyToConfirm() == .works)
        isOfAnotherIdentity = true
        #expect(await savedCode(check: .works).copyToConfirm() == .missing)
        #expect(await savedCode(check: .works).copy() == .works)
        #expect(await savedCode(check: .unknown).copyToConfirm() == .unknown)
        isOfAnotherIdentity = nil
        #expect(await savedCode(check: .works).copyToConfirm() == .unknown, "No clear answer is no yes")
        #expect(await savedCode(check: .outdated).copyToConfirm() == .missing)
    }
    
    @Test("The page says that the code has changed only when the server has said so, and not without a connection",
          arguments: [(WitlyRecoveryCodeCheck.Result.outdated, true), (.unknown, false), (.notConnected, false), (.works, false)])
    func changedCode(check: WitlyRecoveryCodeCheck.Result, hasChanged: Bool) async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        let context = try await failedPage(check: check)
        #expect(context.viewState.witlySaysCodeHasChanged == hasChanged)
        #expect(context.viewState.witlyAsksForCode == !hasChanged)
        
        // It isn't offered again, and it stays until the new one has worked.
        context.send(viewAction: .witlyRetrySavedCode)
        #expect(context.viewState.witlySavedCode == (hasChanged ? .failed : .trying))
        #expect(try codes.loadCode(for: account)?.rawValue == "old-code")
    }
    
    @Test("After a start on another device the page looks again, and says that the code has changed only when the server has said so",
          arguments: [(WitlyRecoveryCodeCheck.Result.outdated, true), (.notConnected, false)])
    func looksAgain(check: WitlyRecoveryCodeCheck.Result, hasChanged: Bool) async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        let (viewModel, security) = makeViewModel(check: check)
        shownPage = viewModel
        let context = viewModel.context
        // Before, the account had no recovery.
        let locked = deferFulfillment(context.observe(\.viewState.availableActions)) { $0 == [] }
        security.send(.init(verificationState: .unverified, recoveryState: .disabled))
        try await locked.fulfill()
        #expect(tried.isEmpty)
        
        viewModel.witlyLookAgain()
        #expect(context.viewState.availableActions == nil, "It says that it is loading")
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await waitUntil { context.viewState.witlySavedCode == .failed && context.viewState.availableActions == [.recovery] }
        #expect(context.viewState.witlySaysCodeHasChanged == hasChanged)
        #expect(!context.viewState.witlyIsLocked)
        
        // One that failed before is asked about once more too.
        viewModel.witlyLookAgain()
        #expect(!context.viewState.witlySaysCodeHasChanged)
        try await waitUntil { tried.count == 2 && context.viewState.witlySavedCode == .failed && context.viewState.availableActions != nil }
        #expect(context.viewState.witlySaysCodeHasChanged == hasChanged)
    }
    
    @Test("A passphrase of a set-up that may never have counted isn't the account's code, so nothing is said about a change")
    func changedPassphrase() async throws {
        try stage("old-code", for: account, deviceID: "OLD")
        #expect(try await !failedPage(check: .outdated).viewState.witlySaysCodeHasChanged)
    }
    
    /// Once the saved code has failed and the ways on are there.
    private func failedPage(check: WitlyRecoveryCodeCheck.Result) async throws -> IdentityConfirmationScreenViewModelType.Context {
        let (viewModel, security) = makeViewModel(check: check)
        shownPage = viewModel
        let context = viewModel.context
        let failed = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .failed }
        let shown = deferFulfillment(context.observe(\.viewState.availableActions)) { $0 != nil }
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await failed.fulfill()
        try await shown.fulfill()
        return context
    }
    
    // MARK: A typed code
    
    @Test("A typed code was replaced only if it is the saved one, whatever its spaces, and the server has another", arguments: [
        ("old-code", WitlyRecoveryCodeCheck.Result.outdated, true), (" old -code\n", .outdated, true), ("old-cod", .outdated, false), ("old-codf", .outdated, false),
        ("", .outdated, false), ("old-code", .unknown, false), ("old-code", .notConnected, false), ("old-code", .works, false)
    ])
    func replacedCode(typed: String, check: WitlyRecoveryCodeCheck.Result, isReplaced: Bool) async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        #expect(await savedCode(check: check).isReplaced(typed: typed) == isReplaced)
    }
    
    @Test("On a phone without a saved code nobody can tell")
    func replacedCodeWithoutASavedOne() async {
        #expect(await !savedCode(check: .outdated).isReplaced(typed: "old-code"))
    }
    
    // MARK: The page again
    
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
    
    @Test
    func thePageTriesACodeAgainThatCouldNotBeReadOnTheLockedPhone() async throws {
        lockedCodes.code = .init(rawValue: "right-code")
        lockedCodes.isLocked = true
        let (viewModel, security) = makeViewModel(codes: lockedCodes)
        let context = viewModel.context
        
        let failed = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .failed }
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await failed.fulfill()
        #expect(tried.isEmpty)
        
        lockedCodes.isLocked = false
        let trying = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .trying }
        becomeActive()
        try await trying.fulfill()
        try await waitUntil { self.tried == ["right-code"] }
    }
    
    @Test
    func anUnreadablePhoneThatTurnsOutToHoldNoCodeGoesBackToTheUsualPage() async throws {
        lockedCodes.isLocked = true
        let (viewModel, security) = makeViewModel(codes: lockedCodes)
        let context = viewModel.context
        
        let failed = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .failed }
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await failed.fulfill()
        
        lockedCodes.isLocked = false
        let notSaved = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .notSaved }
        becomeActive()
        try await notSaved.fulfill()
    }
    
    @Test
    func thePageTriesACodeThatArrivesLater() async throws {
        let (viewModel, security) = makeViewModel()
        let context = viewModel.context
        
        let notSaved = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .notSaved }
        security.send(.init(verificationState: .unverified, recoveryState: .incomplete))
        try await notSaved.fulfill()
        
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        let failed = deferFulfillment(context.observe(\.viewState.witlySavedCode)) { $0 == .failed }
        becomeActive()
        try await failed.fulfill()
        #expect(tried == ["old-code"])
        
        // Coming back to the app doesn't repeat a code that failed.
        becomeActive()
        try await Task.sleep(for: .milliseconds(50))
        #expect(tried == ["old-code"])
        #expect(context.viewState.witlySavedCode == .failed)
    }
    
    // MARK: A confirmation that was cut off
    
    @Test
    func aConfirmedDeviceWithoutTheBackupKeyIsFinished() async throws {
        try codes.saveCode(.init(rawValue: "right-code"), for: account)
        let (recovery, security, _) = makeUnfinishedRecovery()
        for state in [SessionSecurityState(verificationState: .unverified, recoveryState: .incomplete),
                      .init(verificationState: .verified, recoveryState: .enabled),
                      .init(verificationState: .verified, recoveryState: .disabled)] {
            security.send(state)
            try await Task.sleep(for: .milliseconds(30))
            #expect(tried.isEmpty)
        }
        
        security.send(.init(verificationState: .verified, recoveryState: .incomplete))
        try await waitUntil { self.tried == ["right-code"] }
        withExtendedLifetime(recovery) { }
    }
    
    @Test
    func aConfirmationThatFinishesByItselfIsLeftAlone() async throws {
        try codes.saveCode(.init(rawValue: "right-code"), for: account)
        let (recovery, security, _) = makeUnfinishedRecovery(delay: .milliseconds(100))
        security.send(.init(verificationState: .verified, recoveryState: .incomplete))
        try await Task.sleep(for: .milliseconds(20))
        security.send(.init(verificationState: .verified, recoveryState: .enabled))
        try await Task.sleep(for: .milliseconds(200))
        #expect(tried.isEmpty)
        withExtendedLifetime(recovery) { }
    }
    
    @Test
    func itWaitsForTheHomeserver() async throws {
        try codes.saveCode(.init(rawValue: "right-code"), for: account)
        let (recovery, security, reachability) = makeUnfinishedRecovery()
        reachability.send(.unreachable)
        security.send(.init(verificationState: .verified, recoveryState: .incomplete))
        try await Task.sleep(for: .milliseconds(50))
        #expect(tried.isEmpty)
        
        reachability.send(.reachable)
        try await waitUntil { self.tried == ["right-code"] }
        withExtendedLifetime(recovery) { }
    }
    
    @Test
    func aCodeThatNeverWorksIsNotTriedForever() async throws {
        try codes.saveCode(.init(rawValue: "old-code"), for: account)
        let (recovery, security, _) = makeUnfinishedRecovery(delay: .milliseconds(1))
        security.send(.init(verificationState: .verified, recoveryState: .incomplete))
        try await waitUntil { self.tried.count == 5 }
        becomeActive()
        try await Task.sleep(for: .milliseconds(100))
        #expect(tried.count == 5)
        withExtendedLifetime(recovery) { }
    }
    
    @Test
    func aCodeThatIsMissingIsLookedForWhenTheAppBecomesActive() async throws {
        let (recovery, security, _) = makeUnfinishedRecovery()
        security.send(.init(verificationState: .verified, recoveryState: .incomplete))
        try await Task.sleep(for: .milliseconds(50))
        try codes.saveCode(.init(rawValue: "right-code"), for: account)
        becomeActive()
        try await waitUntil { self.tried == ["right-code"] }
        withExtendedLifetime(recovery) { }
    }
    
    // MARK: - Private
    
    /// Stands for the keychain, which can't be read while the phone is locked.
    private final nonisolated class LockableCodeStore: WitlyRecoveryCodeStoring, @unchecked Sendable {
        var code: WitlyRecoveryCode?
        var isLocked = false
        
        func loadCode(for account: WitlyCanonicalAccount) throws -> WitlyRecoveryCode? {
            guard !isLocked else { throw WitlyRecoveryCodeStoreError.readFailed }
            return code
        }
        
        func saveCode(_ code: WitlyRecoveryCode, for account: WitlyCanonicalAccount) throws {
            self.code = code
        }
    }
    
    private func becomeActive() {
        notificationCenter.post(name: UIApplication.didBecomeActiveNotification, object: nil)
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
    
    private func makeUnfinishedRecovery(delay: Duration = .milliseconds(10))
        -> (WitlyUnfinishedRecovery, CurrentValueSubject<SessionSecurityState, Never>, CurrentValueSubject<HomeserverReachability, Never>) {
        let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unknown, recoveryState: .unknown))
        let reachability = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
        return (WitlyUnfinishedRecovery(savedCode: savedCode(), securityState: security.asCurrentValuePublisher(),
                                        reachability: reachability.asCurrentValuePublisher(),
                                        notificationCenter: notificationCenter, delay: delay),
                security, reachability)
    }
    
    private func stage(_ passphrase: String, for account: WitlyCanonicalAccount, deviceID: String) throws {
        _ = try staged.stagePassphraseIfNeeded(passphrase, for: account, deviceID: deviceID)
        _ = try staged.claimAttemptedMarker(for: account, deviceID: deviceID)
    }
    
    private func savedCode(codes: WitlyRecoveryCodeStoring? = nil, check: WitlyRecoveryCodeCheck.Result = .unknown,
                           confirm: ((WitlyRecoveryCode) async -> Bool)? = nil) -> WitlySavedRecoveryCode {
        WitlySavedRecoveryCode(account: account, recoveryCodes: codes ?? self.codes, stagedPassphrases: staged, confirm: confirm ?? { [unowned self] code in
            tried.append(code.rawValue)
            return code.rawValue == rightCode
        }, check: { _ in check }, isOfAnotherIdentity: { [unowned self] _ in isOfAnotherIdentity })
    }
    
    private func makeViewModel(codes: WitlyRecoveryCodeStoring? = nil, timeout: Duration = .seconds(30), check: WitlyRecoveryCodeCheck.Result = .unknown,
                               confirm: ((WitlyRecoveryCode) async -> Bool)? = nil)
        -> (IdentityConfirmationScreenViewModel, CurrentValueSubject<SessionSecurityState, Never>) {
        let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .unknown))
        let clientProxy = ClientProxyMock(.init())
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = security.asCurrentValuePublisher()
        return (IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock(),
                                                    witlySavedCode: savedCode(codes: codes, check: check, confirm: confirm), witlySavedCodeTimeout: timeout,
                                                    witlyNotificationCenter: notificationCenter, witlyCanDeleteAccount: true),
                security)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing
import UIKit

/// Nothing leads to Element's reset of an identity that the account has, and the page "Confirm your digital identity" still has a way on.
@MainActor
struct WitlyIdentityResetTests {
    private let clientProxy = ClientProxyMock(.init())
    private let security = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .unverified, recoveryState: .disabled))
    
    @Test
    func thePageNeverStartsAReset() async throws {
        let page = makePage()
        let deferred = deferFailure(page.actionsPublisher, timeout: .seconds(1)) { $0.isReset }
        page.context.send(viewAction: .reset)
        try await deferred.fulfill()
    }
    
    @Test
    func theInboxNeverStartsAReset() async throws {
        let userSession = userSession
        let inbox = HomeScreenViewModel(userSession: userSession,
                                        availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                        selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                        analyticsService: AnalyticsServiceMock(.init()),
                                        bugReportService: BugReportServiceMock(.init()),
                                        userIndicatorController: UserIndicatorControllerMock())
        let deferred = deferFailure(inbox.actions, timeout: .seconds(1)) {
            if case .presentEncryptionResetScreen = $0 {
                true
            } else {
                false
            }
        }
        inbox.context.send(viewAction: .resetEncryption)
        try await deferred.fulfill()
    }
    
    @Test
    func tryAgainFindsAnotherDevice() async throws {
        let page = try await pageWithoutAWayOn()
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(true)
        
        page.context.send(viewAction: .witlyCheckAgain)
        #expect(page.context.viewState.availableActions == nil, "It shows that it is loading")
        let found = deferFulfillment(page.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await found.fulfill()
        #expect(page.context.viewState.availableActions == [.interactiveVerification])
        #expect(!page.context.viewState.witlyOffersCheckAgain)
    }
    
    @Test
    func tryAgainStaysWhenNothingChanged() async throws {
        let page = try await pageWithoutAWayOn()
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .failure(.sdkError(ClientProxyMockError.generic))
        
        page.context.send(viewAction: .witlyCheckAgain)
        let checked = deferFulfillment(page.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await checked.fulfill()
        #expect(page.context.viewState.witlyOffersCheckAgain)
    }
    
    @Test
    func tryAgainLeavesAConfirmedDeviceToTheFlow() async throws {
        let page = try await pageWithoutAWayOn()
        page.context.send(viewAction: .witlyCheckAgain)
        security.send(.init(verificationState: .verified, recoveryState: .disabled))
        let deferred = deferFailure(page.context.observe(\.viewState.availableActions), timeout: .seconds(2)) { $0 != nil }
        try await deferred.fulfill()
    }
    
    @Test
    func tryAgainOnlyShowsWhereThereIsNoOtherWay() {
        #expect(state([]).witlyOffersCheckAgain)
        #expect(state([], savedCode: .notSaved).witlyOffersCheckAgain)
        #expect(!state(nil).witlyOffersCheckAgain)
        #expect(!state([.recovery]).witlyOffersCheckAgain)
        #expect(!state([.interactiveVerification]).witlyOffersCheckAgain)
        #expect(!state([], savedCode: .trying).witlyOffersCheckAgain)
        #expect(!state([], savedCode: .failed).witlyOffersCheckAgain)
    }
    
    // MARK: An account that nothing can open any more
    
    @Test("The page says that the account is locked, and offers to delete it")
    func lockedAccount() async throws {
        let page = try await pageWithoutAWayOn(wayIn: .nothing)
        #expect(page.context.viewState.witlyIsLocked)
        #expect(page.context.viewState.witlyCheckedAgain == nil)
        
        let deferred = deferFulfillment(page.actionsPublisher) { $0 == .witlyDeleteAccount }
        page.context.send(viewAction: .witlyDeleteAccount)
        try await deferred.fulfill()
        
        let startsFresh = deferFulfillment(page.actionsPublisher) { $0 == .witlyStartFresh }
        page.context.send(viewAction: .witlyStartFresh)
        try await startsFresh.fulfill()
    }
    
    @Test("The page stays as it is while that isn't sure, or if the app can't delete accounts",
          arguments: [(WitlyIdentityWayIn.possible, true), (.onlyThisPhone, true), (.noAnswer, true), (.nothing, false)])
    func perhapsNotLocked(wayIn: WitlyIdentityWayIn, canDelete: Bool) async throws {
        let page = try await pageWithoutAWayOn(wayIn: wayIn, canDelete: canDelete)
        #expect(!page.context.viewState.witlyIsLocked)
        
        let deferred = deferFailure(page.actionsPublisher, timeout: .milliseconds(300)) { $0 == .witlyDeleteAccount || $0 == .witlyStartFresh }
        page.context.send(viewAction: .witlyDeleteAccount)
        page.context.send(viewAction: .witlyStartFresh)
        try await deferred.fulfill()
    }
    
    @Test("\"Try again\" says that nothing changed, or that there is no answer, and then the page still says what it knew")
    func tryAgainSaysWhatItFound() async throws {
        var wayIn = WitlyIdentityWayIn.nothing
        let page = try await pageWithoutAWayOn(wayIn: wayIn)
        
        for (answer, said) in [(WitlyIdentityWayIn.nothing, IdentityConfirmationScreenViewState.WitlyCheckedAgain.unchanged), (.noAnswer, .noAnswer)] {
            wayIn = answer
            page.context.send(viewAction: .witlyCheckAgain)
            #expect(page.context.viewState.witlyCheckedAgain == nil)
            let checked = deferFulfillment(page.context.observe(\.viewState.witlyCheckedAgain)) { $0 != nil }
            try await checked.fulfill()
            #expect(page.context.viewState.witlyCheckedAgain == said)
            #expect(page.context.viewState.witlyIsLocked)
        }
        
        wayIn = .possible
        page.context.send(viewAction: .witlyCheckAgain)
        let checked = deferFulfillment(page.context.observe(\.viewState.witlyCheckedAgain)) { $0 != nil }
        try await checked.fulfill()
        #expect(!page.context.viewState.witlyIsLocked)
    }
    
    @Test("A phone that can never finish what it began is locked too, but only after \"Try again\"", arguments: [true, false])
    func cannotFinish(canDelete: Bool) async throws {
        let page = try await pageWithoutAWayOn(wayIn: .onlyThisPhone, canDelete: canDelete) { .cannotFinish }
        #expect(!page.context.viewState.witlyIsLocked)
        
        page.context.send(viewAction: .witlyCheckAgain)
        let checked = deferFulfillment(page.context.observe(\.viewState.witlyCheckedAgain)) { $0 != nil }
        try await checked.fulfill()
        
        #expect(page.context.viewState.witlyCheckedAgain == .unchanged)
        #expect(page.context.viewState.witlyIsLocked == canDelete)
        #expect(page.context.viewState.witlyOffersCheckAgain)
    }
    
    @Test("A try that failed for now, or none at all, never makes the page say that the account is locked, also when everything else got an answer")
    func cannotFinishForNow() async throws {
        var outcome = WitlyMissingIdentity.cannotFinish
        let page = try await pageWithoutAWayOn(wayIn: .onlyThisPhone) { outcome }
        
        for (next, isLocked) in [(WitlyMissingIdentity.notMissing, false), (.cannotFinish, true), (.notMissing, false)] {
            outcome = next
            page.context.send(viewAction: .witlyCheckAgain)
            let checked = deferFulfillment(page.context.observe(\.viewState.witlyCheckedAgain)) { $0 != nil }
            try await checked.fulfill()
            
            #expect(page.context.viewState.witlyIsLocked == isLocked)
            #expect(page.context.viewState.witlyCheckedAgain == (isLocked ? .unchanged : .noAnswer))
            #expect(page.context.viewState.witlyOffersCheckAgain)
        }
    }
    
    @Test("Without an answer to \"Try again\" such a phone isn't called locked")
    func cannotFinishWithoutAnAnswer() async throws {
        var wayIn = WitlyIdentityWayIn.onlyThisPhone
        let page = try await pageWithoutAWayOn(wayIn: wayIn) { .cannotFinish }
        wayIn = .noAnswer
        
        page.context.send(viewAction: .witlyCheckAgain)
        let checked = deferFulfillment(page.context.observe(\.viewState.witlyCheckedAgain)) { $0 != nil }
        try await checked.fulfill()
        
        #expect(page.context.viewState.witlyCheckedAgain == .noAnswer)
        #expect(!page.context.viewState.witlyIsLocked)
    }
    
    @Test("Another device that comes back is offered in place of deleting the account")
    func lockedAccountFindsADevice() async throws {
        let page = try await pageWithoutAWayOn(wayIn: .nothing)
        #expect(page.context.viewState.witlyIsLocked)
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(true)
        
        page.context.send(viewAction: .witlyCheckAgain)
        try await waitForActions(of: page)
        
        #expect(!page.context.viewState.witlyIsLocked)
        #expect(page.context.viewState.availableActions == [.interactiveVerification])
    }
    
    // MARK: A lost recovery code
    
    @Test("Whoever doesn't have what the page offers gets on from there",
          arguments: [(SecureBackupRecoveryState.incomplete, false, WitlyLostCode.code),
                      (.enabled, true, .codeAndDevice),
                      (.disabled, true, .device)])
    func lostCode(recovery: SecureBackupRecoveryState, hasDevice: Bool, lost: WitlyLostCode) async throws {
        security.send(.init(verificationState: .unverified, recoveryState: recovery))
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(hasDevice)
        let page = makePage()
        try await waitForActions(of: page)
        #expect(page.context.viewState.witlyLostCode == lost)
        
        let deferred = deferFulfillment(page.actionsPublisher) { $0 == .witlyLostCode(lost) }
        page.context.send(viewAction: .witlyLostCode)
        try await deferred.fulfill()
    }
    
    @Test("A device that the page didn't hear of is asked for once more, and without an answer the next page names it too",
          arguments: [(true, WitlyLostCode.codeAndDevice), (false, .code), (nil, .codeAndDevice)] as [(Bool?, WitlyLostCode)])
    func lostCodeAfterAFailedLook(hasDevice: Bool?, lost: WitlyLostCode) async throws {
        security.send(.init(verificationState: .unverified, recoveryState: .enabled))
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .failure(.sdkError(ClientProxyMockError.generic))
        let page = makePage()
        try await waitForActions(of: page)
        #expect(page.context.viewState.availableActions == [.recovery])
        
        if let hasDevice {
            clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(hasDevice)
        }
        let deferred = deferFulfillment(page.actionsPublisher) { $0 == .witlyLostCode(lost) }
        page.context.send(viewAction: .witlyLostCode)
        #expect(page.context.viewState.availableActions == nil, "It shows that it is loading")
        try await deferred.fulfill()
        #expect(page.context.viewState.availableActions == (hasDevice == true ? [.interactiveVerification, .recovery] : [.recovery]))
    }
    
    @Test("An app that can't delete accounts doesn't offer it, as the page would have no way on")
    func lostCodeWithoutDeletion() async throws {
        security.send(.init(verificationState: .unverified, recoveryState: .enabled))
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(true)
        let page = makePage(canDelete: false)
        try await waitForActions(of: page)
        #expect(page.context.viewState.witlyLostCode == nil)
    }
    
    // MARK: An account without an identity
    
    @Test(arguments: [WitlyMissingIdentity.replaced, .signedDevice])
    func theSignUpIsRepairedOnceByItselfAndThePageGoesOnLoading(outcome: WitlyMissingIdentity) async throws {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        var looks = 0
        let page = makePage(timeout: .seconds(1)) {
            looks += 1
            return outcome
        }
        let shown = deferFailure(page.context.observe(\.viewState.availableActions), timeout: .milliseconds(500)) { $0 != nil }
        try await shown.fulfill()
        #expect(looks == 1)
        
        // The device is never confirmed.
        let deferred = deferFulfillment(page.context.observe(\.viewState.witlyOffersCheckAgain)) { $0 }
        try await deferred.fulfill()
        security.send(security.value)
        try await Task.sleep(for: .milliseconds(100))
        #expect(looks == 1)
        #expect(!page.context.viewState.witlyOffersReset)
    }
    
    @Test
    func tryAgainLooksForTheIdentityOnceMore() async throws {
        var outcome = WitlyMissingIdentity.notMissing
        var looks = 0
        let page = try await pageWithoutAWayOn {
            looks += 1
            return outcome
        }
        #expect(looks == 1)
        
        outcome = .replaced
        page.context.send(viewAction: .witlyCheckAgain)
        try await Task.sleep(for: .milliseconds(1200))
        #expect(looks == 2)
        #expect(page.context.viewState.availableActions == nil)
        security.send(.init(verificationState: .verified, recoveryState: .disabled))
        let deferred = deferFailure(page.context.observe(\.viewState.availableActions), timeout: .seconds(1)) { $0 != nil }
        try await deferred.fulfill()
    }
    
    /// Setting recovery up reports it at once, and a second try with the same code would run into the first.
    @Test(arguments: [true, false])
    func theSavedCodeIsNotTriedWhileTheSignUpIsFinished(isConfirmed: Bool) async throws {
        var tries = 0
        let codes = WitlyRecoveryCodeStore(service: "tests.\(UUID().uuidString)")
        let account = WitlyCanonicalAccount(userID: "@user:one.example.com", homeserverURL: "https://one.example.com")
        try codes.saveCode(.init(rawValue: "invented-code"), for: account)
        defer { codes.removeCode(for: account) }
        let savedCode = WitlySavedRecoveryCode(account: account, recoveryCodes: codes,
                                               stagedPassphrases: .init(service: "tests.\(UUID().uuidString)")) { _ in
            tries += 1
            return true
        }
        
        var isFinishing = false
        var triesMeanwhile = 0
        let activity = NotificationCenter()
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        let page = IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock(), witlySavedCode: savedCode,
                                                       witlyNotificationCenter: activity,
                                                       witlyReplaceMissingIdentity: { [security] in
                                                           guard isFinishing else { return .notMissing }
                                                           security.send(.init(verificationState: .unverified, recoveryState: .enabled))
                                                           activity.post(name: UIApplication.didBecomeActiveNotification, object: nil)
                                                           try? await Task.sleep(for: .milliseconds(200))
                                                           triesMeanwhile = tries
                                                           if isConfirmed {
                                                               security.send(.init(verificationState: .verified, recoveryState: .enabled))
                                                           }
                                                           return isConfirmed ? .signedDevice : .notMissing
                                                       }, witlyReplacedTimeout: .milliseconds(100))
        try await waitForActions(of: page)
        
        isFinishing = true
        page.context.send(viewAction: .witlyCheckAgain)
        try await Task.sleep(for: .milliseconds(1800))
        #expect(triesMeanwhile == 0)
        #expect(tries == (isConfirmed ? 0 : 1), "What changed meanwhile isn't lost.")
        #expect(page.context.viewState.isUnverified == !isConfirmed)
    }
    
    // MARK: Signing out
    
    /// Nobody else has the keys of a sign-up that was cut off, so the usual warning takes the place of the plain question.
    @Test(arguments: [SecureBackupRecoveryState.disabled, .incomplete, .unknown, .enabled], [SecureBackupKeyBackupState.enabled, .unknown])
    func signingOutWarnsWhenMessagesWouldBeLost(recovery: SecureBackupRecoveryState, backup: SecureBackupKeyBackupState) async throws {
        clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: recovery, keyBackupState: backup))
        clientProxy.isOnlyDeviceLeftReturnValue = .success(true)
        let page = makePage()
        let asked = deferFulfillment(page.context.observe(\.alertInfo)) { $0 != nil }
        let notYet = deferFailure(page.actionsPublisher, timeout: .milliseconds(300)) { $0 == .logoutWithoutConfirmation }
        page.context.send(viewAction: .logout)
        try await asked.fulfill()
        try await notYet.fulfill()
        
        let alert = try #require(page.context.alertInfo)
        let isSafe = recovery == .enabled && backup == .enabled
        #expect(alert.title == (isSafe ? UntranslatedL10n.screenWitlyLogoutConfirmTitle
                : backup == .unknown ? UntranslatedL10n.screenWitlyLogoutNoBackupTitle : L10n.screenSignoutRecoveryDisabledTitle))
        #expect(alert.message == (isSafe ? UntranslatedL10n.screenWitlyLogoutConfirmMessage
                : backup == .unknown ? UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage
                : recovery == .disabled ? UntranslatedL10n.screenWitlyLogOutNoCode : L10n.screenSignoutKeyBackupDisabledSubtitle))
        #expect(alert.secondaryButton?.title == L10n.actionCancel)
        
        let deferred = deferFulfillment(page.actionsPublisher) { $0 == .logoutWithoutConfirmation }
        alert.primaryButton.action?()
        try await deferred.fulfill()
    }
    
    @Test
    func theResetIsOfferedWhenOnlyTheUserCanDecide() async throws {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        let page = makePage { .needsReset }
        let offered = deferFulfillment(page.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await offered.fulfill()
        #expect(page.context.viewState.witlyOffersReset)
        #expect(!page.context.viewState.witlyOffersCheckAgain)
        
        let deferred = deferFulfillment(page.actionsPublisher) { $0 == .reset(hasConfirmationOptions: false) }
        page.context.send(viewAction: .reset)
        try await deferred.fulfill()
    }
    
    @Test
    func theResetClosesAgainWhenTheAccountHasAnIdentityByNow() async throws {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        var outcome = WitlyMissingIdentity.needsReset
        let page = makePage { outcome }
        let offered = deferFulfillment(page.context.observe(\.viewState.witlyOffersReset)) { $0 }
        try await offered.fulfill()
        try await waitForActions(of: page)
        
        outcome = .notMissing
        let deferred = deferFailure(page.actionsPublisher, timeout: .seconds(1)) { $0.isReset }
        page.context.send(viewAction: .reset)
        try await deferred.fulfill()
        #expect(page.context.viewState.witlyOffersCheckAgain)
    }
    
    @Test
    func anotherWayToConfirmNeedsNoNewIdentity() async throws {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(true)
        let page = makePage {
            Issue.record("Nothing has to be looked for")
            return .replaced
        }
        try await waitForActions(of: page)
        #expect(page.context.viewState.availableActions == [.interactiveVerification])
    }
    
    // MARK: The page of the reset
    
    /// The reset is only offered because of a message backup or recovery that would go, whatever the chats say.
    @Test
    func thePageNeverSaysThatNothingIsLost() async {
        let mode = await WitlyIdentityReset.mode(hasConfirmationOptions: false) { false }
        #expect(mode == .noOptionsWithEncryptedRooms)
        #expect(await WitlyIdentityReset.mode(hasConfirmationOptions: true) { false } == .hasConfirmationOptions)
    }
    
    @Test
    func theResetStartsWhileTheIdentityIsMissing() async throws {
        let reset = resetScreen(mayStart: true)
        clientProxy.resetIdentityReturnValue = .success(nil)
        let deferred = deferFulfillment(reset.actionsPublisher) {
            if case .resetFinished = $0 {
                true
            } else {
                false
            }
        }
        try confirm(reset)
        try await deferred.fulfill()
        #expect(clientProxy.resetIdentityCallsCount == 1)
    }
    
    /// Also what the homeserver doesn't say: `mayStart` is only true for a clear answer.
    @Test
    func theResetStopsWhenTheAccountHasAnIdentityByThen() async throws {
        let reset = resetScreen(mayStart: false)
        let deferred = deferFulfillment(reset.actionsPublisher) {
            if case .cancel = $0 {
                true
            } else {
                false
            }
        }
        try confirm(reset)
        try await deferred.fulfill()
        #expect(!clientProxy.resetIdentityCalled)
        #expect(await !WitlyIdentityReset.mayStart(for: clientProxy), "Nothing is known about this one.")
    }
    
    // MARK: - Private
    
    private func resetScreen(mayStart: Bool) -> EncryptionResetScreenViewModel {
        EncryptionResetScreenViewModel(clientProxy: clientProxy, userIndicatorController: UserIndicatorControllerMock(), witlyMayStart: { mayStart })
    }
    
    private func confirm(_ reset: EncryptionResetScreenViewModel) throws {
        reset.context.send(viewAction: .reset)
        try #require(reset.context.alertInfo).primaryButton.action?()
    }
    
    private var userSession: UserSessionMock {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = security.asCurrentValuePublisher()
        return userSession
    }
    
    private func makePage(timeout: Duration = .seconds(10),
                          replaceMissingIdentity: @escaping () async -> WitlyMissingIdentity = { .notMissing },
                          wayIn: @escaping @autoclosure () -> WitlyIdentityWayIn = .possible, canDelete: Bool = true) -> IdentityConfirmationScreenViewModel {
        IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock(),
                                            witlyReplaceMissingIdentity: replaceMissingIdentity, witlyReplacedTimeout: timeout,
                                            witlyLookForWayIn: { wayIn() }, witlyCanDeleteAccount: canDelete)
    }
    
    private func waitForActions(of page: IdentityConfirmationScreenViewModel) async throws {
        let deferred = deferFulfillment(page.context.observe(\.viewState.availableActions)) { $0 != nil }
        try await deferred.fulfill()
    }
    
    /// No other device and no recovery, as on a first device that isn't confirmed yet.
    private func pageWithoutAWayOn(wayIn: @escaping @autoclosure () -> WitlyIdentityWayIn = .possible, canDelete: Bool = true,
                                   replaceMissingIdentity: @escaping () async -> WitlyMissingIdentity = { .notMissing }) async throws -> IdentityConfirmationScreenViewModel {
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        let page = makePage(replaceMissingIdentity: replaceMissingIdentity, wayIn: wayIn(), canDelete: canDelete)
        try await waitForActions(of: page)
        #expect(page.context.viewState.witlyOffersCheckAgain)
        return page
    }
    
    private func state(_ actions: [IdentityConfirmationScreenViewState.AvailableActions]?,
                       savedCode: IdentityConfirmationScreenViewState.WitlySavedCodeState = .untried) -> IdentityConfirmationScreenViewState {
        .init(availableActions: actions, witlySavedCode: savedCode, isUnverified: true, learnMoreURL: "https://one.example.com",
              userProfile: .init(userID: "@one:one.example.com"))
    }
}

private extension IdentityConfirmationScreenViewModelAction {
    var isReset: Bool {
        if case .reset = self {
            true
        } else {
            false
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

/// The two pages that warn before a log-out on the only device while Witly is connected: the backup is slow or stuck, or none runs on this phone.
/// Every name is invented, and the five seconds are those of a clock that only the tests advance.
struct WitlyLogOutWarningsTests {
    // MARK: The backup is slow or stuck
    
    @Test("After five seconds in which nothing got through the page says that the backup isn't finished, not before, and nothing logs out")
    func slowBackup() async throws {
        let page = Page()
        page.tap(.logout)
        #expect(await page.clock.waitForScheduledSleep() == .seconds(5))
        #expect(page.mode.witlyIsWaiting)
        
        page.clock.advance(by: .milliseconds(4900))
        try await page.keeps { $0.mode.witlyIsWaiting }
        page.clock.advance(by: .milliseconds(100))
        try await waitUntil { page.mode == .witlySlowBackup }
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutOfflineTitle)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutSlowMessage)
        #expect(page.context.alertInfo == nil)
        try await page.keeps { $0.logOuts == 0 && $0.mode == .witlySlowBackup }
    }
    
    @Test("Each step of the backup starts the five seconds anew")
    func stepsStartAnew() async throws {
        let page = Page()
        page.tap(.logout)
        await page.clock.waitForScheduledSleep()
        // Before that nobody hears a report.
        try await waitUntil { page.waits == 1 }
        page.clock.advance(by: .seconds(4))
        page.report(.uploading(uploadedKeyCount: 10, totalKeyCount: 100))
        try await waitUntil { page.mode == .backupOngoing(progress: 0.1) }
        try await waitUntilSleeping(.seconds(5), page.clock)
        
        page.clock.advance(by: .seconds(4))
        try await page.keeps { $0.mode == .backupOngoing(progress: 0.1) }
        page.clock.advance(by: .seconds(1))
        try await waitUntil { page.mode == .witlySlowBackup }
    }
    
    @Test("When the backup moves again the page returns to its progress, where \"Log out\" rests, and it logs out once everything is backed up")
    func movesAgain() async throws {
        let page = try await slowPage()
        page.report(.uploading(uploadedKeyCount: 20, totalKeyCount: 100))
        try await waitUntil { page.mode == .backupOngoing(progress: 0.2) }
        #expect(page.state.witlyQuestionReturns == 1)
        #expect(page.logOuts == 0)
        
        // It can get stuck again.
        try await waitUntilSleeping(.seconds(5), page.clock)
        page.clock.advance(by: .seconds(5))
        try await waitUntil { page.mode == .witlySlowBackup }
        
        page.finish(.success(()))
        try await waitUntil { page.logOuts == 1 }
        #expect(page.mode == .backupOngoing(progress: 1), "It no longer says that the backup isn't finished.")
    }
    
    @Test("A new report that the backup waits, or news about the connection, isn't a step")
    func notASteps() async throws {
        let page = try await slowPage()
        page.report(.waiting)
        page.reachability.send(.reachable)
        try await page.keeps { $0.mode == .witlySlowBackup && $0.state.witlyQuestionReturns == 0 }
    }
    
    @Test("While the page waits more taps on \"Log out\" do nothing")
    func tapsWhileItWaits() async throws {
        let page = Page()
        page.tap(.logout)
        await page.clock.waitForScheduledSleep()
        // Element asks to check the connection after two seconds. From then on a tap logged out.
        try await waitUntil { page.mode == .waitingToStart(hasStalled: true) }
        page.tap(.logout)
        page.tap(.logout)
        try await page.keeps { $0.logOuts == 0 && $0.waits == 1 }
    }
    
    @Test("\"Log out anyway\" logs out at once and only once, whatever becomes of the backup after it", arguments: [true, false])
    func logOutAnyway(isBackedUpLater: Bool) async throws {
        let page = try await slowPage()
        page.tap(.logout)
        try await waitUntil { page.logOuts == 1 }
        
        let (waits, mode) = (page.waits, page.mode)
        page.finish(isBackedUpLater ? .success(()) : .failure(.failedUploadingForBackup))
        try await page.keeps { $0.logOuts == 1 && $0.mode == mode && $0.context.alertInfo == nil }
        #expect(page.waits <= waits + 1, "It isn't tried again and again.")
    }
    
    @Test("A question about unsent messages closes when the page comes, and again when the backup moves")
    func openQuestionCloses() async throws {
        let page = Page()
        page.tap(.logout)
        await page.clock.waitForScheduledSleep()
        page.client.witlyUnsentMessageCountReturnValue = 2
        page.tap(.logout)
        try await waitUntil { page.context.alertInfo?.id == .witlyUnsentMessages }
        page.clock.advance(by: .seconds(5))
        try await waitUntil { page.mode == .witlySlowBackup }
        #expect(page.context.alertInfo == nil)
        
        page.tap(.logout)
        try await waitUntil { page.context.alertInfo?.id == .witlyUnsentMessages }
        page.report(.uploading(uploadedKeyCount: 20, totalKeyCount: 100))
        try await waitUntil { page.mode == .backupOngoing(progress: 0.2) }
        #expect(page.context.alertInfo == nil)
        #expect(page.logOuts == 0)
    }
    
    @Test("A tap on \"Log out anyway\" that still looks for unsent messages doesn't count once the backup moves")
    func tapThatStillLooks() async throws {
        let page = try await slowPage()
        let (look, lookIsOver) = AsyncStream<Void>.makeStream()
        let looks = page.client.witlyUnsentMessageCountCallsCount
        page.client.witlyUnsentMessageCountClosure = {
            for await _ in look { }
            return 0
        }
        page.tap(.logout)
        try await waitUntil { page.client.witlyUnsentMessageCountCallsCount == looks + 1 }
        page.report(.uploading(uploadedKeyCount: 20, totalKeyCount: 100))
        try await waitUntil { page.mode == .backupOngoing(progress: 0.2) }
        lookIsOver.finish()
        try await page.keeps { $0.logOuts == 0 }
    }
    
    @Test("Before it logs out after that page it looks for unsent messages once more")
    func unsentMessagesAfterIt() async throws {
        let page = try await slowPage()
        page.client.witlyUnsentMessageCountReturnValue = 1
        page.finish(.success(()))
        try await waitUntil { page.context.alertInfo?.id == .witlyUnsentMessages }
        #expect(page.mode == .saveRecoveryKey, "Behind it is the first question, and no bar that is full.")
        #expect(page.logOuts == 0)
        
        page.answerAlert(.logOut)
        try await waitUntil { page.waits == 2 }
        page.finish(.success(()))
        try await waitUntil { page.logOuts == 1 }
    }
    
    @Test("After Cancel under the question about unsent messages nothing logs out by itself: once the backup is finished the page asks",
          arguments: [true, false])
    func cancelWhileItWaits(isSlow: Bool) async throws {
        let page = isSlow ? try await slowPage() : Page()
        if !isSlow {
            page.tap(.logout)
            await page.clock.waitForScheduledSleep()
        }
        page.client.witlyUnsentMessageCountReturnValue = 2
        page.tap(.logout)
        try await waitUntil { page.context.alertInfo?.id == .witlyUnsentMessages }
        page.answerAlert(.cancel)
        page.finish(.success(()))
        try await waitUntil { page.mode == .saveRecoveryKey }
        try await page.keeps { $0.logOuts == 0 && $0.mode == .saveRecoveryKey && $0.context.alertInfo == nil }
        
        // The next tap is a new one.
        page.client.witlyUnsentMessageCountReturnValue = 0
        page.tap(.logout)
        try await waitUntil { page.waits == 2 }
        page.finish(.success(()))
        try await waitUntil { page.logOuts == 1 }
    }
    
    @Test("While the question about unsent messages is open nothing logs out behind it, also when the backup is finished")
    func finishedUnderTheQuestion() async throws {
        let page = Page()
        page.tap(.logout)
        await page.clock.waitForScheduledSleep()
        page.client.witlyUnsentMessageCountReturnValue = 2
        page.tap(.logout)
        try await waitUntil { page.context.alertInfo?.id == .witlyUnsentMessages }
        page.finish(.success(()))
        try await waitUntil { page.mode == .saveRecoveryKey }
        try await waitUntil { page.context.alertInfo?.id == .witlyUnsentMessages }
        try await page.keeps { $0.logOuts == 0 }
    }
    
    @Test("Cancel that is tapped while the page counts the unsent messages again counts too")
    func cancelWhileItCounts() async throws {
        let page = Page()
        page.tap(.logout)
        await page.clock.waitForScheduledSleep()
        page.client.witlyUnsentMessageCountReturnValue = 2
        page.tap(.logout)
        try await waitUntil { page.context.alertInfo?.id == .witlyUnsentMessages }
        
        // The last message is sent meanwhile.
        let (counted, hasCounted) = AsyncStream<Void>.makeStream()
        var isCounting = false
        page.client.witlyUnsentMessageCountClosure = {
            isCounting = true
            for await _ in counted { }
            return 0
        }
        page.finish(.success(()))
        try await waitUntil { isCounting }
        page.answerAlert(.cancel)
        hasCounted.finish()
        try await waitUntil { page.mode == .saveRecoveryKey }
        try await page.keeps { $0.logOuts == 0 && $0.context.alertInfo == nil }
    }
    
    @Test("After two failures the page says it too, with the error once, and it is tried again every five seconds")
    func failures() async throws {
        let page = Page()
        page.tap(.logout)
        await page.clock.waitForScheduledSleep()
        try await page.fail(2)
        try await waitUntil { page.mode == .witlySlowBackup }
        #expect(page.context.alertInfo?.id == .backupUploadFailed)
        page.context.alertInfo = nil
        
        #expect(await page.clock.waitForScheduledSleep() == .seconds(5))
        #expect(page.waits == 2)
        page.clock.advance(by: .seconds(5))
        try await page.fail(1)
        #expect(await page.clock.waitForScheduledSleep() == .seconds(5))
        #expect(page.context.alertInfo == nil, "It has said so.")
        #expect(page.mode == .witlySlowBackup)
        #expect(page.logOuts == 0)
        
        page.clock.advance(by: .seconds(5))
        try await waitUntil { page.waits == 4 }
        page.finish(.success(()))
        try await waitUntil { page.logOuts == 1 }
    }
    
    @Test("When the backup disappears while the page waits it says so, and offers a new code where one starts a backup", arguments: [true, false], [true, false])
    func backupIsGone(isSlowBefore: Bool, newCodeStartsBackup: Bool) async throws {
        let page = isSlowBefore ? try await slowPage() : Page()
        page.newCodeStartsBackup = newCodeStartsBackup
        if !isSlowBefore {
            page.tap(.logout)
            await page.clock.waitForScheduledSleep()
        }
        page.backup.send(.unknown)
        try await page.fail(2)
        try await checkItSaysThatThereIsNone(page, offersNewCode: newCodeStartsBackup)
        #expect(!page.clock.hasPendingSleep)
    }
    
    @Test("When the server has no backup the page says so, though the phone has nothing left to back up, and nothing logs out", arguments: [true, false])
    func goneFromTheServer(newCodeStartsBackup: Bool) async throws {
        let page = Page()
        (page.isOnServer, page.newCodeStartsBackup) = (false, newCodeStartsBackup)
        page.tap(.logout)
        try await waitUntil { page.waits == 1 }
        page.finish(.success(()))
        try await checkItSaysThatThereIsNone(page, offersNewCode: newCodeStartsBackup)
    }
    
    @Test("When the server doesn't say whether it has the backup the page asks once more, and only \"Log out anyway\" there logs out")
    func serverDoesNotSay() async throws {
        let page = Page()
        page.isOnServer = nil
        page.tap(.logout)
        try await waitUntil { page.waits == 1 }
        page.finish(.success(()))
        try await waitUntil { page.context.alertInfo?.id == .witlyNoBackup }
        #expect(page.context.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutConfirmTitle)
        #expect(page.context.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage)
        #expect(page.mode == .saveRecoveryKey)
        try await page.keeps { $0.logOuts == 0 }
        page.answerAlert(.logOut)
        try await waitUntil { page.logOuts == 1 }
    }
    
    @Test("When the check of the code has shown that the backup is gone, the page behind says so", arguments: [true, false])
    func goneDuringTheCheck(newCodeStartsBackup: Bool) async throws {
        let page = Page()
        page.newCodeStartsBackup = newCodeStartsBackup
        page.tap(.checkRecoveryKey)
        page.backup.send(.unknown)
        try page.closeCodePage()
        try await checkItSaysThatThereIsNone(page, offersNewCode: newCodeStartsBackup)
    }
    
    /// "Log out" looks for them before, but the way through the code doesn't.
    @Test("The question about a missing backup also names messages that were never sent", arguments: [true, false])
    func unsentMessagesAfterTheCheck(hasUnsent: Bool) async throws {
        let page = Page()
        page.newCodeStartsBackup = false
        page.client.witlyUnsentMessageCountReturnValue = hasUnsent ? 1 : 0
        page.tap(.checkRecoveryKey)
        page.backup.send(.unknown)
        try page.closeCodePage()
        try await waitUntil { page.context.alertInfo?.id == .witlyNoBackup }
        let message = try #require(page.context.alertInfo?.message)
        #expect(message.hasPrefix(UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage))
        #expect(message.contains(UntranslatedL10n.screenWitlyLogoutUnsent(1)) == hasUnsent)
        #expect(page.logOuts == 0)
    }
    
    @Test("While no backup runs the page doesn't say that it carries on")
    func neverSlowWithoutABackup() async throws {
        let page = Page()
        page.tap(.logout)
        await page.clock.waitForScheduledSleep()
        page.backup.send(.unknown)
        page.clock.advance(by: .seconds(5))
        try await page.keeps { $0.mode.witlyIsWaiting }
    }
    
    @Test("When the connection goes the page says that instead, and asks again once it is back")
    func connectionGoes() async throws {
        let page = try await slowPage()
        page.reachability.send(.unreachable)
        try await waitUntil { page.mode == .offline }
        #expect(!page.clock.hasPendingSleep)
        page.reachability.send(.reachable)
        try await waitUntil { page.mode == .saveRecoveryKey }
        #expect(page.state.witlyQuestionReturns == 1)
        try await page.keeps { $0.logOuts == 0 }
    }
    
    // MARK: No backup runs on this phone
    
    @Test("The page says so, and \"Get a new code\" shows only while one can be made",
          arguments: [(SecureBackupRecoveryState.disabled, true), (.enabled, true), (.incomplete, false), (.unknown, false), (.settingUp, false)])
    func noBackup(recoveryState: SecureBackupRecoveryState, offersNewCode: Bool) async throws {
        let page = Page(.witlyNoBackup, recovery: recoveryState)
        let losesAccount = recoveryState == .disabled
        let title = losesAccount ? UntranslatedL10n.screenWitlyLogoutLostAccountTitle : UntranslatedL10n.screenWitlyLogoutNoBackupTitle
        #expect(page.state.title == title)
        let words = if losesAccount {
            UntranslatedL10n.screenWitlyLogoutLostAccountMessage
        } else {
            offersNewCode ? UntranslatedL10n.screenWitlyLogoutNoBackupMessage : UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage
        }
        #expect(page.state.subtitle == words, "It only speaks of a new code where there is the button.")
        #expect(page.state.witlyOffersNewCode == offersNewCode)
        #expect(!page.state.witlyOffersCodeCheck)
        
        page.reachability.send(.unreachable)
        let offlineWords = losesAccount ? UntranslatedL10n.screenWitlyLogoutLostAccountOfflineMessage : UntranslatedL10n.screenWitlyLogoutNoBackupOfflineMessage
        try await waitUntil { page.state.subtitle == offlineWords }
        #expect(page.state.title == title)
        #expect(!page.state.witlyOffersNewCode)
        #expect(page.state.witlyQuestionReturns == 1, "The buttons move, so they rest.")
        #expect(page.mode == .witlyNoBackup)
        page.reachability.send(.reachable)
        try await waitUntil { page.state.subtitle == words }
        #expect(page.state.witlyOffersNewCode == offersNewCode)
        #expect(page.state.witlyQuestionReturns == 2)
        #expect(page.state.title == title)
        try await page.keeps { $0.mode == .witlyNoBackup && $0.logOuts == 0 }
    }
    
    @Test("While the backup runs the page of the only device without a code says that the account is lost, and offers a code while it is connected")
    func noCodeWithABackup() async throws {
        let page = Page(.noRecovery, recovery: .disabled)
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutLostAccountTitle)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutLostAccountCodeMessage)
        #expect(page.state.witlyOffersNewCode && page.state.witlyLosesAccount)
        
        page.reachability.send(.unreachable)
        try await waitUntil { page.state.subtitle == UntranslatedL10n.screenWitlyLogoutLostAccountOfflineMessage }
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutLostAccountTitle)
        #expect(!page.state.witlyOffersNewCode)
        #expect(page.state.witlyQuestionReturns == 1, "The buttons move, so they rest.")
        page.reachability.send(.reachable)
        try await waitUntil { page.state.subtitle == UntranslatedL10n.screenWitlyLogoutLostAccountCodeMessage }
        #expect(page.state.witlyOffersNewCode)
        #expect(page.state.witlyQuestionReturns == 2)
        #expect(page.mode == .noRecovery && page.logOuts == 0)
        
        page.tap(.logout)
        try await waitUntil { page.logOuts == 1 }
        #expect(page.waits == 0)
    }
    
    @Test("Where there may be another device that page keeps its words, also without a connection", arguments: [true, false])
    func noCodeButMaybeAnotherDevice(isOffline: Bool) {
        let page = Page(.noRecovery, recovery: .disabled, isOffline: isOffline, hasOtherDevice: true)
        #expect(page.state.title == L10n.screenSignoutRecoveryDisabledTitle)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogOutNoCode)
        #expect(!page.state.witlyLosesAccount)
    }
    
    /// Opened without a connection, with what the last sync left on the phone. The SDK can take a while to say it too.
    @Test("What the phone knows counts while the SDK can't say, and a code is only offered once that says it too",
          arguments: [SecureBackupLogoutConfirmationScreenViewMode.noRecovery, .witlyNoBackup])
    func noCodeOnThePhone(mode: SecureBackupLogoutConfirmationScreenViewMode) async throws {
        let page = Page(mode, recovery: .unknown, isOffline: true, hasNoCodeOnPhone: true)
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutLostAccountTitle)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutLostAccountOfflineMessage)
        
        page.reachability.send(.reachable)
        let careful = mode == .noRecovery ? UntranslatedL10n.screenWitlyLogOutNoCode : UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage
        try await waitUntil { page.state.subtitle == careful }
        #expect(!page.state.witlyOffersNewCode)
        #expect(page.mode == mode)
        
        page.recovery.send(.disabled)
        let words = mode == .noRecovery ? UntranslatedL10n.screenWitlyLogoutLostAccountCodeMessage : UntranslatedL10n.screenWitlyLogoutLostAccountMessage
        try await waitUntil { page.state.subtitle == words }
        #expect(page.state.witlyOffersNewCode)
        #expect(page.logOuts == 0)
    }
    
    @Test("When it turns out that there is a code after all the page asks as it does with one")
    func codeAfterAll() async throws {
        let page = Page(.noRecovery, recovery: .unknown, isOffline: true, hasNoCodeOnPhone: true)
        page.reachability.send(.reachable)
        page.recovery.send(.enabled)
        try await waitUntil { page.mode == .saveRecoveryKey }
        #expect(!page.state.witlyLosesAccount)
        try await page.keeps { $0.logOuts == 0 }
    }
    
    @Test("When it turns out without a connection that there is no code, \"Your backup isn’t finished\" says that the account is lost")
    func offlineAndNoCode() async throws {
        let page = Page(recovery: .unknown, isOffline: true)
        page.tap(.logout)
        try await waitUntil { page.mode == .offline }
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutOfflineMessage)
        page.recovery.send(.disabled)
        try await waitUntil { page.state.subtitle == UntranslatedL10n.screenWitlyLogoutLostAccountOfflineMessage }
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutLostAccountTitle)
        #expect(page.mode == .offline)
        page.reachability.send(.reachable)
        try await waitUntil { page.state.subtitle == UntranslatedL10n.screenWitlyLogoutLostAccountCodeMessage }
        #expect(page.logOuts == 0)
    }
    
    @Test("Opened without a connection the page asks the server once it is back, and offers a new code only where one starts a backup", arguments: [true, false])
    func asksOnceConnected(startsBackup: Bool) async throws {
        let page = Page(.witlyNoBackup, recovery: .disabled, isOffline: true)
        page.newCodeStartsBackup = startsBackup
        page.reachability.send(.reachable)
        let words = startsBackup ? UntranslatedL10n.screenWitlyLogoutLostAccountMessage : UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage
        try await waitUntil { page.state.subtitle == words }
        #expect(page.state.witlyOffersNewCode == startsBackup)
        #expect(page.state.witlyQuestionReturns == 1, "It changes once, and not before the answer.")
    }
    
    @Test("Where there may be another device the page doesn't say that the account is lost")
    func mayHaveOtherDevice() {
        let page = Page(.witlyNoBackup, recovery: .disabled, hasOtherDevice: true)
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutNoBackupTitle)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutNoBackupMessage)
        #expect(page.state.witlyOffersNewCode)
    }
    
    @Test("When it turns out that there is no recovery code the page says that the account is lost, and its buttons rest")
    func codeIsGone() async throws {
        let page = Page(.witlyNoBackup, recovery: .enabled)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutNoBackupMessage)
        page.recovery.send(.disabled)
        try await waitUntil { page.state.subtitle == UntranslatedL10n.screenWitlyLogoutLostAccountMessage }
        #expect(page.state.witlyQuestionReturns == 1)
    }
    
    @Test("Opened without a connection the page says so from the start, and \"Log out anyway\" logs out")
    func noBackupOffline() async throws {
        let page = Page(.witlyNoBackup, recovery: .disabled, isOffline: true)
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutLostAccountTitle)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutLostAccountOfflineMessage)
        #expect(!page.state.witlyOffersNewCode)
        page.tap(.logout)
        try await waitUntil { page.logOuts == 1 }
    }
    
    /// The SDK does that once it notices that the backup is gone. The phone has every other key, so a new code still works.
    @Test("When the recovery turns incomplete \"Get a new code\" stays")
    func recoveryTurnsIncomplete() async throws {
        let page = Page(.witlyNoBackup, recovery: .enabled)
        page.recovery.send(.incomplete)
        try await page.keeps { $0.state.witlyOffersNewCode && $0.state.subtitle == UntranslatedL10n.screenWitlyLogoutNoBackupMessage }
    }
    
    @Test("Opened after the SDK has noticed that the backup is lost the page offers a new code too")
    func openedWithAnIncompleteRecovery() {
        let page = Page(.witlyNoBackup, recovery: .incomplete, isBackupLost: true)
        #expect(page.state.witlyOffersNewCode)
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutNoBackupTitle)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutNoBackupMessage)
    }
    
    @Test("A new code that the connection ended comes back with the connection")
    func newCodeWithoutAConnection() async throws {
        let page = Page(.witlyNoBackup, recovery: .enabled)
        page.tap(.generateRecoveryKey)
        #expect(page.context.alertInfo?.id == .witlyNewCode)
        page.answerAlert(.newCode)
        page.reachability.send(.unreachable)
        try await waitUntil { !page.state.witlyOffersNewCode }
        page.newCodeStartsBackup = false // As without an answer of the server.
        try page.closeCodePage()
        try await page.keeps { !$0.state.witlyOffersNewCode }
        page.newCodeStartsBackup = true
        page.reachability.send(.reachable)
        try await waitUntil { page.state.witlyOffersNewCode }
    }
    
    @Test("After a new code that failed the page offers another only where that one would start a backup", arguments: [true, false])
    func newCodeFailed(startsBackup: Bool) async throws {
        let page = Page(.witlyNoBackup, recovery: .disabled)
        page.tap(.generateRecoveryKey)
        page.newCodeStartsBackup = startsBackup
        try page.closeCodePage()
        if startsBackup {
            try await page.keeps(\.state.witlyOffersNewCode)
        } else {
            try await waitUntil { !page.state.witlyOffersNewCode }
            #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage)
        }
        #expect(page.mode == .witlyNoBackup)
        #expect(page.logOuts == 0)
    }
    
    @Test("\"Log out anyway\" there logs out, as there is no backup to wait for")
    func logOutAnywayWithoutABackup() async throws {
        let page = Page(.witlyNoBackup, recovery: .disabled)
        page.tap(.logout)
        try await waitUntil { page.logOuts == 1 }
        #expect(page.waits == 0)
    }
    
    @Test("A new code leads to the progress of the new backup, and the page asks once that is finished. It never logs out by itself.")
    func newCode() async throws {
        let page = Page(.witlyNoBackup, recovery: .disabled)
        try await page.saveNewCode()
        #expect(page.state.witlyWaitsForNewBackup, "There is no \"Log out\" yet.")
        #expect(page.mode.witlyIsWaiting)
        page.report(.uploading(uploadedKeyCount: 50, totalKeyCount: 100))
        try await waitUntil { page.mode == .backupOngoing(progress: 0.5) }
        
        let returns = page.state.witlyQuestionReturns
        page.finish(.success(()))
        try await waitUntil { page.mode == .saveRecoveryKey }
        #expect(!page.state.witlyWaitsForNewBackup)
        #expect(page.state.witlyQuestionReturns == returns + 1)
        try await page.keeps { $0.logOuts == 0 && $0.mode == .saveRecoveryKey }
        
        // That tap waits for the backup as any other does.
        page.tap(.logout)
        try await waitUntil { page.waits == 2 }
        #expect(page.logOuts == 0)
        page.finish(.success(()))
        try await waitUntil { page.logOuts == 1 }
    }
    
    @Test("A new backup that is slow says so too, and even after that the page only asks")
    func newBackupIsSlow() async throws {
        let page = Page(.witlyNoBackup, recovery: .disabled)
        try await page.saveNewCode()
        try await waitUntilSleeping(.seconds(5), page.clock)
        page.clock.advance(by: .seconds(5))
        try await waitUntil { page.mode == .witlySlowBackup }
        page.finish(.success(()))
        try await waitUntil { page.mode == .saveRecoveryKey }
        try await page.keeps { $0.logOuts == 0 }
    }
    
    @Test("When the connection was gone meanwhile the page goes on waiting for the new backup, and then asks")
    func newBackupWithoutAConnection() async throws {
        let page = Page(.witlyNoBackup, recovery: .disabled)
        try await page.saveNewCode()
        page.reachability.send(.unreachable)
        try await waitUntil { page.mode == .offline }
        page.reachability.send(.reachable)
        try await waitUntil { page.mode.witlyIsWaiting && page.waits == 2 }
        #expect(page.state.witlyWaitsForNewBackup)
        page.finish(.success(()))
        try await waitUntil { page.mode == .saveRecoveryKey }
        try await page.keeps { $0.logOuts == 0 }
    }
    
    @Test("When the new backup is gone at once the page says again that there is none", arguments: [true, false])
    func newBackupIsGone(newCodeStartsBackup: Bool) async throws {
        let page = Page(.witlyNoBackup, recovery: .disabled)
        page.newCodeStartsBackup = newCodeStartsBackup
        try await page.saveNewCode()
        page.backup.send(.unknown)
        try await page.fail(2)
        try await checkItSaysThatThereIsNone(page, offersNewCode: newCodeStartsBackup)
        #expect(!page.state.witlyWaitsForNewBackup)
    }
    
    @Test("When a backup starts without a new code the page asks as it does with one", arguments: [SecureBackupRecoveryState.enabled, .disabled])
    func backupStarts(recoveryState: SecureBackupRecoveryState) async throws {
        let page = Page(.witlyNoBackup, recovery: recoveryState)
        page.backup.send(.enabled)
        try await waitUntil { page.mode == (recoveryState == .enabled ? .saveRecoveryKey : .noRecovery) }
        #expect(page.state.witlyQuestionReturns == 1)
        try await page.keeps { $0.logOuts == 0 }
    }
    
    // MARK: - Helpers
    
    /// The page while the backup is slow.
    private func slowPage() async throws -> Page {
        let page = Page()
        page.tap(.logout)
        await page.clock.waitForScheduledSleep()
        page.clock.advance(by: .seconds(5))
        try await waitUntil { page.mode == .witlySlowBackup }
        return page
    }
    
    /// On the page with "Get a new code", or in a question over the first page. Nothing logs out before "Log out anyway".
    private func checkItSaysThatThereIsNone(_ page: Page, offersNewCode: Bool) async throws {
        if offersNewCode {
            try await waitUntil { page.mode == .witlyNoBackup }
            #expect(page.state.witlyOffersNewCode)
            #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutNoBackupMessage)
            #expect(page.context.alertInfo == nil)
        } else {
            try await waitUntil { page.context.alertInfo?.id == .witlyNoBackup }
            #expect(page.context.alertInfo?.title == UntranslatedL10n.screenWitlyLogoutNoBackupTitle)
            #expect(page.context.alertInfo?.message == UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage)
            #expect(page.context.alertInfo?.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
            #expect(page.mode == .saveRecoveryKey)
        }
        try await page.keeps { $0.logOuts == 0 }
        offersNewCode ? page.tap(.logout) : page.answerAlert(.logOut)
        try await waitUntil { page.logOuts == 1 }
    }
    
    private func waitUntilSleeping(_ duration: Duration, _ clock: ManualClock) async throws {
        try await waitUntil { clock.hasPendingSleep }
        #expect(await clock.waitForScheduledSleep() == duration)
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

/// The page of the only device, with a backup that does what the test says.
private final class Page {
    let clock = ManualClock()
    let client = ClientProxyMock(.init(userID: "@user:one.example.com", deviceID: "instwarnings"))
    let reachability: CurrentValueSubject<HomeserverReachability, Never>
    let backup: CurrentValueSubject<SecureBackupKeyBackupState, Never>
    let recovery: CurrentValueSubject<SecureBackupRecoveryState, Never>
    let viewModel: SecureBackupLogoutConfirmationScreenViewModel
    private(set) var logOuts = 0
    /// How often the page has waited for the backup.
    private(set) var waits = 0
    /// What the server says about the backup. Nil when it doesn't.
    var isOnServer: Bool? = true
    var newCodeStartsBackup = true
    
    private let controller = SecureBackupControllerMock()
    private var uploadState: CurrentValueSubject<SecureBackupSteadyState, Never>?
    private var result: AsyncStream<Result<Void, SecureBackupControllerError>>.Continuation?
    private var savedCode: AsyncStream<Void>.Continuation?
    private var cancellable: AnyCancellable?
    
    var context: SecureBackupLogoutConfirmationScreenViewModel.Context {
        viewModel.context
    }
    
    var state: SecureBackupLogoutConfirmationScreenViewState {
        context.viewState
    }
    
    var mode: SecureBackupLogoutConfirmationScreenViewMode {
        state.mode
    }
    
    init(_ mode: SecureBackupLogoutConfirmationScreenViewMode = .saveRecoveryKey, recovery recoveryState: SecureBackupRecoveryState = .enabled, isOffline: Bool = false,
         hasOtherDevice: Bool = false, isBackupLost: Bool? = nil, hasNoCodeOnPhone: Bool = false) {
        reachability = .init(isOffline ? .unreachable : .reachable)
        backup = .init(mode == .witlyNoBackup ? .unknown : .enabled)
        recovery = .init(recoveryState)
        controller.keyBackupState = backup.asCurrentValuePublisher()
        controller.recoveryState = recovery.asCurrentValuePublisher()
        controller.witlyIsBackupLost = isBackupLost
        client.secureBackupController = controller
        client.homeserverReachabilityPublisher = reachability.asCurrentValuePublisher()
        viewModel = .init(userSession: UserSessionMock(.init(clientProxy: client)), mode: mode, witlyHasOtherDevice: hasOtherDevice,
                          witlyFollowsRecovery: true, witlyHasNoCodeOnPhone: hasNoCodeOnPhone, witlyClock: clock)
        
        controller.waitForKeyBackupUploadUploadStateSubjectClosure = { [weak self] uploadState in
            let (results, result) = AsyncStream<Result<Void, SecureBackupControllerError>>.makeStream()
            self?.uploadState = uploadState
            self?.result = result
            self?.waits += 1
            for await result in results {
                return result
            }
            return .failure(.failedUploadingForBackup)
        }
        // As `SecureBackupController` does.
        controller.witlyIsBackupOnServerClosure = { [weak self] in
            if self?.isOnServer == false {
                self?.backup.send(.unknown)
            }
            return self?.isOnServer
        }
        controller.witlyNewCodeStartsBackupAsksServerClosure = { [weak self] _ in self?.newCodeStartsBackup }
        cancellable = viewModel.actions.sink { [weak self] action in
            switch action {
            case .logout: self?.logOuts += 1
            case .generateRecoveryKey(let continuation), .witlyStartBackup(let continuation), .checkRecoveryKey(let continuation): self?.savedCode = continuation
            case .cancel, .witlyShowCode: break
            }
        }
    }
    
    func tap(_ action: SecureBackupLogoutConfirmationScreenViewAction) {
        context.send(viewAction: action)
    }
    
    enum Answer {
        case logOut, newCode, cancel
    }
    
    /// As SwiftUI does it: the question goes, and its action runs.
    func answerAlert(_ answer: Answer) {
        let alert = context.alertInfo
        context.alertInfo = nil
        switch answer {
        case .logOut, .newCode: alert?.primaryButton.action?()
        case .cancel: alert?.secondaryButton?.action?()
        }
    }
    
    /// Without a new code, or after the check of one.
    func closeCodePage() throws {
        try #require(savedCode).finish()
    }
    
    func report(_ state: SecureBackupSteadyState) {
        uploadState?.send(state)
    }
    
    func finish(_ result: Result<Void, SecureBackupControllerError>) {
        self.result?.yield(result)
        self.result = nil
    }
    
    /// Lets this many tries fail, one after the other.
    func fail(_ count: Int) async throws {
        for _ in 0..<count {
            for _ in 0..<300 where result == nil {
                try await Task.sleep(for: .milliseconds(10))
            }
            try #require(result != nil)
            finish(.failure(.failedUploadingForBackup))
        }
    }
    
    /// As `SecureBackupController` and the page of the code do it.
    func saveNewCode() async throws {
        tap(.generateRecoveryKey)
        if context.alertInfo != nil {
            answerAlert(.newCode)
        }
        let savedCode = try #require(savedCode)
        backup.send(.enabled)
        recovery.send(.enabled)
        savedCode.yield()
        for _ in 0..<300 where waits == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(waits == 1)
    }
    
    /// Whether it stays like that for a while.
    func keeps(_ condition: (Page) -> Bool) async throws {
        for _ in 0..<50 where condition(self) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition(self))
    }
}

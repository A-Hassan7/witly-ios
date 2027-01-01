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
        #expect(page.mode == .backupOngoing(progress: 1))
        #expect(page.logOuts == 0)
        
        page.context.alertInfo?.primaryButton.action?()
        try await waitUntil { page.logOuts == 1 }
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
    
    /// It can't be made again there, so the page must not say that it carries on. QA still tries what helps.
    @Test("A backup that is gone is as before: the error, and the next tap logs out", arguments: [true, false])
    func backupIsGone(isSlowBefore: Bool) async throws {
        let page = isSlowBefore ? try await slowPage() : Page()
        if !isSlowBefore {
            page.tap(.logout)
            await page.clock.waitForScheduledSleep()
        }
        page.backup.send(.unknown)
        try await page.fail(2)
        try await waitUntil { page.context.alertInfo?.id == .backupUploadFailed }
        #expect(page.mode.witlyIsWaiting)
        #expect(!page.clock.hasPendingSleep)
        #expect(page.logOuts == 0)
        
        page.tap(.logout)
        try await waitUntil { page.logOuts == 1 }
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
        #expect(page.state.title == UntranslatedL10n.screenWitlyLogoutNoBackupTitle)
        #expect(page.state.subtitle == UntranslatedL10n.screenWitlyLogoutNoBackupMessage)
        #expect(page.state.witlyOffersNewCode == offersNewCode)
        #expect(!page.state.witlyOffersCodeCheck)
        
        page.reachability.send(.unreachable)
        try await waitUntil { !page.state.witlyOffersNewCode }
        #expect(page.mode == .witlyNoBackup)
        page.reachability.send(.reachable)
        try await waitUntil { page.state.witlyOffersNewCode == offersNewCode }
        #expect(page.mode == .witlyNoBackup)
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
    
    @Test("When the new backup is gone at once the page asks, with the error")
    func newBackupIsGone() async throws {
        let page = Page(.witlyNoBackup, recovery: .disabled)
        try await page.saveNewCode()
        page.backup.send(.unknown)
        try await page.fail(2)
        try await waitUntil { page.context.alertInfo?.id == .backupUploadFailed }
        #expect(page.mode == .saveRecoveryKey)
        #expect(!page.state.witlyWaitsForNewBackup)
        try await page.keeps { $0.logOuts == 0 }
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
    let reachability = CurrentValueSubject<HomeserverReachability, Never>(.reachable)
    let backup: CurrentValueSubject<SecureBackupKeyBackupState, Never>
    let viewModel: SecureBackupLogoutConfirmationScreenViewModel
    private(set) var logOuts = 0
    /// How often the page has waited for the backup.
    private(set) var waits = 0
    
    private let recovery: CurrentValueSubject<SecureBackupRecoveryState, Never>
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
    
    init(_ mode: SecureBackupLogoutConfirmationScreenViewMode = .saveRecoveryKey, recovery recoveryState: SecureBackupRecoveryState = .enabled) {
        backup = .init(mode == .witlyNoBackup ? .unknown : .enabled)
        recovery = .init(recoveryState)
        controller.keyBackupState = backup.asCurrentValuePublisher()
        controller.recoveryState = recovery.asCurrentValuePublisher()
        client.secureBackupController = controller
        client.homeserverReachabilityPublisher = reachability.asCurrentValuePublisher()
        viewModel = .init(userSession: UserSessionMock(.init(clientProxy: client)), mode: mode, witlyFollowsRecovery: true, witlyClock: clock)
        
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
        cancellable = viewModel.actions.sink { [weak self] action in
            switch action {
            case .logout: self?.logOuts += 1
            case .generateRecoveryKey(let continuation): self?.savedCode = continuation
            case .cancel, .checkRecoveryKey: break
            }
        }
    }
    
    func tap(_ action: SecureBackupLogoutConfirmationScreenViewAction) {
        context.send(viewAction: action)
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

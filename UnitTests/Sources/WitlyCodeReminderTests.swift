//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import Foundation
import LocalAuthentication
import Testing
import UIKit

/// When Witly says that there is a recovery code to keep, and when it stops. An invented account and homeserver.
@MainActor
final class WitlyCodeReminderTests {
    /// What the account has on the homeserver, for each of its phones.
    private final class Account {
        var key: String? = "FIRST"
        var note: String?
        var isOffline = false
        var refusesNotes = false
        var isCodeInUse = true
        private(set) var written = [String]()
        
        func source(hasWorkingCode: Bool = true) -> WitlyCodeReminder.Source {
            .init(isCodeInUse: { self.isCodeInUse }, hasWorkingCode: { hasWorkingCode }, read: { type in
                guard !self.isOffline else { return .unclear }
                let content = type == WitlyCodeReminder.eventType ? self.note : self.key.map { #"{"key": "\#($0)"}"# }
                return content.map { .content(Data($0.utf8)) } ?? .missing
            }, write: { _, content in
                guard !self.isOffline, !self.refusesNotes else { return false }
                self.note = content
                self.written.append(content)
                return true
            })
        }
    }
    
    private let account = Account()
    private let userID = "@sam:\(UUID().uuidString)"
    private let suite = "tests.\(UUID().uuidString)"
    private let chats = CurrentValueSubject<Bool, Never>(true)
    private var now = Date(timeIntervalSince1970: 1_800_000_000)
    
    private var defaults: UserDefaults {
        UserDefaults(suiteName: suite) ?? .standard
    }
    
    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }
    
    private func open(hasWorkingCode: Bool = true, defaults: UserDefaults? = nil) async -> WitlyCodeReminder {
        let reminder = WitlyCodeReminder(source: account.source(hasWorkingCode: hasWorkingCode), hasChats: chats.eraseToAnyPublisher(),
                                         userID: userID, defaults: defaults ?? self.defaults, now: { self.now }, calendar: .init(identifier: .gregorian))
        await reminder.refresh()
        return reminder
    }
    
    private func nextDay() {
        now += 86400
    }
    
    // MARK: - When
    
    @Test
    func theFirstDayIsFree() async {
        let first = await open()
        #expect(first.status.value == .init(isKept: false))
        #expect(!first.status.value.showsCard)
        
        nextDay()
        // The app is still open from yesterday.
        await first.refresh()
        #expect(!first.status.value.showsRow)
        first.opened()
        await first.refresh()
        #expect(first.status.value.showsCard)
        #expect(first.status.value.showsRow)
        
        // Also after a new start.
        let second = await open()
        #expect(second.status.value.showsCard)
    }
    
    @Test
    func itWaitsForTheChatsOfAnApp() async {
        chats.send(false)
        _ = await open()
        nextDay()
        let reminder = await open()
        #expect(!reminder.status.value.showsRow)
        chats.send(true)
        await reminder.refresh()
        #expect(reminder.status.value.showsCard)
        // An app that is removed later changes nothing.
        chats.send(false)
        await reminder.refresh()
        #expect(reminder.status.value.showsCard)
    }
    
    @Test
    func nothingAsksForACodeThatThisPhoneCanNotShow() async {
        _ = await open(hasWorkingCode: false)
        nextDay()
        #expect(await !open(hasWorkingCode: false).status.value.showsRow)
        #expect(await open().status.value.showsRow)
    }
    
    @Test
    func nothingAsksWhileTheBackupIsSwitchedOff() async {
        _ = await open()
        nextDay()
        let reminder = await open()
        #expect(reminder.status.value.showsCard)
        account.isCodeInUse = false
        await reminder.refresh()
        #expect(reminder.status.value == .init())
        account.isCodeInUse = true
        account.key = nil
        await reminder.refresh()
        #expect(reminder.status.value == .init())
    }
    
    // MARK: - What ends it
    
    @Test
    func aTapOnTheCardEndsItForGoodButNotTheRow() async {
        _ = await open()
        nextDay()
        await open().cardWasTapped()
        #expect(account.written == [#"{"card_key":"FIRST"}"#])
        nextDay()
        let later = await open().status.value
        #expect(!later.showsCard)
        #expect(later.showsRow)
        
        // On another phone of the account too.
        let otherPhone = UserDefaults(suiteName: suite + ".other")
        defer { UserDefaults().removePersistentDomain(forName: suite + ".other") }
        _ = await open(defaults: otherPhone)
        nextDay()
        let other = await open(defaults: otherPhone).status.value
        #expect(!other.showsCard)
        #expect(other.showsRow)
    }
    
    /// Nothing about the code is in it, only which key it was.
    @Test
    func keptCountsForTheAccount() async {
        _ = await open()
        nextDay()
        let reminder = await open()
        await reminder.codeWasKept()
        #expect(reminder.status.value.isKept == true)
        #expect(!reminder.status.value.showsRow)
        #expect(account.note.map { Data($0.utf8) }.flatMap { try? JSONDecoder().decode(WitlyCodeReminder.Note.self, from: $0) }
            == .init(keptKey: "FIRST", cardKey: "FIRST"))
        
        let otherPhone = UserDefaults(suiteName: suite + ".other")
        defer { UserDefaults().removePersistentDomain(forName: suite + ".other") }
        #expect(await open(defaults: otherPhone).status.value.isKept == true)
    }
    
    @Test
    func aCodeMadeOrEnteredByHandIsKept() async {
        _ = await open()
        nextDay()
        let reminder = await open()
        #expect(reminder.status.value.showsCard)
        account.key = "SECOND"
        await WitlyCodeReminder.codeWasKeptByHand(userID: userID, defaults: defaults)
        #expect(!reminder.status.value.showsRow)
        await reminder.refresh()
        #expect(reminder.status.value.isKept == true)
        #expect(account.note?.contains("SECOND") == true)
        
        // Somebody else's code says nothing about this one.
        let other = await open()
        await WitlyCodeReminder.codeWasKeptByHand(userID: "@other:example.com", defaults: defaults)
        #expect(other.status.value.isKept == true)
        WitlyCodeReminder.forget(userID: "@other:example.com", defaults: defaults)
    }
    
    @Test("After \"Later\" the row in You shows at once, and the card in Chats on another day")
    func putOff() async {
        let reminder = await open()
        account.key = "SECOND"
        WitlyCodeReminder.codeWasPutOff(userID: userID, defaults: defaults, now: now)
        await reminder.refresh()
        #expect(reminder.status.value.showsRow)
        #expect(!reminder.status.value.showsCard)
        #expect(!reminder.status.value.isUnseen, "They have seen it")
        #expect(await !open().status.value.showsCard, "Also after a new start on the same day")
        
        nextDay()
        #expect(await open().status.value.showsCard)
        await open().codeWasKept()
        #expect(await !open().status.value.showsRow)
    }
    
    /// Such as one that Witly made by itself again.
    @Test
    func aNewCodeStartsOver() async {
        _ = await open()
        await open().codeWasKept()
        account.key = "SECOND"
        let reminder = await open()
        #expect(reminder.status.value == .init(isKept: false))
        nextDay()
        #expect(await open().status.value.showsCard)
    }
    
    /// Its answer got lost. A code on paper may have stopped working, so this can't wait for another day, or for the chats of an app.
    @Test("A new code that nobody has seen is said at once, until somebody has kept it, and a tap on the card only ends the card", arguments: [true, false])
    func unseenCode(endsOldCode: Bool) async {
        chats.send(false)
        let reminder = await open()
        await reminder.codeWasKept()
        account.isCodeInUse = false
        account.key = "SECOND"
        WitlyCodeReminder.codeIsUnseen(userID: userID, endsOldCode: endsOldCode, defaults: defaults)
        #expect(!reminder.status.value.showsCard, "Not before the phone is done with it.")
        
        account.isCodeInUse = true
        await reminder.refresh()
        #expect(reminder.status.value == .init(isKept: false, isDue: true, endsOldCode: endsOldCode, isUnseen: true))
        #expect(reminder.status.value.showsCard)
        
        // Also after a new start.
        let second = await open()
        await second.cardWasTapped()
        #expect(!second.status.value.showsCard)
        #expect(second.status.value.showsRow && second.status.value.endsOldCode == endsOldCode)
        await second.codeWasKept()
        #expect(second.status.value == .init(isKept: true, isDue: true, isCardOver: true))
        #expect(await open().status.value.isKept == true)
    }
    
    /// What an earlier version has left knows nothing of `endsOldCode`.
    @Test
    func anEarlierMemoryIsStillRead() async throws {
        let old = Data(#"{"key":"FIRST","firstSeen":0,"isDue":true,"isKept":false,"isCardOver":true,"hasAnswer":true,"isSent":false}"#.utf8)
        #expect(try JSONDecoder().decode(WitlyCodeReminder.Memory.self, from: old).isDue)
        defaults.set(old, forKey: "witly.code_reminder.\(userID)")
        #expect(await open().status.value == .init(isKept: false, isDue: true, isCardOver: true))
    }
    
    // MARK: - Without a connection
    
    @Test
    func nothingIsClaimedBeforeTheHomeserverHasAnswered() async {
        account.isOffline = true
        let reminder = await open()
        #expect(reminder.status.value.isKept == nil)
        #expect(!reminder.status.value.showsRow)
    }
    
    @Test
    func whatCouldNotBeSentIsSentLater() async {
        _ = await open()
        nextDay()
        let reminder = await open()
        account.isOffline = true
        await reminder.codeWasKept()
        #expect(reminder.status.value.isKept == true)
        #expect(account.written.isEmpty)
        #expect(await open().status.value.isKept == true)
        
        account.isOffline = false
        account.refusesNotes = true
        _ = await open()
        #expect(account.written.isEmpty)
        account.refusesNotes = false
        _ = await open()
        #expect(account.written.count == 1)
        // And only once.
        _ = await open()
        #expect(account.written.count == 1)
    }
    
    @Test
    func aLogOutForgetsIt() async {
        _ = await open()
        nextDay()
        #expect(await open().status.value.showsCard)
        WitlyCodeReminder.forget(userID: userID, defaults: defaults)
        #expect(await !open().status.value.showsCard)
    }
    
    // MARK: - What is said
    
    @Test
    func thePageAsksToKeepTheCode() {
        func summary(_ state: SecureBackupRecoveryState = .enabled, saveState: WitlyRecoverySaveCheck.State = .settled,
                     savedCopy: WitlySavedRecoveryCode.Copy = .works, isKept: Bool?) -> WitlyRecoverySummary? {
            .init(state: state, saveState: saveState, savedCopy: savedCopy, keeping: .init(isKept: isKept))
        }
        #expect(summary(isKept: false)?.title == "Keep your code safe")
        #expect(summary(isKept: false)?.asksToKeep == true)
        #expect(summary(isKept: true)?.title == "Code saved")
        #expect(summary(isKept: true)?.asksToKeep == false)
        #expect(summary(isKept: nil)?.title == nil)
        // What is wrong with the code goes first.
        #expect(summary(savedCopy: .missing, isKept: false)?.title == "Code not on this phone")
        #expect(summary(saveState: .notConfirmed, isKept: false)?.title == "Code not confirmed")
        #expect(summary(.disabled, isKept: false)?.asksToKeep == false)
    }
    
    @Test("The page names a new code that nobody has seen, and shows none while nobody knows which one counts")
    func thePageAboutANewCode() throws {
        let unseen = try #require(WitlyRecoverySummary(state: .enabled, saveState: .settled, savedCopy: .works,
                                                       keeping: .init(isKept: false, isDue: true, endsOldCode: true)))
        #expect(unseen.asksToKeep && unseen.canShowCode)
        #expect(unseen.title == "Save your new code")
        #expect(unseen.message == "Your new recovery code is ready, and the old one no longer works. "
            + "Write the new one down or put it in a password manager, so it isn’t only on this phone.")
        
        for keeping in [WitlyCodeReminder.Status.kept, .init(), .init(isKept: false)] {
            for copy in [WitlySavedRecoveryCode.Copy.works, .missing, .unknown] {
                let unclear = try #require(WitlyRecoverySummary(state: .enabled, saveState: .settled, savedCopy: copy, keeping: keeping, unclearCode: .replacesOld))
                #expect(unclear.title == "We’re still checking your new code" && !unclear.canShowCode && !unclear.asksToKeep)
                #expect(unclear.hasCode, "A new one can still be asked for.")
            }
        }
    }
    
    @Test("A code that was asked for before a log-out shows once by itself, and a cancelled Face ID isn't a code that fails")
    func showsAtOnce() {
        let showing = WitlyCodeShowing(isAsked: true) { }
        #expect(showing.take())
        #expect(!showing.take() && !showing.isAsked, "Then the button is there as usual.")
        #expect(!WitlyCodeShowing(isAsked: false) { }.take())
        let waiting = WitlyCodeShowing(isAsked: true) { }
        waiting.pageCanNotCheck(false)
        #expect(waiting.isAsked)
        waiting.pageCanNotCheck(true)
        #expect(!waiting.take(), "Once the server answers the code waits for its button.")
        
        for code in [LAError.userCancel, .appCancel, .systemCancel] {
            #expect(WitlyRecoveryCodeRevealRow.isCancelled(LAError(code)))
        }
        #expect(!WitlyRecoveryCodeRevealRow.isCancelled(LAError(.authenticationFailed)))
        #expect(!WitlyRecoveryCodeRevealRow.isCancelled(CancellationError()))
    }
    
    /// The backup itself doesn't hear of "I've saved it", and goes on saying that nobody has seen the code.
    @Test
    func onceTheNewCodeIsSavedALogOutAsksTheUsualQuestion() async {
        let backup = SecureBackupControllerMock(.init())
        backup.witlyUnseenCode = .replacesOld
        let client = ClientProxyMock(.init(userID: userID, deviceID: "instcode"))
        client.secureBackupController = backup
        
        WitlyCodeReminder.codeIsUnseen(userID: userID, endsOldCode: true, defaults: defaults)
        let reminder = await open()
        #expect(WitlyLogoutCheck.newCode(client, reminder: reminder) == .unseen(.replacesOld))
        backup.witlyUnseenCode = nil
        #expect(WitlyLogoutCheck.newCode(client, reminder: reminder) == .unseen(.replacesOld), "As after a new start of the app.")
        backup.witlyUnseenCode = .replacesOld
        
        // Without a connection it counts at once too.
        account.isOffline = true
        await reminder.codeWasKept()
        #expect(WitlyLogoutCheck.newCode(client, reminder: reminder) == nil)
        
        // The next one is another code.
        WitlyCodeReminder.codeIsUnseen(userID: userID, endsOldCode: true, defaults: defaults)
        #expect(WitlyLogoutCheck.newCode(client, reminder: reminder) == .unseen(.replacesOld))
    }
    
    /// After a new start without a connection nobody can say whether the code is in use. "Forgot PIN?" still has to speak of it.
    @Test(arguments: [true, false])
    func aLogOutSpeaksOfTheUnseenCodeBeforeTheRecoveryIsKnown(endsOldCode: Bool) async {
        func client(_ recoveryState: SecureBackupRecoveryState) -> ClientProxyMock {
            let client = ClientProxyMock(.init(userID: userID, deviceID: "instcode", homeserverReachability: .unreachable))
            client.secureBackupController = SecureBackupControllerMock(.init(recoveryState: recoveryState, keyBackupState: .unknown))
            return client
        }
        WitlyCodeReminder.codeIsUnseen(userID: userID, endsOldCode: endsOldCode, defaults: defaults)
        account.isCodeInUse = false
        account.isOffline = true
        let reminder = await open()
        #expect(reminder.status.value == .init(), "The cards say nothing yet.")
        
        #expect(WitlyLogoutCheck.newCode(client(.unknown), reminder: reminder) == .unseen(endsOldCode ? .replacesOld : .first))
        #expect(WitlyLogoutCheck.newCode(client(.disabled), reminder: reminder) == nil, "Without a recovery the code opens nothing.")
        
        await reminder.codeWasKept()
        #expect(WitlyLogoutCheck.newCode(client(.unknown), reminder: reminder) == nil)
    }
    
    @Test
    func youAsksOnlyOnceItIsTime() async {
        func board(_ memory: WitlyCodeReminder.Memory, savedCopy: WitlySavedRecoveryCode.Copy = .works) async -> WitlyBoardModel {
            let parameters = WitlyMadeUp.boardParameters(savedCopy: savedCopy, clientProxy: WitlyMadeUp.accountProxy(status: nil))
            let reminder = WitlyCodeReminder(source: account.source(), hasChats: Just(false).eraseToAnyPublisher(), userID: userID, defaults: nil, memory: memory)
            await reminder.refresh()
            let model = WitlyBoardModel(userSession: parameters.userSession, appLockService: parameters.appLockService,
                                        notificationCenter: parameters.notificationCenter, platformsService: parameters.platformsService,
                                        credits: parameters.assistant.credits, devicesService: parameters.devicesService,
                                        recoverySaveCheck: .init(clientProxy: parameters.userSession.clientProxy, storage: parameters.recoveryStorage),
                                        codeReminder: reminder) { savedCopy }
            await model.refreshSavedCopy()
            for _ in 0..<100 where model.recoveryCodeText == nil {
                try? await Task.sleep(for: .milliseconds(10))
            }
            return model
        }
        let firstDay = await board(.init(key: "FIRST", firstSeen: .now))
        #expect(firstDay.needs.isEmpty)
        #expect(firstDay.recoveryCodeText == "Not saved yet")
        #expect(firstDay.privacyText == "Lock on")
        
        let due = await board(.init(key: "FIRST", firstSeen: .now, isDue: true))
        #expect(due.needs == [.saveCode])
        #expect(due.needs.first?.title == "Save recovery code")
        #expect(due.needs.first?.note == "Open old chats on a new phone.")
        #expect(due.recoveryCodeText == "Not saved yet")
        #expect(due.privacyText == "Lock on")
        
        let unseen = await board(.init(key: "FIRST", firstSeen: .now, isDue: true, endsOldCode: true))
        #expect(unseen.needs == [.saveUnseenCode])
        #expect(unseen.needs.first?.title == "Save your new recovery code")
        #expect(unseen.needs.first?.note == "Your old one no longer works.")
        #expect(unseen.needs.first?.setting == .recovery)
        #expect(unseen.recoveryCodeText == "Not saved yet")
        
        let kept = await board(.init(key: "FIRST", firstSeen: .now, isDue: true, isKept: true))
        #expect(kept.needs.isEmpty)
        #expect(kept.recoveryCodeText == "Saved")
        #expect(kept.privacyText == "Lock on · Code saved")
        
        let missing = await board(.init(key: "FIRST", firstSeen: .now, isDue: true), savedCopy: .missing)
        #expect(missing.needs.isEmpty)
        #expect(missing.recoveryCodeText == "Not on this phone")
    }
    
    /// "Show my code" and × both end it, and only the first opens the page.
    @Test(arguments: [true, false])
    func eitherTapEndsTheCard(opens: Bool) async throws {
        _ = await open()
        nextDay()
        let reminder = await open()
        let chats = HomeScreenViewModel(userSession: UserSessionMock(.init(clientProxy: ClientProxyMock(.init(userID: userID)))),
                                        availableSessionsPublisher: .init([]),
                                        selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                        analyticsService: AnalyticsServiceMock(.init()), bugReportService: BugReportServiceMock(.init()),
                                        userIndicatorController: UserIndicatorControllerMock(), witlyCodeReminder: reminder)
        for _ in 0..<200 where !chats.state.witlyShowsCodeReminder {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(chats.state.witlyShowsCodeReminder)
        
        var opened = 0
        let subscription = chats.actions.sink {
            if case .presentWitlyRecoveryCode = $0 {
                opened += 1
            }
        }
        chats.context.send(viewAction: opens ? .witlyShowCode : .witlyCloseCodeReminder)
        #expect(!chats.state.witlyShowsCodeReminder)
        #expect(opened == (opens ? 1 : 0))
        for _ in 0..<200 where account.written.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!reminder.status.value.showsCard)
        #expect(reminder.status.value.showsRow)
        subscription.cancel()
    }
    
    @Test("The card in Chats names a new code that nobody has seen")
    func cardAboutANewCode() async throws {
        WitlyCodeReminder.codeIsUnseen(userID: userID, endsOldCode: true, defaults: defaults)
        let clientProxy = ClientProxyMock(.init(userID: userID))
        let chats = await HomeScreenViewModel(userSession: UserSessionMock(.init(clientProxy: clientProxy)), availableSessionsPublisher: .init([]),
                                              selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                              analyticsService: AnalyticsServiceMock(.init()), bugReportService: BugReportServiceMock(.init()),
                                              userIndicatorController: UserIndicatorControllerMock(), witlyCodeReminder: open())
        for _ in 0..<200 where !chats.state.witlyShowsCodeReminder {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(chats.state.witlyShowsCodeReminder && chats.state.witlyHasUnseenCode)
        let banner = HomeScreenRecoveryKeyConfirmationBanner(state: .witlyUnseenCode, context: chats.context)
        #expect(banner.title == "You have a new recovery code")
        #expect(banner.message == "The one you saved before no longer works. Save the new one, so you can still open your old messages on a new phone.")
        #expect(banner.actionTitle == "Show my code")
    }
    
    @Test
    func todaysSettingsSayItToo() {
        func state(_ status: WitlyCodeReminder.Status, _ recovery: SecureBackupRecoveryState = .enabled) -> WitlyPrivacySecurityScreenViewState {
            var state = WitlyPrivacySecurityScreenViewState(showShareAnalytics: false)
            state.update(with: .init(verificationState: .verified, recoveryState: recovery), codeReminder: status)
            return state
        }
        #expect(state(.init(isKept: false)).isCodeNotKept)
        #expect(!state(.init(isKept: false)).showRecoveryCodeBadge)
        #expect(state(.init(isKept: false, isDue: true)).showRecoveryCodeBadge)
        #expect(!state(.kept).isCodeNotKept)
        #expect(!state(.kept).showRecoveryCodeBadge)
        #expect(!state(.init()).isCodeNotKept)
        #expect(state(.init(isKept: false), .disabled).showRecoveryCodeBadge)
        #expect(!state(.init(isKept: false), .disabled).isCodeNotKept)
    }
    
    /// Not on the user's other devices, and not for long.
    @Test
    func aCopiedCodeStaysOnThisDeviceAndGoesAway() {
        let options = WitlyRecoveryCodeClipboard.options(now: now)
        #expect(options[.localOnly] as? Bool == true)
        #expect(options[.expirationDate] as? Date == now.addingTimeInterval(120))
    }
}
#endif

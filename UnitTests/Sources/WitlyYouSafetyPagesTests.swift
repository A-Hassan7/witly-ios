//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
@testable import ElementX
import Foundation
import Testing

/// What the pages of the redesign say that remove, block and sign out. What they do is tested with today's view models.
@MainActor
struct WitlyYouSafetyPagesTests {
    // MARK: - Connected apps
    
    private func summary(_ status: WitlyPlatformStatus, removal: WitlyPlatformRemoval = .idle, canRetry: Bool = false,
                         platform: WitlyPlatform = .whatsapp, isConnectable: Bool = true) -> WitlyAppSummary {
        .init(row: .init(platform: platform, status: status, removal: removal, canRetrySetup: canRetry), isConnectable: isConnectable)
    }
    
    @Test
    func anAppSaysHowItIsDoing() {
        #expect(summary(.connected).value == "Up to date")
        #expect(summary(.disconnected).value == "Stopped")
        #expect(summary(.disconnected).title == "WhatsApp stopped")
        #expect(summary(.disconnected).action == .reconnect)
        #expect(summary(.notConfigured).value == "Connect")
        #expect(summary(.readyToLink).message == "Connect WhatsApp to see chats in your inbox.")
        #expect(summary(.needsAttention, canRetry: true).value == "Try again")
        #expect(summary(.needsAttention, canRetry: true).note == "Setup didn’t finish")
    }
    
    @Test
    func nothingIsOfferedThatCanNotBeDone() {
        // Slack never gets "Try again" after a failed setup.
        let failed = summary(.needsAttention, platform: .slack)
        #expect(failed.value == nil)
        #expect(failed.action == nil)
        #expect(failed.isBeyondRetry)
        #expect(failed.canReport)
        #expect(failed.note == "Setup didn’t finish")
        #expect(failed.title == "Setup didn’t finish")
        #expect(failed.message == "Slack couldn’t be set up.")
        #expect(!summary(.needsAttention, canRetry: true).isBeyondRetry)
        #expect(!summary(.needsAttention, removal: .queued, platform: .slack).isBeyondRetry)
        
        let unavailable = summary(.notConfigured, platform: .slack, isConnectable: false)
        #expect(unavailable.value == nil)
        #expect(unavailable.action == nil)
        #expect(unavailable.message == unavailable.note)
        #expect(unavailable.message != nil)
    }
    
    /// A setup that must not be started again leads to the report, or says where that is.
    @Test
    func aFailedSetupLeadsToTheReport() {
        func failed(opensReport: Bool = false, reportsInSettings: Bool = false, removal: WitlyPlatformRemoval = .idle) -> WitlyAppSummary {
            .init(row: .init(platform: .slack, status: .needsAttention, removal: removal), isConnectable: true, opensReport: opensReport,
                  reportsInSettings: reportsInSettings)
        }
        #expect(failed(opensReport: true).rowTarget == .report)
        #expect(failed(opensReport: true).value == "Report a problem")
        #expect(failed(opensReport: true).message == "Slack couldn’t be set up.")
        #expect(failed().rowTarget == .page)
        // Also over the inbox, where Witly can't take reports.
        #expect(failed().message == "Slack couldn’t be set up.")
        #expect(failed(reportsInSettings: true).rowTarget == .page)
        #expect(failed(reportsInSettings: true).message == "Slack couldn’t be set up. You can report this in Settings.")
        #expect(failed(opensReport: true, removal: .queued).rowTarget == .nothing)
        
        // Every other app keeps its page, which has more than the report.
        for status in [WitlyPlatformStatus.connected, .disconnected, .notConfigured, .needsAttention] {
            let row = WitlyPlatformRow(platform: .whatsapp, status: status, canRetrySetup: true)
            #expect(WitlyAppSummary(row: row, isConnectable: true, opensReport: true).rowTarget == .page)
        }
        #expect(summary(.checking).rowTarget == .nothing)
    }
    
    @Test
    func anAppThatIsBeingRemovedIsNotCalledUpToDate() {
        for removal in [WitlyPlatformRemoval.removing, .queued, .failed] {
            #expect(summary(.connected, removal: removal).value == nil)
            #expect(summary(.connected, removal: removal).title != "Up to date")
        }
        #expect(!summary(.connected, removal: .queued).opens)
        // It is still there, so it can be tried again.
        #expect(summary(.connected, removal: .failed).opens)
    }
    
    @Test
    func anAppWithNothingToSayOrDoHasNoPage() {
        for status in [WitlyPlatformStatus.connected, .connectedImportingHistory, .disconnected, .notConfigured, .readyToLink, .needsAttention] {
            #expect(summary(status).opens)
        }
        for status in [WitlyPlatformStatus.checking, .settingUp, .interrupted, .removing, .unknown] {
            #expect(!summary(status).opens)
            #expect(summary(status).value == nil)
            #expect(summary(status).note != nil)
        }
    }
    
    /// The page closes once the app is gone, and must not take a report with it that was opened from there.
    @Test
    func aReportIsNotOfferedWhileAnAppIsRemoved() {
        for removal in [WitlyPlatformRemoval.removing, .queued] {
            for status in [WitlyPlatformStatus.connected, .disconnected, .removing] {
                #expect(!summary(status, removal: removal).canReport)
                #expect(!summary(status, removal: removal).canRemove)
            }
        }
        #expect(!summary(.removing).canReport)
        #expect(summary(.connected).canRemove)
        #expect(!summary(.connected).canReport)
        #expect(summary(.connected, removal: .failed).canRemove)
        #expect(summary(.disconnected).canRemove)
        #expect(summary(.disconnected).canReport)
        // It couldn't be removed, but everything else that a stopped app has is still there.
        let notRemoved = summary(.disconnected, removal: .failed)
        #expect(notRemoved.canRemove)
        #expect(notRemoved.canReport)
        #expect(notRemoved.action == .reconnect)
        #expect(notRemoved.opens)
        #expect(notRemoved.title == "Couldn’t remove WhatsApp")
        #expect(notRemoved.message == "Please try again.")
        // Nothing is known about it then, such as offline.
        let unknown = summary(.unknown, removal: .failed)
        #expect(unknown.title == "Couldn’t remove WhatsApp")
        #expect(unknown.message == "We can’t check this right now.")
        #expect(unknown.action == .refresh)
        #expect(unknown.canReport)
        for status in [WitlyPlatformStatus.notConfigured, .readyToLink, .needsAttention] {
            #expect(summary(status).canReport)
            #expect(!summary(status).canRemove)
        }
    }
    
    // MARK: - Recovery code
    
    private static let states = [SecureBackupRecoveryState.enabled, .disabled, .incomplete]
    private static let copies = [WitlySavedRecoveryCode.Copy.works, .missing, .unknown]
    
    /// Each text names only what the page can do then: get a new code, or enter it.
    @Test(arguments: [(SecureBackupRecoveryState.enabled, "Get a new one", nil), (.disabled, "Get a new one", "Get a new code"),
                      (.incomplete, "Enter it", "I already have a code")] as [(SecureBackupRecoveryState, String, String?)])
    func aCodeThatIsNotConfirmed(state: SecureBackupRecoveryState, does: String, action: String?) throws {
        for copy in Self.copies {
            let summary = try #require(WitlyRecoverySummary(state: state, saveState: .notConfirmed, savedCopy: copy))
            #expect(summary.title == "Code not confirmed")
            #expect(summary.message == "Witly hasn’t confirmed that your code is saved. \(does), so you don’t lose your chats if you lose this phone.")
            #expect(summary.action == action)
            // Where there is no button, the row that replaces the code is there.
            #expect(summary.hasCode == (action == nil))
        }
    }
    
    @Test
    func theCodeIsSavedOnlyWhereThisPhoneHasOneThatWorks() throws {
        let works = try #require(WitlyRecoverySummary(state: .enabled, saveState: .settled, savedCopy: .works))
        #expect(works.title == "Code saved")
        #expect(works.canShowCode)
        
        let missing = try #require(WitlyRecoverySummary(state: .enabled, saveState: .settled, savedCopy: .missing))
        #expect(missing.title == "Code not on this phone")
        #expect(missing.message == "Use the one you saved to open old messages on a new phone. If you can’t find it, get a new one. The old one then stops working.")
        #expect(missing.hasCode)
        #expect(!missing.canShowCode)
        
        let unknown = try #require(WitlyRecoverySummary(state: .enabled, saveState: .settled, savedCopy: .unknown))
        #expect(unknown.title == nil)
        #expect(unknown.message == works.message)
        #expect(unknown.canShowCode)
        
        for state in Self.states {
            for copy in Self.copies where state != .enabled || copy != .works {
                #expect(WitlyRecoverySummary(state: state, saveState: .settled, savedCopy: copy)?.title != "Code saved")
            }
        }
    }
    
    @Test
    func withoutACodeThePageOffersOne() {
        let missing = WitlyRecoverySummary(state: .disabled, saveState: .settled, savedCopy: .missing)
        #expect(missing?.title == "Save your recovery code")
        #expect(missing?.action == "Get my code")
        #expect(missing?.hasCode == false)
        let elsewhere = WitlyRecoverySummary(state: .incomplete, saveState: .settled, savedCopy: .missing)
        #expect(elsewhere?.title == "Enter recovery code")
        #expect(elsewhere?.action == "I already have a code")
        for state in [SecureBackupRecoveryState.unknown, .settingUp] {
            #expect(WitlyRecoverySummary(state: state, saveState: .notConfirmed, savedCopy: .works) == nil)
        }
    }
    
    /// The Board and the inbox say nothing then either.
    @Test
    func duringTheFirstTryThePageSaysNothing() {
        for state in Self.states {
            for copy in Self.copies {
                #expect(WitlyRecoverySummary(state: state, saveState: .settingUp, savedCopy: copy) == nil)
            }
        }
    }
    
    // MARK: - Blocked people
    
    @Test(arguments: [("@instagram_1001:made.up", "Robin Vale", "Robin Vale"),
                      // On Matrix the first part of the ID may be the name. From another app it is only the ID.
                      ("@robin:made.up", "robin", "robin"),
                      ("@robin:made.up", "@robin:made.up", nil),
                      ("@robin:made.up", nil, nil),
                      ("@instagram_1001:made.up", "instagram_1001", nil),
                      ("@messenger_1001:made.up", "messenger_1001", nil),
                      ("@slack_t1-u2:made.up", "slack_t1-u2", nil),
                      ("@whatsapp_447700900142:made.up", "  ", "+44 7700 900142"),
                      ("@whatsapp_447700900142:made.up", nil, "+44 7700 900142"),
                      ("@whatsapp_447700900142:made.up", "whatsapp_447700900142", "+44 7700 900142"),
                      ("@whatsapp_447700900142:made.up", "+447700900142", "+44 7700 900142"),
                      // WhatsApp hides the number: this is no number, and never shown.
                      ("@whatsapp_lid-1002:made.up", nil, nil),
                      ("@instagram_17841400000:made.up", nil, nil),
                      // What a bridge calls somebody without a name. On Matrix it is a name.
                      ("@instagram_17841400000:made.up", "Unknown user", nil),
                      ("@messenger_1001:made.up", " Unknown user ", nil),
                      ("@robin:made.up", "Unknown user", "Unknown user"),
                      ("@instagram_1001:made.up", "Unknown user 2", "Unknown user 2"),
                      ("@slack_t1-u2:made.up", "@slack_t1-u2:made.up", nil)] as [(String, String?, String?)])
    func aBlockedPersonHasANameOrANumberButNeverAnID(id: String, name: String?, shown: String?) {
        #expect(WitlyBlockedPeopleScreen.name(of: .init(userID: id, displayName: name)) == shown)
    }
    
    // MARK: - Numbers and addresses
    
    @Test(arguments: [("+447700900142", "+44 7700 900142"), ("447700900142", "+44 7700 900142"), ("+12025550142", "+1 202 555 0142"),
                      ("+33612345678", "+33 612 345 678"), ("+4915112345678", "+49 151 1234 5678"), ("+35312345678", "+353 1234 5678"),
                      // Nothing that isn't a number with a country code.
                      ("+44 7700 900142", "+44 7700 900142"), ("07700900142", "07700900142"), ("123", "123"), ("Robin Vale", "Robin Vale"), ("", "")])
    func aPhoneNumberHasSpaces(number: String, shown: String) {
        #expect(WitlyContactText.phone(number) == shown)
    }
    
    /// "|" is where a line can end.
    @Test(arguments: [("sam@example.com", "sam@|example|.com"), ("robin.vale@mail.example", "robin|.vale@|mail|.example"),
                      ("a@madeupbakery.com", "a@|m|a|d|e|u|p|b|a|k|e|r|y|.com"), ("@robin", "@robin"), ("Made Up Bakery", "Made Up Bakery"),
                      ("Up to date", "Up to date"), ("+44 7700 900142", "+44 7700 900142")])
    func anAddressGetsNoHyphen(address: String, shown: String) {
        let breakable = WitlyContactText.breakable(address)
        #expect(breakable.replacingOccurrences(of: WitlyContactText.lineEnd, with: "|") == shown)
        #expect(breakable.replacingOccurrences(of: WitlyContactText.lineEnd, with: "") == address)
    }
    
    // MARK: - Account and devices
    
    @Test
    func accountCountsTheDevicesAgainAfterASignOut() async {
        let service = DevicesService()
        var parameters = WitlyMadeUp.boardParameters()
        parameters.devicesService = service
        let model = WitlyBoardModel(userSession: parameters.userSession, appLockService: parameters.appLockService,
                                    notificationCenter: parameters.notificationCenter, platformsService: parameters.platformsService,
                                    accountService: parameters.accountService, devicesService: parameters.devicesService,
                                    recoverySaveCheck: .init(clientProxy: parameters.userSession.clientProxy, storage: parameters.recoveryStorage)) { .works }
        #expect(model.devicesText == nil)
        await model.refreshDevices()
        #expect(model.devicesText == "2 devices")
        try? await service.signOutOtherDevices()
        await model.refreshDevices()
        #expect(model.devicesText == "1 device")
        // No answer says nothing about how many there are.
        await service.fail()
        await model.refreshDevices()
        #expect(model.devicesText == "1 device")
    }
}

private actor DevicesService: WitlyDevicesService {
    private var list = [WitlyDevice(id: "one", name: "iPhone 17", lastActiveAt: nil, isThisDevice: true),
                        WitlyDevice(id: "two", name: "iPad Air", lastActiveAt: nil, isThisDevice: false)]
    private var fails = false
    
    func fail() {
        fails = true
    }
    
    func devices() async throws -> [WitlyDevice] {
        guard !fails else { throw URLError(.timedOut) }
        return list
    }
    
    func signOut(deviceID: String) async throws {
        list.removeAll { $0.id == deviceID }
    }
    
    func signOutOtherDevices() async throws {
        list.removeAll { !$0.isThisDevice }
    }
}
#endif

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import SwiftUI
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
    
    /// All chats of the app are deleted, so nothing may say that some only might be.
    @Test(arguments: [WitlyPlatform.whatsapp, .instagram, .slack])
    func removingAnAppSaysThatItsChatsAreDeleted(platform: WitlyPlatform) {
        let name = platform.name
        #expect(UntranslatedL10n.screenWitlyPlatformsRemoveFoot(name)
            == "Deletes its chats from Witly. Your \(name) account and your chats there stay as they are.")
        #expect(UntranslatedL10n.screenWitlyPlatformsRemoveMessage(name)
            == "All your \(name) chats and their messages are deleted from Witly, on all your devices. "
            + "Your \(name) account, your chats there and your other apps stay as they are. "
            + "If you connect \(name) again, its chats come back as new ones, and older messages may be missing.")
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
    
    /// A setup that must not be started again leads to the report.
    @Test
    func aFailedSetupLeadsToTheReport() {
        func failed(opensReport: Bool = false, removal: WitlyPlatformRemoval = .idle) -> WitlyAppSummary {
            .init(row: .init(platform: .slack, status: .needsAttention, removal: removal), isConnectable: true, opensReport: opensReport)
        }
        #expect(failed(opensReport: true).rowTarget == .report)
        #expect(failed(opensReport: true).value == "Report a problem")
        #expect(failed(opensReport: true).message == "Slack couldn’t be set up.")
        #expect(failed().rowTarget == .page)
        // Where Witly can't take reports.
        #expect(failed().message == "Slack couldn’t be set up.")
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
                      (.incomplete, "Enter it to check", "I already have a code")] as [(SecureBackupRecoveryState, String, String?)])
    func aCodeThatIsNotConfirmed(state: SecureBackupRecoveryState, does: String, action: String?) throws {
        for copy in Self.copies {
            let summary = try #require(WitlyRecoverySummary(state: state, saveState: .notConfirmed, savedCopy: copy))
            #expect(summary.title == "Code not confirmed")
            #expect(summary.message == "We’re not sure your recovery code saved properly. \(does), so losing your phone doesn’t mean losing your chats.")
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
    
    @Test("When the server has lost the backup the page offers only a new code, and says what that does")
    func lostBackup() {
        let summary = WitlyRecoverySummary.lostBackup
        #expect(summary.title == "Your messages aren’t being backed up")
        #expect(summary.message == "The code you saved can’t open your old messages on a new phone any more. Get a new one. "
            + "That starts your backup again, with every message this phone can still open.")
        #expect(summary.action == "Get a new code")
        #expect(!summary.hasCode && !summary.canShowCode)
    }
    
    /// The SDK goes on with a backup that is gone, so the page asks the server when it opens.
    @Test("The page finds out that the server has lost the backup, its switch leads to a new code then, and a new code ends it")
    func pageFindsALostBackup() async throws {
        let controller = SecureBackupControllerMock(.init(recoveryState: .incomplete, keyBackupState: .enabled, witlyIsBackupOnServer: false))
        let markAsGone = try #require(controller.witlyIsBackupOnServerClosure)
        controller.witlyIsBackupOnServerClosure = { [weak controller] in
            controller?.witlyIsBackupLost = true
            return await markAsGone()
        }
        let viewModel = SecureBackupScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                    chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL)
        #expect(!viewModel.context.viewState.witlyIsBackupLost)
        try await waitUntil { viewModel.context.viewState.witlyIsBackupLost }
        #expect(viewModel.context.viewState.keyBackupState == .unknown)
        
        var opensCode = false
        let cancellable = viewModel.actions.sink { action in
            guard case .manageRecoveryKey = action else { return }
            opensCode = true
        }
        defer { cancellable.cancel() }
        viewModel.context.send(viewAction: .keyStorageToggled(true))
        #expect(opensCode)
        #expect(!controller.enableCalled)
        
        _ = await controller.activateRecoveryKey()
        try await waitUntil { !viewModel.context.viewState.witlyIsBackupLost }
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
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
    
    @Test("A value stands beside the title if it fits there on one line, or in half of the row beside a title that takes several",
          arguments: [(40 as CGFloat, 183 as CGFloat, true), (40, 231, true), (40, 232, false), (40, 400, false), (250, 135, true), (250, 136, false), (900, 60, true)])
    func whereTheValueOfARowStands(title: CGFloat, value: CGFloat, isBeside: Bool) {
        #expect(WitlyRowTextLayout.fitsBeside(title: title, value: value, in: 279) == isBeside)
    }
    
    /// Laid out as wide as each address needs, so that this doesn't depend on a font or a phone.
    @Test(arguments: ["sam@example.com"] + WitlyMadeUpAccountScreen.emails.values.sorted(), [DynamicTypeSize.large, .xxxLarge, .accessibility1, .accessibility5])
    func anAddressBreaksOnlyIfItIsLongerThanTheRow(email: String, textSize: DynamicTypeSize) {
        func size(_ view: some View, width: CGFloat = 5000) -> CGSize {
            UIHostingController(rootView: view.environment(\.dynamicTypeSize, textSize)).sizeThatFits(in: .init(width: width, height: 5000))
        }
        let row = WitlyBoardRowText(title: "Email", value: email)
        let title = size(Text("Email").font(WitlyTokens.Fonts.body))
        let address = size(Text(WitlyContactText.breakable(email)).font(WitlyTokens.Fonts.preview))
        let onTwoLines = title.height + WitlyRowTextLayout.below + address.height
        let room = title.width + WitlyRowTextLayout.beside + address.width
        
        if !textSize.isAccessibilitySize {
            #expect(abs(size(row, width: room + 1).height - max(title.height, address.height)) <= 1, "Beside the title")
            #expect(abs(size(row, width: room - 2).height - onTwoLines) <= 1, "Below it, on one line")
        }
        #expect(abs(size(row, width: address.width + 1).height - onTwoLines) <= 1, "Below it, on one line")
        #expect(size(row, width: address.width - 2).height > onTwoLines + address.height / 2, "It has to break here.")
    }
    
    // MARK: - Account and devices
    
    @Test
    func accountCountsTheDevicesAgainAfterASignOut() async {
        let service = DevicesService()
        var parameters = WitlyMadeUp.boardParameters()
        parameters.devicesService = service
        let model = WitlyBoardModel(userSession: parameters.userSession, appLockService: parameters.appLockService,
                                    notificationCenter: parameters.notificationCenter, platformsService: parameters.platformsService,
                                    credits: parameters.assistant.credits, devicesService: parameters.devicesService,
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

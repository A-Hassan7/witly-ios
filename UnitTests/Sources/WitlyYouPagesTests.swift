//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
@testable import ElementX
import Foundation
import Testing
import UserNotifications

@MainActor
struct WitlyYouPagesTests {
    // MARK: - One rule for all chats
    
    @Test
    func fourEqualRulesAreOne() async {
        let server = Server(.mentionsAndKeywordsOnly)
        let rules = WitlyNotificationRules(clientProxy: server.clientProxy)
        #expect(rules.usual == .loading)
        #expect(rules.chosen == nil)
        
        await rules.load()
        #expect(rules.usual == .same(.mentionsAndKeywordsOnly))
        #expect(rules.chosen == .mentionsAndKeywordsOnly)
        // It also has to live until here, as the closures don't hold it.
        #expect(server.changes == 0)
    }
    
    /// Groups and pairs could be set apart in Element and in Witly until now, encrypted and other chats by older apps.
    @Test(arguments: 0..<4)
    func oneThatDiffersIsNeverShownAsTheRule(index: Int) async {
        let server = Server(.allMessages)
        server.modes[index] = .mentionsAndKeywordsOnly
        let rules = WitlyNotificationRules(clientProxy: server.clientProxy)
        await rules.load()
        
        #expect(rules.usual == .different)
        #expect(rules.chosen == nil)
        // Looking at it changes nothing.
        #expect(server.changes == 0)
    }
    
    @Test
    func continuingSetsAllFour() async {
        let server = Server(.mentionsAndKeywordsOnly)
        server.modes[2] = .allMessages
        let rules = WitlyNotificationRules(clientProxy: server.clientProxy)
        await rules.load()
        
        #expect(await rules.use(.allMessages))
        #expect(server.modes == Array(repeating: .allMessages, count: 4))
        #expect(rules.usual == .same(.allMessages))
        #expect(rules.saving == nil)
    }
    
    @Test
    func theSameRuleAgainIsNotSaved() async {
        let server = Server(.allMessages)
        let rules = WitlyNotificationRules(clientProxy: server.clientProxy)
        await rules.load()
        
        #expect(await rules.use(.allMessages))
        #expect(server.changes == 0)
    }
    
    @Test
    func theWarningDoesNotFlashWhileARuleIsSaved() async {
        let server = Server(.allMessages)
        let rules = WitlyNotificationRules(clientProxy: server.clientProxy)
        await rules.load()
        
        var seen: [WitlyNotificationRules.Usual] = []
        server.onChange = {
            // As the server does after each of the four.
            server.settings.callbacks.send(.settingsDidChange)
            try? await Task.sleep(for: .milliseconds(20))
            seen.append(rules.usual)
            #expect(rules.chosen == .mentionsAndKeywordsOnly)
        }
        #expect(await rules.use(.mentionsAndKeywordsOnly))
        
        #expect(seen == Array(repeating: .same(.allMessages), count: 4))
        #expect(rules.usual == .same(.mentionsAndKeywordsOnly))
    }
    
    /// Going back from All chats while it saves makes Notifications load.
    @Test
    func aPageThatOpensWhileARuleIsSavedShowsNoWarning() async {
        let server = Server(.allMessages)
        let rules = WitlyNotificationRules(clientProxy: server.clientProxy)
        await rules.load()
        
        var seen: [WitlyNotificationRules.Usual] = []
        server.onChange = {
            await rules.load()
            seen.append(rules.usual)
        }
        #expect(await rules.use(.mentionsAndKeywordsOnly))
        #expect(seen == Array(repeating: .same(.allMessages), count: 4))
        #expect(rules.usual == .same(.mentionsAndKeywordsOnly))
        #expect(rules.saving == nil)
    }
    
    /// Not even while it asks the server for the last time: `saving` never ends before `usual` is what was saved.
    @Test
    func aPageThatOpensAtTheEndOfSavingDoesNotStopTheLastLoad() async {
        let server = Server(.allMessages)
        let rules = WitlyNotificationRules(clientProxy: server.clientProxy)
        await rules.load()
        
        server.onRead = {
            guard rules.saving != nil else { return }
            await rules.load()
        }
        #expect(await rules.use(.mentionsAndKeywordsOnly))
        #expect(rules.usual == .same(.mentionsAndKeywordsOnly))
        #expect(rules.saving == nil)
    }
    
    @Test
    func whatWasSavedOnlyInPartIsShownAsDifferent() async {
        let server = Server(.allMessages)
        let rules = WitlyNotificationRules(clientProxy: server.clientProxy)
        await rules.load()
        
        server.failsAfter = 2
        #expect(await !rules.use(.mentionsAndKeywordsOnly))
        #expect(rules.usual == .different)
        #expect(rules.saving == nil)
        
        server.failsAfter = nil
        #expect(await rules.use(.mentionsAndKeywordsOnly))
        #expect(rules.usual == .same(.mentionsAndKeywordsOnly))
    }
    
    @Test
    func aChangeFromElsewhereIsShown() async throws {
        let server = Server(.allMessages)
        let rules = WitlyNotificationRules(clientProxy: server.clientProxy)
        await rules.load()
        
        server.modes = Array(repeating: .mentionsAndKeywordsOnly, count: 4)
        server.settings.callbacks.send(.settingsDidChange)
        for _ in 0..<100 where rules.usual != .same(.mentionsAndKeywordsOnly) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(rules.usual == .same(.mentionsAndKeywordsOnly))
    }
    
    // MARK: - Chats with their own rule
    
    @Test
    func chatsWithTheirOwnRuleAreListed() async {
        let rules = WitlyNotificationRules(clientProxy: WitlyMadeUp.accountProxy(status: nil))
        await rules.load()
        
        #expect(rules.chats.map(\.name) == ["Flat 4 (no drama)"])
        #expect(rules.chats.map(\.mode.witlyName) == ["Muted"])
    }
    
    // MARK: - The switch
    
    @Test(arguments: [(UNAuthorizationStatus.authorized, true, true), (.denied, true, true), (.notDetermined, true, false), (.authorized, false, false)])
    func theSwitchIsOffUntilTheUserWasAsked(alerts: UNAuthorizationStatus, isEnabled: Bool, isOn: Bool) async {
        let userSettings = UserSettings.mock()
        userSettings.account.enableNotifications = isEnabled
        let parameters = WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: nil), userSettings: userSettings, alerts: alerts)
        let viewModel = NotificationSettingsScreenViewModel(userSettings: userSettings,
                                                            userNotificationCenter: parameters.notificationCenter,
                                                            notificationToneManager: NotificationToneManager(userSettings: userSettings),
                                                            notificationSettingsProxy: parameters.userSession.clientProxy.notificationSettings,
                                                            userIndicatorController: parameters.userIndicatorController,
                                                            isModallyPresented: false)
        await viewModel.readSystemAuthorizationStatus()
        #expect(viewModel.context.viewState.witlyShowsAlerts == isOn)
    }
    
    // MARK: - Status
    
    @Test(arguments: [("🎸 Band practice", "🎸", "Band practice"), ("  ☕️Tea ", "☕️", "Tea"), ("Band practice", "😄", "Band practice"),
                      ("5 minutes", "😄", "5 minutes"), ("❤️ Home", "❤️", "Home")])
    func aWrittenStatusIsAnEmojiAndWords(text: String, emoji: String, words: String) {
        #expect(WitlyStatus.written(text) == .init(text: words, emoji: Character(emoji)))
    }
    
    @Test(arguments: ["", "   ", "🎸", " 🎸 "])
    func aStatusNeedsWords(text: String) {
        #expect(WitlyStatus.written(text) == nil)
    }
    
    @Test
    func aStatusIsAtMostThirtyCharacters() {
        #expect(WitlyStatus.written(String(repeating: "a", count: 40))?.text.count == 30)
    }
    
    // MARK: - Words
    
    @Test
    func noSoundIsNamedAfterElement() {
        let names = NotificationToneManager.allDefaultAlerts.map(\.witlyName)
        #expect(names.contains("Witly"))
        #expect(names.contains("Fade"))
        #expect(!names.contains { $0.contains("Element") })
    }
    
    // MARK: - Which pages there are
    
    @Test
    func thePagesOfTheBoardOpenInTheNewLook() {
        let parameters = WitlyMadeUp.boardParameters(clientProxy: WitlyMadeUp.accountProxy(status: nil))
        let board = WitlyBoardCoordinator(parameters: parameters)
        var actions = 0
        let cancellable = board.actions.sink { _ in actions += 1 }
        defer { cancellable.cancel() }
        
        let own: [WitlySetting] = [.notifications, .sound, .allChats, .privacy, .status, .help]
        for setting in own {
            board.open(setting)
        }
        #expect(actions == 0)
        #expect(parameters.navigationStackCoordinator.stackCoordinators.count == own.count)
        
        // The others are opened by today's coordinators, which show them in the new look.
        for setting in [WitlySetting.account, .deleteAccount, .devices, .lock, .recovery, .blocked, .connectedApps, .profile, .report] {
            board.open(setting)
        }
        #expect(actions == 9)
    }
    
    @Test
    func privacySaysWhatIsSaved() async {
        func model(_ state: SecureBackupRecoveryState, backup: SecureBackupKeyBackupState = .enabled, isCodeConfirmed: Bool = true,
                   savedCopy: WitlySavedRecoveryCode.Copy = .works) async -> WitlyBoardModel {
            let clientProxy = WitlyMadeUp.accountProxy(status: nil)
            clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: state, keyBackupState: backup))
            let parameters = WitlyMadeUp.boardParameters(recoveryState: state, isCodeConfirmed: isCodeConfirmed, savedCopy: savedCopy, clientProxy: clientProxy)
            let model = WitlyBoardModel(userSession: parameters.userSession, appLockService: parameters.appLockService,
                                        notificationCenter: parameters.notificationCenter, platformsService: parameters.platformsService,
                                        credits: parameters.assistant.credits, devicesService: parameters.devicesService,
                                        recoverySaveCheck: .init(clientProxy: parameters.userSession.clientProxy, storage: parameters.recoveryStorage)) { savedCopy }
            // Nothing is claimed before the homeserver has answered.
            #expect(model.recoveryCodeText != "Saved")
            await model.refreshSavedCopy()
            return model
        }
        #expect(await model(.enabled).recoveryCodeText == "Saved")
        // The code was changed elsewhere or isn't here. The recovery works, so nothing needs the user.
        let missing = await model(.enabled, savedCopy: .missing)
        #expect(missing.recoveryCodeText == "Not on this phone")
        #expect(missing.needs.isEmpty)
        // Nobody could tell, as when offline.
        let unknown = await model(.enabled, savedCopy: .unknown)
        #expect(unknown.recoveryCodeText == nil)
        // The server has no backup that it opens.
        #expect(await model(.enabled, backup: .unknown).recoveryCodeText == nil)
        
        #expect(await model(.disabled).recoveryCodeText == "Not saved")
        #expect(await model(.incomplete).recoveryCodeText == "Code needed")
        #expect(await model(.unknown).recoveryCodeText == nil)
        // Matrix may call it set up though nobody has the code.
        for state in [SecureBackupRecoveryState.enabled, .disabled, .incomplete, .unknown] {
            #expect(await model(state, isCodeConfirmed: false).recoveryCodeText == "Not confirmed")
        }
        // Not before the server has said so.
        #expect(await model(.enabled).blockedText == nil)
    }
}

/// Keeps the four rules as the server does: pairs and groups, each encrypted or not.
@MainActor
private final class Server {
    var modes: [RoomNotificationModeProxy]
    var changes = 0
    var failsAfter: Int?
    var onChange: (() async -> Void)?
    var onRead: (() async -> Void)?
    let settings = NotificationSettingsProxyMock(with: .init())
    let clientProxy = WitlyMadeUp.accountProxy(status: nil)
    
    init(_ mode: RoomNotificationModeProxy) {
        modes = Array(repeating: mode, count: 4)
        settings.getDefaultRoomNotificationModeIsEncryptedIsOneToOneClosure = { [unowned self] isEncrypted, isOneToOne in
            await onRead?()
            return modes[Self.index(isEncrypted, isOneToOne)]
        }
        settings.setDefaultRoomNotificationModeIsEncryptedIsOneToOneModeClosure = { [unowned self] isEncrypted, isOneToOne, mode in
            if let left = failsAfter {
                guard left > 0 else { throw URLError(.timedOut) }
                failsAfter = left - 1
            }
            changes += 1
            modes[Self.index(isEncrypted, isOneToOne)] = mode
            await onChange?()
        }
        clientProxy.notificationSettings = settings
    }
    
    private static func index(_ isEncrypted: Bool, _ isOneToOne: Bool) -> Int {
        (isEncrypted ? 0 : 1) + (isOneToOne ? 0 : 2)
    }
}
#endif

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import os
import SwiftUI
import Testing

@MainActor
struct WitlyBoardTests {
    // MARK: - What needs the user
    
    @Test
    func nothingNeedsTheUserWhenAllIsWell() async {
        let model = makeModel()
        await model.refresh()
        
        #expect(model.needs.isEmpty)
        #expect(model.appsText == "3 connected")
        #expect(model.shownApps == [.whatsapp, .instagram, .slack])
        #expect(model.privacyText == "Face ID · Saved")
        #expect(model.creditsText == "99% left")
        #expect(model.devicesText == "2 devices")
    }
    
    @Test
    func theRecoveryCodeComesBeforeStoppedApps() async {
        let model = makeModel(platforms: .init(["whatsapp": "FAILED", "slack": "DISCONNECTED"]), recoveryState: .disabled)
        await model.refresh()
        
        #expect(model.needs == [.saveCode, .reconnect(.slack), .finishSetup(.whatsapp)])
        #expect(model.appsText == "Slack stopped")
        #expect(model.privacyText == "Face ID · Code needed")
        #expect(model.needs.map(\.setting) == [.recovery, .slack, .whatsapp])
        #expect(model.needs.map(\.title) == ["Save recovery code", "Reconnect Slack", "Finish WhatsApp setup"])
    }
    
    @Test
    func anAppThatDidNotFinishNeedsSetup() async {
        let model = makeModel(platforms: .init(["whatsapp": "FAILED"]))
        await model.refresh()
        
        #expect(model.needs == [.finishSetup(.whatsapp)])
        #expect(model.appsText == "Setup needed")
    }
    
    @Test
    func appsThatWereNeverConnectedNeedNothing() async {
        let model = makeModel(platforms: .init([:]))
        await model.refresh()
        
        #expect(model.needs.isEmpty)
        #expect(model.shownApps.isEmpty)
        #expect(model.appsText == "0 connected")
    }
    
    // MARK: - Nothing is claimed that isn't known
    
    @Test
    func beforeAnyAnswerNothingIsClaimed() {
        let model = makeModel()
        
        #expect(model.needs.isEmpty)
        #expect(model.appsText == UntranslatedL10n.screenWitlyPlatformsDescriptionChecking)
        #expect(model.creditsText == nil)
        #expect(model.devicesText == nil)
    }
    
    @Test
    func whenNothingAnswersValuesAreLeftOut() async {
        let model = makeModel(platforms: .init(nil), credits: .failure(URLError(.timedOut)), devices: .failure(URLError(.timedOut)))
        await model.refresh()
        
        #expect(model.needs.isEmpty)
        #expect(model.appsText == UntranslatedL10n.screenWitlyPlatformsDescriptionUnknown)
        #expect(model.credits == .unavailable)
        #expect(model.creditsText == nil)
        #expect(model.devicesText == nil)
    }
    
    @Test
    func leavingWhileItLoadsClaimsNothing() async {
        let model = makeModel(platforms: .init(nil), credits: .failure(URLError(.cancelled)))
        let task = Task { await model.refresh() }
        task.cancel()
        await task.value
        
        #expect(model.apps == .checking)
        #expect(model.credits == .loading)
    }
    
    @Test
    func anAppInAnUnknownStateIsNotCounted() async {
        let model = makeModel(platforms: .init(["whatsapp": "CONNECTED", "slack": "SOMETHING_NEW"]))
        await model.refresh()
        
        #expect(model.appsText == UntranslatedL10n.screenWitlyPlatformsDescriptionUnknown)
        #expect(model.shownApps == [.whatsapp])
    }
    
    @Test(arguments: [(SessionVerificationState.verified, SecureBackupRecoveryState.unknown), (.verified, .settingUp), (.unverified, .disabled),
                      (.unverified, .incomplete), (.unknown, .unknown)])
    func anUnknownRecoveryCodeIsNotMentioned(verification: SessionVerificationState, recovery: SecureBackupRecoveryState) {
        let model = makeModel(verificationState: verification, recoveryState: recovery)
        
        #expect(model.needs.isEmpty)
        #expect(model.privacyText == "Face ID")
    }
    
    @Test
    func aPhoneWithoutTheExistingCodeIsAskedToEnterIt() {
        let model = makeModel(recoveryState: .incomplete)
        
        #expect(model.needs == [.enterCode])
        #expect(model.needs.map(\.title) == ["Enter recovery code"])
        #expect(model.needs.map(\.setting) == [.recovery])
        #expect(model.privacyText == "Face ID · Code needed")
    }
    
    // MARK: - Tiles
    
    @Test(arguments: [(UNAuthorizationStatus.authorized, true, "On"), (.provisional, true, "On"), (.denied, true, "Blocked"),
                      (.notDetermined, true, "Off"), (.authorized, false, "Off"), (.denied, false, "Off")])
    func notifications(status: UNAuthorizationStatus, isEnabled: Bool, text: String) async {
        let model = makeModel(notifications: status, areNotificationsEnabled: isEnabled)
        await model.refresh()
        
        #expect(model.notificationsText == text)
    }
    
    @Test
    func mutedChatsAreCounted() async {
        let model = makeModel(clientProxy: WitlyMadeUp.clientProxy)
        await model.refresh()
        
        #expect(model.notificationsText == "On · 1 muted")
    }
    
    @Test
    func theLock() {
        #expect(makeModel(appLock: .mock(pinCode: nil)).lockName == "Off")
        #expect(makeModel(appLock: .mock(biometryType: .none)).lockName == "PIN")
        #expect(makeModel(appLock: .mock(biometryType: .touchID)).lockName == "Touch ID")
    }
    
    @Test
    func oneDevice() async {
        let model = makeModel(devices: .success([.init(id: "1", name: "iPhone", lastActiveAt: nil, isThisDevice: true)]))
        await model.refresh()
        
        #expect(model.devicesText == "1 device")
    }
    
    // MARK: - Where it leads
    
    @Test
    func everySettingOpensAPage() {
        let own: Set<WitlySetting> = [.rules, .credits, .creations, .pastQuestions]
        for setting in WitlySetting.allCases {
            let parameters = WitlyMadeUp.boardParameters()
            let board = WitlyBoardCoordinator(parameters: parameters)
            parameters.navigationStackCoordinator.setRootCoordinator(board)
            var actions = [SettingsScreenCoordinatorAction]()
            let cancellable = board.actions.sink { actions.append($0) }
            
            board.open(setting)
            
            #expect(actions.count == (own.contains(setting) ? 0 : 1), "\(setting)")
            #expect(parameters.navigationStackCoordinator.stackCoordinators.count == (own.contains(setting) ? 1 : 0), "\(setting)")
            cancellable.cancel()
        }
    }
    
    @Test
    func settingsThatTheBuildDoesNotHaveAreHidden() {
        let parameters = WitlyMadeUp.boardParameters()
        parameters.appSettings.developerOptionsEnabled = false
        #expect(WitlyBoardCoordinator(parameters: parameters).hiddenSettings == [.developerOptions])
        parameters.appSettings.developerOptionsEnabled = true
        #expect(WitlyBoardCoordinator(parameters: parameters).hiddenSettings.isEmpty)
    }
    
    @Test
    func itIsOffUnlessADebugBuildAsksForIt() {
        #expect(!WitlyRedesign.showsBoard)
    }
    
    // MARK: - Your rules
    
    @Test
    func theRulesAreLoadedOnceAndSaved() async throws {
        let service = RulesService(text: "Keep it short")
        let model = WitlyRulesModel(loader: .init(service: service, directory: WitlyPreviewKnowsDirectory()))
        await model.load()
        let editor = try #require(model.state.value)
        #expect(editor.text == "Keep it short")
        #expect(!editor.canGenerate)
        #expect(!editor.canSave)
        
        editor.text = "Never agree to plans"
        // The lock closed and opened again.
        await model.load()
        #expect(model.state.value === editor)
        
        #expect(await editor.save() == "Never agree to plans")
        #expect(service.text == "Never agree to plans")
        #expect(!editor.hasChanges)
    }
    
    @Test
    func rulesThatDoNotLoadCanBeTriedAgain() async {
        let service = RulesService(text: "Keep it short", error: URLError(.notConnectedToInternet))
        let model = WitlyRulesModel(loader: .init(service: service, directory: WitlyPreviewKnowsDirectory()))
        await model.load()
        guard case .offline = model.state else {
            Issue.record("Should be offline")
            return
        }
        
        service.error = nil
        await model.retry()
        #expect(model.state.value?.text == "Keep it short")
    }
    
    // MARK: - Helpers
    
    private func makeModel(platforms: FakePlatforms = .init(["whatsapp": "CONNECTED", "instagram": "CONNECTED", "slack": "CONNECTED"]),
                           credits: Result<WitlyCreditsState, Error> = .success(.available(remaining: 1_981_816, allocated: 2_000_000, resetDate: nil)),
                           devices: Result<[WitlyDevice], Error> = .success([.init(id: "1", name: "iPhone", lastActiveAt: nil, isThisDevice: true),
                                                                             .init(id: "2", name: "iPad", lastActiveAt: nil, isThisDevice: false)]),
                           clientProxy: ClientProxyMock = .init(.init()),
                           verificationState: SessionVerificationState = .verified, recoveryState: SecureBackupRecoveryState = .enabled,
                           notifications: UNAuthorizationStatus = .authorized, areNotificationsEnabled: Bool = true,
                           appLock: AppLockServiceMock = .mock()) -> WitlyBoardModel {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: verificationState, recoveryState: recoveryState))
            .asCurrentValuePublisher()
        let appSettings = AppSettings.volatile()
        appSettings.enableNotifications = areNotificationsEnabled
        let notificationCenter = UserNotificationCenterMock()
        notificationCenter.authorizationStatusReturnValue = notifications
        return .init(userSession: userSession, appSettings: appSettings, appLockService: appLock, notificationCenter: notificationCenter,
                     platformsService: platforms, accountService: FakeAccount(result: credits), devicesService: FakeDevices(result: devices))
    }
}

/// By app, the login status that the backend answers. `FAILED` is a setup that didn't finish. Nil when it can't be asked.
private nonisolated struct FakePlatforms: WitlyPlatformsService {
    let logins: [String: String]?
    
    init(_ logins: [String: String]?) {
        self.logins = logins
    }
    
    func bridgeList() async throws -> WitlyBridgeList {
        guard let logins else { throw URLError(.timedOut) }
        let rows = logins.map { service, login in
            let deploy = login == "FAILED" ? "ERROR" : "READY"
            return """
            {"service": "\(service)", "deploy_status": "\(deploy)", "registration_status": "REGISTERED", "login_status": "\(login)",
             "remote_state": "\(login)", "status_stale": false}
            """
        }
        return try JSONDecoder().decode(WitlyBridgeList.self, from: Data("[\(rows.joined(separator: ","))]".utf8))
    }
    
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome {
        throw CancellationError()
    }
    
    func bridgeLogins(service: BridgeService) async throws -> WitlyBridgeLogins {
        throw CancellationError()
    }
}

private nonisolated struct FakeAccount: WitlyAccountServiceProtocol {
    let result: Result<WitlyCreditsState, Error>
    
    func identity() async throws -> WitlyAccountIdentity {
        throw CancellationError()
    }
    
    func credits() async throws -> WitlyCreditsState {
        try result.get()
    }
}

private nonisolated struct FakeDevices: WitlyDevicesService {
    let result: Result<[WitlyDevice], Error>
    
    func devices() async throws -> [WitlyDevice] {
        try result.get()
    }
    
    func signOut(deviceID: String) async throws { }
    
    func signOutOtherDevices() async throws { }
}

/// Keeps the user's rules, and nothing else.
private final nonisolated class RulesService: WitlyContextServiceProtocol {
    private let stored: OSAllocatedUnfairLock<(text: String, error: URLError?)>
    
    var text: String {
        stored.withLock { $0.text }
    }
    
    var error: URLError? {
        get { stored.withLock { $0.error } }
        set { stored.withLock { $0.error = newValue } }
    }
    
    init(text: String, error: URLError? = nil) {
        stored = .init(initialState: (text, error))
    }
    
    func notes() async throws -> [WitlyContextNote] {
        if let error {
            throw error
        }
        return [.init(kind: .instructions, text: text)]
    }
    
    func save(_ note: WitlyContextNote) async throws {
        #expect(note.kind == .instructions)
        stored.withLock { $0.text = note.text }
    }
    
    func brief(roomID: String) async throws -> WitlyContextSections {
        .init()
    }
    
    func summary() async throws -> WitlyContextSections {
        .init()
    }
    
    func describe(_ kind: WitlyContextNote.Kind, roomID: String?) async throws -> String {
        ""
    }
    
    func forgetCheck(roomID: String, id: String?) async throws -> WitlyForgetCheck {
        .sample
    }
    
    func forget(roomID: String, id: String?, code: String) async throws { }
    
    func offChats() async throws -> [String] {
        []
    }
    
    func offCheck(roomID: String) async throws -> WitlyForgetCheck {
        .sample
    }
    
    func turnOff(roomID: String, code: String) async throws { }
    
    func turnOn(roomID: String) async throws { }
}

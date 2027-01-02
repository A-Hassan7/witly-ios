//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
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
        #expect(model.privacyText == "Lock on · Code saved")
        #expect(model.creditsText == "99% left")
        #expect(model.devicesText == "2 devices")
    }
    
    @Test
    func theRecoveryCodeComesBeforeStoppedApps() async {
        let model = makeModel(platforms: .init([.whatsapp: .unfinished, .slack: .stopped]), recoveryState: .disabled)
        await model.refresh()
        
        #expect(model.needs == [.saveCode, .reconnect(.slack), .finishSetup(.whatsapp)])
        #expect(model.appsText == "Slack stopped")
        #expect(model.privacyText == "Lock on · Code needed")
        #expect(model.needs.map(\.setting) == [.recovery, .slack, .whatsapp])
        #expect(model.needs.map(\.title) == ["Save recovery code", "Reconnect Slack", "Finish WhatsApp setup"])
        #expect(WitlyBoardModel.Need.names(model.needs) == "Your recovery code, Slack and 1 more")
        #expect(WitlyBoardModel.Need.names([.saveCode, .reconnect(.slack)]) == "Your recovery code and Slack")
        #expect(WitlyBoardModel.Need.names([.reconnect(.whatsapp), .reconnect(.slack)]) == "WhatsApp and Slack")
    }
    
    /// Opening Slack's sign-in already starts it, and the user may leave it again.
    @Test
    func aStoppedAppStaysWhileItsSignInIsOpen() async {
        let model = makeModel(platforms: .init(inTurn: [[.slack: .stopped], [.slack: .stoppedSigningIn]]))
        await model.refresh()
        #expect(model.needs == [.reconnect(.slack)])
        await model.refresh()
        #expect(model.needs == [.reconnect(.slack)])
        #expect(model.appsText == "Slack stopped")
    }
    
    @Test
    func anAppThatDidNotFinishNeedsSetup() async {
        let model = makeModel(platforms: .init([.whatsapp: .unfinished]))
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
        #expect(model.hasNoApps)
        #expect(model.appsText == "None yet")
    }
    
    /// The tile says "None yet" only when that is certain, and not of an app that is only away for a moment.
    @Test(arguments: [(WitlyMadeUp.Bridge.connected, "1 connected"), (.bringingIn, "1 connected"), (.reconnecting, "Reconnecting"), (.stopped, "Slack stopped"),
                      (.unfinished, "Setup needed"), (.unheardOf, UntranslatedL10n.screenWitlyPlatformsDescriptionUnknown)])
    func withAnAppItIsNotNoneYet(bridge: WitlyMadeUp.Bridge, text: String) async {
        let model = makeModel(platforms: .init([.slack: bridge]))
        #expect(!model.hasNoApps)
        await model.refresh()
        
        #expect(!model.hasNoApps)
        #expect(model.appsText == text)
        #expect(model.shownApps == (bridge == .unheardOf ? [] : [.slack]))
    }
    
    @Test
    func besideAConnectedAppTheOthersAreCounted() async {
        let model = makeModel(platforms: .init([.whatsapp: .connected, .slack: .reconnecting]))
        await model.refresh()
        
        #expect(model.appsText == "1 connected")
    }
    
    // MARK: - The user's account
    
    @Test
    func theAccountHasTheNameAndTheDevices() async {
        let clientProxy = ClientProxyMock(.init(deviceID: "PHONE"))
        clientProxy.userProfilePublisher = .init(UserProfile(userID: "@sam:example.com", displayName: "Sam"))
        let model = makeModel(clientProxy: clientProxy)
        #expect(model.accountTexts == ["Sam", "Account"])
        
        await model.refresh()
        #expect(model.accountTexts == ["Sam", "Account", "2 devices"])
    }
    
    @Test("Without a name the account is called Account, never by its ID", arguments: [nil, "", " "] as [String?])
    func theAccountWithoutAName(name: String?) async {
        let clientProxy = ClientProxyMock(.init(deviceID: "PHONE"))
        clientProxy.userProfilePublisher = .init(UserProfile(userID: "@sam:example.com", displayName: name))
        let model = makeModel(clientProxy: clientProxy)
        await model.refresh()
        #expect(model.accountTexts == ["Account", "2 devices"])
    }
    
    // MARK: - An account that is gone completely
    
    /// The server then says the same as before a first sign-in, but the chats are still there.
    @Test
    func anAppWithChatsAndNobodySignedInStopped() async {
        let model = makeModel(platforms: .init([.whatsapp: .signedOut]), clientProxy: WitlyMadeUp.clientProxy)
        await model.refresh()
        
        #expect(model.needs == [.reconnect(.whatsapp)])
        #expect(model.needs.map(\.title) == ["Reconnect WhatsApp"])
        #expect(model.appsText == "WhatsApp stopped")
        #expect(model.shownApps == [.whatsapp])
        #expect(!model.hasNoApps)
    }
    
    @Test(arguments: [true, false])
    func anAppThatWasRemovedOrNeverSignedInDidNotStop(isRemoved: Bool) async {
        // Some chats of a removed app may stay.
        let model = isRemoved ? makeModel(platforms: .init([:]), clientProxy: WitlyMadeUp.clientProxy) : makeModel(platforms: .init([.whatsapp: .signedOut]))
        await model.refresh()
        
        #expect(model.needs.isEmpty)
        #expect(model.appsText == "None yet")
        #expect(model.shownApps.isEmpty)
        #expect(model.hasNoApps)
    }
    
    /// Right after the start the server may answer before the chats are there.
    @Test
    func theChatsMayComeAfterTheAnswer() async {
        let chats = CurrentValueSubject<[RoomSummary], Never>([])
        let allChats = RoomSummaryProviderMock(.init())
        allChats.roomListPublisher = chats.asCurrentValuePublisher()
        let clientProxy = ClientProxyMock(.init(deviceID: "PHONE"))
        clientProxy.staticRoomSummaryProvider = allChats
        let model = makeModel(platforms: .init([.whatsapp: .signedOut]), clientProxy: clientProxy)
        await model.refresh()
        #expect(model.appsText == "None yet")
        
        chats.send(WitlyMadeUp.chats.map(\.summary))
        #expect(model.appsText == "WhatsApp stopped")
    }
    
    /// Whatever the server says, with chats and without. All of them ask `WitlyAppsReport.status`.
    @Test(arguments: WitlyMadeUp.Bridge.allCases, [true, false])
    func everyPlaceNamesTheSameStoppedApps(bridge: WitlyMadeUp.Bridge, hasChats: Bool) async {
        let clientProxy = hasChats ? WitlyMadeUp.clientProxy : ClientProxyMock(.init(deviceID: "PHONE"))
        let isStopped = [.stopped, .stoppedSigningIn].contains(bridge) || bridge == .signedOut && hasChats
        
        let places = makePlaces(.init([.whatsapp: bridge, .slack: .stopped]), clientProxy: clientProxy)
        await places.ask()
        for place in Place.allCases {
            #expect(places.stopped[place] == (isStopped ? [.whatsapp, .slack] : [.slack]), "\(place)")
        }
    }
    
    /// Removed and set up again, beside chats that stayed. The user began to sign in, or did not, and closed Witly.
    @Test(arguments: [WitlyMadeUp.Bridge.neverSignedIn, .signingInFirst])
    func anAppThatWasNeverSignedInToDidNotStopBesideOldChats(bridge: WitlyMadeUp.Bridge) async {
        let places = makePlaces(.init([.whatsapp: bridge]))
        await places.ask()
        
        #expect(Place.allCases.allSatisfy { places.stopped[$0] == [] })
        #expect(places.connectedApps.state.rows.first { $0.platform == .whatsapp }?.status == .readyToLink)
        #expect(places.board.appsText == "None yet")
    }
    
    /// The server doesn't know whether WhatsApp was ever signed in to, and some chats stayed. The same chats are there after the removal.
    @Test(arguments: [BridgeRemovalOutcome.completed, .queued])
    func afterRemoveNothingSaysStopped(outcome: BridgeRemovalOutcome) async {
        let places = makePlaces(.init([.whatsapp: .signedOut], removal: outcome))
        await places.ask()
        #expect(Place.allCases.allSatisfy { places.stopped[$0] == [.whatsapp] })
        
        await places.connectedApps.remove(.whatsapp)
        #expect(places.connectedApps.state.rows.first { $0.platform == .whatsapp }?.removal == .removed)
        #expect(places.connectedApps.state.rows.allSatisfy { $0.status == .notConfigured })
        
        await places.ask()
        #expect(Place.allCases.allSatisfy { places.stopped[$0] == [] })
    }
    
    /// The last answer is from before the sign-in, and the next one may still say the same.
    @Test
    func afterASignInNothingSaysStopped() async {
        var now = Date(timeIntervalSince1970: 0)
        let recentConnections = WitlyRecentConnections { now }
        let places = makePlaces(.init([.whatsapp: .signedOut]), recentConnections: recentConnections)
        await places.ask()
        #expect(Place.allCases.allSatisfy { places.stopped[$0] == [.whatsapp] })
        
        recentConnections.record(.whatsapp)
        // Connected apps asks when the user is back on it, see `WitlyPlatformsTests`.
        for place in Place.allCases where place != .connectedApps {
            #expect(places.stopped[place] == [], "\(place)")
        }
        await places.ask()
        #expect(Place.allCases.allSatisfy { places.stopped[$0] == [] })
        
        // The server still says that nobody is signed in, so it is right.
        now = now.addingTimeInterval(WitlyRecentConnections.syncingWindow)
        await places.ask()
        #expect(Place.allCases.allSatisfy { places.stopped[$0] == [.whatsapp] })
    }
    
    /// Without it, a page would keep "stopped" on the screen until something else changes.
    @Test
    func thePagesChangeWithTheSignIn() async {
        let recentConnections = WitlyRecentConnections()
        let places = makePlaces(.init([.whatsapp: .signedOut]), recentConnections: recentConnections)
        await places.ask()
        
        let changes = OSAllocatedUnfairLock(initialState: 0)
        withObservationTracking { _ = places.inbox.stoppedApps(appsWithChats: [.whatsapp]) } onChange: { changes.withLock { $0 += 1 } }
        withObservationTracking { _ = places.board.needs } onChange: { changes.withLock { $0 += 1 } }
        withObservationTracking { _ = places.flirting.empty } onChange: { changes.withLock { $0 += 1 } }
        recentConnections.record(.whatsapp)
        #expect(changes.withLock { $0 } == 3)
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
        let model = makeModel(platforms: .init([.whatsapp: .connected, .slack: .unheardOf]))
        await model.refresh()
        
        #expect(model.appsText == UntranslatedL10n.screenWitlyPlatformsDescriptionUnknown)
        #expect(model.shownApps == [.whatsapp])
    }
    
    @Test(arguments: [(SessionVerificationState.verified, SecureBackupRecoveryState.unknown), (.verified, .settingUp), (.unverified, .disabled),
                      (.unverified, .incomplete), (.unknown, .unknown)])
    func anUnknownRecoveryCodeIsNotMentioned(verification: SessionVerificationState, recovery: SecureBackupRecoveryState) {
        let model = makeModel(verificationState: verification, recoveryState: recovery)
        
        #expect(model.needs.isEmpty)
        #expect(model.privacyText == "Lock on")
    }
    
    @Test
    func aPhoneWithoutTheExistingCodeIsAskedToEnterIt() {
        let model = makeModel(recoveryState: .incomplete)
        
        #expect(model.needs == [.enterCode])
        #expect(model.needs.map(\.title) == ["Enter recovery code"])
        #expect(model.needs.map(\.setting) == [.recovery])
        #expect(model.privacyText == "Lock on · Code needed")
    }
    
    @Test(arguments: [SecureBackupRecoveryState.enabled, .disabled, .incomplete, .settingUp, .unknown])
    func aCodeThatMayNotBeSavedIsToBeChecked(recovery: SecureBackupRecoveryState) async {
        let model = makeModel(platforms: .init([.slack: .stopped]), recoveryState: recovery, isCodeConfirmed: false)
        #expect(model.privacyText == "Code not confirmed")
        #expect(model.needs == [.checkCode])
        #expect(model.needs.map(\.title) == ["Check recovery code"])
        #expect(model.needs.map(\.note) == ["We’re not sure it saved properly."])
        #expect(model.needs.map(\.setting) == [.recovery])
        
        await model.refresh()
        #expect(model.needs == [.checkCode, .reconnect(.slack)])
        #expect(WitlyBoardModel.Need.names(model.needs) == "Your recovery code and Slack")
    }
    
    @Test(arguments: [SecureBackupRecoveryState.enabled, .disabled, .incomplete])
    func nothingIsSaidWhileWitlyFirstSetsTheCodeUp(recovery: SecureBackupRecoveryState) {
        for isCodeConfirmed in [true, false] {
            let model = makeModel(recoveryState: recovery, isCodeConfirmed: isCodeConfirmed, isOnFirstTry: true)
            #expect(model.privacyText == "Lock on")
            #expect(model.needs.isEmpty)
        }
    }
    
    @Test("When the server has lost the backup You says so, whatever the SDK says about the recovery, and asks for a new code only if the one there is in doubt",
          arguments: [SecureBackupRecoveryState.enabled, .incomplete], [true, false])
    func lostBackup(recovery: SecureBackupRecoveryState, isCodeConfirmed: Bool) async {
        let clientProxy = ClientProxyMock(.init(deviceID: "PHONE"))
        clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: recovery, keyBackupState: .unknown, witlyIsBackupLost: true))
        let model = makeModel(platforms: .init([.slack: .stopped]), clientProxy: clientProxy, recoveryState: recovery, isCodeConfirmed: isCodeConfirmed)
        let need: WitlyBoardModel.Need = isCodeConfirmed ? .startBackup : .newCode
        #expect(model.needs == [need])
        #expect(model.needs.map(\.title) == [isCodeConfirmed ? "Start your backup again" : "Get a new recovery code"])
        #expect(model.needs.map(\.note) == ["Your messages aren’t being backed up."])
        #expect(model.needs.map(\.setting) == [.recovery])
        #expect(model.privacyText == "Lock on · Code needed")
        #expect(model.recoveryCodeText == (isCodeConfirmed ? "Code needed" : "New code needed"))
        
        await model.refresh()
        #expect(model.needs == [need, .reconnect(.slack)])
        #expect(WitlyBoardModel.Need.names(model.needs) == "Your recovery code and Slack")
    }
    
    @Test("Without a code You speaks of the lost backup once the server has said that there is none, and until then of the code")
    func lostBackupWithoutACode() {
        let clientProxy = ClientProxyMock(.init(deviceID: "PHONE"))
        let controller = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: .unknown, witlyIsBackupSwitchedOff: false))
        clientProxy.secureBackupController = controller
        #expect(makeModel(clientProxy: clientProxy, recoveryState: .disabled).needs == [.saveCode])
        
        controller.witlyHasBackupOnServer = false
        controller.witlyIsBackupSwitchedOff = true
        #expect(makeModel(clientProxy: clientProxy, recoveryState: .disabled).needs.isEmpty, "The user has switched it off")
        controller.witlyIsBackupSwitchedOff = false
        let model = makeModel(clientProxy: clientProxy, recoveryState: .disabled)
        #expect(model.needs.map(\.title) == ["Start your backup again"])
        #expect(model.needs.map(\.note) == ["Your messages aren’t being backed up."])
        #expect(model.needs.map(\.setting) == [.recovery])
        #expect(model.privacyText == "Lock on · Code needed")
        #expect(model.recoveryCodeText == "Code needed")
    }
    
    @Test("You says nothing when no backup runs and the server doesn't answer")
    func backupWithoutAnAnswer() {
        let clientProxy = ClientProxyMock(.init(deviceID: "PHONE"))
        clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .enabled, keyBackupState: .unknown, witlyIsBackupOnServer: nil))
        let model = makeModel(clientProxy: clientProxy)
        #expect(model.needs.isEmpty && model.privacyText == "Lock on" && model.recoveryCodeText == nil)
    }
    
    /// A code would switch the backup on again.
    @Test(arguments: [true, false])
    func noCodeIsOfferedWhileTheUserHasSwitchedTheBackupOff(isCodeConfirmed: Bool) {
        let clientProxy = ClientProxyMock(.init(deviceID: "PHONE"))
        clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: .unknown, witlyIsBackupSwitchedOff: true))
        let model = makeModel(clientProxy: clientProxy, recoveryState: .disabled, isCodeConfirmed: isCodeConfirmed)
        
        #expect(model.needs.isEmpty)
        #expect(model.privacyText == "Lock on")
        #expect(model.recoveryCodeText == nil)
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
        // The phone has Face ID, but the user doesn't unlock Witly with it.
        let onlyPIN = AppLockServiceMock.mock(biometryType: .faceID)
        onlyPIN.biometricUnlockEnabled = false
        #expect(makeModel(appLock: onlyPIN).lockName == "PIN")
    }
    
    /// And what is known about the recovery code. A code in doubt takes the place of both.
    @Test(arguments: [(SecureBackupRecoveryState.enabled, " · Code saved"), (.disabled, " · Code needed"), (.incomplete, " · Code needed"), (.unknown, "")])
    func theTileSaysWhetherThereIsALock(recovery: SecureBackupRecoveryState, code: String) async {
        for (pinCode, text) in [("2023", "Lock on"), (nil, "Lock off")] {
            let model = makeModel(recoveryState: recovery, appLock: .mock(pinCode: pinCode))
            await model.refresh()
            #expect(model.privacyText == text + code)
            let inDoubt = makeModel(recoveryState: recovery, isCodeConfirmed: false, appLock: .mock(pinCode: pinCode))
            #expect(inDoubt.privacyText == "Code not confirmed")
        }
    }
    
    /// Matrix calls it set up, but this phone has no code that works, or nobody could say so yet.
    @Test(arguments: [WitlySavedRecoveryCode.Copy.missing, .unknown])
    func theTileCallsNoCodeSavedThatIsNotCertain(savedCopy: WitlySavedRecoveryCode.Copy) async {
        let model = makeModel(savedCopy: savedCopy)
        #expect(model.privacyText == "Lock on")
        await model.refresh()
        #expect(model.privacyText == "Lock on")
    }
    
    @Test
    func creditsThatANumberCannotTellAreInWords() async {
        let cases: [(WitlyCreditsState, String?)] = [
            (.noAllocation, UntranslatedL10n.screenWitlyAccountCreditsNoAllocation),
            (.available(remaining: 0, allocated: 100), UntranslatedL10n.screenWitlyAccountCreditsExhausted),
            (.available(remaining: 50, allocated: 100), nil)
        ]
        for (credits, note) in cases {
            let model = makeModel(credits: .success(credits))
            #expect(model.creditsNote == nil)
            await model.refresh()
            #expect(model.creditsNote == note)
        }
        let model = makeModel(credits: .failure(URLError(.timedOut)))
        await model.retryCredits()
        #expect(model.creditsNote == UntranslatedL10n.screenWitlyAccountCreditsUnavailable)
    }
    
    @Test
    func oneDevice() async {
        let model = makeModel(devices: .success([.init(id: "1", name: "iPhone", lastActiveAt: nil, isThisDevice: true)]))
        await model.refresh()
        
        #expect(model.devicesText == "1 device")
    }
    
    // MARK: - Asking again
    
    @Test(.timeLimit(.minutes(1)))
    func theBoardAsksAgainUntilAnAppIsKnown() async throws {
        let platforms = FakePlatforms(inTurn: [[.slack: .unheardOf], [.slack: .unheardOf], [.slack: .stopped]])
        let model = makeModel(platforms: platforms)
        await model.refresh()
        #expect(model.needs.isEmpty)
        
        let board = Task { await model.keepCurrent() }
        try await waitUntil { model.needs == [.reconnect(.slack)] }
        
        // Now all is known, so it doesn't ask any more.
        let askCount = platforms.askCount
        #expect(askCount == 3)
        try await Task.sleep(for: .milliseconds(100))
        #expect(platforms.askCount == askCount)
        board.cancel()
    }
    
    @Test(.timeLimit(.minutes(1)))
    func theBoardAsksAgainUntilThereIsAnAnswer() async throws {
        let model = makeModel(platforms: .init(inTurn: [nil, nil, [.slack: .stopped]]))
        await model.refresh()
        #expect(model.apps == .unavailable)
        
        let board = Task { await model.keepCurrent() }
        try await waitUntil { model.needs == [.reconnect(.slack)] }
        board.cancel()
    }
    
    /// What is known about the others stays when there is no answer.
    @Test(.timeLimit(.minutes(1)))
    func askingAgainInVainTakesNothingAway() async throws {
        let platforms = FakePlatforms(inTurn: [[.whatsapp: .stopped, .slack: .unheardOf], nil])
        let model = makeModel(platforms: platforms)
        
        let board = Task { await model.keepCurrent() }
        try await waitUntil { platforms.askCount > 3 }
        
        #expect(model.needs == [.reconnect(.whatsapp)])
        board.cancel()
        await board.value
        let askCount = platforms.askCount
        try await Task.sleep(for: .milliseconds(100))
        #expect(platforms.askCount == askCount, "It asks only while the Board shows.")
    }
    
    @Test("A page behind the Board asks for the apps too, and without a first answer they can't be known")
    func appsAskedByAPage() async {
        let model = makeModel(platforms: .init(inTurn: [nil, [.slack: .connected], nil]))
        #expect(model.apps == .checking)
        await model.refreshApps()
        #expect(model.apps == .unavailable)
        await model.refreshApps()
        #expect(model.shownApps == [.slack])
        await model.refreshApps()
        #expect(model.shownApps == [.slack], "The last answer stays")
    }
    
    // MARK: - Where it leads
    
    /// The page of today that each setting opens, by the name of its action. The others open one of `WitlyYouPages`.
    private static let actions: [WitlySetting: String] = [
        .knows: "witlyKnows",
        .connectedApps: "witlyPlatforms(opening: nil)", .slack: "witlyPlatforms(opening: nil)",
        .whatsapp: "witlyPlatforms(opening: nil)", .instagram: "witlyPlatforms(opening: nil)",
        .look: "witlyAppearance",
        .blocked: "blockedUsers", .lock: "appLock", .recovery: "secureBackup",
        .account: "witlyAccountManagement", .deleteAccount: "witlyAccountManagement", .devices: "witlyDevices",
        .profile: "userDetails", .report: "bugReport", .developerOptions: "developerOptions"
    ]
    
    @Test
    func everySettingOpensItsPage() {
        for setting in WitlySetting.allCases {
            let parameters = WitlyMadeUp.boardParameters()
            parameters.userSession.userSettings.app.witlyFlirtingEnabled = true
            let board = WitlyBoardCoordinator(parameters: parameters)
            parameters.navigationStackCoordinator.setRootCoordinator(board)
            var actions = [String]()
            let cancellable = board.actions.sink { actions.append("\($0)") }
            
            board.open(setting)
            
            let pages = parameters.navigationStackCoordinator.stackCoordinators
            switch setting {
            case .credits, .creations, .pastQuestions:
                #expect(actions.isEmpty, "\(setting)")
                #expect(pages.count == 1, "\(setting)")
                #expect((pages.first as? WitlyBoardPageCoordinator)?.page == .credits, "\(setting)")
            case .rules, .flirting:
                // Your rules is from What Witly knows, so that it is behind the lock.
                #expect(actions.isEmpty)
                #expect(pages.count == 1)
                #expect(!(pages.first is WitlyBoardPageCoordinator))
            case .notifications, .sound, .allChats, .privacy, .status, .help:
                #expect(actions.isEmpty, "\(setting)")
                #expect(pages.count == 1, "\(setting)")
                #expect((pages.first as? WitlyBoardPageCoordinator)?.page == .setting(setting), "\(setting)")
            case .reads:
                #expect(actions.isEmpty)
                #expect(pages.count == 1)
                #expect((pages.first as? WitlyBoardPageCoordinator)?.page == .setting(.privacy), "It is a row there")
            default:
                #expect(actions.count == 1, "\(setting)")
                #expect(actions.first == Self.actions[setting], "\(setting)")
                #expect(pages.isEmpty, "\(setting)")
            }
            cancellable.cancel()
        }
    }
    
    @Test("A second quick tap on Your rules opens nothing more, also while the lock is open")
    func rulesTappedTwice() {
        let parameters = WitlyMadeUp.boardParameters()
        let stack = parameters.navigationStackCoordinator
        let board = WitlyBoardCoordinator(parameters: parameters)
        stack.setRootCoordinator(board)
        parameters.assistant.knows.lock.open()
        #expect(stack.stackCoordinators.isEmpty)
        
        board.open(.rules)
        board.open(.rules)
        #expect(stack.stackCoordinators.count == 1)
        
        stack.pop(animated: false)
        #expect(stack.stackCoordinators.isEmpty)
        board.open(.rules)
        #expect(stack.stackCoordinators.count == 1, "It opens again once the page is gone")
    }
    
    @Test("A second quick tap on Flirting or Privacy opens nothing more", arguments: [WitlySetting.flirting, .privacy])
    func pageTappedTwice(setting: WitlySetting) {
        let parameters = WitlyMadeUp.boardParameters()
        parameters.userSession.userSettings.app.witlyFlirtingEnabled = true
        let stack = parameters.navigationStackCoordinator
        let board = WitlyBoardCoordinator(parameters: parameters)
        stack.setRootCoordinator(board)
        #expect(stack.stackCoordinators.isEmpty)
        
        board.open(setting)
        board.open(setting)
        #expect(stack.stackCoordinators.count == 1)
        
        stack.pop(animated: false)
        #expect(stack.stackCoordinators.isEmpty)
        board.open(setting)
        #expect(stack.stackCoordinators.count == 1, "It opens again once the page is gone")
    }
    
    /// Each row names one app, so it leads there also when several stopped.
    @Test
    func reconnectOpensTheSignInOfTheAppItNames() async {
        let model = makeModel(platforms: .init([.whatsapp: .stopped, .instagram: .unfinished, .slack: .stopped]))
        await model.refresh()
        #expect(model.needs == [.reconnect(.whatsapp), .reconnect(.slack), .finishSetup(.instagram)])
        
        let board = WitlyBoardCoordinator(parameters: WitlyMadeUp.boardParameters())
        var steps = [WitlyConnectedAppsStep?]()
        let cancellable = board.actions.sink { action in
            if case .witlyPlatforms(let step) = action {
                steps.append(step)
            }
        }
        for need in model.needs {
            board.openNeed(need)
        }
        
        // Setup is finished from the list.
        #expect(steps == [.reconnect(.whatsapp), .reconnect(.slack), nil])
        cancellable.cancel()
    }
    
    @Test("While a page opens from You no tap counts, so no other row opens a second one, and soon every tap does", arguments: [true, false])
    func rowsRestWhileAPageOpens(isNeed: Bool) {
        var parameters = WitlyMadeUp.boardParameters()
        let lateTaps = WitlyLateTaps { [] }
        parameters.lateTaps = lateTaps
        let board = WitlyBoardCoordinator(parameters: parameters)
        #expect(!lateTaps.stopsTap(at: .zero))
        
        if isNeed {
            board.openNeed(.reconnect(.slack))
        } else {
            board.open(.devices)
        }
        #expect(lateTaps.stopsTap(at: .zero))
        #expect(!lateTaps.stopsTap(at: .zero, begunAt: .now + WitlyRestTime.page))
    }
    
    @Test
    func askingAboutAChatClosesTheSettingsFirst() async throws {
        let parameters = WitlyMadeUp.boardParameters()
        let board = WitlyBoardCoordinator(parameters: parameters)
        var steps = [String]()
        let settings = board.actions.sink { steps.append("\($0)") }
        let assistant = parameters.assistant.actions.sink { action in
            if case .showConversation(let scope) = action {
                steps.append(scope == .room(id: "!a:b") ? "ask" : "another chat")
            }
        }
        
        board.ask(about: "!a:b")
        #expect(steps == ["dismiss"])
        try await waitUntil { steps.count > 1 }
        #expect(steps == ["dismiss", "ask"])
        settings.cancel()
        assistant.cancel()
    }
    
    @Test("A past question chosen under AI credits shows in Ask Witly, and You is back on the credits")
    func aPastQuestionOpensInAskWitly() {
        let parameters = WitlyMadeUp.boardParameters()
        let stack = parameters.navigationStackCoordinator
        let board = WitlyBoardCoordinator(parameters: parameters)
        stack.setRootCoordinator(board)
        var shown = [WitlyAskScope]()
        let cancellable = parameters.assistant.actions.sink { action in
            if case .showConversation(let scope) = action {
                shown.append(scope)
            }
        }
        defer { cancellable.cancel() }
        func pages() -> [WitlyBoardPageCoordinator.Page] {
            stack.stackCoordinators.compactMap { ($0 as? WitlyBoardPageCoordinator)?.page }
        }
        
        board.open(.credits)
        board.openPastQuestions()
        // A second quick tap.
        board.openPastQuestions()
        #expect(pages() == [.credits, .pastQuestions])
        
        board.showPastQuestion()
        #expect(pages() == [.credits])
        #expect(shown == [.inbox])
        
        // The user went back before the question was loaded.
        board.showPastQuestion()
        #expect(pages() == [.credits])
        #expect(shown == [.inbox])
    }
    
    @Test
    func settingsThatTheBuildDoesNotHaveAreHidden() {
        var parameters = WitlyMadeUp.boardParameters()
        parameters.hasDeveloperOptions = true // As in Witly Dev.
        let appSettings = parameters.userSession.userSettings.app
        appSettings.witlyFlirtingEnabled = true
        appSettings.developerOptionsEnabled = false
        #expect(WitlyBoardCoordinator(parameters: parameters).hiddenSettings == [.developerOptions, .flirting])
        appSettings.developerOptionsEnabled = true
        // Until "Witly in this chat" is switched on.
        #expect(WitlyBoardCoordinator(parameters: parameters).hiddenSettings == [.flirting])
    }
    
    @Test("Flirting is found and opens only while Developer options show it, and that counts at once")
    func flirtingIsHiddenUntilDeveloperOptionsShowIt() {
        var parameters = WitlyMadeUp.boardParameters()
        parameters.showsWitlyInChat = true
        parameters.hasDeveloperOptions = true
        let appSettings = parameters.userSession.userSettings.app
        appSettings.developerOptionsEnabled = true
        let stack = parameters.navigationStackCoordinator
        let board = WitlyBoardCoordinator(parameters: parameters)
        stack.setRootCoordinator(board)
        
        #expect(board.hiddenSettings == [.flirting])
        #expect(WitlySetting.matching("Flirting", hidden: board.hiddenSettings).isEmpty)
        board.open(.flirting)
        #expect(stack.stackCoordinators.isEmpty)
        
        appSettings.witlyFlirtingEnabled = true
        #expect(board.hiddenSettings.isEmpty)
        #expect(WitlySetting.matching("Flirting", hidden: board.hiddenSettings) == [.flirting])
        board.open(.flirting)
        #expect(stack.stackCoordinators.count == 1)
        stack.pop(animated: false)
        
        appSettings.witlyFlirtingEnabled = false
        #expect(board.hiddenSettings == [.flirting])
        board.open(.flirting)
        #expect(stack.stackCoordinators.isEmpty)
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
    
    @Test
    func rulesThatWereNotSavedStayInTheBox() async throws {
        let service = RulesService(text: "Keep it short")
        let model = WitlyRulesModel(loader: .init(service: service, directory: WitlyPreviewKnowsDirectory()))
        await model.load()
        let editor = try #require(model.state.value)
        
        editor.text = "Never agree to plans"
        service.error = URLError(.notConnectedToInternet)
        #expect(await editor.save() == nil)
        
        #expect(editor.saveProblem == .failed)
        #expect(editor.text == "Never agree to plans")
        #expect(editor.canSave)
        #expect(service.text == "Keep it short")
    }
    
    // MARK: - Helpers
    
    private nonisolated enum Place: CaseIterable {
        case chats, you, connectedApps, flirting
    }
    
    /// All that say which apps stopped, as they are in the app: each asks the server by itself.
    @MainActor
    private struct Places {
        let inbox: WitlyEmptyInbox
        let board: WitlyBoardModel
        let connectedApps: WitlyPlatformsViewModel
        let flirting: WitlyFlirtingModel
        let clientProxy: ClientProxyMock
        
        func ask() async {
            await inbox.load()
            await board.refresh()
            await connectedApps.refresh()
            await flirting.loadApps()
        }
        
        /// What each says right now.
        var stopped: [Place: [WitlyPlatform]] {
            var appsWithChats: Set<WitlyPlatformIdentity> = []
            let subscription = clientProxy.witlyAppsWithChats.sink { appsWithChats = $0 }
            defer { subscription.cancel() }
            var stoppedOnFlirting: [WitlyPlatform] = []
            if case .stopped(let stopped) = flirting.empty {
                stoppedOnFlirting = stopped.apps
            }
            return [.chats: inbox.stoppedApps(appsWithChats: appsWithChats)?.apps ?? [],
                    .you: WitlyPlatform.allCases.filter { board.needs.contains(.reconnect($0)) },
                    .connectedApps: connectedApps.state.rows.filter { $0.status == .disconnected }.map(\.platform),
                    .flirting: stoppedOnFlirting]
        }
    }
    
    private func makePlaces(_ platforms: FakePlatforms, clientProxy: ClientProxyMock = WitlyMadeUp.clientProxy,
                            recentConnections: WitlyRecentConnections = .init()) -> Places {
        let appsWithChats = clientProxy.witlyAppsWithChats
        return .init(inbox: .init(service: platforms, recentConnections: recentConnections),
                     board: makeModel(platforms: platforms, clientProxy: clientProxy, recentConnections: recentConnections),
                     connectedApps: .init(service: platforms, appsWithChats: appsWithChats, recentConnections: recentConnections),
                     flirting: .init(chats: { [] }, apps: .init(service: platforms, recentConnections: recentConnections), appsWithChats: appsWithChats),
                     clientProxy: clientProxy)
    }
    
    /// The app's credits, with this answer of the server.
    private static func credits(_ result: Result<WitlyCreditsState, Error>) -> WitlyCredits {
        WitlyCredits {
            switch try result.get() {
            case .available(let remaining, let allocated, _):
                .init(tokensRemaining: remaining, tokensAllocated: allocated, lastResetAt: nil, resetPeriod: nil)
            case .noAllocation:
                .init(tokensRemaining: 0, tokensAllocated: 0, lastResetAt: nil, resetPeriod: nil)
            case .loading, .unavailable:
                throw URLError(.timedOut)
            }
        }
    }
    
    private func makeModel(platforms: FakePlatforms = .init([.whatsapp: .connected, .instagram: .connected, .slack: .connected]),
                           credits: Result<WitlyCreditsState, Error> = .success(.available(remaining: 1_981_816, allocated: 2_000_000, resetDate: nil)),
                           devices: Result<[WitlyDevice], Error> = .success([.init(id: "1", name: "iPhone", lastActiveAt: nil, isThisDevice: true),
                                                                             .init(id: "2", name: "iPad", lastActiveAt: nil, isThisDevice: false)]),
                           clientProxy: ClientProxyMock = .init(.init(deviceID: "PHONE")),
                           verificationState: SessionVerificationState = .verified, recoveryState: SecureBackupRecoveryState = .enabled,
                           isCodeConfirmed: Bool = true, isOnFirstTry: Bool = false,
                           savedCopy: WitlySavedRecoveryCode.Copy = .works,
                           notifications: UNAuthorizationStatus = .authorized, areNotificationsEnabled: Bool = true,
                           appLock: AppLockServiceMock = .mock(), recentConnections: WitlyRecentConnections = .init()) -> WitlyBoardModel {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: verificationState, recoveryState: recoveryState))
            .asCurrentValuePublisher()
        userSession.userSettings.account.enableNotifications = areNotificationsEnabled
        let notificationCenter = UserNotificationCenterMock()
        notificationCenter.authorizationStatusReturnValue = notifications
        return .init(userSession: userSession, appLockService: appLock, notificationCenter: notificationCenter,
                     platformsService: platforms, credits: Self.credits(credits), devicesService: FakeDevices(result: devices),
                     appsInterval: .milliseconds(5), recentConnections: recentConnections,
                     recoverySaveCheck: .init(clientProxy: clientProxy, storage: WitlyMadeUp.RecoveryStorage(isPending: !isCodeConfirmed),
                                              isOnFirstTry: { isOnFirstTry })) { savedCopy }
    }
}

/// Without an answer it can't be reached. Once an app was removed, no app is set up any more.
private nonisolated struct FakePlatforms: WitlyPlatformsService {
    private let answers: [String?]
    private let removal: BridgeRemovalOutcome?
    private let isRemoved = OSAllocatedUnfairLock(initialState: false)
    private let count = OSAllocatedUnfairLock(initialState: 0)
    
    var askCount: Int {
        count.withLock { $0 }
    }
    
    @MainActor
    init(_ bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge>?, removal: BridgeRemovalOutcome? = nil) {
        self.init(inTurn: [bridges], removal: removal)
    }
    
    /// Answers in this order, and then with the last one again.
    @MainActor
    init(inTurn answers: [KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge>?], removal: BridgeRemovalOutcome? = nil) {
        self.answers = answers.map { $0.map(WitlyMadeUp.bridgesAnswer) }
        self.removal = removal
    }
    
    func bridgeList() async throws -> WitlyBridgeList {
        let index = count.withLock { count in
            count += 1
            return count - 1
        }
        guard let answer = isRemoved.withLock { $0 } ? "[]" : answers[min(index, answers.count - 1)] else { throw URLError(.timedOut) }
        return try JSONDecoder().decode(WitlyBridgeList.self, from: Data(answer.utf8))
    }
    
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome {
        guard let removal else { throw CancellationError() }
        isRemoved.withLock { $0 = true }
        return removal
    }
    
    func bridgeLogins(service: BridgeService) async throws -> WitlyBridgeLogins {
        throw CancellationError()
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
        if let error {
            throw error
        }
        #expect(note.kind == .instructions)
        stored.withLock { $0.text = note.text }
    }
    
    func allBriefs() async throws -> WitlyContextBriefs? {
        nil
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
#endif

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

// The pages behind the Board that remove, block, lock, sign out and delete. Each stands by itself, on the view model of today's
// page, and none of them can reach a server or an account.

extension WitlyMadeUp {
    private static var kept: Any?
    
    /// A view holds its view model weakly. With `WITLY_END=1` the page shows its end, for pictures with the largest text.
    static func page(_ view: some View, keeping viewModel: Any) -> AnyView {
        kept = viewModel
        return AnyView(ElementNavigationStack {
            if WitlyRedesign.isOn("WITLY_END") {
                view.defaultScrollAnchor(.bottom)
            } else {
                // Without an anchor of its own, which would win over one that a screen sets around this.
                view
            }
        })
    }
}

private extension WitlyMadeUp {
    static func apps(_ rows: [WitlyPlatformRow], accounts: [String] = []) -> WitlyPlatformsViewModel {
        .init(service: AGChatAPIClient(session: WitlySession()), isSlackLoginEnabled: true, initialState: .init(rows: rows, accounts: accounts))
    }
    
    /// What the server says about the apps, all of them connected except one that stopped or that has no account any more.
    static func appList(_ platforms: [WitlyPlatform], stopped: WitlyPlatform? = nil, signedOut: WitlyPlatform? = nil) -> String {
        "[" + platforms.map {
            let state = $0 == stopped ? #""login_status": "DISCONNECTED", "remote_state": "BAD_CREDENTIALS""#
                : $0 == signedOut ? #""login_status": "LOGGED_OUT", "remote_state": "LOGGED_OUT""#
                : #""login_status": "CONNECTED", "remote_state": "CONNECTED""#
            return #"{"service": "\#($0.service.rawValue)", "deploy_status": "READY", "registration_status": "REGISTERED", \#(state), "status_stale": false}"#
        }.joined(separator: ", ") + "]"
    }
    
    /// WhatsApp is connected and this one stopped, also when the page asks again.
    static func stoppedApp(_ platform: WitlyPlatform) -> [String: WitlyMadeUpAnswer] {
        ["GET /bridges": .init(appList([.whatsapp, platform], stopped: platform)),
         "GET /bridges/\(platform.service.rawValue)/login": #"{"logins": [{"name": "Made Up Bakery", "profile": {"username": "madeupbakery"}}]}"#]
    }
    
    static func recovery(_ state: SecureBackupRecoveryState, backup: SecureBackupKeyBackupState = .enabled, isCodeConfirmed: Bool = true,
                         savedCopy: WitlySavedRecoveryCode.Copy = .works, isBackupLost: Bool? = false, codeReminder: WitlyCodeReminder? = nil,
                         isToday: Bool = false, unclearCode: WitlyUnclearCode? = nil, isOnServer: Bool? = nil,
                         isOnlyDevice: Bool = false, hasAnswer: Bool = true) -> AnyView {
        let controller = SecureBackupControllerMock()
        controller.witlyIsBackupLost = isBackupLost
        controller.witlyUnclearCode = unclearCode
        if let isOnServer {
            controller.witlyIsBackupSwitchedOff = false
            controller.witlyIsBackupOnServerReturnValue = isOnServer
            controller.witlyHasBackupOnServer = isOnServer
        } else if hasAnswer, backup == .enabled {
            controller.witlyIsBackupOnServerReturnValue = true
            controller.witlyHasBackupOnServer = true
        }
        controller.keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(backup).asCurrentValuePublisher()
        controller.recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(state).asCurrentValuePublisher()
        let viewModel = SecureBackupScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                    chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL,
                                                    witlyIsCodeCertain: { isCodeConfirmed }, witlyIsOnlyDevice: { isOnlyDevice })
        if isToday {
            return page(SecureBackupScreen(context: viewModel.context, recoveryCodeClient: clientProxy), keeping: viewModel)
        }
        return page(WitlyRecoveryScreen(context: viewModel.context, clientProxy: clientProxy, recoveryStorage: RecoveryStorage(isPending: !isCodeConfirmed),
                                        checkSavedCopy: { _ in savedCopy }, codeReminder: codeReminder),
                    keeping: viewModel)
    }
    
    /// Chats came yesterday, and nobody has kept the code. With `WITLY_CODE=unseen` it is a new one that nobody has seen, and the one from before no
    /// longer works. Only in memory.
    static var codeReminder: WitlyCodeReminder {
        let source = WitlyCodeReminder.Source(isCodeInUse: { true }, hasWorkingCode: { true }, read: { type in
            type == WitlyRecoveryCodeCheck.defaultKeyType ? .content(Data(#"{"key": "MADEUP"}"#.utf8)) : .missing
        }, write: { _, _ in true })
        return .init(source: source, hasChats: Just(true).eraseToAnyPublisher(), userID: me.id, defaults: nil,
                     memory: .init(key: "MADEUP", firstSeen: .now.addingTimeInterval(-86400), isDue: true, hasAnswer: true,
                                   endsOldCode: ProcessInfo.witlySetting("WITLY_CODE") == "unseen"))
    }
    
    /// From now on the code can be shown, which is an invented one, and isn't kept yet.
    static func startKeepingCode() {
        WitlyCodeReminder.madeUp = codeReminder
        WitlyRecoveryCodeRevealRow.madeUpCode = .init(rawValue: "MADE UPMA DEUP MADE UPMA DEUP MADE UPMA DEUP")
    }
    
    static func blocked(_ people: [UserProfile]) -> AnyView {
        let clientProxy = clientProxy
        clientProxy.ignoredUsersPublisher = .init(people.map(\.id))
        clientProxy.profileForClosure = { id in .success(people.first { $0.id == id } ?? UserProfile(userID: id)) }
        return blocked(clientProxy)
    }
    
    static func blocked(_ clientProxy: ClientProxyMock) -> AnyView {
        let viewModel = BlockedUsersScreenViewModel(hideProfiles: false, userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                    userIndicatorController: UserIndicatorControllerMock())
        return page(WitlyBlockedPeopleScreen(context: viewModel.context), keeping: viewModel)
    }
    
    static let devices = [WitlyDevice(id: "MADEUP", name: "iPhone 17", lastActiveAt: nil, isThisDevice: true),
                          WitlyDevice(id: "MADEUPTOO", name: "iPad Air", lastActiveAt: .now.addingTimeInterval(-86400), isThisDevice: false)]
    
    /// The whole way from `explain` works, and deletes nothing.
    static func deletion(_ step: WitlyAccountDeletionStep, page deletionPage: WitlyDeletionPages.Page? = nil, method: WitlyReauthMethod = .google,
                         failure: WitlyAccountDeletionError? = nil, typed: String = "", service: Deletion = .init()) -> AnyView {
        let viewModel = WitlyAccountDeletionScreenViewModel(accountService: Deletion.Account(), deletionService: service,
                                                            acceptedDeletion: .init(userID: me.id, defaults: nil))
        viewModel.state.step = step
        viewModel.state.failure = failure
        viewModel.state.bindings.confirmation = typed
        if step == .reauthenticate {
            viewModel.state.methods = [method]
            viewModel.state.selectedMethod = method
        }
        return page(WitlyDeleteAccountScreen(context: viewModel.context, hasCloseButton: true, page: deletionPage), keeping: viewModel)
    }
}

extension WitlyMadeUp {
    /// Says yes to everything, unless it is told otherwise. It asks no server.
    struct Deletion: WitlyAccountDeletionServiceProtocol {
        struct Account: WitlyAccountServiceProtocol {
            var provider = "google"
            
            func identity() async throws -> WitlyAccountIdentity {
                .init(user: .init(id: "made-up", email: "sam@example.com", phone: nil, emailConfirmedAt: "2026-01-01T00:00:00Z",
                                  appMetadata: .init(provider: provider, providers: [provider])))
            }
            
            func credits() async throws -> WitlyCreditsState {
                .unavailable
            }
        }
        
        var challengeFailure: WitlyAccountDeletionError?
        var signInFailure: WitlyAccountDeletionError?
        var failure: WitlyAccountDeletionError?
        
        func requestChallenge() async throws -> WitlyDeletionChallenge {
            if let challengeFailure {
                throw challengeFailure
            }
            return .init(challengeID: "made-up", expiresAt: .now.addingTimeInterval(300), ttlSeconds: 300, maxAuthAgeSeconds: 300)
        }
        
        func startReauthentication(_ method: WitlyReauthMethod) async throws { }
        
        func completeReauthentication(_ method: WitlyReauthMethod, secret: String) async throws -> WitlyFreshCredential {
            if let signInFailure {
                throw signInFailure
            }
            return .init(accessToken: "", userID: "made-up", obtainedAt: .now)
        }
        
        func deleteAccount(credential: WitlyFreshCredential, challenge: WitlyDeletionChallenge) async throws {
            // Long enough for a look at the page.
            try? await Task.sleep(for: .seconds(5))
            if let failure {
                throw failure
            }
        }
        
        func deletionProgress() async -> WitlyDeletionProgress {
            .notRequested
        }
    }
}

/// "Confirm your digital identity" for an account without a recovery code or another device. "Try again" finds the same, or with
/// `WITLY_IDENTITY=offline` no answer.
final class WitlyMadeUpLockedAccountScreen: WitlyMadeUpScreen {
    private let viewModel: IdentityConfirmationScreenViewModel = {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(false)
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = .init(SessionSecurityState(verificationState: .unverified, recoveryState: .disabled))
        var looks = 0
        return IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock(), witlyLookForWayIn: {
            looks += 1
            return looks > 1 && ProcessInfo.witlySetting("WITLY_IDENTITY") == "offline" ? .noAnswer : .nothing
        }, witlyCanDeleteAccount: true)
    }()
    
    override class var name: String {
        "lockedAccount"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpLockedAccountView(viewModel: viewModel))
    }
}

private struct WitlyMadeUpLockedAccountView: View {
    let viewModel: IdentityConfirmationScreenViewModel
    
    @State private var isDeleting = false
    @State private var isStartingFresh = false
    
    var body: some View {
        ElementNavigationStack {
            IdentityConfirmationScreen(context: viewModel.context)
        }
        // As `UserSessionFlowCoordinator` does.
        .onReceive(viewModel.actionsPublisher) { action in
            isDeleting = action == .witlyDeleteAccount
            isStartingFresh = action == .witlyStartFresh
        }
        .fullScreenCover(isPresented: $isDeleting) { WitlyMadeUp.deletion(.explain) }
        .fullScreenCover(isPresented: $isStartingFresh) { WitlyMadeUp.startFresh(.init()) }
    }
}

/// "Confirm your digital identity" with a recovery code to enter, and the page after "I can’t find my code". With
/// `WITLY_IDENTITY=both` another device could confirm this one too, and with `device` only that.
final class WitlyMadeUpLostCodeScreen: WitlyMadeUpScreen {
    private let viewModel: IdentityConfirmationScreenViewModel = {
        let offer = ProcessInfo.witlySetting("WITLY_IDENTITY")
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(offer == "both" || offer == "device")
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = .init(SessionSecurityState(verificationState: .unverified,
                                                                               recoveryState: offer == "device" ? .disabled : .incomplete))
        return IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock(), witlyCanDeleteAccount: true)
    }()
    
    override class var name: String {
        "lostCode"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpLostCodeView(viewModel: viewModel))
    }
}

/// "Confirm your digital identity" on a phone whose saved code was replaced on another device. With `WITLY_CODE=offline` nobody can say that.
/// With `WITLY_IDENTITY=both` another device could confirm this one too.
final class WitlyMadeUpChangedCodeScreen: WitlyMadeUpScreen {
    private nonisolated struct OldCode: WitlyRecoveryCodeStoring {
        func loadCode(for account: WitlyCanonicalAccount) throws -> WitlyRecoveryCode? {
            .init(rawValue: "made-up")
        }
        
        func saveCode(_ code: WitlyRecoveryCode, for account: WitlyCanonicalAccount) throws { }
    }
    
    private let viewModel: IdentityConfirmationScreenViewModel = {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.hasDevicesToVerifyAgainstReturnValue = .success(ProcessInfo.witlySetting("WITLY_IDENTITY") == "both")
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = .init(SessionSecurityState(verificationState: .unverified, recoveryState: .incomplete))
        let isOffline = ProcessInfo.witlySetting("WITLY_CODE") == "offline"
        let savedCode = WitlySavedRecoveryCode(account: .init(userID: WitlyMadeUp.me.id, homeserverURL: "https://example.com"), recoveryCodes: OldCode(),
                                               confirm: { _ in false }, check: { _ in isOffline ? .unknown : .outdated })
        return IdentityConfirmationScreenViewModel(userSession: userSession, userSettings: .mock(), witlySavedCode: savedCode, witlyCanDeleteAccount: true)
    }()
    
    override static var name: String {
        "changedCode"
    }
    
    /// With `WITLY_WAS_THIS_YOU=1` taking the account back was put off.
    override var view: AnyView {
        if ProcessInfo.witlySetting("WITLY_WAS_THIS_YOU") == "1" {
            WitlyWasThisYouNotice.shared.show(WitlyMadeUp.freshStart, onOpen: { }, onAnswer: { _ in WitlyWasThisYouNotice.shared.close() })
        }
        return AnyView(WitlyMadeUpLostCodeView(viewModel: viewModel))
    }
}

private struct WitlyMadeUpLostCodeView: View {
    let viewModel: IdentityConfirmationScreenViewModel
    
    @State private var lost: WitlyLostCode?
    @State private var isDeleting = false
    @State private var isStartingFresh = false
    
    var body: some View {
        ElementNavigationStack {
            IdentityConfirmationScreen(context: viewModel.context)
                .navigationDestination(item: $lost) { lost in
                    WitlyLostCodeScreen(lost: lost, userProfile: viewModel.context.viewState.userProfile,
                                        mediaProvider: viewModel.context.mediaProvider) { action in
                        isDeleting = action == .deleteAccount
                        isStartingFresh = action == .startFresh
                    }
                }
        }
        // As `OnboardingFlowCoordinator` and `UserSessionFlowCoordinator` do.
        .onReceive(viewModel.actionsPublisher) { action in
            if case .witlyLostCode(let lost) = action {
                self.lost = lost
            }
        }
        .fullScreenCover(isPresented: $isDeleting) { WitlyMadeUp.deletion(.explain) }
        .fullScreenCover(isPresented: $isStartingFresh) { WitlyMadeUp.startFresh(.init()) }
    }
}

// MARK: - Connected apps

/// One of each kind.
final class WitlyMadeUpAppsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "apps"
    }
    
    override var view: AnyView {
        let viewModel = WitlyMadeUp.apps([.init(platform: .whatsapp, status: .connected), .init(platform: .instagram, status: .notConfigured),
                                          .init(platform: .slack, status: .disconnected)])
        return WitlyMadeUp.page(WitlyAppsScreen(context: viewModel.context, onCheckAgain: { }, onOpen: { _ in }), keeping: viewModel)
    }
}

/// Something is under way, or didn't work.
final class WitlyMadeUpAppsBusyScreen: WitlyMadeUpScreen {
    override class var name: String {
        "appsBusy"
    }
    
    override var view: AnyView {
        let viewModel = WitlyMadeUp.apps([.init(platform: .whatsapp, status: .needsAttention, canRetrySetup: true),
                                          .init(platform: .instagram, status: .connectedImportingHistory),
                                          .init(platform: .slack, status: .connected, removal: .queued)])
        return WitlyMadeUp.page(WitlyAppsScreen(context: viewModel.context, onCheckAgain: { }, onOpen: { _ in }), keeping: viewModel)
    }
}

/// Today's list, with an app that stopped.
final class WitlyMadeUpAppsTodayScreen: WitlyMadeUpScreen {
    override class var name: String {
        "appsToday"
    }
    
    override var view: AnyView {
        let viewModel = WitlyMadeUp.apps([.init(platform: .whatsapp, status: .connected), .init(platform: .instagram, status: .disconnected),
                                          .init(platform: .slack, status: .notConfigured)])
        return WitlyMadeUp.page(WitlyPlatformsScreen(context: viewModel.context), keeping: viewModel)
    }
}

/// Today's page of an app that stopped. It can't be removed here, so it also shows what comes then.
class WitlyMadeUpOneAppStoppedTodayScreen: WitlyMadeUpScreen {
    override class var name: String {
        "oneAppStoppedToday"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.stoppedApp(.slack)) { $1 }
    }
    
    var removal: WitlyPlatformRemoval {
        .idle
    }
    
    override var view: AnyView {
        // Today's page is a form, which takes no scroll anchor.
        WitlyMadeUp.scrollIfAsked()
        let viewModel = WitlyMadeUp.apps([.init(platform: .slack, status: .disconnected, removal: removal)], accounts: ["Made Up Bakery"])
        return WitlyMadeUp.page(WitlyPlatformDetailScreen(platform: .slack, context: viewModel.context), keeping: viewModel)
    }
}

/// The same after it couldn't be removed.
final class WitlyMadeUpOneAppNotRemovedTodayScreen: WitlyMadeUpOneAppStoppedTodayScreen {
    override class var name: String {
        "oneAppNotRemovedToday"
    }
    
    override var removal: WitlyPlatformRemoval {
        .failed
    }
}

/// Connected apps with an app that stopped and can be removed: its page closes, and the list says that it isn't connected.
/// Today's pages, or with `WITLY_BOARD=1` those of the redesign.
class WitlyMadeUpAppsRemoveScreen: WitlyMadeUpScreen {
    private static var shown: (NavigationStackCoordinator, WitlyPlatformsFlowCoordinator)?
    
    override class var name: String {
        "appsRemove"
    }
    
    /// Those with chats on the phone, also after the removal.
    var appsWithChats: Set<WitlyPlatformIdentity> {
        []
    }
    
    /// The status that answers the removal, and what the server says about the apps from then on.
    var outcome: (status: Int, apps: WitlyMadeUpAnswer) {
        (204, .init(WitlyMadeUp.appList([.whatsapp])))
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let outcome = outcome
        var removal = WitlyMadeUpAnswer("", status: outcome.status)
        removal.changes = ["GET /bridges": outcome.apps]
        return super.answers.merging(WitlyMadeUp.stoppedApp(.instagram)) { $1 }
            .merging(["DELETE /bridges/instagram": removal]) { $1 }
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        let stackCoordinator = NavigationStackCoordinator()
        let flowCoordinator = WitlyPlatformsFlowCoordinator(navigationStackCoordinator: stackCoordinator, witlySession: WitlySession(),
                                                            matrixDeviceID: nil, appsWithChats: Just(appsWithChats).eraseToAnyPublisher(),
                                                            diagnostics: .live(dsn: nil))
        flowCoordinator.onReport = { }
        Self.shown = (stackCoordinator, flowCoordinator)
        flowCoordinator.startAsRoot { }
        return stackCoordinator
    }
}

/// The account of WhatsApp is gone completely, and its chats are still there. The server deletes them with the app, but not the made-up one.
final class WitlyMadeUpAppsSignedOutScreen: WitlyMadeUpAppsRemoveScreen {
    override class var name: String {
        "appsSignedOut"
    }
    
    override var appsWithChats: Set<WitlyPlatformIdentity> {
        [.whatsapp]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var removal = WitlyMadeUpAnswer("", status: 204)
        removal.changes = ["GET /bridges": "[]"]
        return super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer([.whatsapp: .signedOut])),
                                      "GET /bridges/whatsapp/login": #"{"logins": []}"#,
                                      "DELETE /bridges/whatsapp": removal]) { $1 }
    }
}

/// The same, but the connection is lost with the removal, so nothing is known about the app after it.
final class WitlyMadeUpAppsRemoveOfflineScreen: WitlyMadeUpAppsRemoveScreen {
    override class var name: String {
        "appsRemoveOffline"
    }
    
    override var outcome: (status: Int, apps: WitlyMadeUpAnswer) {
        (503, .init("{}", status: 503))
    }
}

/// The same, but the removal fails after the account is gone.
final class WitlyMadeUpAppsRemoveSignedOutScreen: WitlyMadeUpAppsRemoveScreen {
    override class var name: String {
        "appsRemoveSignedOut"
    }
    
    override var outcome: (status: Int, apps: WitlyMadeUpAnswer) {
        (503, .init(WitlyMadeUp.appList([.whatsapp, .instagram], signedOut: .instagram)))
    }
}

/// A setup that must not be started again.
final class WitlyMadeUpAppsFailedScreen: WitlyMadeUpScreen {
    override class var name: String {
        "appsFailed"
    }
    
    override var view: AnyView {
        let viewModel = WitlyMadeUp.apps([.init(platform: .whatsapp, status: .connected), .init(platform: .instagram, status: .connected),
                                          .init(platform: .slack, status: .needsAttention)])
        return WitlyMadeUp.page(WitlyAppsScreen(context: viewModel.context, onReport: { }, onCheckAgain: { }, onOpen: { _ in }), keeping: viewModel)
    }
}

class WitlyMadeUpOneAppScreen: WitlyMadeUpScreen {
    override class var name: String {
        "oneApp"
    }
    
    var row: WitlyPlatformRow {
        .init(platform: .whatsapp, status: .connected)
    }
    
    /// A number that Ofcom keeps for made-up people.
    var accounts: [String] {
        ["+447700900142"]
    }
    
    override var view: AnyView {
        let viewModel = WitlyMadeUp.apps([row], accounts: accounts)
        return WitlyMadeUp.page(WitlyAppScreen(platform: row.platform, context: viewModel.context) { }, keeping: viewModel)
    }
}

class WitlyMadeUpOneAppStoppedScreen: WitlyMadeUpOneAppScreen {
    override class var name: String {
        "oneAppStopped"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.stoppedApp(.slack)) { $1 }
    }
    
    override var row: WitlyPlatformRow {
        .init(platform: .slack, status: .disconnected)
    }
    
    override var accounts: [String] {
        ["Made Up Bakery"]
    }
}

/// The same after it couldn't be removed.
final class WitlyMadeUpOneAppNotRemovedScreen: WitlyMadeUpOneAppStoppedScreen {
    override class var name: String {
        "oneAppNotRemoved"
    }
    
    override var row: WitlyPlatformRow {
        .init(platform: .slack, status: .disconnected, removal: .failed)
    }
}

final class WitlyMadeUpOneAppNewScreen: WitlyMadeUpOneAppScreen {
    override class var name: String {
        "oneAppNew"
    }
    
    override var row: WitlyPlatformRow {
        .init(platform: .instagram, status: .notConfigured)
    }
    
    override var accounts: [String] {
        []
    }
}

final class WitlyMadeUpOneAppUnfinishedScreen: WitlyMadeUpOneAppScreen {
    override class var name: String {
        "oneAppUnfinished"
    }
    
    override var row: WitlyPlatformRow {
        .init(platform: .whatsapp, status: .needsAttention, canRetrySetup: true)
    }
    
    override var accounts: [String] {
        []
    }
}

final class WitlyMadeUpOneAppFailedScreen: WitlyMadeUpOneAppScreen {
    override class var name: String {
        "oneAppFailed"
    }
    
    override var row: WitlyPlatformRow {
        .init(platform: .slack, status: .needsAttention)
    }
    
    override var accounts: [String] {
        []
    }
}

// MARK: - Lock and recovery

final class WitlyMadeUpLockScreen: WitlyMadeUpScreen {
    override class var name: String {
        "lock"
    }
    
    override var view: AnyView {
        let viewModel = AppLockSetupSettingsScreenViewModel(appLockService: AppLockServiceMock.mock(biometryType: .faceID))
        return WitlyMadeUp.page(WitlyLockScreen(context: viewModel.context), keeping: viewModel)
    }
}

final class WitlyMadeUpRecoveryScreen: WitlyMadeUpScreen {
    override class var name: String {
        "recovery"
    }
    
    override var view: AnyView {
        WitlyMadeUp.recovery(.enabled)
    }
}

final class WitlyMadeUpRecoveryMissingScreen: WitlyMadeUpScreen {
    override class var name: String {
        "recoveryMissing"
    }
    
    override var view: AnyView {
        WitlyMadeUp.recovery(.disabled)
    }
}

/// The server has no backup any more, and the phone still has every key. The SDK has noticed it, so it asks for the code from before. With
/// `WITLY_CODE=unsure` nobody can tell whether there is one that works, and with `none` there never was one. With `unknown`
/// the server doesn't answer, and with `unused` the server has one that this phone doesn't use.
/// With `unusedOnly` no other device is signed in then. With `offline` the app was started without a connection, so nobody has noticed
/// anything yet, and with `reconnected` the recovery is known again, but the server hasn't said anything about the backup. Also in today's look.
final class WitlyMadeUpRecoveryBackupGoneScreen: WitlyMadeUpScreen {
    override static var name: String {
        "recoveryBackupGone"
    }
    
    override var view: AnyView {
        let code = ProcessInfo.witlySetting("WITLY_CODE")
        guard code != "offline", code != "reconnected" else {
            return WitlyMadeUp.recovery(code == "offline" ? .unknown : .enabled, isBackupLost: nil, isToday: !WitlyRedesign.showsBoard, hasAnswer: false)
        }
        let isUnused = code == "unused" || code == "unusedOnly"
        guard code != "unknown", !isUnused else {
            return WitlyMadeUp.recovery(.enabled, backup: .unknown, isBackupLost: isUnused ? false : nil, isToday: !WitlyRedesign.showsBoard,
                                        isOnServer: isUnused ? true : nil, isOnlyDevice: code == "unusedOnly")
        }
        return WitlyMadeUp.recovery(code == "none" ? .disabled : .incomplete, backup: .unknown, isCodeConfirmed: code != "unsure",
                                    isBackupLost: code != "none", isToday: !WitlyRedesign.showsBoard, isOnServer: false)
    }
}

/// A tap on the new code asks first. With `WITLY_CODE=unsure` nobody can tell whether there is one that works. Also in today's look.
final class WitlyMadeUpRecoveryQuestionScreen: WitlyMadeUpScreen {
    override static var name: String {
        "recoveryQuestion"
    }
    
    override var view: AnyView {
        WitlyMadeUp.recovery(.enabled, isBackupLost: ProcessInfo.witlySetting("WITLY_CODE") == "unsure" ? nil : false, isToday: !WitlyRedesign.showsBoard)
    }
}

/// A new code was sent, and nobody knows yet which one counts. With `WITLY_CODE=first` there was none before, with `offline` the
/// app was started without a connection, and with `backupGone` the server has lost the backup as well. Also in today's look.
final class WitlyMadeUpRecoveryUnclearScreen: WitlyMadeUpScreen {
    override static var name: String {
        "recoveryUnclear"
    }
    
    override var view: AnyView {
        let code = ProcessInfo.witlySetting("WITLY_CODE")
        guard code != "offline", code != "backupGone" else {
            return WitlyMadeUp.recovery(code == "offline" ? .unknown : .incomplete, backup: .unknown, isBackupLost: code == "backupGone",
                                        isToday: !WitlyRedesign.showsBoard, unclearCode: .replacesOld)
        }
        let isFirst = code == "first"
        return WitlyMadeUp.recovery(isFirst ? .disabled : .enabled, isToday: !WitlyRedesign.showsBoard, unclearCode: isFirst ? .first : .replacesOld)
    }
}

/// There is a code that this phone doesn't have.
final class WitlyMadeUpRecoveryEnterScreen: WitlyMadeUpScreen {
    override class var name: String {
        "recoveryEnter"
    }
    
    override var view: AnyView {
        WitlyMadeUp.recovery(.incomplete)
    }
}

/// The code was changed on another device, or this phone never had it.
final class WitlyMadeUpRecoveryNotHereScreen: WitlyMadeUpScreen {
    override class var name: String {
        "recoveryNotHere"
    }
    
    override var view: AnyView {
        WitlyMadeUp.recovery(.enabled, savedCopy: .missing)
    }
}

/// Offline, or before the homeserver has answered: no heading.
final class WitlyMadeUpRecoveryNoAnswerScreen: WitlyMadeUpScreen {
    override class var name: String {
        "recoveryNoAnswer"
    }
    
    override var view: AnyView {
        WitlyMadeUp.recovery(.enabled, savedCopy: .unknown)
    }
}

final class WitlyMadeUpRecoveryNotConfirmedScreen: WitlyMadeUpScreen {
    override class var name: String {
        "recoveryNotConfirmed"
    }
    
    override var view: AnyView {
        WitlyMadeUp.recovery(.enabled, isCodeConfirmed: false)
    }
}

final class WitlyMadeUpRecoveryNotConfirmedEnterScreen: WitlyMadeUpScreen {
    override class var name: String {
        "recoveryNotConfirmedEnter"
    }
    
    override var view: AnyView {
        WitlyMadeUp.recovery(.incomplete, isCodeConfirmed: false)
    }
}

/// How a code looks while it shows. In the app that needs Face ID or the passcode first.
final class WitlyMadeUpRecoveryShownScreen: WitlyMadeUpScreen {
    override class var name: String {
        "recoveryShown"
    }
    
    override var view: AnyView {
        let page = WitlyPage(title: WitlySetting.recovery.title) {
            WitlyBoardGroup {
                WitlyShownRecoveryCode(code: .init(rawValue: "MADE UPMA DEUP MADE UPMA DEUP MADE UPMA DEUP")) { } onHide: { }
                    .padding(.top, WitlyTokens.Space.insideRowHorizontal)
            }
        }
        return WitlyMadeUp.page(page, keeping: ())
    }
}

/// The user hasn't kept the code yet. "Show my code" shows an invented one.
class WitlyMadeUpRecoveryNotKeptScreen: WitlyMadeUpScreen {
    override class var name: String {
        "recoveryNotKept"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startKeepingCode()
        return WitlyMadeUp.recovery(.enabled)
    }
}

final class WitlyMadeUpRecoveryNotKeptTodayScreen: WitlyMadeUpRecoveryNotKeptScreen {
    override static var name: String {
        "recoveryNotKeptToday"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startKeepingCode()
        return WitlyMadeUp.recovery(.enabled, isToday: true)
    }
}

/// Three seconds after "Show my code" the connection comes back. The server is asked for three seconds without an answer, and four seconds later it
/// gives the one of `WITLY_ANSWER`: `yes`, `gone` (it has no backup) or `outdated` (the code has been replaced, and nothing about the backup).
/// Without the setting it never does. With `WITLY_KEPT=0` the user hasn't kept the code yet. Also in today's look.
final class WitlyMadeUpRecoveryReconnectsScreen: WitlyMadeUpScreen {
    override static var name: String {
        "recoveryReconnects"
    }
    
    override var view: AnyView {
        WitlyMadeUp.startKeepingCode()
        if ProcessInfo.witlySetting("WITLY_KEPT") != "0" {
            WitlyCodeReminder.madeUp = nil
        }
        return WitlyMadeUp.recoveryThatReconnects(answer: ProcessInfo.witlySetting("WITLY_ANSWER"), isToday: !WitlyRedesign.showsBoard)
    }
}

private extension WitlyMadeUp {
    static func recoveryThatReconnects(answer: String?, isToday: Bool) -> AnyView {
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.enabled)
        let keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.enabled)
        let network = CurrentValueSubject<NetworkMonitorReachability, Never>(.reachable)
        let savedCopy = CurrentValueSubject<WitlySavedRecoveryCode.Copy, Never>(.works)
        let controller = SecureBackupControllerMock(.init(witlyIsBackupLost: false))
        controller.recoveryState = recoveryState.asCurrentValuePublisher()
        controller.keyBackupState = keyBackupState.asCurrentValuePublisher()
        controller.witlyHasBackupOnServer = true
        let clientProxy = clientProxy
        clientProxy.secureBackupController = controller
        let viewModel = SecureBackupScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                    chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL,
                                                    witlyAskAgainTime: .seconds(1), witlyAnswerTime: .seconds(3),
                                                    witlyNetwork: network.asCurrentValuePublisher())
        Task {
            while !viewModel.context.witlyIsCodeShown {
                try? await Task.sleep(for: .milliseconds(100))
            }
            try? await Task.sleep(for: .seconds(3))
            controller.witlyIsBackupOnServerClosure = {
                try? await Task.sleep(for: .seconds(60))
                return nil
            }
            network.send(.unreachable)
            network.send(.reachable)
            try? await Task.sleep(for: .seconds(7))
            switch answer {
            case "yes":
                controller.witlyIsBackupOnServerClosure = { true }
            case "gone":
                controller.witlyIsBackupOnServerClosure = {
                    controller.witlyHasBackupOnServer = false
                    controller.witlyIsBackupLost = true
                    keyBackupState.send(.unknown)
                    return false
                }
            case "outdated":
                savedCopy.send(.missing)
                recoveryState.send(.enabled) // As after the sync that brings the news of another code.
            default:
                break
            }
        }
        if isToday {
            return page(SecureBackupScreen(context: viewModel.context, recoveryCodeClient: clientProxy), keeping: viewModel)
        }
        return page(WitlyRecoveryScreen(context: viewModel.context, clientProxy: clientProxy, recoveryStorage: RecoveryStorage(isPending: false)) { _ in savedCopy.value },
                    keeping: viewModel)
    }
}

// MARK: - Blocked people

/// A name, a number, and somebody of whom neither is known.
final class WitlyMadeUpBlockedScreen: WitlyMadeUpScreen {
    override class var name: String {
        "blocked"
    }
    
    override var view: AnyView {
        WitlyMadeUp.blocked([.init(userID: "@instagram_1001:made.up", displayName: "Robin Vale"), .init(userID: "@whatsapp_447700900142:made.up"),
                             .init(userID: "@whatsapp_lid-1002:made.up")])
    }
}

/// In Witly, in the other app, or both. Needs `WITLY_BLOCK=1`, and `WITLY_BRIDGE` says how the bridges answer.
class WitlyMadeUpBlockedInAppsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "blockedInApps"
    }
    
    override var view: AnyView {
        WitlyMadeUp.blocked(WitlyMadeUp.clientProxyWithBlockedPeople)
    }
}

/// The same, where a question takes every tap for eight seconds, once it opens and once it was answered. For UI tests that tap twice.
final class WitlyMadeUpBlockedInAppsSlowScreen: WitlyMadeUpBlockedInAppsScreen {
    override class var name: String {
        "blockedInAppsSlow"
    }
    
    override var view: AnyView {
        AnyView(super.view.environment(\.witlyQuestionRest, .seconds(8)))
    }
}

final class WitlyMadeUpBlockedNobodyScreen: WitlyMadeUpScreen {
    override class var name: String {
        "blockedNobody"
    }
    
    override var view: AnyView {
        WitlyMadeUp.blocked([])
    }
}

// MARK: - Account and devices

/// `WITLY_EMAIL` gives it a longer address: `usual`, `wide` or `long`.
final class WitlyMadeUpAccountScreen: WitlyMadeUpScreen {
    /// For the width of an iPhone SE, at the usual text size.
    nonisolated static let emails = [
        // Beside the label, though it takes more than half of the row.
        "usual": "christopher@example.com",
        // On a line of its own.
        "wide": "christopher.fernsby@mail.example.com",
        // On several.
        "long": "christopher.fernsby.karaoke.nights@madeupbakery.example.com"
    ]
    
    override class var name: String {
        "account"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        guard let email = ProcessInfo.witlySetting("WITLY_EMAIL").flatMap({ Self.emails[$0] }) else { return super.answers }
        return super.answers.merging(["GET /auth/v1/user": .init(WitlyMadeUp.userAnswer(email: email))]) { $1 }
    }
    
    override var view: AnyView {
        let parameters = WitlyMadeUp.boardParameters()
        let board = WitlyBoardCoordinator(parameters: parameters)
        let viewModel = WitlyAccountManagementScreenViewModel(accountService: parameters.accountService, canDeleteAccount: true)
        return WitlyMadeUp.page(board.accountPage(viewModel.context), keeping: [board, viewModel] as [Any])
    }
}

extension WitlyMadeUp {
    /// With `WITLY_LOG_OUT=codeUnclear` nobody knows whether a new recovery code counts, and with `codeUnseen` it counts and nobody has seen it. With
    /// `First` at the end of both there was no code before. With `WITLY_CODE=unseen` as well "Show my code" shows an invented one. Nil with any other
    /// setting.
    static var newCodeToLogOutWith: SecureBackupControllerMock? {
        guard let setting = ProcessInfo.witlySetting("WITLY_LOG_OUT"), setting.hasPrefix("codeUn") else { return nil }
        let secureBackupController = SecureBackupControllerMock(.init())
        let code: WitlyUnclearCode = setting.hasSuffix("First") ? .first : .replacesOld
        if setting.hasPrefix("codeUnseen") {
            secureBackupController.witlyUnseenCode = code
            if ProcessInfo.witlySetting("WITLY_CODE") == "unseen" {
                startKeepingCode()
            }
        } else {
            secureBackupController.witlyUnclearCode = code
        }
        return secureBackupController
    }
}

/// The app with You open. Log out on its page Account looks for unsent messages for as long as it ever does, and then asks.
/// With `WITLY_LOG_OUT=noCode` it asks at once, and there is no recovery code. With `noBackup` the backup is off as well. With `openedOffline`
/// the app was opened without a connection, so nobody knows about the recovery, and the backup isn't finished. With `backupOff` this is the only
/// device, its backup is switched off, and a new code starts one, which takes ten seconds. With `backupGone` it is the only one too, and the phone
/// takes its backup for a working one, but the server has none. With `codeFails` and `codeRefused` this is the only device, its backup runs, and no
/// new code comes: there is no connection, or the server refuses it. For `codeUnclear` and `codeUnseen` see `WitlyMadeUp.newCodeToLogOutWith`.
final class WitlyMadeUpLogOutScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "logOut"
    }
    
    override var route: AppRoute? {
        .settings
    }
    
    override var isOffline: Bool {
        ProcessInfo.witlySetting("WITLY_LOG_OUT") == "openedOffline"
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        let setting = ProcessInfo.witlySetting("WITLY_LOG_OUT")
        clientProxy.isOnlyDeviceLeftReturnValue = .success(isOffline || setting == "backupOff" || setting == "backupGone" || setting == "codeFails" || setting == "codeRefused")
        guard !isOffline else {
            clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .unknown, witlyHasCodeOnPhone: true, witlyIsBackedUp: false))
            return clientProxy
        }
        guard setting != "backupOff", setting != "backupGone" else {
            let isGone = setting == "backupGone"
            let secureBackupController = SecureBackupControllerMock(.init(recoveryState: isGone ? .enabled : .disabled, keyBackupState: isGone ? .enabled : .unknown,
                                                                          witlyIsBackupSwitchedOff: !isGone, witlyIsBackupOnServer: !isGone,
                                                                          witlyNewCodeStartsBackup: true))
            secureBackupController.waitForKeyBackupUploadUploadStateSubjectClosure = { await WitlyMadeUp.backUp(reporting: $0) }
            let isOnServer = secureBackupController.witlyIsBackupOnServerClosure
            secureBackupController.witlyIsBackupOnServerClosure = { [weak secureBackupController] in
                secureBackupController?.witlyIsBackupLost = isGone // As `SecureBackupController` knows from this answer on.
                return await isOnServer?()
            }
            clientProxy.secureBackupController = secureBackupController
            return clientProxy
        }
        guard setting != "codeFails", setting != "codeRefused" else {
            let secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled))
            secureBackupController.activateRecoveryKeyClosure = { .failure(setting == "codeFails" ? .witlyNotConnected : .failedActivatingRecoveryKey) }
            clientProxy.secureBackupController = secureBackupController
            return clientProxy
        }
        guard setting != "noCode", setting != "noBackup" else {
            clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: setting == "noCode" ? .enabled : .unknown))
            return clientProxy
        }
        if let secureBackupController = WitlyMadeUp.newCodeToLogOutWith {
            clientProxy.secureBackupController = secureBackupController
            return clientProxy
        }
        clientProxy.secureBackupController = SecureBackupControllerMock(.init())
        clientProxy.witlyUnsentMessageCountClosure = {
            try? await Task.sleep(for: .seconds(8))
            return 0
        }
        return clientProxy
    }
}

/// The app without a recovery code. With `WITLY_BACKUP=off` that is so because the user has switched the backup off, and then nothing
/// offers a code. With `gone` there is a code, but the server has lost the backup, and with `goneWithoutCode` both are missing. `WitlyBackupUITests` looks for it in Chats and in You.
final class WitlyMadeUpNoCodeScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "noCode"
    }
    
    private var isGone: Bool {
        ProcessInfo.witlySetting("WITLY_BACKUP") == "gone"
    }
    
    override var recoveryState: SecureBackupRecoveryState {
        isGone ? .incomplete : .disabled
    }
    
    /// Nobody keeps the screen itself.
    private static var cancellable: AnyCancellable?
    
    /// As `UserSession` does it, so that the notices go once the backup runs again.
    override func securityState(of clientProxy: ClientProxyMock) -> CurrentValuePublisher<SessionSecurityState, Never> {
        let subject = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .verified, recoveryState: recoveryState))
        Self.cancellable = clientProxy.secureBackupController.recoveryState.sink {
            subject.send(.init(verificationState: .verified, recoveryState: $0))
        }
        return subject.asCurrentValuePublisher()
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        guard !isGone else {
            clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .incomplete, keyBackupState: .unknown,
                                                                                  witlyIsBackupOnServer: false, witlyIsBackupLost: true))
            return clientProxy
        }
        let isOff = ProcessInfo.witlySetting("WITLY_BACKUP") == "off"
        let isGoneToo = ProcessInfo.witlySetting("WITLY_BACKUP") == "goneWithoutCode"
        let controller = SecureBackupControllerMock(.init(recoveryState: .disabled, keyBackupState: isOff || isGoneToo ? .unknown : .enabled,
                                                          witlyIsBackupSwitchedOff: isOff, witlyIsBackupOnServer: !isGoneToo))
        if isGoneToo {
            controller.witlyHasBackupOnServer = false // It was asked at the start.
        }
        clientProxy.secureBackupController = controller
        return clientProxy
    }
}

/// The app on the second day: there is a recovery code, and the user hasn't kept it yet.
final class WitlyMadeUpKeepCodeScreen: WitlyMadeUpAppScreen {
    override static var name: String {
        "keepCode"
    }
    
    override var clientProxy: ClientProxyMock {
        WitlyMadeUp.startKeepingCode()
        let clientProxy = super.clientProxy
        clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .enabled, keyBackupState: .enabled))
        return clientProxy
    }
}

class WitlyMadeUpDevicesScreen: WitlyMadeUpScreen {
    override class var name: String {
        "devices"
    }
    
    var pendingSignOut: WitlyDeviceSignOut? {
        nil
    }
    
    var list: WitlyDevicesViewState.List {
        .loaded(WitlyMadeUp.devices)
    }
    
    var confirmedDevices: WitlyConfirmedDevices {
        .known(["MADEUP", "MADEUPTOO"])
    }
    
    /// "Sign out all other devices" finds none any more, and the next list is without them: only then does the page say that they are gone.
    override var answers: [String: WitlyMadeUpAnswer] {
        var gone = WitlyMadeUpAnswer("{}", status: 404)
        gone.changes = ["GET /devices": Self.onlyThisAnswer]
        return super.answers.merging(["POST /devices/sign-out-others": gone]) { $1 }
    }
    
    fileprivate static let onlyThisAnswer: WitlyMadeUpAnswer =
        #"{"devices": [{"device_id": "MADEUP", "name": "iPhone 17", "last_active_at": null, "this_device": true}]}"#
    
    override var view: AnyView {
        let confirmedDevices = confirmedDevices
        let signIn = WitlyMadeUpSignInAgain()
        let viewModel = WitlyDevicesViewModel(ownDeviceID: "MADEUP", service: AGChatAPIClient(session: WitlySession()),
                                              confirmedDevices: { confirmedDevices }, signInAgain: { await signIn.ask(toSignOut: $0) },
                                              initialState: .init(list: list, asksWhatIsUnknown: ProcessInfo.witlySetting("WITLY_FROM") == "question",
                                                                  bindings: .init(pendingSignOut: pendingSignOut)))
        return WitlyMadeUp.page(WitlyMadeUpSignInAgainView(signIn: signIn, page: page(viewModel)), keeping: viewModel)
    }
    
    func page(_ viewModel: WitlyDevicesViewModel) -> AnyView {
        AnyView(WitlyYourDevicesScreen(context: viewModel.context) { }.witlyMadeUpDowns())
    }
}

/// The page for signing in over Your devices. Nobody can sign in there, so only "Not now" closes it.
@Observable
private final class WitlyMadeUpSignInAgain {
    var viewModel: WitlyOnboardingAuthViewModel?
    @ObservationIgnored private var answer: CheckedContinuation<Bool, Never>?
    
    func ask(toSignOut request: WitlyDeviceSignOut) async -> Bool {
        viewModel = WitlyOnboardingAuthViewModel(presentationAnchor: UIWindow(), intent: .signIn, words: .signInAgain(toSignOut: request)) { _ in
            .words(.otherAccount())
        }
        return await withCheckedContinuation { answer = $0 }
    }
    
    func notNow() {
        viewModel = nil
        answer?.resume(returning: false)
        answer = nil
    }
}

private struct WitlyMadeUpSignInAgainView: View {
    let signIn: WitlyMadeUpSignInAgain
    let page: AnyView
    
    var body: some View {
        page.fullScreenCover(isPresented: .init { signIn.viewModel != nil } set: { _ in }) {
            if let viewModel = signIn.viewModel {
                ElementNavigationStack {
                    WitlyOnboardingAuthScreen(context: viewModel.context) { signIn.notNow() }
                }
            }
        }
    }
}

/// The other device isn't confirmed.
class WitlyMadeUpDevicesNotConfirmedScreen: WitlyMadeUpDevicesScreen {
    override class var name: String {
        "devicesNotConfirmed"
    }
    
    override var confirmedDevices: WitlyConfirmedDevices {
        .known(["MADEUP"])
    }
}

/// The same on today's page.
final class WitlyMadeUpDevicesNotConfirmedTodayScreen: WitlyMadeUpDevicesNotConfirmedScreen {
    override static var name: String {
        "devicesNotConfirmedToday"
    }
    
    override func page(_ viewModel: WitlyDevicesViewModel) -> AnyView {
        AnyView(WitlyDevicesScreen(context: viewModel.context))
    }
}

/// This phone isn't confirmed itself, so it can't tell.
class WitlyMadeUpDevicesThisNotConfirmedScreen: WitlyMadeUpDevicesScreen {
    override class var name: String {
        "devicesThisNotConfirmed"
    }
    
    override var confirmedDevices: WitlyConfirmedDevices {
        .notThisOne
    }
}

/// The same on today's page.
final class WitlyMadeUpDevicesThisNotConfirmedTodayScreen: WitlyMadeUpDevicesThisNotConfirmedScreen {
    override static var name: String {
        "devicesThisNotConfirmedToday"
    }
    
    override func page(_ viewModel: WitlyDevicesViewModel) -> AnyView {
        AnyView(WitlyDevicesScreen(context: viewModel.context))
    }
}

/// The homeserver doesn't say which devices are confirmed.
class WitlyMadeUpDevicesNoAnswerScreen: WitlyMadeUpDevicesScreen {
    override class var name: String {
        "devicesNoAnswer"
    }
    
    override var confirmedDevices: WitlyConfirmedDevices {
        .noAnswer
    }
}

/// The same on today's page.
final class WitlyMadeUpDevicesNoAnswerTodayScreen: WitlyMadeUpDevicesNoAnswerScreen {
    override static var name: String {
        "devicesNoAnswerToday"
    }
    
    override func page(_ viewModel: WitlyDevicesViewModel) -> AnyView {
        AnyView(WitlyDevicesScreen(context: viewModel.context))
    }
}

/// Two other devices that only the time tells apart.
final class WitlyMadeUpDevicesTwinsScreen: WitlyMadeUpDevicesScreen {
    override static var name: String {
        "devicesTwins"
    }
    
    override var list: WitlyDevicesViewState.List {
        .loading
    }
    
    override var confirmedDevices: WitlyConfirmedDevices {
        .known(["MADEUP", "MADEUPTOO", "MADEUPTHREE"])
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /devices": #"""
        {"devices": [{"device_id": "MADEUP", "name": "iPhone 17", "last_active_at": null, "this_device": true},
                     {"device_id": "MADEUPTOO", "name": "iPhone 16", "last_active_at": "2026-03-02T14:32:00Z", "this_device": false},
                     {"device_id": "MADEUPTHREE", "name": "iPhone 16", "last_active_at": "2026-03-02T09:05:00Z", "this_device": false}]}
        """#]) { $1 }
    }
}

final class WitlyMadeUpDevicesOnlyThisScreen: WitlyMadeUpDevicesScreen {
    override class var name: String {
        "devicesOnlyThis"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /devices": Self.onlyThisAnswer]) { $1 }
    }
}

/// The server doesn't answer.
final class WitlyMadeUpDevicesFailedScreen: WitlyMadeUpDevicesScreen {
    override class var name: String {
        "devicesFailed"
    }
    
    override var list: WitlyDevicesViewState.List {
        .failed(.other)
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /devices": .init("{}", status: 503)]) { $1 }
    }
}

/// The question before a device is signed out. With `WITLY_DEVICE=long` the device has so long a name that the question has to scroll on an
/// iPhone SE with the largest text.
final class WitlyMadeUpDevicesSignOutScreen: WitlyMadeUpDevicesScreen {
    override class var name: String {
        "devicesSignOut"
    }
    
    override var pendingSignOut: WitlyDeviceSignOut? {
        guard ProcessInfo.witlySetting("WITLY_DEVICE") == "long" else { return .one(WitlyMadeUp.devices[1]) }
        let name = "the old iPad Air in the kitchen that all of us use for recipes, films and homework, and that Grandma takes along when she goes to the lake in summer"
        return .one(.init(id: "MADEUPTOO", name: name, lastActiveAt: nil, isThisDevice: false))
    }
}

/// The server signs out another device only after a new sign-in, so "Sign out" leads to "Sign in again first".
class WitlyMadeUpDevicesSignInAgainScreen: WitlyMadeUpDevicesScreen {
    override class var name: String {
        "devicesSignInAgain"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let refusal = WitlyMadeUpAnswer(#"{"detail": {"code": "sign_in_required", "message": "made-up"}}"#, status: 403)
        return super.answers.merging(["DELETE /devices/MADEUPTOO": refusal, "POST /devices/sign-out-others": refusal]) { $1 }
    }
}

/// The same on today's page.
final class WitlyMadeUpDevicesSignInAgainTodayScreen: WitlyMadeUpDevicesSignInAgainScreen {
    override static var name: String {
        "devicesSignInAgainToday"
    }
    
    override func page(_ viewModel: WitlyDevicesViewModel) -> AnyView {
        AnyView(WitlyDevicesScreen(context: viewModel.context))
    }
}

// MARK: - Delete account

/// What changes. From here every step works, with Google as the way to sign in.
final class WitlyMadeUpDeleteAccountScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccount"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.explain)
    }
}

/// The same, but the sign-in fails.
final class WitlyMadeUpDeleteAccountNotSignedInScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountNotSignedIn"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.explain, service: .init(signInFailure: .reauthFailed))
    }
}

/// The same, but the server refuses in the end.
final class WitlyMadeUpDeleteAccountRejectedScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountRejected"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.explain, service: .init(failure: .rejected))
    }
}

final class WitlyMadeUpDeleteAccountCheckScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountCheck"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.explain, page: .check)
    }
}

/// The first step, with the box for the password.
final class WitlyMadeUpDeleteAccountPasswordScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountPassword"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.reauthenticate, method: .password(email: "sam@example.com"))
    }
}

final class WitlyMadeUpDeleteAccountFailedScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountFailed"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.reauthenticate, failure: .reauthFailed)
    }
}

final class WitlyMadeUpDeleteAccountOfflineScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountOffline"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.explain, page: .check, failure: .networkUnavailable)
    }
}

final class WitlyMadeUpDeleteAccountConfirmEmptyScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountConfirmEmpty"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.confirm)
    }
}

/// The second step, with DELETE typed.
final class WitlyMadeUpDeleteAccountConfirmScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountConfirm"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.confirm, typed: WitlyAccountDeletionScreenViewState.confirmationPhrase)
    }
}

final class WitlyMadeUpDeleteAccountDeletingScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountDeleting"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.deleting)
    }
}

final class WitlyMadeUpDeleteAccountDoneScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountDone"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.deleted)
    }
}
#endif

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

// The pages behind the Board that remove, block, lock, sign out and delete. Each stands by itself, on the view model of today's
// page, and none of them can reach a server or an account.

private extension WitlyMadeUp {
    static var kept: Any?
    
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
    
    static func recovery(_ state: SecureBackupRecoveryState, isCodeConfirmed: Bool = true,
                         savedCopy: WitlySavedRecoveryCode.Copy = .works) -> AnyView {
        let controller = SecureBackupControllerMock()
        controller.keyBackupState = CurrentValueSubject<SecureBackupKeyBackupState, Never>(.enabled).asCurrentValuePublisher()
        controller.recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(state).asCurrentValuePublisher()
        let viewModel = SecureBackupScreenViewModel(secureBackupController: controller, userIndicatorController: UserIndicatorControllerMock(),
                                                    chatBackupDetailsURL: AppSettings.volatile().chatBackupDetailsURL)
        return page(WitlyRecoveryScreen(context: viewModel.context, clientProxy: clientProxy, recoveryStorage: RecoveryStorage(isPending: !isCodeConfirmed),
                                        checkSavedCopy: { _ in savedCopy }),
                    keeping: viewModel)
    }
    
    static func blocked(_ people: [UserProfile]) -> AnyView {
        let clientProxy = clientProxy
        clientProxy.ignoredUsersPublisher = .init(people.map(\.id))
        clientProxy.profileForClosure = { id in .success(people.first { $0.id == id } ?? UserProfile(userID: id)) }
        let viewModel = BlockedUsersScreenViewModel(hideProfiles: false, userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                                    userIndicatorController: UserIndicatorControllerMock())
        return page(WitlyBlockedPeopleScreen(context: viewModel.context), keeping: viewModel)
    }
    
    static let devices = [WitlyDevice(id: "MADEUP", name: "iPhone 17", lastActiveAt: nil, isThisDevice: true),
                          WitlyDevice(id: "MADEUPTOO", name: "iPad Air", lastActiveAt: .now.addingTimeInterval(-86400), isThisDevice: false)]
    
    static func deletion(_ step: WitlyAccountDeletionStep) -> AnyView {
        let viewModel = WitlyAccountDeletionScreen_Previews.viewModel(at: step)
        if step == .confirm {
            viewModel.state.bindings.confirmation = WitlyAccountDeletionScreenViewState.confirmationPhrase
        }
        if step == .reauthenticate {
            viewModel.state.methods = [.password(email: "alex@example.com")]
            viewModel.state.selectedMethod = viewModel.state.methods.first
        }
        return page(WitlyDeleteAccountScreen(context: viewModel.context), keeping: viewModel)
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

/// The account of WhatsApp is gone completely, and its chats are still there. They stay when it is removed.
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
                WitlyShownRecoveryCode(code: .init(rawValue: "MADE UPMA DEUP MADE UPMA DEUP MADE UPMA DEUP")) { }
                    .padding(.top, WitlyTokens.Space.insideRowHorizontal)
            }
        }
        return WitlyMadeUp.page(page, keeping: ())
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

final class WitlyMadeUpBlockedNobodyScreen: WitlyMadeUpScreen {
    override class var name: String {
        "blockedNobody"
    }
    
    override var view: AnyView {
        WitlyMadeUp.blocked([])
    }
}

// MARK: - Account and devices

final class WitlyMadeUpAccountScreen: WitlyMadeUpScreen {
    override class var name: String {
        "account"
    }
    
    override var view: AnyView {
        let parameters = WitlyMadeUp.boardParameters()
        let board = WitlyBoardCoordinator(parameters: parameters)
        let viewModel = WitlyAccountManagementScreenViewModel(accountService: parameters.accountService, canDeleteAccount: true)
        return WitlyMadeUp.page(board.accountPage(viewModel.context), keeping: [board, viewModel] as [Any])
    }
}

/// The app with You open. Log out on its page Account looks for unsent messages for as long as it ever does, and then asks.
/// With `WITLY_LOG_OUT=noCode` it asks at once, and there is no recovery code.
final class WitlyMadeUpLogOutScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "logOut"
    }
    
    override var route: AppRoute? {
        .settings
    }
    
    override var clientProxy: ClientProxyMock {
        let clientProxy = super.clientProxy
        clientProxy.isOnlyDeviceLeftReturnValue = .success(false)
        guard ProcessInfo.witlySetting("WITLY_LOG_OUT") != "noCode" else {
            clientProxy.secureBackupController = SecureBackupControllerMock(.init(recoveryState: .disabled))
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
    
    override var view: AnyView {
        let viewModel = WitlyDevicesViewModel(service: AGChatAPIClient(session: WitlySession()),
                                              initialState: .init(list: list, bindings: .init(pendingSignOut: pendingSignOut)))
        return WitlyMadeUp.page(WitlyYourDevicesScreen(context: viewModel.context) { }, keeping: viewModel)
    }
}

final class WitlyMadeUpDevicesOnlyThisScreen: WitlyMadeUpDevicesScreen {
    override class var name: String {
        "devicesOnlyThis"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /devices": #"{"devices": [{"device_id": "MADEUP", "name": "iPhone 17", "last_active_at": null, "this_device": true}]}"#]) { $1 }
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

/// The question before a device is signed out.
final class WitlyMadeUpDevicesSignOutScreen: WitlyMadeUpDevicesScreen {
    override class var name: String {
        "devicesSignOut"
    }
    
    override var pendingSignOut: WitlyDeviceSignOut? {
        .one(WitlyMadeUp.devices[1])
    }
}

// MARK: - Delete account

final class WitlyMadeUpDeleteAccountScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccount"
    }
    
    override var view: AnyView {
        WitlyMadeUp.deletion(.explain)
    }
}

/// The first step, with the box for the password, from its end.
final class WitlyMadeUpDeleteAccountPasswordScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountPassword"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUp.deletion(.reauthenticate).defaultScrollAnchor(.bottom))
    }
}

/// The second step, with DELETE typed, from its end.
final class WitlyMadeUpDeleteAccountConfirmScreen: WitlyMadeUpScreen {
    override class var name: String {
        "deleteAccountConfirm"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUp.deletion(.confirm).defaultScrollAnchor(.bottom))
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI
import UserNotifications

extension WitlyMadeUp {
    /// The Board's data for the invented account. Everything else about it comes from `WitlyMadeUpServer`.
    static func boardParameters(recoveryState: SecureBackupRecoveryState = .enabled, isCodeConfirmed: Bool = true,
                                savedCopy: WitlySavedRecoveryCode.Copy = .works, hasLock: Bool = true,
                                clientProxy: ClientProxyMock = WitlyMadeUp.clientProxy, userSettings: UserSettings = .mock(),
                                alerts: UNAuthorizationStatus = .authorized) -> WitlyBoardCoordinatorParameters {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy, userSettings: userSettings))
        userSession.sessionSecurityStatePublisher = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .verified, recoveryState: recoveryState))
            .asCurrentValuePublisher()
        let notificationCenter = UserNotificationCenterMock()
        notificationCenter.authorizationStatusReturnValue = alerts
        let appLockService = AppLockServiceMock.mock(pinCode: hasLock ? "2023" : nil, biometryType: .faceID)
        return .init(navigationStackCoordinator: NavigationStackCoordinator(),
                     userSession: userSession,
                     appLockService: appLockService,
                     analytics: AnalyticsServiceMock(.init()),
                     assistant: .inert(styleControls: .init(showsFlirting: userSettings.app.witlyFlirtingEnabledPublisher),
                                       loadCredits: { try await AGChatAPIClient(session: WitlySession()).getCredits() }),
                     isBugReportServiceEnabled: true,
                     userIndicatorController: UserIndicatorControllerMock(),
                     notificationCenter: notificationCenter,
                     recoveryStorage: RecoveryStorage(isPending: !isCodeConfirmed),
                     checkSavedCopy: { _ in savedCopy },
                     readMarksDefaults: nil)
    }
    
    /// In place of the keychain, which a simulator may not let the app read.
    nonisolated struct RecoveryStorage: WitlyRecoveryStoragePendingIndicating {
        let isPending: Bool
        
        func isStoragePending(for userID: String, deviceID: String) -> Bool {
            isPending
        }
        
        func markStoragePending(for userID: String, deviceID: String) throws { }
        
        func clearStoragePending(for userID: String, deviceID: String) { }
    }
    
    /// The invented account with a status, and with one chat that has its own rule.
    /// - Parameter pairs: the rule of chats with one person, if it isn't that of groups.
    static func accountProxy(status: UserStatus.Raw?, rule: RoomNotificationModeProxy = .allMessages, pairs: RoomNotificationModeProxy? = nil,
                             canAlertForMentionsOnly: Bool = true) -> ClientProxyMock {
        let settings = NotificationSettingsProxyMock(with: .init(defaultRoomMode: rule))
        if let pairs {
            settings.getDefaultRoomNotificationModeIsEncryptedIsOneToOneClosure = { _, isOneToOne in isOneToOne ? pairs : rule }
        }
        settings.canPushEncryptedEventsToDeviceReturnValue = canAlertForMentionsOnly
        settings.getRoomsWithUserDefinedRulesReturnValue = chats.filter(\.isMuted).map(\.id)
        settings.getUserDefinedRoomNotificationModeRoomIdReturnValue = .mute
        let clientProxy: ClientProxyMock = WitlyMadeUp.clientProxy
        clientProxy.notificationSettings = settings
        clientProxy.userProfilePublisher = .init(UserProfile(userID: me.id, displayName: me.name, status: .init(raw: status, call: nil)))
        clientProxy.ignoredUsersPublisher = .init([])
        return clientProxy
    }
    
    /// How the backend describes an app, as its health check writes it (`bridge_health.py` in AGChat).
    nonisolated enum Bridge: CaseIterable {
        case connected
        case bringingIn
        /// The connection broke, and the bridge is trying again.
        case reconnecting
        /// The app took the sign-in back.
        case stopped
        /// The same, while the user signs in again or just after leaving that sign-in.
        case stoppedSigningIn
        /// Nobody is signed in: the account is gone completely, or it isn't known whether there was one.
        case signedOut
        /// Set up, and nobody has ever signed in.
        case neverSignedIn
        /// The same, while the user signs in for the first time or just after leaving that sign-in.
        case signingInFirst
        /// It worked before, and fails on the server.
        case notWorking
        /// It could not be set up.
        case unfinished
        /// Something that only a later version understands.
        case unheardOf
    }
    
    /// What `GET /bridges` answers. An app that isn't named was never set up.
    static func bridgesAnswer(_ bridges: KeyValuePairs<WitlyPlatform, Bridge>) -> String {
        let rows = bridges.map { platform, bridge in
            let (deploy, registration, login, remote) = switch bridge {
            case .connected: ("READY", "REGISTERED", "CONNECTED", "CONNECTED")
            case .bringingIn: ("READY", "REGISTERED", "CONNECTED", "BACKFILLING")
            case .reconnecting: ("READY", "REGISTERED", "CONNECTED", "TRANSIENT_DISCONNECT")
            case .stopped: ("READY", "REGISTERED", "LOGGED_OUT", "BAD_CREDENTIALS")
            case .stoppedSigningIn: ("READY", "REGISTERED", "LOGGING_IN", "BAD_CREDENTIALS")
            case .signedOut: ("READY", "REGISTERED", "LOGGED_OUT", "LOGGED_OUT")
            case .neverSignedIn: ("READY", "REGISTERED", "LOGGED_OUT", "NOT_PROVISIONED")
            case .signingInFirst: ("READY", "REGISTERED", "LOGGING_IN", "NOT_PROVISIONED")
            case .notWorking: ("ERROR", "REGISTERED", "CONNECTED", "CONNECTED")
            case .unfinished: ("ERROR", "PENDING", "LOGGED_OUT", "NOT_PROVISIONED")
            case .unheardOf: ("READY", "REGISTERED", "CONNECTED", "SOMETHING_NEW")
            }
            return """
            {"service": "\(platform.service.rawValue)", "deploy_status": "\(deploy)", "registration_status": "\(registration)",
             "login_status": "\(login)", "remote_state": "\(remote)", "status_stale": false}
            """
        }
        return "[\(rows.joined(separator: ", "))]"
    }
    
    static let rules = WitlyPreviewContextService(notes: [.init(kind: .instructions, text: "Never agree to plans before asking me\nKeep it short")])
}
#endif

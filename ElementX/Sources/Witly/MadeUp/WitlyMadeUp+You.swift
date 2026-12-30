//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

extension WitlyMadeUp {
    /// The Board's data for the invented account. Everything else about it comes from `WitlyMadeUpServer`.
    static func boardParameters(recoveryState: SecureBackupRecoveryState = .enabled, isCodeConfirmed: Bool = true, hasLock: Bool = true) -> WitlyBoardCoordinatorParameters {
        let userSession = UserSessionMock(.init(clientProxy: clientProxy))
        userSession.sessionSecurityStatePublisher = CurrentValueSubject<SessionSecurityState, Never>(.init(verificationState: .verified, recoveryState: recoveryState))
            .asCurrentValuePublisher()
        let notificationCenter = UserNotificationCenterMock()
        notificationCenter.authorizationStatusReturnValue = .authorized
        let appLockService = AppLockServiceMock.mock(pinCode: hasLock ? "2023" : nil, biometryType: .faceID)
        return .init(navigationStackCoordinator: NavigationStackCoordinator(),
                     userSession: userSession,
                     appSettings: .volatile(),
                     appLockService: appLockService,
                     assistant: .inert(),
                     isBugReportServiceEnabled: true,
                     userIndicatorController: UserIndicatorControllerMock(),
                     notificationCenter: notificationCenter,
                     recoveryStorage: RecoveryStorage(isPending: !isCodeConfirmed))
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
    
    /// How the backend describes an app, as its health check writes it (`bridge_health.py` in AGChat).
    enum Bridge {
        case connected
        case bringingIn
        /// The connection broke, and the bridge is trying again.
        case reconnecting
        /// The app took the sign-in back.
        case stopped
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

extension WitlyMadeUp {
    /// The Board's data for the invented account. Everything else about it comes from `WitlyMadeUpServer`.
    static func boardParameters(recoveryState: SecureBackupRecoveryState = .enabled, hasLock: Bool = true) -> WitlyBoardCoordinatorParameters {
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
                     notificationCenter: notificationCenter)
    }
    
    static let rules = WitlyPreviewContextService(notes: [.init(kind: .instructions, text: "Never agree to plans before asking me\nKeep it short")])
}
#endif

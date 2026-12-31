//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The check of `UserSessionFlowCoordinator.runLogoutFlow()` for the places that log out without it: "Forgot PIN?" on a locked
/// app, and "Sign out" on "Confirm your digital identity".
///
/// The app lock is there before any session is, so it carries this and the session is added later.
@MainActor
final class WitlyLogoutCheck {
    weak var clientProxy: ClientProxyProtocol?
    private let backupTimeout: Duration
    
    init(clientProxy: ClientProxyProtocol? = nil, backupTimeout: Duration = .seconds(10)) {
        self.clientProxy = clientProxy
        self.backupTimeout = backupTimeout
    }
    
    /// Whether the user can't get their messages back after a logout. Also `true` while that isn't known. Other devices don't
    /// count: one that was never confirmed holds no messages.
    private var losesMessages: Bool {
        guard let backup = clientProxy?.secureBackupController else { return true }
        return backup.recoveryState.value != .enabled || !Self.isBackupWorking(clientProxy)
    }
    
    /// The SDK can report a backup that is gone, after a repair of the identity that was cut off.
    static func isBackupWorking(_ clientProxy: ClientProxyProtocol?, letGo: WitlyBackupLetGo = .shared) -> Bool {
        guard let clientProxy, clientProxy.secureBackupController.keyBackupState.value == .enabled else { return false }
        return !letGo.isBackupUncertain(userID: clientProxy.userID, deviceID: clientProxy.deviceID ?? "")
    }
    
    /// What a user loses who logs out without a working recovery. "This is your only device" is only said when that is known.
    static func message(_ clientProxy: ClientProxyProtocol?, isOnlyDevice: Bool) -> String {
        let isGuess = clientProxy.map { WitlyOwnDevices.isGuess(userID: $0.userID, deviceID: $0.deviceID ?? "") } ?? true
        return if clientProxy?.secureBackupController.recoveryState.value == .disabled {
            L10n.screenSignoutRecoveryDisabledSubtitle // There is no recovery code yet.
        } else if isOnlyDevice, !isGuess {
            L10n.screenSignoutKeyBackupDisabledSubtitle
        } else {
            L10n.screenSignoutOtherVerifiedDeviceDialogContent
        }
    }
    
    /// `false` while that isn't known, such as offline.
    private func isOnlyDevice() async -> Bool {
        guard clientProxy?.secureBackupController.recoveryState.value != .disabled else { return false } // Its message doesn't depend on it.
        let check = ExpiringTaskRunner { @MainActor [weak self] in
            await self?.clientProxy?.isOnlyDeviceLeft()
        }
        guard case .success(true)? = try? await check.run(timeout: min(backupTimeout, .seconds(3))) else { return false }
        return true
    }
    
    /// Whether the keys of the newest messages are on the server. With none left to send that is known at once, also offline.
    private func isBackedUp() async -> Bool {
        let wait = ExpiringTaskRunner { @MainActor [weak self] in
            await self?.clientProxy?.secureBackupController.waitForKeyBackupUpload(uploadStateSubject: .init(.waiting))
        }
        guard case .success? = try? await wait.run(timeout: backupTimeout) else { return false }
        return true
    }
    
    /// What to show before the logout, with the words of the usual warnings. `nil` when no messages would be lost.
    /// It has no Settings button, as Settings can't be opened from there.
    func warning<ID: Hashable>(id: ID, isAfterAlert: Bool = true, logOut: @escaping () -> Void) async -> AlertInfo<ID>? {
        let isUploaded = losesMessages ? false : await isBackedUp()
        let title, message: String
        if losesMessages { // Asked again, as the last upload can show that the backup is gone.
            title = L10n.screenSignoutRecoveryDisabledTitle
            message = await Self.message(clientProxy, isOnlyDevice: isOnlyDevice())
        } else if !isUploaded {
            let isOffline = clientProxy?.homeserverReachabilityPublisher.value != .reachable
            title = isOffline ? L10n.screenSignoutKeyBackupOfflineTitle : L10n.screenSignoutKeyBackupOngoingTitle
            message = isOffline ? L10n.screenSignoutKeyBackupOfflineSubtitle : L10n.screenSignoutKeyBackupOngoingSubtitle
        } else {
            return nil
        }
        
        if isAfterAlert { // Otherwise SwiftUI dismisses it together with the alert that asked.
            try? await Task.sleep(for: .milliseconds(500))
        }
        return .init(id: id,
                     title: title,
                     message: message,
                     primaryButton: .init(title: UntranslatedL10n.screenWitlyAccountLogoutTitle, role: .destructive, action: logOut),
                     secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil))
    }
}

extension AlertInfo {
    /// The question of the Log out buttons, for the pages that log out without `runLogoutFlow()`.
    static func witlyLogOut(id: T, logOut: @escaping () -> Void) -> Self {
        .init(id: id,
              title: UntranslatedL10n.screenWitlyLogoutConfirmTitle,
              message: UntranslatedL10n.screenWitlyLogoutConfirmMessage,
              primaryButton: .init(title: UntranslatedL10n.screenWitlyAccountLogoutTitle, role: .destructive, action: logOut),
              secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil))
    }
}

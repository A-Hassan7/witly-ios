//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The check of `UserSessionFlowCoordinator.runLogoutFlow()` for "Forgot PIN?", which logs out from a locked app.
///
/// The app lock is there before any session is, so it carries this and the session is added later.
@MainActor
final class WitlyLogoutCheck {
    weak var clientProxy: ClientProxyProtocol?
    
    /// Whether the user can't get their messages back after a logout. Also `true` while that isn't known.
    private func losesMessages() async -> Bool {
        guard let clientProxy else { return true }
        if case .success(false) = await clientProxy.isOnlyDeviceLeft() {
            return false
        }
        let backup = clientProxy.secureBackupController
        return backup.recoveryState.value != .enabled || backup.keyBackupState.value != .enabled
    }
    
    /// What to show before the logout, with the words of the usual warning. `nil` when no messages would be lost.
    /// It has no Settings button, as Settings can't be opened from a locked app.
    func warning<ID: Hashable>(id: ID, logOut: @escaping () -> Void) async -> AlertInfo<ID>? {
        guard await losesMessages() else { return nil }
        
        // Otherwise SwiftUI dismisses it together with the alert that asked.
        try? await Task.sleep(for: .milliseconds(500))
        return .init(id: id,
                     title: L10n.screenSignoutRecoveryDisabledTitle,
                     message: L10n.screenSignoutRecoveryDisabledSubtitle,
                     primaryButton: .init(title: UntranslatedL10n.screenWitlyAccountLogoutTitle, role: .destructive, action: logOut),
                     secondaryButton: .init(title: L10n.actionCancel, role: .cancel, action: nil))
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Whether the recovery code that Witly made by itself is certainly saved, and whether to offer one at all. The inbox's banner and the
/// Board both ask here, so that they never disagree.
struct WitlyRecoverySaveCheck {
    enum State {
        /// Nothing is in doubt, and Matrix's own recovery state says what there is.
        case settled
        /// The first try to set recovery up still runs, so there is nothing to say yet, and nothing to offer that would compete with it.
        case settingUp
        /// There is no code because the user has switched the backup off. A new one would switch it on again, so nothing offers it.
        case switchedOff
        /// The server has lost the backup. For what starts it again see `lostBackup`.
        case backupLost
        /// Matrix may call recovery set up, but Witly could not make sure that anybody has the code. It lasts until a later try
        /// works, or the user enters or changes the code.
        case notConfirmed
    }
    
    private let clientProxy: ClientProxyProtocol
    private let storage: WitlyRecoveryStoragePendingIndicating
    private let isOnFirstTry: () -> Bool
    
    init(clientProxy: ClientProxyProtocol, storage: WitlyRecoveryStoragePendingIndicating = WitlyRecoveryStoragePendingIndicatorStore(),
         isOnFirstTry: (() -> Bool)? = nil) {
        self.clientProxy = clientProxy
        self.storage = storage
        self.isOnFirstTry = isOnFirstTry ?? { [weak controller = clientProxy.secureBackupController as? SecureBackupController] in
            controller?.witlyIsOnFirstTry == true
        }
    }
    
    var state: State {
        if isOnFirstTry() {
            return .settingUp
        }
        let controller = clientProxy.secureBackupController
        // Also when a code is in doubt. Without one, only if Witly isn't making it just now.
        if let lostBackup, lostBackup != .noCode || isCodeCertain {
            return .backupLost
        }
        if controller.witlyIsBackupSwitchedOff == true, controller.recoveryState.value == .disabled {
            return .switchedOff
        }
        return isCodeCertain ? .settled : .notConfirmed
    }
    
    /// Whether nothing is in doubt about the code that there is. Whatever `state` says.
    var isCodeCertain: Bool {
        guard let deviceID = clientProxy.deviceID else { return true }
        return !storage.isStoragePending(for: clientProxy.userID, deviceID: deviceID)
    }
    
    /// With `backupLost`: what the notices say, so that they agree with the page Recovery code.
    var lostBackup: WitlyLostBackup? {
        WitlyLostBackup(clientProxy.secureBackupController, isCodeCertain: isCodeCertain)
    }
}

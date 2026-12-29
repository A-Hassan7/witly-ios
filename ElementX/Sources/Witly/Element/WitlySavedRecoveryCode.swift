//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Confirms a new device with the recovery code that this phone still holds for the account, so that a new sign-in can
/// read the older messages without asking for anything.
///
/// Codes are only read for the user ID and homeserver that are signed in, and the homeserver's own key check then
/// decides whether one is right. Nothing is written, replaced or removed here, and no code is shown or logged.
@MainActor
struct WitlySavedRecoveryCode {
    enum Outcome {
        /// This phone holds no code of this account.
        case notSaved
        /// The verification state of the session follows.
        case confirmed
        /// Wrong, replaced elsewhere, or the homeserver can't be reached.
        case failed
    }
    
    let account: WitlyCanonicalAccount
    var recoveryCodes = WitlyRecoveryCodeStore()
    var stagedPassphrases = WitlyRecoveryPassphraseStagingStore()
    let confirm: (WitlyRecoveryCode) async -> Bool
    
    func confirmDevice() async -> Outcome {
        let codes = savedCodes()
        guard !codes.isEmpty else { return .notSaved }
        
        for code in codes {
            if await confirm(code) {
                WitlyLog.info("Confirmed this device with a saved recovery code")
                return .confirmed
            }
        }
        WitlyLog.warning("None of the \(codes.count) saved recovery codes confirmed this device")
        return .failed
    }
    
    /// The recovery code, then the passphrases that were kept because they may be the only key (`WitlySignOutCleanup`).
    /// Those are stored under the device that made them. One that was never used opens nothing.
    private func savedCodes() -> [WitlyRecoveryCode] {
        var codes = [WitlyRecoveryCode]()
        do {
            if let code = try recoveryCodes.loadCode(for: account) {
                codes.append(code)
            }
        } catch {
            WitlyLog.error("Failed reading the saved recovery code")
        }
        do {
            for deviceID in try stagedPassphrases.deviceIDs(for: account) where try stagedPassphrases.hasAttemptedMarker(for: account, deviceID: deviceID) {
                if let passphrase = try stagedPassphrases.stagedPassphrase(for: account, deviceID: deviceID) {
                    codes.append(WitlyRecoveryCode(rawValue: passphrase))
                }
            }
        } catch {
            WitlyLog.error("Failed reading the staged recovery passphrases")
        }
        return codes.reduce(into: []) { unique, code in
            if !code.rawValue.isEmpty, !unique.contains(code) {
                unique.append(code)
            }
        }
    }
}

extension WitlySavedRecoveryCode {
    init?(clientProxy: ClientProxyProtocol) {
        guard !clientProxy.userID.isEmpty, !clientProxy.homeserver.isEmpty,
              let controller = clientProxy.secureBackupController as? SecureBackupController else { return nil }
        self.init(account: WitlyCanonicalAccount(userID: clientProxy.userID, homeserverURL: clientProxy.homeserver)) {
            await controller.confirmDevice(withWitlyCode: $0)
        }
    }
}

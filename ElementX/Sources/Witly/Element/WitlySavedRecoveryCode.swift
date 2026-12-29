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
final class WitlySavedRecoveryCode {
    enum Outcome {
        /// This phone holds no code of this account.
        case notSaved
        /// The keychain can't be read now, as on a locked phone, and nothing else worked.
        case unreadable
        /// The verification state of the session follows.
        case confirmed
        /// Wrong, replaced elsewhere, or the homeserver can't be reached.
        case failed
    }
    
    let account: WitlyCanonicalAccount
    private let recoveryCodes: WitlyRecoveryCodeStoring
    private let stagedPassphrases: WitlyRecoveryPassphraseStagingStore
    private let confirm: (WitlyRecoveryCode) async -> Bool
    /// Only tells a code that wasn't tried yet from the others.
    private var triedHashes = Set<Int>()
    
    init(account: WitlyCanonicalAccount,
         recoveryCodes: WitlyRecoveryCodeStoring = WitlyRecoveryCodeStore(),
         stagedPassphrases: WitlyRecoveryPassphraseStagingStore = .init(),
         confirm: @escaping (WitlyRecoveryCode) async -> Bool) {
        self.account = account
        self.recoveryCodes = recoveryCodes
        self.stagedPassphrases = stagedPassphrases
        self.confirm = confirm
    }
    
    /// Whether the phone holds a code that wasn't tried yet, such as one that iCloud Keychain brought meanwhile.
    var hasUntriedCode: Bool {
        savedCodes().codes.contains { !triedHashes.contains($0.rawValue.hashValue) }
    }
    
    func confirmDevice() async -> Outcome {
        let (codes, isUnreadable) = savedCodes()
        
        for code in codes {
            triedHashes.insert(code.rawValue.hashValue)
            if await confirm(code) {
                WitlyLog.info("Confirmed this device with a saved recovery code")
                return .confirmed
            }
        }
        if isUnreadable {
            return .unreadable
        }
        guard !codes.isEmpty else { return .notSaved }
        WitlyLog.warning("None of the \(codes.count) saved recovery codes confirmed this device")
        return .failed
    }
    
    /// The recovery code, then the passphrases that were kept because they may be the only key (`WitlySignOutCleanup`).
    /// Those are stored under the device that made them. One that was never used opens nothing.
    private func savedCodes() -> (codes: [WitlyRecoveryCode], isUnreadable: Bool) {
        var codes = [WitlyRecoveryCode]()
        var isUnreadable = false
        do {
            if let code = try recoveryCodes.loadCode(for: account) {
                codes.append(code)
            }
        } catch {
            WitlyLog.error("Failed reading the saved recovery code")
            isUnreadable = true
        }
        do {
            for deviceID in try stagedPassphrases.deviceIDs(for: account) where try stagedPassphrases.hasAttemptedMarker(for: account, deviceID: deviceID) {
                if let passphrase = try stagedPassphrases.stagedPassphrase(for: account, deviceID: deviceID) {
                    codes.append(WitlyRecoveryCode(rawValue: passphrase))
                }
            }
        } catch {
            WitlyLog.error("Failed reading the staged recovery passphrases")
            isUnreadable = true
        }
        let unique = codes.reduce(into: [WitlyRecoveryCode]()) { unique, code in
            if !code.rawValue.isEmpty, !unique.contains(code) {
                unique.append(code)
            }
        }
        return (unique, isUnreadable)
    }
}

extension WitlySavedRecoveryCode {
    convenience init?(clientProxy: ClientProxyProtocol) {
        guard !clientProxy.userID.isEmpty, !clientProxy.homeserver.isEmpty,
              let controller = clientProxy.secureBackupController as? SecureBackupController else { return nil }
        self.init(account: WitlyCanonicalAccount(userID: clientProxy.userID, homeserverURL: clientProxy.homeserver)) {
            await controller.confirmDevice(withWitlyCode: $0)
        }
    }
}

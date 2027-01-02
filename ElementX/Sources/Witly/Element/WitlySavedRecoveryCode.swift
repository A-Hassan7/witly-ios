//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The recovery code that this phone holds for the account. It confirms a new device, so that a new sign-in can read the
/// older messages without asking for anything, and Settings shows it (`WitlyRecoveryCodeReveal`).
///
/// Codes are only read for the user ID and homeserver that are signed in, and the homeserver's own key check then
/// decides whether one is right. Nothing is written, replaced or removed here (`WitlyRecoveryCodeKeeper` does that), and
/// no code is logged.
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
    
    enum Current: Equatable {
        case works(WitlyRecoveryCode)
        /// The account's recovery has another key by now.
        case outdated
        /// No code here, or nobody could tell, as when offline.
        case unknown
    }
    
    enum Copy {
        /// Only then is the code "saved".
        case works
        /// There is none here, or it was replaced on another device.
        case missing
        /// Offline, no answer yet, or the keychain can't be read.
        case unknown
    }
    
    let account: WitlyCanonicalAccount
    private let recoveryCodes: WitlyRecoveryCodeStoring
    private let stagedPassphrases: WitlyRecoveryPassphraseStagingStore
    private let confirm: (WitlyRecoveryCode) async -> Bool
    private let check: (WitlyRecoveryCode) async -> WitlyRecoveryCodeCheck.Result
    private let isOfAnotherIdentity: (WitlyRecoveryCode) async -> Bool?
    /// Only tells a code that wasn't tried yet from the others.
    private var triedHashes = Set<Int>()
    
    init(account: WitlyCanonicalAccount,
         recoveryCodes: WitlyRecoveryCodeStoring = WitlyRecoveryCodeStore(),
         stagedPassphrases: WitlyRecoveryPassphraseStagingStore = .init(),
         confirm: @escaping (WitlyRecoveryCode) async -> Bool,
         check: @escaping (WitlyRecoveryCode) async -> WitlyRecoveryCodeCheck.Result = { _ in .unknown },
         isOfAnotherIdentity: @escaping (WitlyRecoveryCode) async -> Bool? = { _ in false }) {
        self.account = account
        self.recoveryCodes = recoveryCodes
        self.stagedPassphrases = stagedPassphrases
        self.confirm = confirm
        self.check = check
        self.isOfAnotherIdentity = isOfAnotherIdentity
    }
    
    var hasCode: Bool {
        !savedCodes().codes.isEmpty
    }
    
    /// Whether the account's own code is saved here, and not only a passphrase from a set-up that may never have counted.
    var hasAccountCode: Bool {
        (try? recoveryCodes.loadCode(for: account))?.rawValue.isEmpty == false
    }
    
    /// Whether the typed code is the one saved here, and the homeserver says that the account has another one now. Any other code may
    /// only have a typing mistake, so that is `false`, and so is an answer that isn't clear.
    func isReplaced(typed: String) async -> Bool {
        guard let code = try? recoveryCodes.loadCode(for: account), !code.rawValue.isEmpty,
              code.rawValue.filter({ !$0.isWhitespace }) == typed.filter({ !$0.isWhitespace }) else { return false }
        return await check(code) == .outdated
    }
    
    /// The code that opens the account's recovery as it is now. Changes nothing on this device or the homeserver.
    func current() async -> Current {
        let (codes, isUnreadable) = savedCodes()
        var canTell = !codes.isEmpty && !isUnreadable
        for code in codes {
            switch await check(code) {
            case .works: return .works(code)
            case .outdated: continue
            case .unknown, .notConnected: canTell = false
            }
        }
        return canTell ? .outdated : .unknown
    }
    
    /// The same for a client, which has no such code on made-up data and in tests.
    static func copy(for clientProxy: ClientProxyProtocol) async -> Copy {
        #if DEBUG
        if WitlyRecoveryCodeRevealRow.madeUpCode != nil {
            return .works
        }
        #endif
        return await WitlySavedRecoveryCode(clientProxy: clientProxy)?.copy() ?? .unknown
    }
    
    /// As `current()`, but also `.outdated` if the code clearly opens the recovery of another identity than the account has now. That is so
    /// from the new identity of a fresh start until its recovery is there. Such a code opens something, and can't confirm this device.
    /// `.unknown` if nobody can tell whose recovery it is.
    func currentToConfirm() async -> Current {
        let answer = await current()
        guard case .works(let code) = answer else { return answer }
        switch await isOfAnotherIdentity(code) {
        case true?:
            WitlyLog.warning("The saved recovery code belongs to an identity that the account doesn't have any more")
            return .outdated
        case false?: return answer
        case nil: return .unknown
        }
    }
    
    /// What a page may say about the code on this phone.
    func copy() async -> Copy {
        await copy { await current() }
    }
    
    /// Whether a code on this phone may still confirm it.
    func copyToConfirm() async -> Copy {
        await copy { await currentToConfirm() }
    }
    
    private func copy(_ current: () async -> Current) async -> Copy {
        let (codes, isUnreadable) = savedCodes()
        guard !codes.isEmpty else { return isUnreadable ? .unknown : .missing }
        return switch await current() {
        case .works: .works
        case .outdated: .missing
        case .unknown: .unknown
        }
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
        self.init(account: WitlyCanonicalAccount(userID: clientProxy.userID, homeserverURL: clientProxy.homeserver),
                  confirm: { await controller.confirmDevice(withWitlyCode: $0) },
                  codeCheck: (clientProxy as? ClientProxy)?.witlyRecoveryCodeCheck)
    }
    
    /// Asks the homeserver. Nobody can tell anything without a check.
    convenience init(account: WitlyCanonicalAccount,
                     recoveryCodes: WitlyRecoveryCodeStoring = WitlyRecoveryCodeStore(),
                     stagedPassphrases: WitlyRecoveryPassphraseStagingStore = .init(),
                     confirm: @escaping (WitlyRecoveryCode) async -> Bool,
                     codeCheck: WitlyRecoveryCodeCheck?) {
        self.init(account: account, recoveryCodes: recoveryCodes, stagedPassphrases: stagedPassphrases, confirm: confirm,
                  check: { await codeCheck?.check($0) ?? .unknown },
                  isOfAnotherIdentity: { await codeCheck?.isOfAnotherIdentity($0) })
    }
}

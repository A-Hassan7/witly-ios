//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Combine
import Foundation

nonisolated enum SecureBackupRecoveryState {
    case unknown
    case disabled
    case enabled
    /// Recovery is not set up properly, the user will need to re-enter it so we can cleanup
    /// https://github.com/element-hq/element-meta/issues/2107
    case incomplete
    case settingUp
}

nonisolated enum SecureBackupKeyBackupState {
    /// Any state where backups couldn't have been enabled but we didn't explicitly disable them on this client.
    /// For all intents and purposes, within the client, this can be treated as `disabled`.
    case unknown
    case enabling
    case enabled
    case disabling
}

/// Represents the progress towards a complete backup before logging out.
enum SecureBackupSteadyState {
    case waiting
    case uploading(uploadedKeyCount: Int, totalKeyCount: Int)
    case error
    case done
}

enum SecureBackupControllerError: Error {
    case failedEnablingBackup
    case failedDisablingBackup
    
    case failedGeneratingRecoveryKey
    case failedActivatingRecoveryKey
    case failedConfirmingRecoveryKey
    
    case failedUploadingForBackup
    
    // WITLY SEAM (new-code)
    /// The server didn't answer, and nothing was changed.
    case witlyNotConnected
    /// The connection broke off half-way, so the server may have taken the new key.
    case witlyAnswerLost
}

// sourcery: AutoMockable
protocol SecureBackupControllerProtocol {
    var recoveryState: CurrentValuePublisher<SecureBackupRecoveryState, Never> { get }
    
    var keyBackupState: CurrentValuePublisher<SecureBackupKeyBackupState, Never> { get }
    
    /// WITLY SEAM (backup-off): whether the user has switched the backup off, which matters while `recoveryState` is `disabled`: a code
    /// would switch it on again, so nothing offers one. Nil when the app can't tell. Until it has asked it counts as switched off,
    /// so that no offer comes and goes. `recoveryState` is sent again when this changes. Ask `WitlyRecoverySaveCheck`.
    var witlyIsBackupSwitchedOff: Bool? { get }
    
    /// WITLY SEAM (log-out question): whether the homeserver has lost the message backup, so that the recovery code from before opens nothing and a
    /// new one starts the backup again with every key of this phone. Only after a clear answer: nil when the app can't tell, and `false` when the
    /// user has switched the backup off. `recoveryState` is sent again when this becomes or stops being `true`.
    var witlyIsBackupLost: Bool? { get }
    
    /// WITLY SEAM (log-out question): whether the account has a recovery code, as far as the phone knows from the last sync. It is for when
    /// `recoveryState` is `unknown`, as after a start without a connection. Nil when the phone can't say. Ask `WitlyLogoutCheck.recoveryState`.
    func witlyHasCodeOnPhone() async -> Bool?
    
    /// WITLY SEAM (log-out question): whether the homeserver has a message backup. The SDK goes on with one that is gone until it has a key to
    /// upload. Once the answer is no, `keyBackupState` is `unknown`. Nil without a clear answer. Ask `WitlyLogoutCheck.isBackupOnServer`.
    func witlyIsBackupOnServer() async -> Bool?
    
    /// WITLY SEAM (log-out question): whether no backup runs here and a new recovery code would start one. That is so when the backup is switched
    /// off for the account, or gone while this phone still has every key. Nil when the server doesn't say. Ask `WitlyLogoutCheck.newCodeStartsBackup`.
    /// - Parameter asksServer: Otherwise what the last sync left on the phone counts.
    func witlyNewCodeStartsBackup(asksServer: Bool) async -> Bool?
    
    func enable() async -> Result<Void, SecureBackupControllerError>
    func disable() async -> Result<Void, SecureBackupControllerError>
    
    /// Generates a new recovery key without activating it, so it can be shown to the user first.
    func generateRecoveryKey() -> String
    /// Makes the most recently generated recovery key the active one.
    ///
    /// WITLY SEAM (new-code): after `witlyAnswerLost` the key stays the same, and the next call first asks the server whether it counts already.
    func activateRecoveryKey() async -> Result<Void, SecureBackupControllerError>
    /// Generates a recovery key (from the passphrase if given) and activates it straight away.
    func generateRecoveryKey(withPassphrase passphrase: String?) async -> Result<String, SecureBackupControllerError>
    func confirmRecoveryKey(_ key: String) async -> Result<Void, SecureBackupControllerError>
    
    /// Checks that the key unlocks the key storage, without otherwise changing the backup the way `confirmRecoveryKey` does.
    ///
    /// WITLY SEAM (new-code): `failedConfirmingRecoveryKey` only when the key was compared with the server's, otherwise `witlyNotConnected`.
    func checkRecoveryKey(_ key: String) async -> Result<Void, SecureBackupControllerError>
    
    func waitForKeyBackupUpload(uploadStateSubject: CurrentValueSubject<SecureBackupSteadyState, Never>) async -> Result<Void, SecureBackupControllerError>
}

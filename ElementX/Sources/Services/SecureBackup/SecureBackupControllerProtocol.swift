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
    /// That was so before, and the server still can't be asked.
    case witlyStillChecking
    /// A typed key didn't work, and it may be right.
    case witlyCodeUnclear
    /// It was the account's, and the server says that there is another one now.
    case witlyCodeReplaced
    // WITLY SEAM (kept-code)
    /// The key is right, but the backup on the server has another one that this phone doesn't know either. Nothing was changed.
    case witlyBackupStaysClosed
}

/// WITLY SEAM (new-code): a new key was sent, and nobody knows whether the server has taken it. The phone remembers it, also over a restart.
nonisolated enum WitlyUnclearCode: String {
    /// There was none that worked before.
    case first
    /// The one from before stops working with it.
    case replacesOld
}

// sourcery: AutoMockable
protocol SecureBackupControllerProtocol {
    var recoveryState: CurrentValuePublisher<SecureBackupRecoveryState, Never> { get }
    
    var keyBackupState: CurrentValuePublisher<SecureBackupKeyBackupState, Never> { get }
    
    /// WITLY SEAM (backup-off): whether the user has switched the backup off, which matters while `recoveryState` is `disabled`: a code
    /// would switch it on again, so nothing offers one. Nil when the app can't tell. Until it has asked it counts as switched off,
    /// so that no offer comes and goes. `recoveryState` is sent again when this changes. Ask `WitlyRecoverySaveCheck`.
    var witlyIsBackupSwitchedOff: Bool? { get }
    
    /// WITLY SEAM (log-out question): whether the homeserver has lost the message backup. The recovery code from before starts it again once it
    /// is typed, and so does a new one, each time with every key of this phone. Only after a clear answer: nil when the app can't tell, and `false` when the
    /// user has switched the backup off. `recoveryState` is sent again when this becomes or stops being `true`.
    var witlyIsBackupLost: Bool? { get }
    
    /// WITLY SEAM (lost-backup): the homeserver's last clear answer to `witlyIsBackupOnServer()`, for what is shown. Nil without one. `recoveryState`
    /// is sent again when this changes and the pages or the notices go by it. Ask `WitlyLostBackup`.
    var witlyHasBackupOnServer: Bool? { get }
    
    /// WITLY SEAM (lost-backup): the connection was gone since that answer, or the server was asked again, and it hasn't given another one. The page
    /// Recovery code sets it and takes it back. It is kept here, as the next page has to know it too. Nil as `false`.
    var witlyIsAnswerOld: Bool? { get set }
    
    /// WITLY SEAM (new-code): nil once it is known which key counts. `recoveryState` is sent again then.
    var witlyUnclearCode: WitlyUnclearCode? { get }
    
    /// WITLY SEAM (new-code): a key that was sent earlier and turned out to count. `generateRecoveryKey` forgets it.
    var witlyTakenCode: String? { get }
    
    /// WITLY SEAM (new-code): `witlyTakenCode` while nobody has seen it, and whether the one from before worked. Only since the last start: ask
    /// `WitlyLogoutCheck.newCode`.
    var witlyUnseenCode: WitlyUnclearCode? { get }
    
    /// WITLY SEAM (new-code): asks the server once which key counts, if that isn't known. `witlyUnclearCode` is nil then, if it has answered.
    func witlyCompareNewCode() async
    
    /// WITLY SEAM (new-code): somebody has seen `witlyTakenCode`, so nothing has to tell them about it any more.
    func witlyCodeWasSeen() async
    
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
    /// WITLY SEAM (new-code): after `witlyAnswerLost` the key stays the same, and the next call first asks the server whether it counts already. If it
    /// does, `witlyTakenCode` is the active one.
    func activateRecoveryKey() async -> Result<Void, SecureBackupControllerError>
    /// Generates a recovery key (from the passphrase if given) and activates it straight away.
    func generateRecoveryKey(withPassphrase passphrase: String?) async -> Result<String, SecureBackupControllerError>
    /// WITLY SEAM (kept-code): a backup that the server has is never deleted or replaced. If it has none, and nobody switched it off, this makes one
    /// that the key opens. It is a success with a key that works, also if that failed: `witlyIsBackupLost` says so then, and the app tries again.
    func confirmRecoveryKey(_ key: String) async -> Result<Void, SecureBackupControllerError>
    
    /// WITLY SEAM (kept-code): the same as `confirmRecoveryKey`, for the pages where the user only wants to know whether the key works.
    ///
    /// WITLY SEAM (new-code): here and in `confirmRecoveryKey` only a key that was compared with the server's is `failedConfirmingRecoveryKey`.
    /// Otherwise it is `witlyNotConnected` or `witlyCodeUnclear`.
    func checkRecoveryKey(_ key: String) async -> Result<Void, SecureBackupControllerError>
    
    func waitForKeyBackupUpload(uploadStateSubject: CurrentValueSubject<SecureBackupSteadyState, Never>) async -> Result<Void, SecureBackupControllerError>
}

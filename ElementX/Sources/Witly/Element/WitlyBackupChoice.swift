//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// Whether the user has switched the message backup off. The account itself holds that: the SDK writes it when the backup is
/// switched off, after it has deleted it, and takes it back when a backup is made.
///
/// The SDK follows it before it makes a backup by itself. But it keeps the key of the deleted one on the phone, and at the next
/// start it reports that one as enabled again without looking. Nothing goes into it, as the homeserver refuses.
/// `SecureBackupController` asks here before it believes that.
struct WitlyBackupChoice {
    /// What the last sync brought. Nil when there is nothing.
    let isOffOnPhone: @MainActor () async -> Bool?
    /// Nil when the homeserver doesn't say.
    let isOffOnServer: @MainActor () async -> Bool?
    /// Then "off" can come from the repair of a missing identity, which switches the backup off for a moment, and not from the user.
    let isRepairUnfinished: @MainActor () -> Bool
    /// The user has just done it. A repair of the identity that isn't finished would make a new backup at the next start.
    let switchedOff: @MainActor () -> Void
    /// Whether the account has a recovery code, from what the last sync brought. Nil when the phone can't say.
    var hasCodeOnPhone: @MainActor () async -> Bool? = { nil }
}

extension WitlyBackupChoice {
    init(client: ClientProtocol, ownKeys: WitlyOwnKeys = .init(), letGo: WitlyBackupLetGo = .shared) {
        self.init(isOffOnPhone: {
            guard let content = try? await client.accountData(eventType: WitlyOwnKeys.backupSettingType) else { return nil }
            return WitlyOwnKeys.isSwitchedOff(Data(content.utf8))
        }, isOffOnServer: {
            guard let session = try? client.session() else { return nil }
            return await ownKeys.isBackupSwitchedOff(for: session)
        }, isRepairUnfinished: {
            guard let session = try? client.session() else { return false }
            return letGo.state(for: session) != nil
        }, switchedOff: {
            guard let session = try? client.session() else { return }
            letGo.set(nil, for: session)
        }, hasCodeOnPhone: {
            do {
                // The SDK reads the same entry, but always from the homeserver.
                guard let content = try await client.accountData(eventType: WitlyRecoveryCodeCheck.defaultKeyType) else { return false }
                return WitlyRecoveryCodeCheck.isDefaultKey(Data(content.utf8))
            } catch {
                return nil
            }
        })
    }
}

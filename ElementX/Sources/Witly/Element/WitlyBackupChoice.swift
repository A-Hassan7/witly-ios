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
}

extension WitlyBackupChoice {
    init(client: ClientProtocol, ownKeys: WitlyOwnKeys = .init()) {
        self.init(isOffOnPhone: {
            guard let content = try? await client.accountData(eventType: WitlyOwnKeys.backupSettingType) else { return nil }
            return WitlyOwnKeys.isSwitchedOff(Data(content.utf8))
        }, isOffOnServer: {
            guard let session = try? client.session() else { return nil }
            return await ownKeys.isBackupSwitchedOff(for: session)
        })
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

extension SecureBackupController {
    /// The backup of an account with everything Witly adds to it: the code it keeps, the new one it holds until the homeserver has taken it, the
    /// check of a typed one, and whether the user has switched the backup off.
    convenience init(witlyClient client: ClientProtocol) {
        self.init(encryption: client.encryption(), witlyKeepCode: {
            await WitlyRecoveryCodeKeeper(client: client)?.keep($0)
            if let userID = try? client.userId() {
                await WitlyCodeReminder.codeWasKeptByHand(userID: userID)
            }
        }, witlyBackupIsCertain: {
            guard let userID = try? client.userId(), let deviceID = try? client.deviceId() else { return }
            WitlyBackupLetGo.shared.backupIsCertain(userID: userID, deviceID: deviceID)
        }, witlyBackupChoice: WitlyBackupChoice(client: client), witlyStageCode: {
            WitlyRecoveryCodeKeeper(client: client)?.stage($0)
        }, witlyCheckCode: {
            guard let session = try? client.session() else { return .unknown }
            return await WitlyRecoveryCodeCheck.compare($0, for: session)
        })
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import MatrixRustSDK
import SwiftUI

extension SecureBackupController {
    /// The backup of an account with everything Witly adds to it: the code it keeps, the new one it holds until the homeserver has taken it, the
    /// check of a typed one, what reminds the user of one that they haven't seen, and whether they have switched the backup off.
    convenience init(witlyClient client: ClientProtocol) {
        self.init(encryption: client.encryption(), witlyKeepCode: {
            await WitlyRecoveryCodeKeeper(client: client)?.keep($0)
        }, witlyBackupIsCertain: {
            guard let userID = try? client.userId(), let deviceID = try? client.deviceId() else { return }
            WitlyBackupLetGo.shared.backupIsCertain(userID: userID, deviceID: deviceID)
        }, witlyBackupChoice: WitlyBackupChoice(client: client), witlyStageCode: {
            WitlyRecoveryCodeKeeper(client: client)?.stage($0) ?? false
        }, witlyStagedCodes: {
            WitlyRecoveryCodeKeeper(client: client)?.stagedCodes()
        }, witlyCheckCode: {
            guard let session = try? client.session() else { return .unknown }
            return await WitlyRecoveryCodeCheck.compare($0, for: session)
        }, witlyIsReplaced: {
            guard let session = try? client.session() else { return false }
            let check = WitlyRecoveryCodeCheck(session: session)
            return await WitlySavedRecoveryCode(account: .init(userID: session.userId, homeserverURL: client.homeserver()),
                                                confirm: { _ in false }, check: { await check.check($0) }).isReplaced(typed: $0)
        }, witlyReportCode: { unseen in
            guard let userID = try? client.userId() else { return }
            if let unseen {
                WitlyCodeReminder.codeIsUnseen(userID: userID, endsOldCode: unseen == .replacesOld)
            } else {
                await WitlyCodeReminder.codeWasKeptByHand(userID: userID)
            }
        })
        witlyLookForNewCode()
    }
    
    static var witlyAppIsActive: some Publisher<Void, Never> {
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification).map { _ in }
    }
}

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
    /// Whether this phone is known to have had all that the recovery code opens. The SDK forgets that once it drops a backup that is gone.
    var hadEveryKey: @MainActor () -> Bool = { false }
    var setHadEveryKey: @MainActor (Bool) -> Void = { _ in }
    /// Whether the backup was made in place of a lost one, and no recovery code opens it yet. It is made first, and the connection can break off
    /// before the code is there. The SDK takes it for a working one then, also after a restart.
    var isWithoutCode: @MainActor () -> Bool = { false }
    var setIsWithoutCode: @MainActor (Bool) -> Void = { _ in }
    
    /// Whether a new recovery code was sent and the homeserver's answer got lost, see `WitlyUnclearCode`.
    var unclearCode: @MainActor () -> WitlyUnclearCode? = { nil }
    var setUnclearCode: @MainActor (WitlyUnclearCode?) -> Void = { _ in }
    
    nonisolated static func everyKeyMark(_ userID: String, _ deviceID: String) -> String {
        "witly.hadEveryKey.\(userID).\(deviceID)"
    }
    
    nonisolated static func withoutCodeMark(_ userID: String, _ deviceID: String) -> String {
        "witly.backupWithoutCode.\(userID).\(deviceID)"
    }
    
    nonisolated static func unclearCodeMark(_ userID: String, _ deviceID: String) -> String {
        "witly.unclearCode.\(userID).\(deviceID)"
    }
    
    /// On the phone, for this account and device. It is there or not, and never false.
    private static func marks(_ name: @escaping (_ userID: String, _ deviceID: String) -> String, for client: ClientProtocol,
                              in defaults: UserDefaults) -> (isSet: @MainActor () -> Bool, set: @MainActor (Bool) -> Void) {
        ({
            guard let session = try? client.session() else { return false }
            return defaults.bool(forKey: name(session.userId, session.deviceId))
        }, { isSet in
            guard let session = try? client.session() else { return }
            let mark = name(session.userId, session.deviceId)
            if !isSet {
                defaults.removeObject(forKey: mark)
            } else if !defaults.bool(forKey: mark) {
                defaults.set(true, forKey: mark)
            }
        })
    }
}

extension WitlyBackupChoice {
    init(client: ClientProtocol, ownKeys: WitlyOwnKeys = .init(), letGo: WitlyBackupLetGo = .shared, defaults: UserDefaults = .standard) {
        let everyKey = Self.marks(Self.everyKeyMark, for: client, in: defaults)
        let withoutCode = Self.marks(Self.withoutCodeMark, for: client, in: defaults)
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
        }, hadEveryKey: everyKey.isSet, setHadEveryKey: everyKey.set, isWithoutCode: withoutCode.isSet, setIsWithoutCode: withoutCode.set, unclearCode: {
            guard let session = try? client.session() else { return nil }
            return defaults.string(forKey: Self.unclearCodeMark(session.userId, session.deviceId)).flatMap(WitlyUnclearCode.init)
        }, setUnclearCode: { code in
            guard let session = try? client.session() else { return }
            defaults.set(code?.rawValue, forKey: Self.unclearCodeMark(session.userId, session.deviceId))
        })
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// Makes a new identity if the account has none.
///
/// The SDK uploads the identity only when it makes it, at the sign-up. If the connection is lost then, the phone keeps one
/// that nobody else knows. The device may count as confirmed or not, and recovery can't be set up. While the homeserver has
/// no identity it takes a new one without a password. The SDK's reset is the only call that uploads one.
///
/// Once the homeserver has the new identity, the reset also empties the default key and deletes every version of the message
/// backup. So it only runs without a default
/// key, and when no backup is left: this phone's own ones go first. The homeserver only shows the newest version, so only
/// then one shows that another phone made. An unclear answer ends the repair.
///
/// The backup that the SDK uses is deleted by the SDK, as it then also counts the keys as not backed up. It still reports that
/// backup at the next start, but notices at the first upload that it is gone, and the warning at the log-out stays true. It
/// never makes a new one by itself after that, so the repair has to, also if it ends without a new identity.
@MainActor
struct WitlyMissingIdentityRepair {
    let encryption: Encryption
    let session: Session
    let stores: WitlyFirstDeviceRecovery.Stores
    
    /// The SDK was asked to delete its backup, and there is no new one yet.
    var isUnfinished: Bool {
        stores.letGo.state(for: session) != nil
    }
    
    func isIdentityMissing() async -> Bool {
        await stores.ownKeys.isIdentityMissing(for: session)
    }
    
    func run() async -> WitlyMissingIdentity {
        await encryption.waitForE2eeInitializationTasks()
        let outcome = await replace()
        if isUnfinished {
            await makeBackupAgain(after: outcome)
        }
        return outcome
    }
    
    private func replace() async -> WitlyMissingIdentity {
        // Until then the SDK's own first upload may still be on its way.
        guard encryption.recoveryState() != .unknown, await isIdentityMissing() else { return .notMissing }
        
        var hasLetGo = false
        var deletedVersions = [String]()
        while true {
            async let defaultKey = stores.probe.fetchDefaultKeyRemoteState(homeserverURL: session.homeserverUrl, userID: session.userId, accessToken: session.accessToken)
            async let backup = stores.ownKeys.backupOrigin(for: session)
            guard await defaultKey != .indeterminate, let backup = await backup else { return .notMissing }
            guard await defaultKey == .absent else { return needsReset() }
            // Another phone can have made one meanwhile.
            guard await isIdentityMissing() else { return .notMissing }
            
            let isInUse = !hasLetGo && encryption.backupState() == .enabled
            switch backup {
            case .noBackup:
                return await makeNewIdentity()
            case .elsewhere:
                // The SDK was asked to delete its own, and it isn't sure that it knows. While there is no identity and no
                // recovery, nobody can have given it the key of this one.
                if isInUse, case .begun(let version) = stores.letGo.state(for: session) {
                    _ = await letGo(of: version)
                }
                return needsReset()
            case .thisDevice(let version, _) where isInUse || (!hasLetGo && stores.letGo.state(for: session) == .begun(version)):
                guard await letGo(of: version) else { return .notMissing }
                hasLetGo = true
            case .thisDevice(_, isEmpty: false):
                return needsReset()
            case .thisDevice(let version, isEmpty: true):
                guard !deletedVersions.contains(version), await stores.ownKeys.deleteBackup(version, for: session) else {
                    WitlyLog.error("The homeserver didn't confirm that the empty message backup of \(session.deviceId) is deleted")
                    return .notMissing
                }
                deletedVersions.append(version)
            }
        }
    }
    
    private func needsReset() -> WitlyMissingIdentity {
        WitlyLog.warning("The account has no identity, but there is a message backup or recovery that this phone can't open")
        return .needsReset
    }
    
    private func makeNewIdentity() async -> WitlyMissingIdentity {
        do {
            if let handle = try await encryption.resetIdentity() {
                await handle.cancel()
                WitlyLog.error("The homeserver wants a password for a new identity")
                return .notMissing
            }
            WitlyLog.info("Made a new identity, as the account had none")
            return .replaced
        } catch {
            WitlyLog.error("Making a new identity failed: \(WitlyFirstDeviceRecovery.kind(of: error))")
            return .notMissing
        }
    }
    
    /// The SDK deletes the version that it uses, and no other one. If the one on the homeserver is another, that stays, and
    /// nothing here can open it. The SDK only offers this together with emptying recovery, which the account doesn't have here,
    /// and with switching backups off, which is taken back. It can be repeated.
    private func letGo(of version: String) async -> Bool {
        stores.letGo.set(.begun(version), for: session)
        do {
            try await encryption.disableRecovery()
        } catch {
            WitlyLog.error("Deleting the message backup of \(session.deviceId) failed: \(WitlyFirstDeviceRecovery.kind(of: error))")
            return false
        }
        stores.letGo.set(.done, for: session)
        return await switchBackupsOn()
    }
    
    private func switchBackupsOn() async -> Bool {
        guard await stores.ownKeys.switchBackupsOn(for: session) else {
            WitlyLog.error("Switching message backups on again failed")
            return false
        }
        return true
    }
    
    /// All of the phone's keys go into the new one. What fails here is tried again later, also after a restart.
    private func makeBackupAgain(after outcome: WitlyMissingIdentity) async {
        if outcome == .replaced, encryption.backupState() == .enabled {
            stores.letGo.set(nil, for: session)
            return
        }
        let state = stores.letGo.state(for: session)
        switch await stores.ownKeys.backupOrigin(for: session) {
        case nil:
            break
        case .noBackup:
            do {
                try await encryption.enableBackups() // Switches them on, too.
                stores.letGo.set(nil, for: session)
                WitlyLog.info("Made a new message backup, as the repair had deleted the last one")
            } catch {
                WitlyLog.error("Making the message backup again failed: \(WitlyFirstDeviceRecovery.kind(of: error))")
            }
        case .thisDevice(let version, _) where state == .begun(version):
            if encryption.backupState() == .enabled { // It was never deleted.
                stores.letGo.set(nil, for: session)
            }
        case .thisDevice, .elsewhere:
            // The phone has none, and the SDK knows.
            if state == .done, await switchBackupsOn() {
                stores.letGo.set(nil, for: session)
            }
        }
    }
}

/// Remembers, from before the SDK is asked to delete its message backup, that a new one has to be made.
final nonisolated class WitlyBackupLetGo: Sendable {
    enum State: Equatable {
        /// With the version that the homeserver showed. Whether the SDK did it isn't sure.
        case begun(String)
        case done
    }
    
    static let shared = WitlyBackupLetGo()
    
    private nonisolated(unsafe) let defaults: UserDefaults
    
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }
    
    func state(for session: Session) -> State? {
        defaults.string(forKey: Self.key(session.userId, session.deviceId)).map { $0.isEmpty ? .done : .begun($0) }
    }
    
    func set(_ state: State?, for session: Session) {
        let value: String? = switch state {
        case .begun(let version): version
        case .done: ""
        case nil: nil
        }
        defaults.set(value, forKey: Self.key(session.userId, session.deviceId))
    }
    
    /// Whether the SDK may still report a message backup that is gone. It notices only when it has a key to upload.
    func isBackupUncertain(userID: String, deviceID: String) -> Bool {
        defaults.string(forKey: Self.key(userID, deviceID))?.isEmpty == false
    }
    
    /// The SDK got the key of the account's backup, and uploads all keys of the phone to it. Or the user has switched it off.
    func backupIsCertain(userID: String, deviceID: String) {
        guard isBackupUncertain(userID: userID, deviceID: deviceID) else { return }
        defaults.removeObject(forKey: Self.key(userID, deviceID))
    }
    
    static func key(_ userID: String, _ deviceID: String) -> String {
        "witly.backupLetGo.\(userID).\(deviceID)"
    }
}

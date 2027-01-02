//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// Whether the account still uses the identity and the message backup of this device, by asking the homeserver.
///
/// The SDK's states only say what this phone remembers. Another phone may have reset the identity or switched recovery off
/// while this one was closed or offline. A missing default key doesn't show it: Tuwunel gives the same answer for one that was
/// emptied as for one that never existed. A backup does, as the SDK signs every new one with the device that made it, and with
/// the identity if the phone has its keys. A reset that was begun on this phone and not finished has thrown those away.
///
/// Only whether the homeserver lists these signatures is checked. They are not verified, except for `confirmedDevices`.
nonisolated struct WitlyOwnKeys: Sendable {
    var send: @Sendable (URLRequest) async throws -> (Data, URLResponse) = {
        // The request carries the access token, so it only ever goes to the homeserver itself.
        try await URLSession.witly.data(for: $0, delegate: WitlyMatrix4SDefaultKeyRemoteProbe.RejectRedirects())
    }
    
    /// Also `false` when the homeserver doesn't say.
    /// - Parameter masterKey: The public part of the identity's master key, as this phone knows it.
    func areCurrent(for session: Session, masterKey: String?) async -> Bool {
        guard let masterKey else { return false }
        async let isIdentityCurrent = isCurrent(masterKey, session)
        async let backup = answer(session, "room_keys/version")
        
        guard await isIdentityCurrent, case .content(let data) = await backup,
              let backup = try? JSONDecoder().decode(Backup.self, from: data) else { return false }
        return backup.isSigned(by: masterKey, session)
    }
    
    /// Whether the account has no message backup and nobody switched them off.
    func isBackupToBeMade(for session: Session, masterKey: String?) async -> Bool {
        guard let masterKey, case .notFound = await answer(session, "room_keys/version"), await isCurrent(masterKey, session) else { return false }
        return await isBackupSwitchedOff(for: session) == false
    }
    
    /// Whether the homeserver clearly says that the account has no identity: it knows this device and lists none of an identity's three keys.
    func isIdentityMissing(for session: Session) async -> Bool {
        guard case .content(let data) = await answer(session, "keys/query", method: "POST", body: ["device_keys": [session.userId: [String]()]]),
              let keys = try? JSONDecoder().decode(AccountKeys.self, from: data) else { return false }
        return keys.deviceKeys[session.userId]?[session.deviceId] != nil
            && [keys.masterKeys, keys.selfSigningKeys, keys.userSigningKeys].allSatisfy { $0?[session.userId] == nil }
    }
    
    enum AccountIdentity: Equatable {
        case masterKey(String)
        case missing
    }
    
    /// The account's identity as the homeserver has it. Nil when it doesn't say, also when it doesn't know this device.
    func accountIdentity(for session: Session) async -> AccountIdentity? {
        await accountIdentityAndMaker(for: session)?.identity
    }
    
    /// Also whether this device made it, which shows by its signature of the master key.
    func accountIdentityAndMaker(for session: Session) async -> (identity: AccountIdentity, isMadeHere: Bool)? {
        guard case .content(let data) = await answer(session, "keys/query", method: "POST", body: ["device_keys": [session.userId: [String]()]]),
              let keys = try? JSONDecoder().decode(AccountKeys.self, from: data), keys.deviceKeys[session.userId]?[session.deviceId] != nil else { return nil }
        guard let master = keys.masterKeys?[session.userId] else {
            let isMissing = [keys.selfSigningKeys, keys.userSigningKeys].allSatisfy { $0?[session.userId] == nil }
            return isMissing ? (identity: AccountIdentity.missing, isMadeHere: false) : nil
        }
        guard let values = master.keys?.values, values.count == 1, let masterKey = values.first else { return nil }
        return (identity: AccountIdentity.masterKey(masterKey), isMadeHere: master.signatures?[session.userId]?["ed25519:\(session.deviceId)"] != nil)
    }
    
    /// Whether the homeserver clearly says that the account has the identity with this master key, and that it hasn't signed this device.
    func isSignatureMissing(for session: Session, masterKey: String) async -> Bool {
        guard case .content(let data) = await answer(session, "keys/query", method: "POST", body: ["device_keys": [session.userId: [String]()]]),
              let keys = try? JSONDecoder().decode(AccountKeys.self, from: data),
              let identity = keys.masterKeys?[session.userId]?.keys, Array(identity.values) == [masterKey],
              let signingKeys = keys.selfSigningKeys?[session.userId]?.keys?.keys, !signingKeys.isEmpty,
              // Every device signs itself.
              let signatures = keys.deviceKeys[session.userId]?[session.deviceId]?.signatures?[session.userId],
              signatures["ed25519:\(session.deviceId)"] != nil else { return false }
        return signingKeys.allSatisfy { signatures[$0] == nil }
    }
    
    /// Which of the user's devices the identity with this master key has confirmed.
    ///
    /// The signatures are verified here, as the SDK does: that a server lists one is no proof.
    func confirmedDevices(for session: Session, masterKey: String) async -> WitlyConfirmedDevices {
        guard case .content(let data) = await answer(session, "keys/query", method: "POST", body: ["device_keys": [session.userId: [String]()]]),
              let content = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .noAnswer }
        
        func own(_ kind: String) -> [String: Any]? {
            (content[kind] as? [String: Any])?[session.userId] as? [String: Any]
        }
        
        guard let identity = own("master_keys")?["keys"] as? [String: String], Array(identity.values) == [masterKey],
              let selfSigning = own("self_signing_keys"), WitlySignedJSON(object: selfSigning).isSigned(by: masterKey, of: session.userId),
              let signingKeys = selfSigning["keys"] as? [String: String], signingKeys.count == 1, let signingKey = signingKeys.values.first,
              // The homeserver leaves out what it can't look up.
              let devices = own("device_keys"), devices[session.deviceId] != nil else { return .unclear }
        
        let confirmed = devices.filter { deviceID, keys in
            guard let keys = keys as? [String: Any], keys["device_id"] as? String == deviceID else { return false }
            return WitlySignedJSON(object: keys).isSigned(by: signingKey, of: session.userId)
        }
        return confirmed[session.deviceId] == nil ? .notThisOne : .known(Set(confirmed.keys))
    }
    
    enum OtherDevices {
        case oneConfirmed, noneConfirmed
        /// This one is confirmed itself, and only has to find out.
        case notNeeded
        /// This one made the identity and isn't confirmed, and no other one is.
        case onlyThisOne
        /// The homeserver doesn't list this device or an identity.
        case unclear
    }
    
    /// Whether another device could confirm this one: the account's identity has signed it, or it made that identity, which shows by
    /// its signature of the master key. Such a device has the identity's keys, also if its own confirmation got lost at the sign-up.
    /// The account's Witly AI device can't.
    /// Nil when the homeserver doesn't say.
    func otherDevices(for session: Session) async -> OtherDevices? {
        guard case .content(let data) = await answer(session, "keys/query", method: "POST", body: ["device_keys": [session.userId: [String]()]]),
              let keys = try? JSONDecoder().decode(AccountKeys.self, from: data) else { return nil }
        guard let devices = keys.deviceKeys[session.userId], let ownDevice = devices[session.deviceId],
              let identity = keys.masterKeys?[session.userId],
              let signingKeys = keys.selfSigningKeys?[session.userId]?.keys?.keys, !signingKeys.isEmpty else { return .unclear }
        
        func isConfirmed(_ device: AccountKeys.Key) -> Bool {
            signingKeys.contains { device.signatures?[session.userId]?[$0] != nil }
        }
        func madeIdentity(_ deviceID: String) -> Bool {
            identity.signatures?[session.userId]?["ed25519:\(deviceID)"] != nil
        }
        
        if isConfirmed(ownDevice) {
            return .notNeeded
        }
        let hasAnother = devices.contains { deviceID, device in
            deviceID != session.deviceId && !WitlyOwnDevices.isWitlyAIDevice(deviceID) && (isConfirmed(device) || madeIdentity(deviceID))
        }
        if hasAnother {
            return .oneConfirmed
        }
        return madeIdentity(session.deviceId) ? .onlyThisOne : .noneConfirmed
    }
    
    enum BackupOrigin: Equatable {
        case thisDevice(version: String, isEmpty: Bool)
        case elsewhere, noBackup
    }
    
    /// Who made the account's newest message backup, the only one that the homeserver shows. Nil when it doesn't say.
    func backupOrigin(for session: Session) async -> BackupOrigin? {
        switch await answer(session, "room_keys/version") {
        case .content(let data):
            guard let backup = try? JSONDecoder().decode(Backup.self, from: data) else { return nil }
            guard backup.authData.signatures[session.userId]?["ed25519:\(session.deviceId)"] != nil else { return .elsewhere }
            guard let version = backup.safeVersion else { return nil }
            return .thisDevice(version: version, isEmpty: backup.count == 0)
        case .notFound: return .noBackup
        case nil: return nil
        }
    }
    
    enum BackupOwner {
        case thisIdentity, another, noBackup
    }
    
    /// Whether the identity with this master key signed the account's newest message backup, whichever of its devices made it. Nil when the
    /// homeserver doesn't say.
    func backupOwner(for session: Session, masterKey: String) async -> BackupOwner? {
        switch await answer(session, "room_keys/version") {
        case .content(let data):
            guard let backup = try? JSONDecoder().decode(Backup.self, from: data) else { return nil }
            return backup.authData.signatures[session.userId]?["ed25519:\(masterKey)"] != nil ? .thisIdentity : .another
        case .notFound: return .noBackup
        case nil: return nil
        }
    }
    
    /// Which key opens the account's recovery. Empty if there is none, also if it was emptied. Nil when the homeserver doesn't say.
    func defaultKeyID(for session: Session) async -> String? {
        switch await answer(session, "user/\(session.userId)/account_data/\(WitlyRecoveryCodeCheck.defaultKeyType)") {
        case .content(let data): WitlyRecoveryCodeCheck.defaultKeyID(in: data) ?? ""
        case .notFound: ""
        case nil: nil
        }
    }
    
    /// Whether the homeserver confirms it. An older version, if there is one, is the account's backup from then on.
    func deleteBackup(_ version: String, for session: Session) async -> Bool {
        if case .content = await answer(session, "room_keys/version/\(version)", method: "DELETE") {
            true
        } else {
            false
        }
    }
    
    /// The SDK switches them off for the whole account when it deletes the backup that it uses.
    func switchBackupsOn(for session: Session) async -> Bool {
        let path = "user/\(session.userId)/account_data/"
        // The second one is the older name for the same.
        guard case .content = await answer(session, path + Self.backupSettingType, method: "PUT", body: ["enabled": true]),
              case .content = await answer(session, path + "m.org.matrix.custom.backup_disabled", method: "PUT", body: ["disabled": false]) else { return false }
        return true
    }
    
    enum Deletion {
        /// Something didn't hold or couldn't be checked, so the homeserver wasn't asked to.
        case notTried
        case deleted
        /// The homeserver refused, or its answer was lost. The backup may be gone.
        case unconfirmed
    }
    
    /// Deletes the account's message backup if it is empty and nobody can ever open it, so that a new one can be made.
    ///
    /// That is what stays if the app is closed after the homeserver has made the backup and before the SDK has stored its key.
    /// This device made it, so nobody else ever had the key, and this phone doesn't have it either. Only for an account's first
    /// device with an unfinished set-up. Whatever can't be checked means that nothing is deleted.
    ///
    /// Everything is asked twice, the second time at once right before the deletion, as it can have changed meanwhile.
    ///
    /// - Parameters:
    ///   - isBackupMissing: Whether the SDK of this verified device has no backup and isn't working on one, at that moment.
    ///   - hasNoDefaultKey: Whether the homeserver says that there is none.
    func deleteLockedEmptyBackup(for session: Session,
                                 masterKey: String?,
                                 isBackupMissing: @escaping @Sendable () -> Bool,
                                 hasNoDefaultKey: @escaping @Sendable () async -> Bool) async -> Deletion {
        guard let masterKey else { return .notTried }
        
        @Sendable func lockedEmptyBackup() async -> String? {
            guard isBackupMissing() else { return nil }
            async let version = emptyBackup(session, masterKey)
            async let isIdentityCurrent = isCurrent(masterKey, session)
            async let isKeyMissing = hasNoDefaultKey()
            guard await isIdentityCurrent, await isKeyMissing, let version = await version, isBackupMissing() else { return nil }
            return version
        }
        
        // A backup made between the two has another version, so it is never the one deleted.
        guard let version = await lockedEmptyBackup(), await lockedEmptyBackup() == version else { return .notTried }
        return await deleteBackup(version, for: session) ? .deleted : .unconfirmed
    }
    
    /// The version of a backup that this device made and that holds no keys.
    private func emptyBackup(_ session: Session, _ masterKey: String) async -> String? {
        guard case .content(let data) = await answer(session, "room_keys/version"),
              let backup = try? JSONDecoder().decode(Backup.self, from: data), backup.isSigned(by: masterKey, session), backup.count == 0 else { return nil }
        return backup.safeVersion
    }
    
    private func isCurrent(_ masterKey: String, _ session: Session) async -> Bool {
        guard case .content(let data) = await answer(session, "keys/query", method: "POST", body: ["device_keys": [session.userId: [String]()]]),
              let identity = try? JSONDecoder().decode(Identity.self, from: data).masterKeys[session.userId] else { return false }
        return Array(identity.keys.values) == [masterKey]
    }
    
    static let backupSettingType = "m.key_backup"
    
    /// Whether message backups are switched off for the account. Nil when the homeserver doesn't say.
    func isBackupSwitchedOff(for session: Session) async -> Bool? {
        switch await answer(session, "user/\(session.userId)/account_data/\(Self.backupSettingType)") {
        case .content(let data): Self.isSwitchedOff(data)
        case .notFound: false
        case nil: nil
        }
    }
    
    /// - Parameter setting: The content of `backupSettingType`. Nil when it says neither.
    static func isSwitchedOff(_ setting: Data) -> Bool? {
        (try? JSONDecoder().decode(BackupSetting.self, from: setting).enabled).map { !$0 }
    }
    
    /// What the homeserver has of the user's account data of this type, right now. What the SDK has can be from before.
    func accountData(_ type: String, for session: Session) async -> WitlyCodeReminder.Answer {
        switch await answer(session, "user/\(session.userId)/account_data/\(type)") {
        case .content(let data): .content(data)
        case .notFound: .missing
        case nil: .unclear
        }
    }
    
    /// Only for entries of Witly's own.
    func setAccountData(_ type: String, _ content: some Encodable & Sendable, for session: Session) async -> Bool {
        guard case .content = await answer(session, "user/\(session.userId)/account_data/\(type)", method: "PUT", body: content) else { return false }
        return true
    }
    
    /// What the homeserver's clock says, in milliseconds since 1970 and right to the second. Messages sent in Witly have its time,
    /// and those from another app the time of that app. Neither have the phone's.
    func homeserverTime(for session: Session) async -> Int64? {
        guard let (_, answer) = await ask(session, "account/whoami"), answer.statusCode == 200,
              let text = answer.value(forHTTPHeaderField: "Date") else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .gmt
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: text).map { Int64($0.timeIntervalSince1970 * 1000) }
    }
    
    private enum Answer {
        case content(Data)
        case notFound
    }
    
    /// Nil for anything but a clear answer.
    private func answer(_ session: Session, _ path: String, method: String = "GET", body: (any Encodable & Sendable)? = nil) async -> Answer? {
        guard let (data, answer) = await ask(session, path, method: method, body: body) else { return nil }
        switch answer.statusCode {
        case 200: return .content(data)
        case 404: return (try? JSONDecoder().decode(MatrixError.self, from: data).errcode) == "M_NOT_FOUND" ? .notFound : nil
        default: return nil
        }
    }
    
    private func ask(_ session: Session, _ path: String, method: String = "GET", body: (any Encodable & Sendable)? = nil) async -> (Data, HTTPURLResponse)? {
        guard let homeserver = URL(string: session.homeserverUrl), homeserver.scheme == "https" else { return nil }
        
        var request = URLRequest(url: homeserver.appending(path: "_matrix/client/v3/\(path)"))
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONEncoder().encode(body)
        }
        
        guard let (data, response) = try? await send(request), let answer = response as? HTTPURLResponse else { return nil }
        return (data, answer)
    }
    
    private struct AccountKeys: Decodable {
        /// Both by user ID, the devices also by device ID.
        let deviceKeys: [String: [String: Key]]
        let masterKeys: [String: Key]?
        let selfSigningKeys: [String: Key]?
        let userSigningKeys: [String: Key]?
        
        struct Key: Decodable {
            /// By key ID.
            let keys: [String: String]?
            /// By user ID and key ID.
            let signatures: [String: [String: String]]?
        }
        
        enum CodingKeys: String, CodingKey {
            case deviceKeys = "device_keys"
            case masterKeys = "master_keys"
            case selfSigningKeys = "self_signing_keys"
            case userSigningKeys = "user_signing_keys"
        }
    }
    
    private struct Identity: Decodable {
        /// By user ID.
        let masterKeys: [String: Key]
        
        struct Key: Decodable {
            let keys: [String: String]
        }
        
        enum CodingKeys: String, CodingKey {
            case masterKeys = "master_keys"
        }
    }
    
    private struct Backup: Decodable {
        let version: String?
        let count: Int?
        let authData: AuthData
        
        /// As it becomes a part of a URL.
        var safeVersion: String? {
            version?.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil ? version : nil
        }
        
        /// Whether signatures of the device and of the identity are listed. They are not verified.
        func isSigned(by masterKey: String, _ session: Session) -> Bool {
            let signatures = authData.signatures[session.userId] ?? [:]
            return signatures["ed25519:\(session.deviceId)"] != nil && signatures["ed25519:\(masterKey)"] != nil
        }
        
        struct AuthData: Decodable {
            /// By user ID and key ID.
            let signatures: [String: [String: String]]
        }
        
        enum CodingKeys: String, CodingKey {
            case version, count
            case authData = "auth_data"
        }
    }
    
    private struct BackupSetting: Decodable {
        let enabled: Bool
    }
    
    private struct MatrixError: Decodable {
        let errcode: String
    }
}

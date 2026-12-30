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
              let signatures = try? JSONDecoder().decode(Backup.self, from: data).authData.signatures[session.userId] else { return false }
        return signatures["ed25519:\(session.deviceId)"] != nil && signatures["ed25519:\(masterKey)"] != nil
    }
    
    /// Whether the account has no message backup and nobody switched them off.
    func isBackupToBeMade(for session: Session, masterKey: String?) async -> Bool {
        guard let masterKey, case .notFound = await answer(session, "room_keys/version"), await isCurrent(masterKey, session) else { return false }
        return await !isBackupSwitchedOff(session)
    }
    
    /// Whether the homeserver clearly says that the account has no identity: it knows this device and lists no master key.
    func isIdentityMissing(for session: Session) async -> Bool {
        guard case .content(let data) = await answer(session, "keys/query", body: ["device_keys": [session.userId: [String]()]]),
              let keys = try? JSONDecoder().decode(AccountKeys.self, from: data) else { return false }
        return keys.deviceKeys[session.userId]?[session.deviceId] != nil && keys.masterKeys?[session.userId] == nil
    }
    
    enum BackupOrigin: Equatable {
        case thisDevice(isEmpty: Bool)
        case elsewhere, noBackup
    }
    
    /// Who made the account's message backup. Nil when the homeserver doesn't say.
    func backupOrigin(for session: Session) async -> BackupOrigin? {
        switch await answer(session, "room_keys/version") {
        case .content(let data):
            guard let backup = try? JSONDecoder().decode(Backup.self, from: data) else { return nil }
            guard backup.authData.signatures[session.userId]?["ed25519:\(session.deviceId)"] != nil else { return .elsewhere }
            return .thisDevice(isEmpty: backup.count == 0)
        case .notFound: return .noBackup
        case nil: return nil
        }
    }
    
    private func isCurrent(_ masterKey: String, _ session: Session) async -> Bool {
        guard case .content(let data) = await answer(session, "keys/query", body: ["device_keys": [session.userId: [String]()]]),
              let identity = try? JSONDecoder().decode(Identity.self, from: data).masterKeys[session.userId] else { return false }
        return Array(identity.keys.values) == [masterKey]
    }
    
    private func isBackupSwitchedOff(_ session: Session) async -> Bool {
        switch await answer(session, "user/\(session.userId)/account_data/m.key_backup") {
        case .content(let data): (try? JSONDecoder().decode(BackupSetting.self, from: data).enabled) != true
        case .notFound: false
        case nil: true
        }
    }
    
    private enum Answer {
        case content(Data)
        case notFound
    }
    
    /// Nil for anything but a clear answer.
    private func answer(_ session: Session, _ path: String, body: [String: [String: [String]]]? = nil) async -> Answer? {
        guard let homeserver = URL(string: session.homeserverUrl), homeserver.scheme == "https" else { return nil }
        
        var request = URLRequest(url: homeserver.appending(path: "_matrix/client/v3/\(path)"))
        request.timeoutInterval = 30
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? JSONEncoder().encode(body)
        }
        
        guard let (data, response) = try? await send(request) else { return nil }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return .content(data)
        case 404: return (try? JSONDecoder().decode(MatrixError.self, from: data).errcode) == "M_NOT_FOUND" ? .notFound : nil
        default: return nil
        }
    }
    
    private struct AccountKeys: Decodable {
        /// Both by user ID, the devices also by device ID.
        let deviceKeys: [String: [String: Key]]
        let masterKeys: [String: Key]?
        
        struct Key: Decodable { }
        
        enum CodingKeys: String, CodingKey {
            case deviceKeys = "device_keys"
            case masterKeys = "master_keys"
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
        let count: Int?
        let authData: AuthData
        
        struct AuthData: Decodable {
            /// By user ID and key ID.
            let signatures: [String: [String: String]]
        }
        
        enum CodingKeys: String, CodingKey {
            case count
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

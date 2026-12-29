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
/// emptied as for one that never existed. A backup does, as the SDK signs every new one with the device that made it.
nonisolated struct WitlyOwnKeys: Sendable {
    struct Phone {
        /// The public part of the identity's master key. Nil if the phone knows none.
        let masterKey: String?
        let isBackupEnabled: Bool
    }
    
    var send: @Sendable (URLRequest) async throws -> (Data, URLResponse) = {
        // The request carries the access token, so it only ever goes to the homeserver itself.
        try await URLSession.witly.data(for: $0, delegate: WitlyMatrix4SDefaultKeyRemoteProbe.RejectRedirects())
    }
    
    /// Also `false` when the homeserver doesn't say.
    func areCurrent(for session: Session, phone: Phone) async -> Bool {
        guard let masterKey = phone.masterKey else { return false }
        async let identity = answer(session, "keys/query", body: ["device_keys": [session.userId: [String]()]])
        async let backup = answer(session, "room_keys/version")
        
        guard case .content(let data) = await identity,
              let identity = try? JSONDecoder().decode(Identity.self, from: data),
              identity.masterKeys[session.userId].map({ Array($0.keys.values) }) == [masterKey] else { return false }
        
        switch await backup {
        case .content(let data):
            guard let signatures = try? JSONDecoder().decode(Backup.self, from: data).authData.signatures else { return false }
            return signatures[session.userId]?["ed25519:\(session.deviceId)"] != nil
        case .notFound:
            // Then the SDK's set-up makes one, unless the phone remembers one that somebody deleted, or backups were switched off.
            guard !phone.isBackupEnabled else { return false }
            return await !isBackupSwitchedOff(session)
        case nil:
            return false
        }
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
        let authData: AuthData
        
        struct AuthData: Decodable {
            /// By user ID and key ID.
            let signatures: [String: [String: String]]
        }
        
        enum CodingKeys: String, CodingKey {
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

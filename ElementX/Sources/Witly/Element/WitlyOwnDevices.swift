//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// Whether another device of the user holds message keys, which decides what a logout warns about.
///
/// The SDK counts every device with keys (`isLastDevice`) and has no list of them. That includes the account's
/// "Witly AI" device, which can't give the user their messages back. So this asks the homeserver for the same devices.
nonisolated struct WitlyOwnDevices: Sendable {
    var send: @Sendable (URLRequest) async throws -> (Data, URLResponse) = {
        // The request carries the access token, so it only ever goes to the homeserver itself.
        try await URLSession.witly.data(for: $0, delegate: WitlyMatrix4SDefaultKeyRemoteProbe.RejectRedirects())
    }
    
    /// The backend gives every account at most one: `WITLYAI` plus 10 random characters.
    static func isWitlyAIDevice(_ deviceID: String) -> Bool {
        deviceID.wholeMatch(of: /WITLYAI[A-Z0-9]{10}/) != nil
    }
    
    /// Also `true` when the homeserver doesn't say: a warning too many is better than losing messages without one.
    func isOnlyDevice(_ session: Session) async -> Bool {
        guard let deviceIDs = await deviceIDs(of: session) else {
            WitlyLog.warning("Couldn't ask for the user's devices, so this one counts as the only one")
            return true
        }
        return deviceIDs.allSatisfy { $0 == session.deviceId || Self.isWitlyAIDevice($0) }
    }
    
    /// The devices with keys.
    private func deviceIDs(of session: Session) async -> [String]? {
        guard let homeserver = URL(string: session.homeserverUrl), homeserver.scheme == "https" else { return nil }
        
        var request = URLRequest(url: homeserver.appending(path: "_matrix/client/v3/keys/query"))
        request.httpMethod = "POST"
        request.timeoutInterval = 5
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(["device_keys": [session.userId: [String]()]])
        
        guard let (data, response) = try? await send(request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let answer = try? JSONDecoder().decode(Answer.self, from: data) else { return nil }
        return answer.deviceKeys[session.userId].map { Array($0.keys) }
    }
    
    private struct Answer: Decodable {
        /// By user ID and device ID.
        let deviceKeys: [String: [String: Keys]]
        
        struct Keys: Decodable { }
        
        enum CodingKeys: String, CodingKey {
            case deviceKeys = "device_keys"
        }
    }
}

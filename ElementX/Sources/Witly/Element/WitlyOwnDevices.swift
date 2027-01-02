//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK
import os

/// The user's devices with keys, by asking the homeserver, as the SDK gives the app no list of them.
///
/// It decides what a logout warns about: the SDK counts every such device (`isLastDevice`), also the account's "Witly AI"
/// device, which can't give the user their messages back. And it shows when there is a new Witly AI device
/// (`WitlyAIDeviceKeeper`).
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
        let deviceIDs = await keys(of: session)?.keys
        Self.setIsGuess(deviceIDs == nil, userID: session.userId, deviceID: session.deviceId)
        guard let deviceIDs else {
            WitlyLog.warning("Couldn't ask for the user's devices, so this one counts as the only one")
            return true
        }
        return deviceIDs.allSatisfy { $0 == session.deviceId || Self.isWitlyAIDevice($0) }
    }
    
    /// `false` unless the homeserver has clearly said so.
    @MainActor
    static func isSurelyOnlyDevice(_ clientProxy: ClientProxyProtocol) async -> Bool {
        guard case .success(true) = await clientProxy.isOnlyDeviceLeft() else { return false }
        return !isGuess(userID: clientProxy.userID, deviceID: clientProxy.deviceID ?? "")
    }
    
    /// The devices of which the homeserver last didn't say whether they are the only one.
    private static let guesses = OSAllocatedUnfairLock(initialState: Set<[String]>())
    
    /// Whether the last answer of `isOnlyDevice` was only the careful one. Then "This is your only device" may not be true.
    static func isGuess(userID: String, deviceID: String) -> Bool {
        guesses.withLock { $0.contains([userID, deviceID]) }
    }
    
    static func setIsGuess(_ isGuess: Bool, userID: String, deviceID: String) {
        guesses.withLock { guesses in
            if isGuess {
                guesses.insert([userID, deviceID])
            } else {
                guesses.remove([userID, deviceID])
            }
        }
    }
    
    /// The Ed25519 key of each device by device ID, empty if it has none. Nil when the homeserver doesn't say.
    func keys(of session: Session) async -> [String: String]? {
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
        guard let devices = answer.deviceKeys[session.userId] else { return nil }
        return Dictionary(uniqueKeysWithValues: devices.map { deviceID, device in (deviceID, device.keys?["ed25519:\(deviceID)"] ?? "") })
    }
    
    private struct Answer: Decodable {
        /// By user ID and device ID.
        let deviceKeys: [String: [String: Device]]
        
        struct Device: Decodable {
            /// By algorithm and device ID.
            let keys: [String: String]?
        }
        
        enum CodingKeys: String, CodingKey {
            case deviceKeys = "device_keys"
        }
    }
}

extension TimelineItemSendFailure.VerifiedUser {
    /// The failure without the user themselves, unless there is nothing else in it. "Send message anyway" is about other people,
    /// and must not accept a device or a new identity of the user along the way.
    nonisolated func witlyWithoutOwnUser(_ ownUserID: String) -> Self {
        switch self {
        case .hasUnsignedDevice(let devices):
            let others = devices.filter { $0.key != ownUserID }
            return others.isEmpty ? self : .hasUnsignedDevice(devices: others)
        case .changedIdentity(let users):
            let others = users.filter { $0 != ownUserID }
            return others.isEmpty ? self : .changedIdentity(users: others)
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CryptoKit
import Foundation

/// An object that the homeserver gives out with signatures, such as the keys of a device.
nonisolated struct WitlySignedJSON {
    let object: [String: Any]
    
    /// Whether a key of an identity really signed this.
    /// - Parameter key: The public part in unpadded base64, which is also how such a key is called.
    func isSigned(by key: String, of userID: String) -> Bool {
        guard let signatures = (object["signatures"] as? [String: Any])?[userID] as? [String: Any],
              let signature = (signatures["ed25519:\(key)"] as? String).flatMap(Self.data),
              let publicKey = Self.data(key).flatMap({ try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }),
              let signed = Self.canonical(object.filter { !["signatures", "unsigned"].contains($0.key) }) else { return false }
        return publicKey.isValidSignature(signature, for: Data(signed.utf8))
    }
    
    /// What is signed is the object in exactly one form: without spaces, and with its keys sorted by their code points.
    static func canonical(_ value: Any) -> String? {
        switch value {
        case let object as [String: Any]:
            var members: [String] = []
            for (key, value) in object.sorted(by: { $0.key.unicodeScalars.lexicographicallyPrecedes($1.key.unicodeScalars) }) {
                guard let key = canonical(key), let value = canonical(value) else { return nil }
                members.append("\(key):\(value)")
            }
            return "{\(members.joined(separator: ","))}"
        case let list as [Any]:
            var items: [String] = []
            for item in list {
                guard let item = canonical(item) else { return nil }
                items.append(item)
            }
            return "[\(items.joined(separator: ","))]"
        default:
            guard value is String || value is NSNumber || value is NSNull,
                  let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes]) else { return nil }
            return String(data: data, encoding: .utf8)
        }
    }
    
    private static func data(_ unpadded: String) -> Data? {
        Data(base64Encoded: unpadded + String(repeating: "=", count: (4 - unpadded.count % 4) % 4))
    }
}

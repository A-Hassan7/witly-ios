//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CommonCrypto
import CryptoKit
import Foundation
import MatrixRustSDK
import Synchronization

/// Whether a saved code opens the account's recovery as it is now.
///
/// It only reads. The SDK's own way (`recover`) also signs the device again and restarts the key backup, which is too
/// much for opening a page. So this compares the code with the key's description on the homeserver, as the Matrix spec
/// says (`m.secret_storage.v1.aes-hmac-sha2`). Nothing about the code is sent or logged.
nonisolated struct WitlyRecoveryCodeCheck: Sendable {
    enum Result {
        case works
        case outdated
        /// An answer that says nothing. Except for `compare` also without one.
        case unknown
        /// Only `compare` says so.
        case notConnected
    }
    
    /// The content of the user's account data of this type. Nil when the homeserver didn't give it.
    let accountData: @Sendable (_ type: String) async -> Data?
    
    @concurrent
    func check(_ code: WitlyRecoveryCode) async -> Result {
        await check(code, pointer: accountData(Self.defaultKeyType))
    }
    
    @concurrent
    private func check(_ code: WitlyRecoveryCode, pointer: Data?) async -> Result {
        guard let pointer,
              let keyID = try? JSONDecoder().decode(DefaultKey.self, from: pointer).key,
              let content = await accountData("m.secret_storage.key.\(keyID)"),
              let description = try? JSONDecoder().decode(KeyDescription.self, from: content) else { return .unknown }
        return description.isOpened(by: code.rawValue).map { $0 ? .works : .outdated } ?? .unknown
    }
    
    /// As `check`, for an account that may have no code at all: then this one opens nothing either.
    @concurrent
    func check(_ code: WitlyRecoveryCode, defaultKey: @Sendable () async -> WitlyMatrix4SDefaultKeyRemoteState) async -> Result {
        let pointer = await accountData(Self.defaultKeyType)
        guard pointer.map(Self.namesNoKey) != true else { return .outdated }
        let result = await check(code, pointer: pointer)
        guard result == .unknown else { return result }
        return await defaultKey() == .absent ? .outdated : .unknown
    }
    
    static func compare(_ code: String, for session: Session, urlSession: URLSession = .witly) async -> Result {
        let connection = Connection()
        let check = WitlyRecoveryCodeCheck(session: session, urlSession: urlSession) { connection.isLost.withLock { $0 = true } }
        let result = await check.check(.init(rawValue: code)) {
            guard !connection.isLost.withLock(\.self) else { return .indeterminate }
            return await WitlyMatrix4SDefaultKeyRemoteProbe().fetchDefaultKeyRemoteState(homeserverURL: session.homeserverUrl, userID: session.userId,
                                                                                         accessToken: session.accessToken)
        }
        return result == .unknown && connection.isLost.withLock(\.self) ? .notConnected : result
    }
    
    private final class Connection: Sendable {
        let isLost = Mutex(false)
    }
    
    static let defaultKeyType = "m.secret_storage.default_key"
    
    /// Whether this content of `defaultKeyType` names a key. It is emptied when the recovery is switched off.
    static func isDefaultKey(_ content: Data) -> Bool {
        defaultKeyID(in: content) != nil
    }
    
    static func defaultKeyID(in content: Data) -> String? {
        try? JSONDecoder().decode(DefaultKey.self, from: content).key
    }
    
    /// Whether the homeserver has emptied it, as an entry of an account can't be deleted. Anything that isn't such an entry says nothing.
    private static func namesNoKey(_ content: Data) -> Bool {
        (try? JSONSerialization.jsonObject(with: content)) is [String: Any] && defaultKeyID(content) == nil
    }
    
    /// The ID of the key that it names.
    static func defaultKeyID(_ content: Data) -> String? {
        (try? JSONDecoder().decode(DefaultKey.self, from: content).key).flatMap { $0.isEmpty ? nil : $0 }
    }
    
    private struct DefaultKey: Decodable {
        let key: String
    }
    
    struct KeyDescription: Decodable {
        struct Passphrase: Decodable {
            let algorithm: String
            let salt: String
            let iterations: UInt32
            let bits: Int?
        }
        
        let algorithm: String
        let iv: String?
        let mac: String?
        let passphrase: Passphrase?
        
        /// Nil when the description can't tell.
        func isOpened(by code: String) -> Bool? {
            guard algorithm == "m.secret_storage.v1.aes-hmac-sha2",
                  let iv = iv.flatMap(Self.decodeBase64), iv.count == kCCBlockSizeAES128,
                  let mac = mac.flatMap(Self.decodeBase64) else { return nil }
            var keys = [Self.decodeRecoveryKey(code)]
            if let passphrase {
                guard passphrase.algorithm == "m.pbkdf2", passphrase.bits ?? 256 == 256, 1...10_000_000 ~= passphrase.iterations else { return nil }
                keys.append(Self.deriveKey(from: code, passphrase))
            }
            return keys.compactMap { $0 }.contains { Self.matches($0, iv: iv, mac: mac) }
        }
        
        private static func matches(_ key: Data, iv: Data, mac: Data) -> Bool {
            let derived = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: key), salt: Data(count: 32), info: Data(), outputByteCount: 64)
                .withUnsafeBytes { Data($0) }
            guard let encrypted = encryptZeros(key: derived.prefix(32), iv: iv) else { return false }
            return HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: encrypted, using: SymmetricKey(data: derived.suffix(32)))
        }
        
        /// 32 zero bytes with AES-256 in counter mode.
        private static func encryptZeros(key: Data, iv: Data) -> Data? {
            var cryptor: CCCryptorRef?
            guard CCCryptorCreateWithMode(CCOperation(kCCEncrypt), CCMode(kCCModeCTR), CCAlgorithm(kCCAlgorithmAES), CCPadding(ccNoPadding),
                                          [UInt8](iv), [UInt8](key), key.count, nil, 0, 0, CCModeOptions(kCCModeOptionCTR_BE),
                                          &cryptor) == kCCSuccess else { return nil }
            defer { CCCryptorRelease(cryptor) }
            var output = [UInt8](repeating: 0, count: 32)
            var count = 0
            guard CCCryptorUpdate(cryptor, [UInt8](repeating: 0, count: 32), 32, &output, 32, &count) == kCCSuccess, count == 32 else { return nil }
            return Data(output)
        }
        
        private static func deriveKey(from code: String, _ passphrase: Passphrase) -> Data? {
            let code = Array(code.utf8CString.dropLast())
            let salt = [UInt8](passphrase.salt.utf8)
            var key = [UInt8](repeating: 0, count: 32)
            let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), code, code.count, salt, salt.count,
                                              CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), passphrase.iterations, &key, key.count)
            return status == kCCSuccess ? Data(key) : nil
        }
        
        /// A key as the SDK shows it: Base58 of two fixed bytes, the 32 bytes of the key, and one that makes the XOR of all zero.
        private static func decodeRecoveryKey(_ code: String) -> Data? {
            let alphabet = Array("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")
            let digits = code.filter { !$0.isWhitespace }
            guard digits.count <= 64 else { return nil }
            var bytes = [UInt8](repeating: 0, count: 35)
            for digit in digits {
                guard var carry = alphabet.firstIndex(of: digit) else { return nil }
                for index in bytes.indices.reversed() {
                    carry += Int(bytes[index]) * 58
                    bytes[index] = UInt8(carry & 0xFF)
                    carry >>= 8
                }
                guard carry == 0 else { return nil }
            }
            guard bytes.starts(with: [0x8B, 0x01]), bytes.reduce(0, ^) == 0 else { return nil }
            return Data(bytes[2..<34])
        }
        
        /// Matrix leaves the padding out, some clients don't.
        private static func decodeBase64(_ string: String) -> Data? {
            let digits = string.prefix { $0 != "=" }
            return Data(base64Encoded: digits + String(repeating: "=", count: (4 - digits.count % 4) % 4))
        }
    }
}

nonisolated extension WitlyRecoveryCodeCheck {
    /// - Parameter onNoConnection: the homeserver couldn't be reached at all.
    init(session: Session, urlSession: URLSession = .witly, onNoConnection: @escaping @Sendable () -> Void = { }) {
        accountData = { type in
            guard let homeserver = URL(string: session.homeserverUrl), homeserver.scheme == "https" else { return nil }
            let url = homeserver.appending(path: "_matrix/client/v3/user")
                .appending(component: session.userId)
                .appending(component: "account_data")
                .appending(component: type)
            var request = URLRequest(url: url)
            request.timeoutInterval = 5
            request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
            // The request carries the access token, so it only ever goes to the homeserver itself.
            do {
                let (data, response) = try await urlSession.data(for: request, delegate: WitlyMatrix4SDefaultKeyRemoteProbe.RejectRedirects())
                return (response as? HTTPURLResponse)?.statusCode == 200 ? data : nil
            } catch {
                onNoConnection()
                return nil
            }
        }
    }
}

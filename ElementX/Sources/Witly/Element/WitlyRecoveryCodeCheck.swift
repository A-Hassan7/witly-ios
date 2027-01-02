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
    /// The public part of the master key that the account has now. Nil when the homeserver didn't give it.
    var accountIdentityKey: @Sendable () async -> String? = { nil }
    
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
    
    /// Whether the recovery that this code opens clearly holds another identity than the account has now. Then the code can't confirm a
    /// device any more, as the SDK only takes the keys that fit. Anything that can't be read or compared is `false`.
    @concurrent
    func isOfAnotherIdentity(_ code: WitlyRecoveryCode) async -> Bool {
        guard let pointer = await accountData(Self.defaultKeyType), let keyID = Self.defaultKeyID(pointer),
              let content = await accountData("m.secret_storage.key.\(keyID)"),
              let description = try? JSONDecoder().decode(KeyDescription.self, from: content),
              let key = description.keys(openedBy: code.rawValue)?.first,
              let stored = await accountData(Self.identityKeyType),
              let secret = try? JSONDecoder().decode(Secret.self, from: stored).encrypted[keyID],
              let privateKey = secret.decrypted(with: key, name: Self.identityKeyType).flatMap({ String(data: $0, encoding: .utf8) }).flatMap(Self.decodeBase64),
              let publicKey = try? Curve25519.Signing.PrivateKey(rawRepresentation: privateKey).publicKey.rawRepresentation,
              let accountKey = await accountIdentityKey().flatMap(Self.decodeBase64), accountKey.count == publicKey.count else { return false }
        return accountKey != publicKey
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
    private static let identityKeyType = "m.cross_signing.master"
    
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
    
    /// Matrix leaves the padding out, some clients don't.
    private static func decodeBase64(_ string: String) -> Data? {
        let digits = string.prefix { $0 != "=" }
        return Data(base64Encoded: digits + String(repeating: "=", count: (4 - digits.count % 4) % 4))
    }
    
    /// What belongs to one name under a key of the recovery.
    private struct DerivedKeys {
        let encryption: Data
        let authentication: SymmetricKey
        
        init(_ key: Data, name: String) {
            let derived = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: key), salt: Data(count: 32), info: Data(name.utf8), outputByteCount: 64)
                .withUnsafeBytes { Data($0) }
            encryption = derived.prefix(32)
            authentication = SymmetricKey(data: derived.suffix(32))
        }
        
        func isMade(_ mac: Data, of encrypted: Data) -> Bool {
            HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: encrypted, using: authentication)
        }
        
        /// AES-256 in counter mode, which is the same in both directions.
        func crypt(_ input: Data, iv: Data) -> Data? {
            var cryptor: CCCryptorRef?
            guard iv.count == kCCBlockSizeAES128,
                  CCCryptorCreateWithMode(CCOperation(kCCEncrypt), CCMode(kCCModeCTR), CCAlgorithm(kCCAlgorithmAES), CCPadding(ccNoPadding),
                                          [UInt8](iv), [UInt8](encryption), encryption.count, nil, 0, 0, CCModeOptions(kCCModeOptionCTR_BE),
                                          &cryptor) == kCCSuccess else { return nil }
            defer { CCCryptorRelease(cryptor) }
            var output = [UInt8](repeating: 0, count: input.count)
            var count = 0
            guard CCCryptorUpdate(cryptor, [UInt8](input), input.count, &output, input.count, &count) == kCCSuccess, count == input.count else { return nil }
            return Data(output)
        }
    }
    
    /// An entry of the recovery.
    private struct Secret: Decodable {
        /// By the ID of the key that opens it.
        let encrypted: [String: Encrypted]
        
        struct Encrypted: Decodable {
            let iv: String
            let ciphertext: String
            let mac: String
            
            /// Nil unless the key made it.
            func decrypted(with key: Data, name: String) -> Data? {
                let keys = DerivedKeys(key, name: name)
                guard let iv = WitlyRecoveryCodeCheck.decodeBase64(iv), let ciphertext = WitlyRecoveryCodeCheck.decodeBase64(ciphertext),
                      let mac = WitlyRecoveryCodeCheck.decodeBase64(mac),
                      keys.isMade(mac, of: ciphertext) else { return nil }
                return keys.crypt(ciphertext, iv: iv)
            }
        }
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
            keys(openedBy: code).map { !$0.isEmpty }
        }
        
        /// The keys that the code gives and the description fits. Nil when it can't tell.
        func keys(openedBy code: String) -> [Data]? {
            guard algorithm == "m.secret_storage.v1.aes-hmac-sha2",
                  let iv = iv.flatMap(WitlyRecoveryCodeCheck.decodeBase64), iv.count == kCCBlockSizeAES128,
                  let mac = mac.flatMap(WitlyRecoveryCodeCheck.decodeBase64) else { return nil }
            var keys = [Self.decodeRecoveryKey(code)]
            if let passphrase {
                guard passphrase.algorithm == "m.pbkdf2", passphrase.bits ?? 256 == 256, 1...10_000_000 ~= passphrase.iterations else { return nil }
                keys.append(Self.deriveKey(from: code, passphrase))
            }
            return keys.compactMap { $0 }.filter { Self.matches($0, iv: iv, mac: mac) }
        }
        
        private static func matches(_ key: Data, iv: Data, mac: Data) -> Bool {
            let keys = DerivedKeys(key, name: "")
            guard let encrypted = keys.crypt(Data(count: 32), iv: iv) else { return false }
            return keys.isMade(mac, of: encrypted)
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
        accountIdentityKey = {
            let ownKeys = WitlyOwnKeys { try await urlSession.data(for: $0, delegate: WitlyMatrix4SDefaultKeyRemoteProbe.RejectRedirects()) }
            guard case .masterKey(let key) = await ownKeys.accountIdentity(for: session) else { return nil }
            return key
        }
    }
}

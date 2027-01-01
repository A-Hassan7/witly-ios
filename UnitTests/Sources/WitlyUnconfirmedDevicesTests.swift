//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import CryptoKit
@testable import ElementX
import Foundation
import MatrixRustSDK
import Testing

private nonisolated let user = "@ada:one.example.com"

/// Which of the user's devices the identity has confirmed. Every name is invented, and the keys are made for the test.
nonisolated struct WitlyUnconfirmedDevicesTests {
    private let account = WitlySignedAccount()
    
    @Test
    func aDeviceIsConfirmedOnceTheIdentityHasSignedIt() async {
        let signed = [account.device("FIRST"), account.device("SECOND", signature: .none)]
        #expect(await confirmed(account.answer(signed)) == .known(["FIRST"]))
        #expect(await confirmed(account.answer([account.device("FIRST"), account.device("SECOND")])) == .known(["FIRST", "SECOND"]))
    }
    
    /// The signatures are verified here, as the SDK does: that a server lists one is no proof.
    @Test(arguments: [WitlySignedAccount.Signature.invented, .ofAnotherDevice, .ofAnIdentityBefore])
    func aSignatureThatDoesNotFitCountsAsNone(signature: WitlySignedAccount.Signature) async {
        let devices = [account.device("FIRST"), account.device("SECOND", signature: signature)]
        #expect(await confirmed(account.answer(devices)) == .known(["FIRST"]))
        // The one in the hand can't tell about others then.
        let first = [account.device("FIRST", signature: signature == .ofAnotherDevice ? .none : signature), account.device("SECOND")]
        #expect(await confirmed(account.answer(first)) == .notThisOne)
    }
    
    @Test
    func theKeysOfAnotherDeviceDoNotConfirmThisOne() async {
        let copied = account.device("FIRST").replacingOccurrences(of: #""FIRST": {"#, with: #""SECOND": {"#)
        #expect(await confirmed(account.answer([account.device("FIRST"), copied])) == .known(["FIRST"]))
    }
    
    @Test
    func whatIsUnclearIsNotTold() async {
        let devices = [account.device("FIRST"), account.device("SECOND", signature: .none)]
        // Nobody answered, or not with that.
        for answer in [(0, ""), (200, ""), (404, #"{"errcode":"M_NOT_FOUND"}"#), (502, account.answer(devices).1)] {
            #expect(await confirmed(answer) == .noAnswer)
        }
        #expect(await confirmed((200, "{}")) == .unclear)
        // This phone isn't in it, so others may be missing as well.
        #expect(await confirmed(account.answer([account.device("SECOND", signature: .none)])) == .unclear)
        // The identity isn't the one that this phone knows.
        #expect(await confirmed(account.answer(devices), masterKey: WitlySignedAccount().masterKey) == .unclear)
        // The key that signs devices isn't the identity's.
        #expect(await confirmed(account.answer(devices, isSelfSigningKeyTrue: false)) == .unclear)
    }
    
    /// As the specification of Matrix has it.
    @Test(arguments: [("{}", "{}"),
                      (#"{ "two": "Two", "one": 1 }"#, #"{"one":1,"two":"Two"}"#),
                      (#"{"b": "2", "a": "1", "B": "3", "10": [true, null], "9": {"z": [], "é": "a/b\n\""}}"#,
                       #"{"10":[true,null],"9":{"z":[],"é":"a/b\n\""},"B":"3","a":"1","b":"2"}"#)])
    func whatIsSignedHasOneForm(json: String, canonical: String) throws {
        #expect(try WitlySignedJSON.canonical(JSONSerialization.jsonObject(with: Data(json.utf8))) == canonical)
    }
    
    // MARK: - Helpers
    
    private func confirmed(_ answer: (Int, String), masterKey: String? = nil) async -> WitlyConfirmedDevices {
        let session = Session(accessToken: "invented-token", refreshToken: nil, userId: user, deviceId: "FIRST",
                              homeserverUrl: "https://one.example.com", oauthData: nil, slidingSyncVersion: .unstable)
        let ownKeys = WitlyOwnKeys { request in
            let url = try #require(request.url)
            #expect(url.path(percentEncoded: false) == "/_matrix/client/v3/keys/query")
            guard answer.0 != 0 else { throw URLError(.networkConnectionLost) }
            return try (Data(answer.1.utf8), #require(HTTPURLResponse(url: url, statusCode: answer.0, httpVersion: nil, headerFields: nil)))
        }
        return await ownKeys.confirmedDevices(for: session, masterKey: masterKey ?? account.masterKey)
    }
}

/// An account with its identity. What is signed is written out here, so that the app's own way to write it is tested too.
nonisolated struct WitlySignedAccount {
    enum Signature {
        case right, none, invented, ofAnotherDevice, ofAnIdentityBefore
    }
    
    private let master = Curve25519.Signing.PrivateKey()
    private let selfSigning = Curve25519.Signing.PrivateKey()
    
    var masterKey: String {
        Self.name(master)
    }
    
    /// A member of `device_keys`. The homeserver sends its parts in any order, and adds what isn't signed.
    func device(_ id: String, signature: Signature = .right) -> String {
        func signed(_ id: String) -> String {
            #"{"algorithms":["m.olm.v1.curve25519-aes-sha2"],"device_id":"\#(id)","keys":{"curve25519:\#(id)":"a/b+c","ed25519:\#(id)":"d"},"user_id":"\#(user)"}"#
        }
        let own = Self.name(selfSigning)
        let before = Curve25519.Signing.PrivateKey()
        let listed = switch signature {
        case .right: #""ed25519:\#(own)": "\#(Self.sign(signed(id), with: selfSigning))""#
        case .none: #""ed25519:\#(id)": "own""#
        case .invented: #""ed25519:\#(own)": "\#(Self.sign(signed(id), with: .init()))""#
        case .ofAnotherDevice: #""ed25519:\#(own)": "\#(Self.sign(signed("FIRST"), with: selfSigning))""#
        case .ofAnIdentityBefore: #""ed25519:\#(Self.name(before))": "\#(Self.sign(signed(id), with: before))""#
        }
        return #"""
        "\#(id)": {"user_id": "\#(user)", "unsigned": {"device_display_name": "iPhone"}, "signatures": {"\#(user)": {\#(listed)}},
                   "keys": {"ed25519:\#(id)": "d", "curve25519:\#(id)": "a/b+c"}, "device_id": "\#(id)", "algorithms": ["m.olm.v1.curve25519-aes-sha2"]}
        """#
    }
    
    func answer(_ devices: [String], isSelfSigningKeyTrue: Bool = true) -> (Int, String) {
        let own = Self.name(selfSigning)
        let signed = #"{"keys":{"ed25519:\#(own)":"\#(own)"},"usage":["self_signing"],"user_id":"\#(user)"}"#
        let signature = Self.sign(signed, with: isSelfSigningKeyTrue ? master : .init())
        return (200, #"""
        {"device_keys": {"\#(user)": {\#(devices.joined(separator: ", "))}},
         "master_keys": {"\#(user)": {"user_id": "\#(user)", "usage": ["master"], "keys": {"ed25519:\#(masterKey)": "\#(masterKey)"}}},
         "self_signing_keys": {"\#(user)": {"user_id": "\#(user)", "usage": ["self_signing"], "keys": {"ed25519:\#(own)": "\#(own)"},
                                            "signatures": {"\#(user)": {"ed25519:\#(masterKey)": "\#(signature)"}}}}}
        """#)
    }
    
    private static func name(_ key: Curve25519.Signing.PrivateKey) -> String {
        unpadded(key.publicKey.rawRepresentation)
    }
    
    private static func sign(_ text: String, with key: Curve25519.Signing.PrivateKey) -> String {
        (try? key.signature(for: Data(text.utf8))).map(unpadded) ?? ""
    }
    
    private static func unpadded(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "=", with: "")
    }
}

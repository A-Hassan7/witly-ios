//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// A recovery key that was changed or typed is saved for the next sign-in, and Settings shows the saved code on any
/// confirmed device. Invented codes in Keychain services of their own.
@MainActor
final class WitlyRecoveryCodeKeptTests {
    private enum TestError: Error { case refused }
    
    private let account = WitlyCanonicalAccount(userID: "@user:one.example.com", homeserverURL: "https://one.example.com")
    private let otherAccount = WitlyCanonicalAccount(userID: "@user:two.example.com", homeserverURL: "https://two.example.com")
    private let codes = WitlyRecoveryCodeStore(service: "tests.\(UUID().uuidString)")
    private let staged = WitlyRecoveryPassphraseStagingStore(service: "tests.\(UUID().uuidString)")
    private let pending = WitlyRecoveryStoragePendingIndicatorStore(service: "tests.\(UUID().uuidString)")
    
    /// The key the account's recovery has now, and whether the homeserver can be asked.
    private var currentKey = "first-code"
    private var isOffline = false
    
    deinit {
        for account in [account, otherAccount] {
            codes.removeCode(for: account)
            try? staged.clear(for: account, deviceID: "OLD")
            pending.clearStoragePending(for: account.userID, deviceID: "DEVICE")
        }
    }
    
    // MARK: Saving
    
    @Test
    func aChangedKeyReplacesTheSavedCode() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        try codes.saveCode(.init(rawValue: "other-code"), for: otherAccount)
        try pending.markStoragePending(for: account.userID, deviceID: "DEVICE")
        
        let result = await makeController().generateRecoveryKey(withPassphrase: nil)
        #expect(try result.get() == "changed-code")
        #expect(try codes.loadCode(for: account)?.rawValue == "changed-code")
        #expect(try codes.loadCode(for: otherAccount)?.rawValue == "other-code")
        #expect(!pending.isStoragePending(for: account.userID, deviceID: "DEVICE"))
        
        // The next sign-in needs nothing typed.
        #expect(await savedCode().confirmDevice() == .confirmed)
    }
    
    @Test
    func aChangedKeyIsAlsoSavedWhenUploadingTheMessageKeysFailed() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        let encryption = makeEncryption()
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { [unowned self] _, _, listener in
            listener.onUpdate(status: .roomKeyUploadError)
            currentKey = "changed-code"
            return "changed-code"
        }
        _ = await makeController(encryption).generateRecoveryKey(withPassphrase: nil)
        #expect(try codes.loadCode(for: account)?.rawValue == "changed-code")
    }
    
    @Test
    func aChangeThatFailedKeepsTheSavedCode() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        let encryption = makeEncryption()
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { _, _, _ in throw TestError.refused }
        guard case .failure = await makeController(encryption).generateRecoveryKey(withPassphrase: nil) else {
            Issue.record("it has to fail")
            return
        }
        #expect(try codes.loadCode(for: account)?.rawValue == "first-code")
    }
    
    @Test
    func aTypedKeyThatWorksIsSaved() async throws {
        currentKey = "typed-code"
        // With an outdated code on the phone, and without any.
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        for _ in 0..<2 {
            #expect(await savedCode().confirmDevice() != .confirmed)
            guard case .success = await makeController().confirmRecoveryKey("typed-code") else {
                Issue.record("it has to work")
                return
            }
            #expect(try codes.loadCode(for: account)?.rawValue == "typed-code")
            #expect(await savedCode().confirmDevice() == .confirmed)
            codes.removeCode(for: account)
        }
    }
    
    @Test
    func aTypingMistakeKeepsTheSavedCode() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        guard case .failure = await makeController().confirmRecoveryKey("first-cod") else {
            Issue.record("it has to fail")
            return
        }
        #expect(try codes.loadCode(for: account)?.rawValue == "first-code")
        #expect(await savedCode().confirmDevice() == .confirmed)
    }
    
    /// Through a real `ClientProxy`, which connects the saving, so this uses the app's own Keychain service.
    @Test
    func theSignedInClientSavesTheKey() async throws {
        let userID = "@\(UUID().uuidString.lowercased()):one.example.com"
        let account = WitlyCanonicalAccount(userID: userID, homeserverURL: "https://one.example.com")
        let store = WitlyRecoveryCodeStore()
        defer { store.removeCode(for: account) }
        
        let client = ClientSDKMock(.init(homeserverURL: account.homeserverURL, userID: userID))
        client.deviceIdReturnValue = "DEVICE"
        client.encryptionReturnValue = makeEncryption()
        let clientProxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                                userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        
        _ = await clientProxy.secureBackupController.confirmRecoveryKey("first-cod")
        #expect(try store.loadCode(for: account) == nil)
        _ = await clientProxy.secureBackupController.confirmRecoveryKey("first-code")
        #expect(try store.loadCode(for: account)?.rawValue == "first-code")
        _ = await clientProxy.secureBackupController.generateRecoveryKey(withPassphrase: nil)
        #expect(try store.loadCode(for: account)?.rawValue == "changed-code")
    }
    
    /// Through a real `ClientProxy`, which connects the two.
    @Test(arguments: [BackupState.enabled, .unknown])
    func onlyOpeningRecoveryMakesTheBackupCertainAgain(backup: BackupState) async throws {
        let userID = "@\(UUID().uuidString.lowercased()):one.example.com"
        let account = WitlyCanonicalAccount(userID: userID, homeserverURL: "https://one.example.com")
        let mark = WitlyBackupLetGo.key(userID, "DEVICE")
        defer {
            WitlyRecoveryCodeStore().removeCode(for: account)
            UserDefaults.standard.removeObject(forKey: mark)
        }
        let encryption = makeEncryption()
        encryption.backupStateReturnValue = backup
        encryption.recoverRecoveryKeyClosure = { [unowned self] key in
            guard key == currentKey else { throw TestError.refused }
        }
        let client = ClientSDKMock(.init(homeserverURL: account.homeserverURL, userID: userID))
        client.deviceIdReturnValue = "DEVICE"
        client.encryptionReturnValue = encryption
        let clientProxy = try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                                userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
        let controller = try #require(clientProxy.secureBackupController as? SecureBackupController)
        let isUncertain = { WitlyBackupLetGo.shared.isBackupUncertain(userID: userID, deviceID: "DEVICE") }
        
        UserDefaults.standard.set("7", forKey: mark)
        _ = await controller.confirmRecoveryKey("first-cod")
        #expect(await !controller.confirmDevice(withWitlyCode: .init(rawValue: "first-cod")))
        #expect(isUncertain())
        
        _ = await controller.confirmRecoveryKey("first-code")
        #expect(isUncertain() == (backup != .enabled))
        
        UserDefaults.standard.set("7", forKey: mark)
        #expect(await controller.confirmDevice(withWitlyCode: .init(rawValue: "first-code")))
        #expect(isUncertain() == (backup != .enabled))
        
        // A key made on this phone would hold the old backup's key.
        UserDefaults.standard.set("7", forKey: mark)
        _ = await controller.generateRecoveryKey(withPassphrase: nil)
        #expect(isUncertain())
        
        // That a backup has to be made again stays for the repair.
        UserDefaults.standard.set("", forKey: mark)
        _ = await controller.confirmRecoveryKey("changed-code")
        #expect(UserDefaults.standard.string(forKey: mark) == "")
    }
    
    // MARK: Showing
    
    @Test
    func aNewSignInShowsTheSavedCode() async throws {
        // Nothing of the first set-up is left on this device but the code itself.
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        let reveal = makeReveal()
        #expect(reveal.isOffered)
        await reveal.refresh()
        #expect(reveal.isOffered)
        #expect(await reveal.codeToShow()?.rawValue == "first-code")
    }
    
    @Test
    func anOutdatedCodeIsNotOffered() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        currentKey = "changed-elsewhere"
        let reveal = makeReveal()
        #expect(await reveal.codeToShow() == nil)
        await reveal.refresh()
        #expect(!reveal.isOffered)
        
        // iCloud Keychain brings the new one.
        try codes.replaceCode(with: .init(rawValue: "changed-elsewhere"), for: account)
        await reveal.refresh()
        #expect(reveal.isOffered)
        #expect(await reveal.codeToShow()?.rawValue == "changed-elsewhere")
    }
    
    /// The page is open meanwhile. The SDK says that recovery is on before the new code is saved.
    @Test(arguments: ["first-code", nil])
    func aNewCodeIsOfferedAtOnce(before: String?) async throws {
        if let before {
            try codes.saveCode(.init(rawValue: before), for: account)
        }
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.enabled)
        let reveal = makeReveal(recoveryState: recoveryState)
        #expect(reveal.isOffered == (before != nil))
        
        recoveryState.send(.settingUp)
        #expect(!reveal.isOffered)
        currentKey = "changed-code"
        recoveryState.send(.enabled)
        try await waitUntil { !reveal.isOffered }
        
        try codes.replaceCode(with: .init(rawValue: "changed-code"), for: account)
        recoveryState.send(.enabled)
        try await waitUntil { reveal.isOffered }
        #expect(await reveal.codeToShow()?.rawValue == "changed-code")
    }
    
    @Test("The row with a shown code stays without an answer, and goes once the server says that another phone has made a new one")
    func codeReplacedWhilePageIsOpen() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        let recoveryState = CurrentValueSubject<SecureBackupRecoveryState, Never>(.enabled)
        let reveal = makeReveal(recoveryState: recoveryState)
        #expect(await reveal.codeToShow()?.rawValue == "first-code")
        
        isOffline = true
        currentKey = "changed-elsewhere"
        await reveal.refresh()
        #expect(reveal.isOffered)
        
        // The sync brings the news, and the SDK says again how the recovery is.
        isOffline = false
        recoveryState.send(.enabled)
        try await waitUntil { !reveal.isOffered }
    }
    
    /// Asking about the old code can take longer than asking about the new one.
    @Test
    func aLateAnswerAboutTheOldCodeDoesNotHideTheNewOne() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        currentKey = "changed-code"
        let (answers, answer) = AsyncStream.makeStream(of: Void.self)
        var isAsked = false
        let slow = WitlySavedRecoveryCode(account: account, recoveryCodes: codes, stagedPassphrases: staged) { _ in false } check: { [unowned self] code in
            guard code.rawValue != currentKey else { return .works }
            isAsked = true
            for await _ in answers { break }
            return .outdated
        }
        let reveal = makeReveal(savedCode: slow)
        
        let old = Task { await reveal.refresh() }
        try await waitUntil { isAsked }
        try codes.replaceCode(with: .init(rawValue: "changed-code"), for: account)
        await reveal.refresh()
        answer.yield()
        await old.value
        #expect(reveal.isOffered)
    }
    
    @Test
    func offlineTheRowStaysButShowsNoCode() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        isOffline = true
        let reveal = makeReveal()
        await reveal.refresh()
        #expect(reveal.isOffered)
        #expect(await reveal.codeToShow() == nil)
    }
    
    @Test
    func withoutACodeOfThisAccountThereIsNoRow() async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: otherAccount)
        let reveal = makeReveal()
        await reveal.refresh()
        #expect(!reveal.isOffered)
        #expect(await reveal.codeToShow() == nil)
    }
    
    @Test
    func aKeptPassphraseThatWorksIsShown() async throws {
        try codes.saveCode(.init(rawValue: "outdated-code"), for: account)
        _ = try staged.stagePassphraseIfNeeded("first-code", for: account, deviceID: "OLD")
        _ = try staged.claimAttemptedMarker(for: account, deviceID: "OLD")
        #expect(await makeReveal().codeToShow()?.rawValue == "first-code")
    }
    
    @Test(arguments: [(SessionVerificationState.unverified, SecureBackupRecoveryState.enabled, SecureBackupKeyBackupState.enabled),
                      (.verified, .incomplete, .enabled), (.verified, .disabled, .enabled), (.verified, .enabled, .unknown)])
    func onlyAConfirmedDeviceWithWorkingRecoveryShowsIt(verification: SessionVerificationState,
                                                        recovery: SecureBackupRecoveryState,
                                                        backup: SecureBackupKeyBackupState) async throws {
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        let reveal = makeReveal(verification: verification, recovery: recovery, backup: backup)
        #expect(!reveal.isOffered)
        #expect(await reveal.codeToShow() == nil)
    }
    
    // MARK: The check
    
    /// Both keys and descriptions are the public test values of the Matrix Rust SDK (`secret_storage.rs`).
    private nonisolated static let withPassphrase = """
    {"algorithm":"m.secret_storage.v1.aes-hmac-sha2","iv":"gH2iNpiETFhApvW6/FFEJQ","mac":"9Lw12m5SKDipNghdQXKjgpfdj1/K7HFI2brO+UWAGoM",
     "passphrase":{"algorithm":"m.pbkdf2","salt":"IuLnH7S85YtZmkkBJKwNUKxWF42g9O1H","iterations":10}}
    """
    private nonisolated static let withoutPassphrase = """
    {"algorithm":"m.secret_storage.v1.aes-hmac-sha2","iv":"xv5b6/p3ExEw++wTyfSHEg==","mac":"ujBBbXahnTAMkmPUX2/0+VTfUh63pGyVRuBcDMgmJC8="}
    """
    private nonisolated static let passphrase = "It's a secret to everybody"
    private nonisolated static let key = "EsTj 3yST y93F SLpB jJsz eAXc 2XzA ygD3 w69H fGaN TKBj jXEd"
    
    @Test(arguments: [(passphrase, withPassphrase, WitlyRecoveryCodeCheck.Result.works),
                      (key, withoutPassphrase, .works),
                      (key.replacingOccurrences(of: " ", with: ""), withoutPassphrase, .works),
                      (passphrase + ".", withPassphrase, .outdated),
                      (key, withPassphrase, .outdated),
                      (passphrase, withoutPassphrase, .outdated),
                      (String(key.dropLast()) + "e", withoutPassphrase, .outdated),
                      (String(key.dropLast()), withoutPassphrase, .outdated),
                      ("", withoutPassphrase, .outdated),
                      (key, #"{"algorithm":"m.secret_storage.v1.aes-hmac-sha2"}"#, .unknown),
                      (key, #"{"algorithm":"another"}"#, .unknown),
                      (key, "{}", .unknown)])
    func aCodeIsComparedWithTheKeysDescription(code: String, description: String, expected: WitlyRecoveryCodeCheck.Result) async {
        let check = WitlyRecoveryCodeCheck { type in
            switch type {
            case "m.secret_storage.default_key": Data(#"{"key":"KEYID"}"#.utf8)
            case "m.secret_storage.key.KEYID": Data(description.utf8)
            default: nil
            }
        }
        #expect(await check.check(.init(rawValue: code)) == expected)
    }
    
    @Test
    func withoutAnAnswerTheCheckSaysNothing() async {
        #expect(await WitlyRecoveryCodeCheck { _ in nil }.check(.init(rawValue: Self.key)) == .unknown)
        // Recovery that was turned off leaves an empty entry behind.
        #expect(await WitlyRecoveryCodeCheck { _ in Data("{}".utf8) }.check(.init(rawValue: Self.key)) == .unknown)
    }
    
    /// What the recovery of `withoutPassphrase` holds as the identity: the private key of `identity`, 32 times the byte 7.
    private nonisolated static let storedIdentity = """
    {"encrypted":{"KEYID":{"iv":"AAECAwQFBgcICQoLDA0ODw","ciphertext":"/Ky03ufFz2cnnYLTdeds0xkC8US9YH/2fntZiksbtIg4r5BDxP7CKtOqkg",
     "mac":"1cjuuSQA+Q+gz1zLRsjrz7HkPEImqyUjDR9w63566C4"}}}
    """
    /// The same with something in it that is no key.
    private nonisolated static let storedText = """
    {"encrypted":{"KEYID":{"iv":"AAECAwQFBgcICQoLDA0ODw","ciphertext":"3Lbupuz16UgE2Leu","mac":"UmYxuWPKZwtVwRsVQXyZ68gqQezgvn4J/UboX3ogXzI"}}}
    """
    private nonisolated static let identity = "6kpsY+KcUgq+9VB7Ey7F+ZVHdq6+vnuSQh7qaRRG0iw"
    private nonisolated static let anotherIdentity = "E5j2LG0aRXxRumpLXz29L2n8qTIWIY3ImX5Ba9F9k8o"
    
    @Test("The identity in the recovery is compared with the one that the account has", arguments: [(anotherIdentity, true), (identity, false), (identity + "=", false)])
    func aCodeOfAnotherIdentity(account: String, isAnother: Bool) async {
        #expect(await identityCheck(stored: Self.storedIdentity, account: account).isOfAnotherIdentity(.init(rawValue: Self.key)) == isAnother)
    }
    
    @Test("Whatever can't be read or compared says neither",
          arguments: [(key, storedIdentity, ""),
                      (key, storedIdentity, "not a key"),
                      (key, "", anotherIdentity),
                      (key, "{}", anotherIdentity),
                      (key, storedText, anotherIdentity),
                      (key, storedIdentity.replacingOccurrences(of: "KEYID", with: "ANOTHER"), anotherIdentity),
                      (key, storedIdentity.replacingOccurrences(of: "1cju", with: "2cju"), anotherIdentity),
                      (passphrase, storedIdentity, anotherIdentity)])
    func aCodeOfAnUnclearIdentity(code: String, stored: String, account: String) async {
        #expect(await identityCheck(stored: stored, account: account).isOfAnotherIdentity(.init(rawValue: code)) == nil)
    }
    
    @Test("\"Start fresh\" hears of it from the homeserver's own answers, for the code that is saved here",
          arguments: [("another", WitlySavedRecoveryCode.Copy.missing), ("same", .works), ("silent", .unknown)])
    func startFreshAsksTheHomeserver(host: String, expected: WitlySavedRecoveryCode.Copy) async throws {
        try codes.saveCode(.init(rawValue: Self.key), for: account)
        var session = try ClientSDKMock(.init()).session()
        (session.userId, session.deviceId, session.homeserverUrl) = (account.userID, "DEVICE", "https://\(host).example.com")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [IdentityURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        defer { urlSession.invalidateAndCancel() }
        
        let savedCode = WitlySavedRecoveryCode(account: account, recoveryCodes: codes, stagedPassphrases: staged, confirm: { _ in false },
                                               codeCheck: WitlyRecoveryCodeCheck(session: session, urlSession: urlSession))
        let actions = WitlyStartFresh.Actions(savedCode: savedCode, signOutOthers: { _ in nil }, requestPass: { _, _ in .failure(.later) })
        #expect(await actions.codeOnPhone() == expected)
        #expect(await actions.workingCode()?.rawValue == Self.key)
    }
    
    /// - Parameters:
    ///   - stored: Empty without an answer.
    ///   - account: Empty without an answer.
    private func identityCheck(stored: String, account: String) -> WitlyRecoveryCodeCheck {
        WitlyRecoveryCodeCheck(accountData: { type in
            switch type {
            case "m.secret_storage.default_key": Data(#"{"key":"KEYID"}"#.utf8)
            case "m.secret_storage.key.KEYID": Data(Self.withoutPassphrase.utf8)
            case "m.cross_signing.master": stored.isEmpty ? nil : Data(stored.utf8)
            default: nil
            }
        }, accountIdentityKey: { account.isEmpty ? nil : account })
    }
    
    /// A homeserver whose name says which identity the account has. "silent" doesn't say.
    private final nonisolated class IdentityURLProtocol: URLProtocol {
        override static func canInit(with request: URLRequest) -> Bool {
            true
        }
        
        override static func canonicalRequest(for request: URLRequest) -> URLRequest {
            request
        }
        
        override func startLoading() {
            guard let url = request.url, let answer = Self.answer(to: url),
                  let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
                client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(answer.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
        
        override func stopLoading() { }
        
        private static func answer(to url: URL) -> String? {
            switch url.lastPathComponent {
            case "m.secret_storage.default_key": return #"{"key":"KEYID"}"#
            case "m.secret_storage.key.KEYID": return WitlyRecoveryCodeKeptTests.withoutPassphrase
            case "m.cross_signing.master": return WitlyRecoveryCodeKeptTests.storedIdentity
            case "query" where url.host() != "silent.example.com":
                let key = url.host() == "same.example.com" ? WitlyRecoveryCodeKeptTests.identity : WitlyRecoveryCodeKeptTests.anotherIdentity
                return """
                {"device_keys":{"@user:one.example.com":{"DEVICE":{}}},"master_keys":{"@user:one.example.com":{"keys":{"ed25519:\(key)":"\(key)"}}}}
                """
            default: return nil
            }
        }
    }
    
    // MARK: What a page may call saved
    
    @Test
    func onlyACodeThatWorksIsCalledSaved() async throws {
        #expect(await savedCode().copy() == .missing)
        try codes.saveCode(.init(rawValue: "first-code"), for: account)
        #expect(await savedCode().copy() == .works)
        
        isOffline = true
        #expect(await savedCode().copy() == .unknown)
        isOffline = false
        // Another device changed it.
        currentKey = "changed-code"
        #expect(await savedCode().copy() == .missing)
        
        // Get a new code.
        _ = await makeController().generateRecoveryKey(withPassphrase: nil)
        #expect(await savedCode().copy() == .works)
    }
    
    @Test
    func aKeychainThatCanNotBeReadDoesNotMeanThatThereIsNoCode() async {
        let unreadable = WitlySavedRecoveryCode(account: account, recoveryCodes: UnreadableCodes(), stagedPassphrases: staged) { _ in false }
        #expect(await unreadable.copy() == .unknown)
    }
    
    private nonisolated struct UnreadableCodes: WitlyRecoveryCodeStoring {
        func loadCode(for account: WitlyCanonicalAccount) throws -> WitlyRecoveryCode? {
            throw TestError.refused
        }
        
        func saveCode(_ code: WitlyRecoveryCode, for account: WitlyCanonicalAccount) throws { }
    }
    
    // MARK: - Private
    
    /// Stands for the homeserver: a change makes "changed-code" the key, and only the present key is accepted.
    private func makeEncryption() -> EncryptionSDKMock {
        let encryption = EncryptionSDKMock(.init())
        encryption.backupStateReturnValue = .enabled
        encryption.backupExistsOnServerReturnValue = true
        encryption.enableRecoveryWaitForBackupsToUploadKeyProgressListenerClosure = { [unowned self] _, _, _ in
            currentKey = "changed-code"
            return "changed-code"
        }
        encryption.recoverRecoveryKeyClosure = { [unowned self] key in
            guard key == currentKey else { throw TestError.refused }
        }
        return encryption
    }
    
    private func makeController(_ encryption: EncryptionSDKMock? = nil) -> SecureBackupController {
        let keeper = WitlyRecoveryCodeKeeper(account: account, deviceID: "DEVICE", store: codes, staged: staged, pendingIndicator: pending)
        return SecureBackupController(encryption: encryption ?? makeEncryption()) { await keeper.keep($0) }
    }
    
    private func savedCode() -> WitlySavedRecoveryCode {
        WitlySavedRecoveryCode(account: account, recoveryCodes: codes, stagedPassphrases: staged) { [unowned self] in
            $0.rawValue == currentKey
        } check: { [unowned self] in
            isOffline ? .unknown : $0.rawValue == currentKey ? .works : .outdated
        }
    }
    
    private func makeReveal(verification: SessionVerificationState = .verified,
                            recovery: SecureBackupRecoveryState = .enabled,
                            backup: SecureBackupKeyBackupState = .enabled,
                            recoveryState: CurrentValueSubject<SecureBackupRecoveryState, Never>? = nil,
                            savedCode: WitlySavedRecoveryCode? = nil) -> WitlyRecoveryCodeReveal {
        let client = ClientProxyMock(.init())
        client.verificationStatePublisher = CurrentValueSubject<SessionVerificationState, Never>(verification).asCurrentValuePublisher()
        let controller = SecureBackupControllerMock(.init(recoveryState: recovery, keyBackupState: backup))
        if let recoveryState {
            controller.recoveryState = recoveryState.asCurrentValuePublisher()
        }
        client.secureBackupController = controller
        return WitlyRecoveryCodeReveal(client: client, savedCode: savedCode ?? self.savedCode())
    }
}

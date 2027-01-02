//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
import Testing

/// "Was this you?": what is asked about, and what the phone remembers of the answer. The server is a stand-in, and everything is invented.
final class WitlyWasThisYouTests {
    private let userID = "@sam:\(UUID().uuidString)"
    private let suite = "tests.\(UUID().uuidString)"
    private let server = WitlyWasThisYouServer()
    
    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }
    
    // MARK: What is asked about
    
    @Test
    func theServerAnswerDecodes() throws {
        let json = """
        {"resets": [{"id": "r2", "device_id": "inst-b", "device_name": "iPhone 17", "reset_at": "2027-01-02T09:41:07.123456Z"},
                    {"id": "r1", "device_id": "inst-c", "device_name": null, "reset_at": "2027-01-02T09:40:07Z"}]}
        """
        let resets = try AGChatAPIClient.jsonDecoder.decode(WitlyIdentityResetList.self, from: Data(json.utf8)).resets
        #expect(resets.map(\.id) == ["r2", "r1"])
        #expect(resets.map(\.deviceName) == ["iPhone 17", nil])
        #expect(Int(resets[0].date.timeIntervalSince(resets[1].date)) == 60)
    }
    
    @Test("It asks once for each device, with the time of its last try, and one answer counts for all of them")
    func severalTries() async {
        server.entries = [.invented("r4", of: "B", at: 4), .invented("r3", of: "C", at: 3), .invented("r2", of: "B", at: 2), .invented("r1", of: "B", at: 1)]
        let wasThisYou = makeWasThisYou()
        await wasThisYou.look()
        #expect(wasThisYou.next?.deviceID == "B")
        #expect(wasThisYou.next?.date == Date(timeIntervalSince1970: 4))
        
        if let next = wasThisYou.next {
            wasThisYou.itWasMe(next)
        }
        await server.waitForAnswers(3)
        #expect(Set(server.answered) == ["r1", "r2", "r4"])
        #expect(wasThisYou.next?.deviceID == "C", "The other device is asked about next")
    }
    
    @Test("A device that starts fresh again is asked about again, whatever was said before", arguments: [false, true])
    func anotherStart(wasPutOff: Bool) async throws {
        server.entries = [.invented("r1", of: "B", at: 1)]
        let wasThisYou = makeWasThisYou()
        await wasThisYou.look()
        let first = try #require(wasThisYou.next)
        if wasPutOff {
            wasThisYou.putOff(first)
        } else {
            wasThisYou.itWasMe(first)
        }
        #expect(wasThisYou.next == nil)
        
        server.entries.insert(.invented("r2", of: "B", at: 2), at: 0)
        await wasThisYou.look()
        #expect(wasThisYou.next?.date == Date(timeIntervalSince1970: 2))
    }
    
    @Test("What another device chose as its name stays short, on one line and in quotation marks",
          arguments: [("iPhone 17", "“iPhone 17”"), (nil, nil), ("  \n", nil), ("“”", nil), ("a\n\nb", "“a b”"), ("a”. \"b", "“a. b”")] as [(String?, String?)])
    func name(name: String?, shown: String?) {
        #expect(WitlyFreshStart(deviceID: "B", deviceName: name, date: .now, resetIDs: ["r"]).shownName == shown)
        let long = WitlyFreshStart(deviceID: "B", deviceName: String(repeating: "a", count: 500), date: .now, resetIDs: ["r"])
        #expect(long.shownName?.count == WitlyDeviceName.maximumLength + 2)
    }
    
    @Test("A device without a name has sentences of its own, never in quotation marks", arguments: [nil, " ", "“”"] as [String?])
    func withoutName(name: String?) {
        let start = WitlyFreshStart(deviceID: "B", deviceName: name, date: .now, resetIDs: ["r"])
        #expect(start.question == "Somebody started fresh with your account on a device without a name, \(start.shownDate()). If it was you, confirm this phone. If it wasn’t, take your account back.")
        #expect(start.goes(withOthers: false) == "A device without a name is signed out.")
        #expect(start.goes(withOthers: true) == "A device without a name and all your other devices are signed out.")
    }
    
    @Test("Day and time, and the year only if it is another one")
    func date() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/London"))
        let start = WitlyFreshStart(deviceID: "B", deviceName: nil, date: Date(timeIntervalSince1970: 1_798_882_867), resetIDs: ["r"]) // 2 January 2027, 09:41
        let locale = Locale(identifier: "en_GB")
        let sameYear = start.shownDate(now: start.date.addingTimeInterval(86400), calendar: calendar, locale: locale)
        #expect(sameYear.contains("2 January"))
        #expect(sameYear.contains("09:41"))
        #expect(!sameYear.contains("2027"))
        #expect(start.shownDate(now: start.date.addingTimeInterval(400 * 86400), calendar: calendar, locale: locale).contains("2027"))
    }
    
    // MARK: The answers of the server
    
    @Test("An error that can pass is asked about again, a sign-in that is gone or refused takes a new one, and only a server that doesn't know this phone is left alone until the next start of the app", arguments: [
        (AGChatAPIError(status: 404, detail: ""), .known, true), (AGChatAPIError(status: 409, detail: "", code: "caller_device_unknown"), .known, false),
        (AGChatAPIError(status: 403, detail: "", code: "device_signed_out"), .signInNeeded, true), (AGChatAPIError(status: 403, detail: "", code: "sign_in_required"), .signInNeeded, true),
        (AGChatAPIError(status: 500, detail: ""), .later, true), (AGChatAPIError(status: 503, detail: ""), .later, true), (AGChatAPIError(status: 504, detail: ""), .later, true),
        (AGChatAPIError(status: -1, detail: ""), .later, true), (URLError(.notConnectedToInternet), .later, true), (SupabaseAuthError(message: "", status: 503), .later, true),
        (SupabaseAuthError(message: "", status: 401), .signInNeeded, true), (DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "")), .known, true)
    ] as [(any Error, WitlyWasThisYou.Look, Bool)]) // swiftlint:disable:this large_tuple
    func lookFails(error: any Error, look: WitlyWasThisYou.Look, asksAgain: Bool) async {
        server.entries = [.invented("r1", of: "B", at: 1)]
        server.loadError = error
        server.isSignedIn = look != .signInNeeded
        let wasThisYou = makeWasThisYou()
        #expect(await wasThisYou.look() == look)
        #expect(wasThisYou.next == nil)
        
        server.loadError = nil
        await wasThisYou.look()
        #expect(server.looks == (asksAgain ? 2 : 1))
        #expect((wasThisYou.next != nil) == asksAgain)
        
        let afterARestart = makeWasThisYou()
        await afterARestart.look()
        #expect(afterARestart.next != nil)
    }
    
    @Test("A refresh that a newer sign-in has overtaken asks nobody to sign in")
    func overtakenRefresh() async {
        server.loadError = SupabaseAuthError(message: "", status: 401)
        #expect(await makeWasThisYou().look() == .later)
    }
    
    @Test("An answer that didn't get through is never asked for again on this phone, and is sent again until the server has it",
          arguments: [(500, nil), (503, nil), (-1, nil), (409, "caller_device_unknown"), (400, nil), (404, nil), (422, nil), (403, "device_signed_out")] as [(Int, String?)])
    func answerFails(status: Int, code: String?) async throws {
        server.entries = [.invented("r1", of: "B", at: 1)]
        server.answerError = AGChatAPIError(status: status, detail: "", code: code)
        let wasThisYou = makeWasThisYou()
        await wasThisYou.look()
        try wasThisYou.itWasMe(#require(wasThisYou.next))
        for _ in 0..<100 { // It is sent at once, too.
            await Task.yield()
        }
        await wasThisYou.look()
        #expect(wasThisYou.next == nil)
        #expect(wasThisYou.lastPutOff == nil)
        #expect(server.answered.isEmpty)
        
        // A new start of another device is asked about all the same.
        server.entries.append(.invented("r2", of: "C", at: 2))
        let afterARestart = makeWasThisYou()
        await afterARestart.look()
        #expect(afterARestart.next?.deviceID == "C")
        
        server.answerError = nil
        let later = makeWasThisYou()
        await later.look()
        #expect(server.answered == ["r1"])
        #expect(server.entries.map(\.id) == ["r2"])
        await later.look()
        #expect(server.answered == ["r1"], "Not once the server doesn't ask any more")
    }
    
    // MARK: What the phone remembers
    
    @Test("If the app is closed before an answer, the page comes again. Once it was put off, only the notice does")
    func putOff() async throws {
        server.entries = [.invented("r1", of: "B", at: 1)]
        await makeWasThisYou().look()
        
        let wasThisYou = makeWasThisYou()
        await wasThisYou.look()
        try wasThisYou.putOff(#require(wasThisYou.next))
        
        let afterARestart = makeWasThisYou()
        await afterARestart.look()
        #expect(afterARestart.next == nil)
        #expect(afterARestart.lastPutOff?.deviceID == "B")
        #expect(server.answered.isEmpty)
    }
    
    @Test("Taking the account back answers once it is finished, also if the app was closed in the middle", arguments: [false, true])
    func finished(wasClosed: Bool) async throws {
        server.entries = [.invented("r2", of: "B", at: 2), .invented("r1", of: "B", at: 1)]
        var wasThisYou = makeWasThisYou()
        await wasThisYou.look()
        try wasThisYou.beginTakingBack(#require(wasThisYou.next))
        #expect(server.answered.isEmpty)
        if wasClosed {
            wasThisYou = makeWasThisYou()
        }
        #expect(wasThisYou.takingBack?.deviceID == "B")
        wasThisYou.startedFresh(at: Date(timeIntervalSince1970: 3))
        await server.waitForAnswers(2)
        #expect(Set(server.answered) == ["r1", "r2"])
        #expect(wasThisYou.takingBack == nil)
    }
    
    @Test("Taking the account back answers every start that the server listed, and those from before it that turn up later")
    func takingBackAnswersAll() async throws {
        server.entries = [.invented("r3", of: "D", at: 3), .invented("r2", of: "C", at: 2), .invented("r1", of: "B", at: 1)]
        let wasThisYou = makeWasThisYou()
        await wasThisYou.look()
        try wasThisYou.beginTakingBack(#require(wasThisYou.next))
        wasThisYou.startedFresh(at: Date(timeIntervalSince1970: 5))
        await server.waitForAnswers(3)
        #expect(Set(server.answered) == ["r1", "r2", "r3"])
        
        server.entries = [.invented("r6", of: "F", at: 6), .invented("r4", of: "E", at: 4)]
        let later = makeWasThisYou()
        await later.look()
        #expect(later.next?.deviceID == "F", "Only what came after it")
        try later.putOff(#require(later.next))
        #expect(later.next == nil)
        await later.look()
        #expect(Set(server.answered) == ["r1", "r2", "r3", "r4"])
    }
    
    @Test("A start from before one of the user's own is known as such, on the phone that did that too", arguments: [false, true])
    func replaced(isOfThisPhone: Bool) async throws {
        server.entries = [.invented("r5", of: "C", at: 5), .invented("r3", of: "B", at: 3), .invented("r1", of: "D", at: 1)]
        let wasThisYou = makeWasThisYou()
        await wasThisYou.look()
        let newest = try #require(wasThisYou.next)
        #expect(!wasThisYou.isReplaced(newest))
        if isOfThisPhone {
            wasThisYou.startedFresh(at: Date(timeIntervalSince1970: 4))
            #expect(!wasThisYou.isReplaced(newest))
            #expect(wasThisYou.next == newest, "An ordinary start answers nothing")
        } else {
            wasThisYou.itWasMe(newest)
        }
        let older = WitlyFreshStart(deviceID: "B", deviceName: nil, date: Date(timeIntervalSince1970: 3), resetIDs: ["r3"])
        #expect(makeWasThisYou().isReplaced(older))
    }
    
    @Test("One that didn't begin answers nothing, and the phone knows whether the other device is signed out", arguments: [false, true])
    func stopped(isSignedOut: Bool) async throws {
        server.entries = [.invented("r1", of: "B", at: 1)]
        let wasThisYou = makeWasThisYou()
        await wasThisYou.look()
        let start = try #require(wasThisYou.next)
        wasThisYou.beginTakingBack(start)
        wasThisYou.stopTakingBack(isSignedOut: isSignedOut)
        wasThisYou.startedFresh(at: nil)
        await wasThisYou.look()
        #expect(server.answered.isEmpty)
        #expect(wasThisYou.next == start)
        #expect(makeWasThisYou().isSignedOut(start) == isSignedOut)
        
        let newer = WitlyFreshStart(deviceID: "B", deviceName: nil, date: .now, resetIDs: ["r2", "r1"])
        #expect(!wasThisYou.isSignedOut(newer), "It has signed in again since")
    }
    
    @Test("The account can be taken back until every start is answered. One that was put off only counts while its pages are open, and one from before the user's own never")
    func mayTakeBack() async throws {
        server.entries = [.invented("r5", of: "B", at: 5)]
        let wasThisYou = makeWasThisYou()
        #expect(!wasThisYou.mayTakeBack(includesPutOff: true), "Nothing is known yet")
        await wasThisYou.look()
        #expect(wasThisYou.mayTakeBack(includesPutOff: false))
        
        try wasThisYou.putOff(#require(wasThisYou.next))
        #expect(!wasThisYou.mayTakeBack(includesPutOff: false))
        #expect(wasThisYou.mayTakeBack(includesPutOff: true))
        
        try wasThisYou.itWasMe(#require(wasThisYou.lastPutOff))
        #expect(!wasThisYou.mayTakeBack(includesPutOff: true))
        await server.waitForAnswers(1)
        server.entries = [.invented("r3", of: "C", at: 3)]
        await wasThisYou.look()
        #expect(wasThisYou.next != nil)
        #expect(!wasThisYou.mayTakeBack(includesPutOff: true))
    }
    
    @Test("Nothing stays once the account leaves the phone or the server has nothing to ask")
    func forgotten() async throws {
        server.entries = [.invented("r1", of: "B", at: 1)]
        let wasThisYou = makeWasThisYou()
        await wasThisYou.look()
        try wasThisYou.putOff(#require(wasThisYou.next))
        let defaults = try #require(UserDefaults(suiteName: suite))
        #expect(defaults.data(forKey: WitlyWasThisYou.key(userID)) != nil)
        
        server.entries = []
        await wasThisYou.look()
        #expect(defaults.data(forKey: WitlyWasThisYou.key(userID)) == nil)
        
        wasThisYou.beginTakingBack(.init(deviceID: "B", deviceName: nil, date: .now, resetIDs: ["r1"]))
        #expect(wasThisYou.takingBack != nil)
        WitlyWasThisYou.forget(userID: userID, defaults: defaults)
        #expect(wasThisYou.takingBack == nil)
    }
    
    // MARK: - Private
    
    /// Each one is like after a restart of the app.
    private func makeWasThisYou() -> WitlyWasThisYou {
        server.makeWasThisYou(userID: userID, suite: suite)
    }
}

/// Signing the other devices out before an account is taken back.
final class WitlyOtherDevicesTests {
    private var calls = [String]()
    private var logins = [Result<String, any Error>]()
    private var signOuts = [Result<Void, any Error>]()
    /// Nil until it is confirmed.
    private var callsWhenSignedOut: [String]?
    
    @Test("The new sign-in is installed, then it gets the chat login, and only then the others are signed out. After that it gets the login once more")
    func order() async {
        #expect(await makeDevices().signOut(with: .invented()) == nil)
        #expect(calls == ["install", "log in", "sign out", "log in"])
    }
    
    @Test("It repeats until the server confirms it", arguments: [AGChatAPIError(status: 502, detail: "", code: "sign_out_unconfirmed"), AGChatAPIError(status: 500, detail: ""),
                                                                 AGChatAPIError(status: -1, detail: ""), URLError(.networkConnectionLost)] as [any Error])
    func repeats(error: any Error) async {
        signOuts = [.failure(error), .failure(error)]
        #expect(await makeDevices().signOut(with: .invented()) == nil)
        #expect(calls == ["install", "log in", "sign out", "sign out", "sign out", "log in"])
    }
    
    @Test("If the server never confirms it, it says so after some tries, and a later one doesn't install the sign-in again")
    func neverConfirmed() async {
        signOuts = Array(repeating: .failure(AGChatAPIError(status: 502, detail: "", code: "sign_out_unconfirmed")), count: WitlyOtherDevices.tries)
        let devices = makeDevices()
        #expect(await devices.signOut(with: .invented()) == .othersStillSignedIn)
        #expect(calls.filter { $0 == "sign out" }.count == WitlyOtherDevices.tries)
        
        calls = []
        #expect(await devices.signOut(with: .invented()) == nil)
        #expect(calls == ["log in", "sign out", "log in"])
        calls = []
        #expect(await devices.signOut(with: .invented(token: "newer")) == nil)
        #expect(calls == ["install", "log in", "sign out", "log in"])
    }
    
    @Test("Once the others are signed out, that counts, also if the login afterwards fails. Before that nothing says so", arguments: [
        URLError(.timedOut), AGChatAPIError(status: 403, detail: "", code: "sign_in_required")
    ] as [any Error])
    func loginAfterwardsFails(error: any Error) async {
        signOuts = [.failure(AGChatAPIError(status: 404, detail: ""))]
        let devices = makeDevices()
        #expect(await devices.signOut(with: .invented()) == .othersStillSignedIn)
        #expect(callsWhenSignedOut == nil)
        
        (calls, logins) = ([], [.success("FIRST"), .failure(error)])
        #expect(await devices.signOut(with: .invented()) == nil)
        #expect(callsWhenSignedOut == ["log in", "sign out", "log in"])
    }
    
    @Test("If the server doesn't know this phone, it gets the chat login again first")
    func deviceUnknown() async {
        signOuts = [.failure(AGChatAPIError(status: 409, detail: "", code: "caller_device_unknown"))]
        #expect(await makeDevices().signOut(with: .invented()) == nil)
        #expect(calls == ["install", "log in", "sign out", "log in", "sign out", "log in"])
    }
    
    @Test("If another device was quicker, it takes a new sign-in, whichever call says so", arguments: ["sign_in_required", "device_signed_out"], [false, true])
    func quicker(code: String, isOfLogin: Bool) async {
        let error = AGChatAPIError(status: 403, detail: "", code: code)
        if isOfLogin {
            logins = [.failure(error)]
        } else {
            signOuts = [.failure(error)]
        }
        #expect(await makeDevices().signOut(with: .invented()) == .signInRefused)
        #expect(calls == (isOfLogin ? ["install", "log in"] : ["install", "log in", "sign out"]))
    }
    
    @Test("The chat login is repeated without an answer, and nobody is signed out before it is there")
    func loginRepeats() async {
        logins = [.failure(URLError(.timedOut)), .failure(AGChatAPIError(status: 503, detail: ""))]
        #expect(await makeDevices().signOut(with: .invented()) == nil)
        #expect(calls == ["install", "log in", "log in", "log in", "sign out", "log in"])
    }
    
    @Test("What another try can't change ends it, and nobody is signed out", arguments: [
        (.success("another-device"), .othersStillSignedIn), (.failure(WitlyOtherDevices.MissingSecret()), .othersStillSignedIn),
        (.failure(AGChatAPIError(status: 404, detail: "")), .othersStillSignedIn), (.failure(SupabaseAuthError(message: "", status: 401)), .signInRefused),
        (.failure(AGChatAPIError(status: 403, detail: "", code: "deletion_pending")), .beingDeleted)
    ] as [(Result<String, any Error>, WitlyStartFresh.Reason)])
    func loginFails(login: Result<String, any Error>, reason: WitlyStartFresh.Reason) async {
        logins = [login]
        #expect(await makeDevices().signOut(with: .invented()) == reason)
        #expect(calls == ["install", "log in"])
    }
    
    @Test("A sign-in without its session can't take the place of the old one, so nothing is asked")
    func withoutSession() async {
        let credential = WitlyFreshCredential(accessToken: "invented", userID: "user", obtainedAt: .now)
        #expect(await makeDevices().signOut(with: credential) == .othersStillSignedIn)
        #expect(calls.isEmpty)
    }
    
    @Test("What is sent: the secret of this phone and its ID, with the new sign-in, and no device is removed by itself")
    func requests() async throws {
        let suite = "tests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OtherDevicesURLProtocol.self]
        let session = WitlySession(authService: SupabaseAuthService(),
                                   persistence: WitlyMemorySessionPersistence(identifier: "witly.tests.\(UUID().uuidString)", initial: WitlyMadeUp.account))
        let api = AGChatAPIClient(session: session, urlSession: URLSession(configuration: configuration), matrixDeviceID: "FIRST")
        let secrets = WitlyInstallationCredentialStore(keychainService: "tests.\(UUID().uuidString)")
        let keychain = KeychainControllerMock()
        keychain.restorationTokensReturnValue = []
        let chatLogin = WitlyChatLogin(userID: "@sam:one.example.com", deviceID: "FIRST", session: session, apiClient: api, secrets: secrets, keychain: keychain,
                                       defaults: UserDefaults(suiteName: suite) ?? .standard)
        let devices = WitlyOtherDevices(deviceID: "FIRST", session: session, apiClient: api, chatLogin: chatLogin)
        
        #expect(await devices.signOut(with: .invented()) == .othersStillSignedIn)
        #expect(OtherDevicesURLProtocol.requests.isEmpty, "Without a secret none is made: it would be another device's")
        #expect(try secrets.savedSecret(forSupabaseUserID: "user") == nil)
        
        let secret = try secrets.secret(forSupabaseUserID: "user")
        defer { secrets.clear(forSupabaseUserID: "user") }
        #expect(await devices.signOut(with: .invented()) == nil)
        #expect(try await session.validToken() == "invented-fresh-token")
        let wasThisYou = WitlyWasThisYou(userID: "@sam:\(UUID().uuidString)", session: session, apiClient: api, secrets: secrets)
        await wasThisYou.look()
        try wasThisYou.itWasMe(#require(wasThisYou.next))
        for _ in 0..<1000 where OtherDevicesURLProtocol.requests.count < 5 {
            try await Task.sleep(for: .milliseconds(5))
        }
        
        let sent = OtherDevicesURLProtocol.requests
        #expect(sent.map(\.line) == ["POST /provision/installation-sessions", "POST /devices/sign-out-others", "POST /provision/installation-sessions",
                                     "GET /account/identity-resets", "POST /account/identity-resets/r1/answer"])
        #expect(sent.allSatisfy { $0.bearer == "Bearer invented-fresh-token" })
        #expect(sent.filter { !$0.line.hasSuffix("installation-sessions") }.allSatisfy { $0.deviceID == "FIRST" })
        #expect(sent[0].body["installation_secret"] == secret.base64URLEncoded)
        #expect(sent[2].body["installation_secret"] == secret.base64URLEncoded, "The same one")
        #expect(sent[4].body == ["installation_secret": secret.base64URLEncoded])
    }
    
    @Test("Only the sign-in of \"Start fresh\" keeps its session, and it never shows in a log", arguments: [false, true])
    func credential(keepsSession: Bool) async throws {
        let session = WitlySession(authService: SupabaseAuthService(),
                                   persistence: WitlyMemorySessionPersistence(identifier: "witly.tests.\(UUID().uuidString)", initial: WitlyMadeUp.account))
        let fresh = SupabaseSession(accessToken: "invented-fresh-token", refreshToken: "invented-refresh", expiresIn: 3600,
                                    user: .init(id: WitlyMadeUp.account.userId, email: nil, phone: nil))
        let service = WitlyAccountDeletionService(session: session, keepsSession: keepsSession) { _ in .success(fresh) }
        let credential = try await service.completeReauthentication(.google, secret: "")
        #expect(credential.session?.refreshToken == (keepsSession ? "invented-refresh" : nil))
        #expect(!"\(credential)".contains("invented"))
        #expect(try await session.validToken() == WitlyMadeUp.account.supabaseToken, "It isn't installed by that")
    }
    
    // MARK: - Private
    
    private func makeDevices() -> WitlyOtherDevices {
        WitlyOtherDevices(deviceID: "FIRST", actions: .init(install: { [unowned self] _ in calls.append("install") },
                                                            logIn: { [unowned self] in
                                                                calls.append("log in")
                                                                return try logins.isEmpty ? "FIRST" : logins.removeFirst().get()
                                                            }, signOutOthers: { [unowned self] in
                                                                calls.append("sign out")
                                                                if !signOuts.isEmpty {
                                                                    try signOuts.removeFirst().get()
                                                                }
                                                            }, onSignedOut: { [unowned self] in callsWhenSignedOut = calls }, retryDelay: .milliseconds(1)))
    }
}

/// The pages from "Was this you?" to the new code.
final class WitlyTakeBackPagesTests {
    private let start = WitlyStartFreshStandIn()
    private let signIn = WitlyFreshSignInStandIn()
    private let server = WitlyWasThisYouServer()
    private let suite = "tests.\(UUID().uuidString)"
    private var hasMoreDevices: Bool? = true
    private var time = Date(timeIntervalSince1970: 1_800_000_000)
    private var ends = [WitlyStartFreshModel.End]()
    private lazy var wasThisYou = server.makeWasThisYou(userID: "@sam:example.com", suite: suite)
    
    init() {
        signIn.now = { [unowned self] in time }
        server.entries = [.invented("r1", of: "B", at: 1)]
    }
    
    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }
    
    @Test("\"It was me\" answers at once and begins nothing")
    func itWasMe() async throws {
        let model = try await makeModel()
        #expect(model.page == .wasThisYou)
        #expect(!model.canClose && !model.canGoBack, "It wants an answer")
        model.close()
        model.answer(itWasMe: true)
        await server.waitForAnswers(1)
        #expect(server.answered == ["r1"])
        #expect(ends == [.itWasMe])
        #expect(start.runs == 0)
    }
    
    @Test("\"It wasn't me\" leads through the pages of Start fresh, and is answered by nobody before the end")
    func wholeWay() async throws {
        let model = try await makeModel()
        model.answer(itWasMe: false)
        #expect(model.page == .takeBack)
        model.takeBack()
        #expect(model.page == .whatChanges)
        await goToTheRedButton(model)
        #expect(wasThisYou.takingBack == nil)
        start.whileItRuns = { [unowned self] in #expect(wasThisYou.takingBack?.deviceID == "B", "So that a phone that is closed now still knows") }
        await confirm(model)
        #expect(model.page == .done)
        #expect(start.tookBack == [true])
        #expect(server.answered.isEmpty, "The start itself says when it is done")
    }
    
    @Test("\"Not now\", and leaving any page after it, puts it off", arguments: [WitlyStartFreshModel.Page.takeBack, .whatChanges, .check, .confirm])
    func notNow(page: WitlyStartFreshModel.Page) async throws {
        let model = try await makeModel()
        model.answer(itWasMe: false)
        if page != .takeBack {
            model.takeBack()
        }
        if page == .check || page == .confirm {
            model.goOn()
        }
        if page == .confirm {
            await goThroughSignIn(on: model)
        }
        #expect(model.page == page)
        model.close()
        #expect(ends == [.putOff])
        #expect(wasThisYou.next == nil)
        #expect(wasThisYou.lastPutOff?.deviceID == "B")
        #expect(start.runs == 0)
    }
    
    @Test("Back leads to the question, if that was there")
    func back() async throws {
        let model = try await makeModel()
        model.answer(itWasMe: false)
        #expect(model.canGoBack)
        model.goBack()
        #expect(model.page == .wasThisYou)
        #expect(try await !makeModel(isTakingBack: true).canGoBack)
    }
    
    @Test("A phone that is confirmed meanwhile goes on, as the account isn't taken back by that")
    func phoneConfirmed() async throws {
        let model = try await makeModel(isTakingBack: true)
        model.phoneWasConfirmed()
        #expect(ends.isEmpty)
        #expect(start.stops == 0)
    }
    
    @Test("It goes on without the homeserver, which can have ended the login of this phone")
    func withoutTheHomeserver() async throws {
        start.canRemember = false
        let model = try await makeModel(isTakingBack: true)
        model.takeBack()
        await goToTheRedButton(model)
        #expect(signIn.calls == ["challenge", "sign in"])
    }
    
    @Test("If the others aren't certainly signed out, it says so and that nothing has begun")
    func stillSignedIn() async throws {
        start.signsOthersOut = false
        start.outcomes = [.nothingChanged(.othersStillSignedIn)]
        let model = try await makeModel(isTakingBack: true)
        model.takeBack()
        await goToTheRedButton(model)
        await confirm(model)
        #expect(model.page == .failed)
        #expect(model.failure == .othersStillSignedIn)
        #expect(start.state == nil)
        
        model.tryAgain()
        await model.run?.value
        #expect(model.page == .done)
        #expect(signIn.calls == ["challenge", "sign in"], "The same sign-in goes on")
    }
    
    @Test("If another device was quicker, it takes a new sign-in with the same challenge, or with a new one once that is too old", arguments: [false, true])
    func quicker(takesLong: Bool) async throws {
        start.signsOthersOut = false
        start.outcomes = [.nothingChanged(.signInRefused)]
        let model = try await makeModel(isTakingBack: true)
        model.takeBack()
        await goToTheRedButton(model)
        await confirm(model)
        #expect(model.failure == .othersStillSignedIn)
        time += takesLong ? 601 : 60
        model.tryAgain()
        #expect(model.page == .check)
        await goThroughSignIn(on: model)
        #expect(model.page == .confirm)
        #expect(signIn.calls == ["challenge", "sign in"] + (takesLong ? ["challenge"] : []) + ["sign in"])
    }
    
    @Test("If the sign-in was used up after the others were signed out, \"Try again\" leads to a new one, and no page says that nothing has changed")
    func signInUsedUp() async throws {
        start.outcomes = [.nothingChanged(.connection), .nothingChanged(.signInAgain)]
        let model = try await makeModel(isTakingBack: true)
        model.takeBack()
        await goToTheRedButton(model)
        await confirm(model)
        #expect(model.failure == .onlySignedOut)
        
        model.tryAgain()
        await model.run?.value
        #expect(model.page == .check)
        #expect(!model.isSignedIn)
        #expect(model.hasChangedSomething)
        #expect(ends.isEmpty)
    }
    
    @Test("Signed out but not begun: it says that the account isn't safe yet, and \"Try again\" goes on")
    func onlySignedOut() async throws {
        start.outcomes = [.nothingChanged(.connection), .nothingChanged(.notConfirmed)]
        let model = try await makeModel(isTakingBack: true)
        #expect(!model.isOtherSignedOut)
        model.takeBack()
        await goToTheRedButton(model)
        await confirm(model)
        #expect(model.failure == .onlySignedOut)
        #expect(model.hasChangedSomething, "No sentence says that nothing has changed")
        #expect(wasThisYou.takingBack == nil)
        
        model.tryAgain()
        await model.run?.value
        #expect(model.page == .confirm)
        #expect(model.problem == .notConfirmed)
        model.close()
        #expect(ends == [.putOff])
        #expect(wasThisYou.lastPutOff != nil)
        
        #expect(try await makeModel(isTakingBack: true).isOtherSignedOut, "The page doesn't promise it again")
    }
    
    @Test("If the server can't do it for this account yet, it says what is left to do, and nothing begins")
    func notYet() async throws {
        let model = try await makeModel(isTakingBack: true)
        model.canOpenDevices = { true }
        model.takeBack()
        model.goOn()
        #expect(!model.offersDevices)
        model.openDevices()
        #expect(ends.isEmpty)
        
        signIn.challengeError = .homeserverOutdated
        model.begin()
        await model.task?.value
        #expect(model.problem == .notYet)
        #expect(model.page == .check)
        #expect(model.offersDevices)
        #expect(model.canClose && model.canGoBack, "The usual ways back stay")
        #expect(WitlyStartFreshScreen.notYet(offersDevices: true)
            == "Witly can’t do this for your account yet. That’s on us, and nothing has changed. If you don’t recognise a device in Your devices, sign it out there.")
        
        model.openDevices()
        #expect(ends == [.devices])
        #expect(wasThisYou.lastPutOff?.deviceID == "B")
        #expect(start.runs == 0)
    }
    
    @Test("One that was cut off first finishes that")
    func unfinished() async throws {
        start.state = .begun
        let model = try await makeModel()
        #expect(model.page == .unfinished)
        await goThroughSignIn(on: model)
        await model.run?.value
        #expect(model.page == .done)
        #expect(start.tookBack == [true])
    }
    
    // MARK: The words
    
    @Test("What to do first depends on how the user signs in", arguments: [
        ("email", ["email"], "First change your Witly password, and the one for your email if somebody may know it."),
        ("google", ["google"], "First change the password of your Google account."), ("apple", ["apple"], "First change the password of your Apple account."),
        ("phone", ["phone"], "First make sure that nobody else can see the codes sent to your phone number."),
        ("azure", ["azure"], "First change the password of every account you sign in to Witly with."),
        ("google", ["google", "email"], "First change the password of every account you sign in to Witly with."),
        (nil, [], "First change the password of every account you sign in to Witly with.")
    ] as [(String?, [String], String)]) // swiftlint:disable:this large_tuple
    func advice(provider: String?, providers: [String], advice: String) {
        let identity = WitlyAccountIdentity(user: .init(id: "user", email: nil, phone: nil, appMetadata: .init(provider: provider, providers: providers)))
        #expect(WitlyStartFreshModel.advice(for: identity) == advice)
    }
    
    @Test("The last sentence goes once the other device is signed out")
    func wayToTakeBack() {
        #expect(WitlyStartFreshScreen.wayToTakeBack(advice: "First this.", isOtherSignedOut: false)
            == "Signing that device out isn’t enough. First this. Then start fresh once more on this phone. That signs the other device out too.")
        #expect(WitlyStartFreshScreen.wayToTakeBack(advice: "First this.", isOtherSignedOut: true)
            == "Signing that device out isn’t enough. First this. Then start fresh once more on this phone.")
    }
    
    @Test("\"What goes\" names all devices unless there is surely no other one", arguments: [(true, true), (nil, true), (false, false)] as [(Bool?, Bool)])
    func devices(hasMore: Bool?, namesAll: Bool) async throws {
        hasMoreDevices = hasMore
        let model = try await makeModel(isTakingBack: true)
        await model.loadDevices()
        #expect(model.freshStart?.goes(withOthers: model.signsMoreOut) == (namesAll ? "“iPhone 17” and all your other devices are signed out." : "“iPhone 17” is signed out."))
    }
    
    // MARK: - Private
    
    private func makeModel(isTakingBack: Bool = false) async throws -> WitlyStartFreshModel {
        let model = WitlyStartFreshModel(startFresh: start, accountService: WitlyFreshAccountStandIn(), signInService: signIn,
                                         actions: .init(loadApps: { nil }, hasMoreDevices: { [unowned self] _ in hasMoreDevices }, isOwner: { true },
                                                        askLogOut: { _, _ in }, now: { [unowned self] in time }, sleep: { _ in await Task.yield() })) { [unowned self] in ends.append($0) }
        await wasThisYou.look()
        try model.ask(about: #require(wasThisYou.next ?? wasThisYou.lastPutOff), isTakingBack: isTakingBack, with: wasThisYou)
        return model
    }
    
    private func goToTheRedButton(_ model: WitlyStartFreshModel) async {
        model.goOn()
        await goThroughSignIn(on: model)
        #expect(model.page == .confirm)
    }
    
    private func goThroughSignIn(on model: WitlyStartFreshModel) async {
        model.begin()
        await model.task?.value
        model.submitSignIn()
        await model.task?.value
    }
    
    private func confirm(_ model: WitlyStartFreshModel) async {
        model.confirm()
        await model.run?.value
    }
}

/// When the question comes: before the page for the new code, which covers the whole app.
final class WitlyWasThisYouFlowTests {
    private let start = WitlyStartFreshStandIn()
    private let server = WitlyWasThisYouServer()
    private let tabs = NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>()
    private let firstPages = NavigationStackCoordinator()
    private let phoneConfirmed = CurrentValueSubject<Bool, Never>(false)
    private let question = WitlyWasThisYouNotice()
    /// Of its own, as `WitlyChatLogin` is the same for the whole app.
    private let userID = "@sam:\(UUID().uuidString)"
    private let suite = "tests.\(UUID().uuidString)"
    private var model: WitlyStartFreshModel?
    private var hasRoom = true
    private var ends = [WitlyStartFreshModel.End]()
    private var timesAsked = 0
    private var timesAskedForChats = 0
    private let signIn = WitlyFreshSignInStandIn()
    /// Ends each page for signing in again that was opened.
    private var signIns = [(Bool) -> Void]()
    private lazy var wasThisYou = server.makeWasThisYou(userID: userID, suite: suite)
    
    init() {
        server.entries = [.invented("r1", of: "B", at: 1)]
    }
    
    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }
    
    @Test("On an unconfirmed phone the first pages wait, and the question comes before them")
    func beforeTheFirstPages() async {
        let flow = makeFlow()
        flow.resume()
        #expect(flow.asksFirst(isPhoneConfirmed: false))
        #expect(flow.asksFirst(isPhoneConfirmed: false), "Still")
        #expect(tabs.fullScreenCoverCoordinator == nil)
        await flow.asking?.value
        #expect(flow.isOpen)
        #expect(model?.page == .wasThisYou)
        #expect(server.looks == 1)
        
        model?.answer(itWasMe: true)
        #expect(!flow.isOpen)
        #expect(ends == [.itWasMe])
        #expect(!flow.asksFirst(isPhoneConfirmed: false), "Now the page for the new code comes")
    }
    
    @Test("With nothing to ask, or on a server that doesn't know the question, the first pages come right after the answer", arguments: [false, true])
    func nothingToAsk(isOldServer: Bool) async {
        server.entries = []
        server.loadError = isOldServer ? AGChatAPIError(status: 404, detail: "") : nil
        let flow = makeFlow()
        #expect(flow.asksFirst(isPhoneConfirmed: false))
        await flow.asking?.value
        #expect(timesAsked == 1)
        #expect(!flow.isOpen)
        #expect(!flow.asksFirst(isPhoneConfirmed: false))
        #expect(server.looks == 1)
    }
    
    @Test("Without an answer the first pages don't wait for long, and the question opens over them once it can be asked")
    func noAnswer() async throws {
        server.loadError = URLError(.timedOut)
        let flow = makeFlow(patience: .milliseconds(1), retryDelay: .milliseconds(50))
        #expect(flow.asksFirst(isPhoneConfirmed: false))
        for _ in 0..<1000 where timesAsked == 0 {
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(timesAsked == 1)
        #expect(!flow.isOpen)
        #expect(!flow.asksFirst(isPhoneConfirmed: false))
        
        tabs.setFullScreenCoverCoordinator(firstPages)
        server.loadError = nil
        await flow.asking?.value
        #expect(model?.page == .wasThisYou)
        #expect(firstPages.fullScreenCoverCoordinator != nil)
        #expect(timesAsked == 1)
    }
    
    @Test("A confirmed phone is asked too, without waiting for it")
    func confirmedPhone() async {
        phoneConfirmed.send(true)
        let flow = makeFlow()
        #expect(!flow.asksFirst(isPhoneConfirmed: true))
        flow.resume()
        await flow.asking?.value
        #expect(flow.isOpen)
        #expect(ends.isEmpty, "Nobody needs a way back here")
    }
    
    @Test("If the phone is unconfirmed again, as after a start elsewhere, it asks before the page for the new code comes")
    func unconfirmedAgain() async {
        server.entries = []
        let flow = makeFlow()
        _ = flow.asksFirst(isPhoneConfirmed: false)
        await flow.asking?.value
        phoneConfirmed.send(true)
        phoneConfirmed.send(false)
        server.entries = [.invented("r1", of: "B", at: 1)]
        #expect(flow.asksFirst(isPhoneConfirmed: false))
        await flow.asking?.value
        #expect(model?.page == .wasThisYou)
    }
    
    @Test("After \"Not now\" the page doesn't come again, and \"It wasn't me\" leads back to \"Take your account back\"")
    func putOff() async {
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        #expect(question.freshStart == nil)
        model?.answer(itWasMe: false)
        model?.close()
        #expect(ends == [.putOff])
        #expect(question.freshStart?.deviceID == "B")
        #expect(!flow.asksFirst(isPhoneConfirmed: false))
        await flow.asking?.value
        #expect(!flow.isOpen)
        
        tabs.setFullScreenCoverCoordinator(firstPages)
        question.answer(itWasMe: false)
        #expect(model?.page == .takeBack)
        #expect(firstPages.fullScreenCoverCoordinator != nil)
        model?.close()
        #expect(question.freshStart != nil, "It stays until it is answered")
    }
    
    @Test("\"It was me\" in Chats answers and closes the notice")
    func answeredInChats() async {
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        model?.answer(itWasMe: false)
        model?.close()
        question.answer(itWasMe: true)
        #expect(question.freshStart == nil)
        #expect(!flow.isOpen)
        await server.waitForAnswers(1)
        #expect(server.answered == ["r1"])
    }
    
    @Test("The short notice opens the page with the question. An answer there closes the notice, and putting it off again keeps it", arguments: [true, false])
    func openedFromTheShortNotice(itWasMe: Bool) async {
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        model?.answer(itWasMe: false)
        model?.close()
        #expect(!flow.isOpen)
        
        question.open()
        #expect(flow.isOpen)
        #expect(model?.page == .wasThisYou)
        #expect(question.freshStart != nil, "Nothing is answered by that")
        model?.answer(itWasMe: itWasMe)
        if !itWasMe {
            #expect(model?.page == .takeBack)
            model?.close()
        }
        #expect(!flow.isOpen)
        #expect((question.freshStart == nil) == itWasMe)
    }
    
    @Test("\"Continue\" on \"Already started fresh\" leads to the question about that one")
    func startedElsewhere() async {
        server.entries = []
        let flow = makeFlow()
        _ = flow.asksFirst(isPhoneConfirmed: false)
        await flow.asking?.value
        tabs.setFullScreenCoverCoordinator(firstPages)
        flow.open()
        #expect(model?.page == .whatChanges, "An ordinary start")
        server.entries = [.invented("r1", of: "B", at: 1)]
        model?.stand(on: .startedElsewhere)
        model?.goOn()
        #expect(ends == [.startedElsewhere])
        await flow.asking?.value
        #expect(model?.page == .wasThisYou)
    }
    
    @Test("An interrupted start comes first, and knows that it was to take the account back")
    func interrupted() async throws {
        await wasThisYou.look()
        try wasThisYou.beginTakingBack(#require(wasThisYou.next))
        start.state = .begun
        let flow = makeFlow()
        flow.resume()
        #expect(!flow.asksFirst(isPhoneConfirmed: false))
        await flow.looking?.value
        #expect(model?.page == .unfinished)
        #expect(model?.freshStart?.deviceID == "B")
    }
    
    @Test("If the app was closed before anything had begun, it asks again, and nothing was answered")
    func closedBeforeTheStart() async throws {
        await wasThisYou.look()
        try wasThisYou.beginTakingBack(#require(wasThisYou.next))
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        #expect(model?.page == .wasThisYou)
        #expect(wasThisYou.takingBack == nil)
        #expect(server.answered.isEmpty)
    }
    
    @Test("It waits while something is open that has to stay")
    func noRoom() async {
        hasRoom = false
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        #expect(!flow.isOpen)
        hasRoom = true
        flow.resume()
        await flow.asking?.value
        #expect(flow.isOpen)
    }
    
    @Test("Without a sign-in to Witly it asks for one in place, and the question comes right after it", arguments: [false, true])
    func signInNeeded(isConfirmed: Bool) async {
        phoneConfirmed.send(isConfirmed)
        server.loadError = SupabaseAuthError(message: "", status: 401)
        server.isSignedIn = false
        let flow = makeFlow()
        #expect(flow.asksFirst(isPhoneConfirmed: isConfirmed) == !isConfirmed)
        flow.resume()
        await flow.asking?.value
        #expect(flow.isOpen)
        #expect(signIns.count == 1)
        #expect(model == nil)
        
        (server.loadError, server.isSignedIn) = (nil, true)
        signIns.first?(true)
        #expect(ends == [.closed])
        await flow.asking?.value
        #expect(model?.page == .wasThisYou)
        #expect(signIns.count == 1)
    }
    
    @Test("\"Not now\" on that page answers nothing, and it comes again at the next start of the app")
    func signInPutOff() async {
        server.loadError = AGChatAPIError(status: 403, detail: "", code: "device_signed_out")
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        signIns.first?(false)
        #expect(!flow.isOpen)
        await flow.asking?.value
        flow.resume()
        await flow.asking?.value
        #expect(!flow.isOpen)
        #expect(signIns.count == 1)
        #expect(server.answered.isEmpty)
        
        let afterARestart = makeFlow()
        afterARestart.resume()
        await afterARestart.asking?.value
        #expect(signIns.count == 2)
    }
    
    @Test("Taking the account back asks for a new sign-in the same way and goes on after it. \"Not now\" leads back to the page", arguments: [true, false])
    func signInNeededWhenTakingBack(isSignedIn: Bool) async throws {
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        let model = try #require(model)
        model.answer(itWasMe: false)
        model.takeBack()
        model.goOn()
        signIn.challengeError = .notSignedIn
        model.begin()
        for _ in 0..<1000 where signIns.isEmpty {
            await Task.yield()
        }
        #expect(signIns.count == 1)
        #expect(model.page == .check)
        
        signIn.challengeError = nil
        signIns.first?(isSignedIn)
        await model.task?.value
        #expect(signIn.calls == (isSignedIn ? ["challenge", "challenge"] : ["challenge"]))
        #expect(model.signIn.methods.isEmpty == !isSignedIn)
        #expect(model.problem == nil)
        #expect(model.page == .check)
        #expect(flow.isOpen)
        #expect(start.runs == 0)
    }
    
    @Test("If the account can't be taken back yet, Your devices opens on a confirmed phone, and the question stays in Chats. On another phone nothing leads there", arguments: [true, false])
    func notYet(isConfirmed: Bool) async throws {
        phoneConfirmed.send(isConfirmed)
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        let model = try #require(model)
        model.answer(itWasMe: false)
        model.takeBack()
        model.goOn()
        signIn.challengeError = .homeserverOutdated
        model.begin()
        await model.task?.value
        #expect(model.problem == .notYet)
        #expect(signIns.isEmpty)
        
        #expect(model.offersDevices == isConfirmed)
        model.openDevices()
        #expect(ends == (isConfirmed ? [.devices] : []))
        #expect(flow.isOpen == !isConfirmed)
        #expect((question.freshStart?.deviceID == "B") == isConfirmed)
        #expect(server.answered.isEmpty)
        #expect(start.runs == 0)
    }
    
    @Test("A start from before one of the user's own waits until the phone is confirmed. \"It wasn't me\" then leads to Your devices, never to a new start")
    func replacedStart() async {
        server.entries = [.invented("r5", of: "B", at: 5), .invented("r3", of: "C", at: 3)]
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        #expect(model?.freshStart?.deviceID == "B")
        model?.answer(itWasMe: true)
        await flow.asking?.value
        #expect(!flow.isOpen)
        #expect(question.freshStart == nil)
        
        phoneConfirmed.send(true)
        await flow.asking?.value
        #expect(model?.page == .wasThisYou)
        #expect(model?.freshStart?.deviceID == "C")
        model?.answer(itWasMe: false)
        #expect(ends == [.itWasMe, .devices])
        #expect(!flow.isOpen)
        #expect(start.runs == 0)
        await server.waitForAnswers(2)
        #expect(Set(server.answered) == ["r5", "r3"])
    }
    
    @Test("One that was put off before leads there from the notice too")
    func replacedStartFromTheNotice() async throws {
        phoneConfirmed.send(true)
        server.entries = [.invented("r3", of: "C", at: 3)]
        await wasThisYou.look()
        try wasThisYou.putOff(#require(wasThisYou.next))
        wasThisYou.startedFresh(at: Date(timeIntervalSince1970: 5))
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        #expect(question.freshStart?.deviceID == "C")
        question.answer(itWasMe: false)
        #expect(ends == [.devices])
        #expect(!flow.isOpen)
        #expect(question.freshStart == nil)
    }
    
    @Test("After an answer that only stays for a while, such as during an update of the server, it asks again when Witly comes back")
    func unknownForAWhile() async {
        server.loadError = AGChatAPIError(status: 404, detail: "")
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        #expect(!flow.isOpen)
        server.loadError = nil
        flow.resume()
        await flow.asking?.value
        #expect(model?.page == .wasThisYou)
    }
    
    // MARK: The login of the chats has ended
    
    @Test("If the login of the chats ends, the question opens by itself, and they stay until it is answered or put off", arguments: [true, false])
    func chatsWait(isPutOff: Bool) async {
        let flow = makeFlow()
        let end = endOfLogin()
        await waitUntil { flow.isOpen }
        #expect(model?.page == .wasThisYou)
        
        if isPutOff {
            putOffQuestion()
        } else {
            model?.answer(itWasMe: true)
        }
        #expect(!flow.isOpen)
        #expect(await end.value == .signedOut)
    }
    
    @Test("They stay all the way through the pages for taking the account back, also from the notice in Chats")
    func chatsWaitForThePages() async {
        let flow = makeFlow()
        flow.resume()
        await flow.asking?.value
        putOffQuestion()
        question.answer(itWasMe: false)
        #expect(model?.page == .takeBack)
        
        var hasEnded = false
        let end = Task {
            let end = await endOfLogin().value
            hasEnded = true
            return end
        }
        await waitUntil { timesAskedForChats == 1 }
        try? await Task.sleep(for: .milliseconds(20))
        #expect(!hasEnded)
        #expect(flow.isOpen)
        
        model?.close()
        #expect(await end.value == .signedOut)
    }
    
    @Test("They stay from one page to the question after it, whether that page was about another start or the user's own", arguments: [true, false])
    func chatsWaitForTheNextQuestion(isOwn: Bool) async {
        let flow = makeFlow()
        if isOwn {
            flow.open()
        } else {
            server.entries.append(.invented("r2", of: "C", at: 2))
        }
        let end = endOfLogin()
        await waitUntil { flow.isOpen && timesAskedForChats == 1 }
        #expect(model?.freshStart?.deviceID == (isOwn ? nil : "C"))
        
        if isOwn {
            model?.close()
        } else {
            putOffQuestion()
        }
        await waitUntil { flow.isOpen }
        #expect(model?.freshStart?.deviceID == "B")
        #expect(WitlyChatLogin.isWaiting(userID: userID))
        putOffQuestion()
        #expect(await end.value == .signedOut)
    }
    
    @Test("A lost connection doesn't end the wait, and the question opens once it is back")
    func chatsWaitForTheConnection() async {
        server.loadError = URLError(.notConnectedToInternet)
        let flow = makeFlow()
        let end = endOfLogin()
        await waitUntil { server.looks > 15 }
        #expect(WitlyChatLogin.isWaiting(userID: userID))
        
        server.loadError = nil
        await waitUntil { flow.isOpen }
        putOffQuestion()
        #expect(await end.value == .signedOut)
    }
    
    @Test("A refused sign-in ends the wait at once, and nobody is asked to sign in first")
    func chatsGoWithTheSignIn() async {
        server.loadError = AGChatAPIError(status: 403, detail: "", code: "device_signed_out")
        let flow = makeFlow()
        #expect(await endOfLogin().value == .signedOut)
        #expect(signIns.isEmpty)
        #expect(!flow.isOpen)
    }
    
    @Test("If the question can't open or there is none any more, they don't wait for it", arguments: [true, false])
    func chatsDoNotWait(hasRoom: Bool) async {
        self.hasRoom = hasRoom
        if hasRoom {
            server.entries = []
        }
        let flow = makeFlow()
        #expect(await endOfLogin().value == .signedOut)
        #expect(!flow.isOpen)
    }
    
    @Test("The notice is said once for each, and never stays for the next account")
    func notice() {
        let first = WitlyFreshStart(deviceID: "B", deviceName: nil, date: .now, resetIDs: ["r1"])
        question.show(first, onOpen: { }, onAnswer: { _ in })
        #expect(question.say())
        #expect(!question.say())
        question.show(.init(deviceID: "C", deviceName: nil, date: .now, resetIDs: ["r2"]), onOpen: { }, onAnswer: { _ in })
        #expect(question.say())
        _ = makeFlow()
        #expect(question.freshStart == nil)
    }
    
    // MARK: - Private
    
    /// "It wasn't me" and then "Not now", as the question itself can't be closed without an answer.
    private func putOffQuestion() {
        model?.answer(itWasMe: false)
        #expect(model?.page == .takeBack)
        model?.close()
    }
    
    /// The server says that it asks this phone.
    private func endOfLogin() -> Task<WitlyChatLogin.End, Never> {
        let chatLogin = WitlyChatLogin(userID: userID, deviceID: "FIRST", actions: .init(logIn: { throw URLError(.timedOut) }, save: { _ in false }, hasQuestion: { [unowned self] _ in
            timesAskedForChats += 1
            return true
        }, checkDelay: .milliseconds(1)), defaults: UserDefaults(suiteName: suite) ?? .standard)
        return Task { await chatLogin.end() }
    }
    
    private func waitUntil(_ isTrue: () -> Bool) async {
        for _ in 0..<1000 where !isTrue() {
            try? await Task.sleep(for: .milliseconds(2))
        }
        #expect(isTrue())
    }
    
    private func makeFlow(patience: Duration = .seconds(60), retryDelay: Duration = .milliseconds(1)) -> WitlyStartFreshFlow {
        WitlyStartFreshFlow(startFresh: start, wasThisYou: wasThisYou, userID: userID, tabs: tabs, firstPages: firstPages,
                            phoneConfirmed: phoneConfirmed.eraseToAnyPublisher(), retryDelay: retryDelay, defaults: UserDefaults(suiteName: suite) ?? .standard,
                            notice: .init(), question: question, patience: patience,
                            makeModel: { [unowned self] startFresh, onEnd in
                                let model = WitlyStartFreshModel(startFresh: startFresh, accountService: WitlyFreshAccountStandIn(),
                                                                 signInService: signIn,
                                                                 actions: .init(loadApps: { nil }, isOwner: { true }, askLogOut: { _, _ in }), onEnd: onEnd)
                                self.model = model
                                return model
                            }, makeSignIn: { [unowned self] onEnd in
                                signIns.append(onEnd)
                                return WitlyBlankCoordinator()
                            }, makeRoom: { [unowned self] in hasRoom }, onEnd: { [unowned self] in ends.append($0) }, onAsked: { [unowned self] in timesAsked += 1 })
    }
}

// MARK: - Stand-ins

final class WitlyBlankCoordinator: CoordinatorProtocol { }

/// Witly's server, as far as it asks about fresh starts.
final class WitlyWasThisYouServer {
    var entries = [WitlyIdentityResetEntry]()
    var loadError: (any Error)?
    var answerError: (any Error)?
    var isSignedIn = true
    private(set) var looks = 0
    private(set) var answered = [String]()
    
    func makeWasThisYou(userID: String, suite: String) -> WitlyWasThisYou {
        WitlyWasThisYou(userID: userID, actions: .init(load: { [self] in
            looks += 1
            if let loadError { throw loadError }
            return entries
        }, answer: { [self] id in
            if let answerError { throw answerError }
            entries.removeAll { $0.id == id }
            answered.append(id)
        }, isSignedIn: { [self] in isSignedIn }), defaults: UserDefaults(suiteName: suite) ?? .standard)
    }
    
    func waitForAnswers(_ count: Int) async {
        for _ in 0..<1000 where Set(answered).count < count {
            await Task.yield()
        }
    }
}

extension WitlyIdentityResetEntry {
    static func invented(_ id: String, of deviceID: String, at seconds: TimeInterval) -> Self {
        .init(id: id, deviceID: deviceID, deviceName: "iPhone 17", date: Date(timeIntervalSince1970: seconds))
    }
}

private extension WitlyFreshCredential {
    static func invented(token: String = "invented-fresh-token") -> Self {
        .init(accessToken: token, userID: "user", obtainedAt: .now,
              session: .init(accessToken: token, refreshToken: "invented-refresh", expiresIn: 3600, user: .init(id: "user", email: nil, phone: nil)))
    }
}

/// Keeps what was sent, and says yes.
private final nonisolated class OtherDevicesURLProtocol: URLProtocol {
    struct Sent {
        let line: String
        let bearer: String?
        let deviceID: String?
        let body: [String: String]
    }
    
    private static let sent = OSAllocatedUnfairLock<[Sent]>(initialState: [])
    
    static var requests: [Sent] {
        sent.withLock { $0 }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else { return }
        let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Self.read(request.httpBodyStream))) as? [String: String]
        let sent = Sent(line: "\(request.httpMethod ?? "") \(url.path())", bearer: request.value(forHTTPHeaderField: "Authorization"),
                        deviceID: request.value(forHTTPHeaderField: "X-Matrix-Device-Id"), body: body ?? [:])
        Self.sent.withLock { $0.append(sent) }
        let answer = switch url.lastPathComponent {
        case "installation-sessions":
            #"{"homeserver_url": "https://one.example.com", "matrix_user_id": "@sam:one.example.com", "matrix_access_token": "invented", "matrix_device_id": "FIRST"}"#
        case "identity-resets": #"{"resets": [{"id": "r1", "device_id": "B", "device_name": null, "reset_at": "2027-01-02T09:41:07Z"}]}"#
        default: "{}"
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
    
    private static func read(_ stream: InputStream?) -> Data {
        guard let stream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        var count = stream.read(&buffer, maxLength: buffer.count)
        while count > 0 {
            data.append(contentsOf: buffer.prefix(count))
            count = stream.read(&buffer, maxLength: buffer.count)
        }
        return data
    }
}

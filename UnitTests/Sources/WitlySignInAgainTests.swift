//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import os
import Testing

/// A new sign-in to Witly on a phone that still has its chats. Everything here is invented.
@Suite(.serialized)
struct WitlySignInAgainTests {
    private let session = WitlySession(authService: SupabaseAuthService(),
                                       persistence: WitlyMemorySessionPersistence(identifier: "witly.tests.\(UUID().uuidString)", initial: WitlyMadeUp.account))
    private let signedIn = SupabaseSession(accessToken: "invented-new-token", refreshToken: "invented-refresh", expiresIn: 3600,
                                           user: .init(id: "user", email: nil, phone: nil))
    
    @Test("The account of the chats on this phone takes the place of the old sign-in")
    func sameAccount() async throws {
        #expect(await accept(.init(200, user: "@sam:one.example.com")) == nil)
        #expect(try await session.validToken() == "invented-new-token")
        #expect(SignInStatusURLProtocol.bearer == "Bearer invented-new-token", "The server is asked about the new one")
    }
    
    @Test("A different account changes nothing, also one without chats", arguments: [SignInStatusURLProtocol.Answer(200, user: "@nina:two.example.com"), .init(404)])
    func differentAccount(answer: SignInStatusURLProtocol.Answer) async throws {
        #expect(await accept(answer) == .words(.otherAccount()))
        #expect(try await session.validToken() == WitlyMadeUp.account.supabaseToken)
    }
    
    @Test("Without a clear answer it changes nothing either, and says that it couldn't connect",
          arguments: [SignInStatusURLProtocol.Answer(200), .init(500), .init(403), .init(nil)])
    func noAnswer(answer: SignInStatusURLProtocol.Answer) async throws {
        #expect(await accept(answer) == .problem(UntranslatedL10n.screenWitlyAccountDeletionErrorNetwork))
        #expect(try await session.validToken() == WitlyMadeUp.account.supabaseToken)
    }
    
    @Test("The page opens over another one and says whether somebody signed in. If something else closes it, nobody did", arguments: [true, false, nil] as [Bool?])
    func pageOverAnother(answer: Bool?) async {
        let stack = NavigationStackCoordinator()
        var onEnd: ((Bool) -> Void)?
        #expect(stack.fullScreenCoverCoordinator == nil)
        let isSignedIn = Task {
            await stack.witlySignInAgain {
                onEnd = $0
                return WitlyBlankCoordinator()
            }
        }
        for _ in 0..<1000 where onEnd == nil {
            await Task.yield()
        }
        #expect(stack.fullScreenCoverCoordinator != nil)
        if let answer {
            onEnd?(answer)
        } else {
            stack.setFullScreenCoverCoordinator(nil)
        }
        #expect(await isSignedIn.value == (answer == true))
        #expect(stack.fullScreenCoverCoordinator == nil)
    }
    
    @Test
    func words() {
        #expect(WitlyOnboardingAuthWords.signInAgain(isPhone: true) == .init(title: "Sign in again", message: "Your Witly sign-in has ended. Your chats are still on this iPhone, and nothing has changed. Sign in so Witly can check your account."))
        #expect(WitlyOnboardingAuthWords.signInAgain(isPhone: false).message.contains("on this iPad,"))
        #expect(WitlyOnboardingAuthWords.otherAccount(isPhone: true) == .init(title: "That’s a different account", message: "The chats on this iPhone belong to another Witly account. Sign in the way you did for that one. Nothing has changed."))
        #expect(WitlyOnboardingAuthWords.otherAccount(isPhone: false).message.contains("on this iPad "))
    }
    
    private func accept(_ answer: SignInStatusURLProtocol.Answer) async -> WitlyOnboardingAuthRefusal? {
        SignInStatusURLProtocol.answer = answer
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SignInStatusURLProtocol.self]
        return await WitlySignInAgain(userID: "@sam:one.example.com", session: session, urlSession: URLSession(configuration: configuration)).accept(signedIn)
    }
}

/// The login of the chats is got once more while they are open.
final class WitlyChatLoginTests {
    private let userID = "@sam:\(UUID().uuidString)"
    private let suite = "tests.\(UUID().uuidString)"
    private var answers = [Result<InstallationSessionResponse, any Error>]()
    private var canSave = true
    private var saved = [String]()
    private var whileItAsks: () async -> Void = { }
    private var time = Date(timeIntervalSince1970: 1_800_000_000)
    private var timesAsked = 0
    
    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }
    
    @Test("Without a newer login the homeserver has signed this phone out")
    func signedOut() async {
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(saved.isEmpty)
    }
    
    @Test("The new login is kept, and the end of the old one is no sign-out. The next end is")
    func renewed() async throws {
        #expect(try await makeChatLogin().renew() == "FIRST")
        #expect(saved == ["invented-new"])
        #expect(await makeChatLogin().end() == .renewed)
        #expect(await makeChatLogin().end() == .signedOut)
    }
    
    @Test("The chats can hear of the end before the answer with the new login is there")
    func endsDuringTheRequest() async throws {
        var end: Task<WitlyChatLogin.End, Never>?
        whileItAsks = { [unowned self] in
            end = Task { await makeChatLogin().end() }
            for _ in 0..<50 {
                await Task.yield()
            }
        }
        _ = try await makeChatLogin().renew()
        #expect(await end?.value == .renewed)
    }
    
    @Test("If the answer got lost, the login is asked for again, and until it is there nothing counts as a sign-out")
    func lostAnswer() async {
        answers = [.failure(URLError(.networkConnectionLost)), .failure(AGChatAPIError(status: 503, detail: ""))]
        await #expect(throws: URLError.self) { try await makeChatLogin().renew() }
        #expect(await makeChatLogin().end() == .unclear)
        #expect(await makeChatLogin().end() == .renewed)
        #expect(saved == ["invented-new"])
    }
    
    @Test("A lost answer only counts for an hour. Asking again at the end of the login doesn't make it longer, and after it the end is a sign-out")
    func lostAnswerRunsOut() async {
        answers = Array(repeating: .failure(URLError(.timedOut)), count: 4)
        await #expect(throws: URLError.self) { try await makeChatLogin().renew() }
        time += 40 * 60
        #expect(await makeChatLogin().end() == .unclear)
        time += 19 * 60
        #expect(await makeChatLogin().end() == .unclear)
        #expect(timesAsked == 3)
        time += 2 * 60
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAsked == 3, "Nothing is asked for any more")
        #expect(saved.isEmpty)
    }
    
    @Test("A new request starts the hour again, as it can have ended the login too, but not if it was refused", arguments: [false, true])
    func anotherRequest(isRefused: Bool) async {
        answers = Array(repeating: .failure(URLError(.timedOut)), count: 3)
        if isRefused {
            answers[1] = .failure(AGChatAPIError(status: 403, detail: ""))
        }
        await #expect(throws: URLError.self) { try await makeChatLogin().renew() }
        time += 50 * 60
        await #expect(throws: (any Error).self) { try await makeChatLogin().renew() }
        time += 50 * 60
        #expect(await makeChatLogin().end() == (isRefused ? .signedOut : .unclear))
        time += 11 * 60
        #expect(await makeChatLogin().end() == .signedOut)
    }
    
    @Test("A login that couldn't be kept isn't a sign-out either")
    func notSaved() async throws {
        canSave = false
        _ = try await makeChatLogin().renew()
        #expect(await makeChatLogin().end() == .unclear)
        canSave = true
        #expect(await makeChatLogin().end() == .renewed)
    }
    
    @Test("A request that the server refused has changed nothing, so an end after it is a sign-out")
    func refused() async {
        answers = [.failure(AGChatAPIError(status: 403, detail: "", code: "sign_in_required"))]
        await #expect(throws: AGChatAPIError.self) { try await makeChatLogin().renew() }
        #expect(await makeChatLogin().end() == .signedOut)
    }
    
    @Test("Only the server's word that this phone is signed out ends it after a lost answer")
    func signedOutAfterALostAnswer() async {
        answers = [.failure(URLError(.timedOut)), .failure(AGChatAPIError(status: 403, detail: "", code: "sign_in_required")),
                   .failure(AGChatAPIError(status: 403, detail: "", code: "device_signed_out"))]
        await #expect(throws: URLError.self) { try await makeChatLogin().renew() }
        #expect(await makeChatLogin().end() == .unclear)
        #expect(await makeChatLogin().end() == .signedOut)
    }
    
    @Test("The login of another device is never kept")
    func anotherDevice() async throws {
        answers = [.success(.invented(deviceID: "SECOND"))]
        #expect(try await makeChatLogin().renew() == "SECOND")
        #expect(saved.isEmpty)
        #expect(await makeChatLogin().end() == .signedOut)
    }
    
    @Test("Only the token changes in what opens the chats, and only for the same user and device")
    func save() {
        let old = RestorationToken(session: Session(accessToken: "invented-old", refreshToken: nil, userId: userID, deviceId: "FIRST", homeserverUrl: "https://one.example.com",
                                                    oauthData: nil, slidingSyncVersion: .unstable),
                                   sessionDirectories: .init(), passphrase: Data("invented".utf8), pusherNotificationClientIdentifier: "pusher")
        let kept = OSAllocatedUnfairLock(uncheckedState: old)
        let keychain = KeychainControllerMock()
        keychain.restorationTokensClosure = { [userID] in [.init(userID: userID, restorationToken: kept.withLockUnchecked { $0 })] }
        keychain.setRestorationTokenForUsernameClosure = { token, _ in kept.withLockUnchecked { $0 = token } }
        
        #expect(!WitlyChatLogin.save(.invented(userID: userID, deviceID: "SECOND"), of: userID, in: keychain))
        #expect(!WitlyChatLogin.save(.invented(userID: "@nina:two.example.com"), of: userID, in: keychain))
        #expect(!keychain.setRestorationTokenForUsernameCalled)
        
        #expect(WitlyChatLogin.save(.invented(userID: userID), of: userID, in: keychain))
        let new = kept.withLockUnchecked { $0 }
        #expect(new.session.accessToken == "invented-new")
        #expect(new.session.deviceId == "FIRST")
        #expect(new.session.homeserverUrl == "https://one.example.com")
        #expect(new.sessionDirectories == old.sessionDirectories)
        #expect(new.passphrase == old.passphrase)
        #expect(new.pusherNotificationClientIdentifier == "pusher")
        
        keychain.setRestorationTokenForUsernameClosure = nil
        #expect(!WitlyChatLogin.save(.invented(userID: userID, token: "invented-newer"), of: userID, in: keychain), "The keychain didn't take it")
    }
    
    // MARK: - Private
    
    /// Each one is like another part of the app.
    private func makeChatLogin() -> WitlyChatLogin {
        WitlyChatLogin(userID: userID, deviceID: "FIRST", actions: .init(logIn: { [unowned self] in
            timesAsked += 1
            await whileItAsks()
            return try answers.isEmpty ? .invented() : answers.removeFirst().get()
        }, save: { [unowned self] in
            guard canSave else { return false }
            saved.append($0.matrixAccessToken)
            return true
        }), defaults: UserDefaults(suiteName: suite) ?? .standard) { [unowned self] in time }
    }
}

private extension InstallationSessionResponse {
    static func invented(userID: String = "@sam:one.example.com", deviceID: String = "FIRST", token: String = "invented-new") -> Self {
        .init(homeserverUrl: "https://elsewhere.example.com", matrixUserId: userID, matrixAccessToken: token, matrixDeviceId: deviceID, matrixRefreshToken: nil, isFirstInstall: false)
    }
}

/// Says whose account it is.
final nonisolated class SignInStatusURLProtocol: URLProtocol {
    struct Answer {
        /// Nil without a connection.
        let status: Int?
        let user: String?
        
        init(_ status: Int?, user: String? = nil) {
            (self.status, self.user) = (status, user)
        }
    }
    
    private static let state = OSAllocatedUnfairLock<(answer: Answer, bearer: String?)>(initialState: (.init(nil), nil))
    
    static var answer: Answer {
        get { state.withLock { $0.answer } }
        set { state.withLock { $0.answer = newValue } }
    }
    
    static var bearer: String? {
        state.withLock { $0.bearer }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        let bearer = request.value(forHTTPHeaderField: "Authorization")
        Self.state.withLock { $0.bearer = bearer }
        let answer = Self.answer
        guard let url = request.url, url.path().hasSuffix("/provision/status"), let status = answer.status,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let user = answer.user.map { "\"\($0)\"" } ?? "null"
        let body = #"{"homeserver_id": "one", "status": "READY", "doublepuppet_registered": true, "matrix_user_id": \#(user)}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

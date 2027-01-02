//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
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
    /// Nil while the homeserver can't say.
    private var isWorking: Bool? = true
    private var timesCheckedLogin = 0
    /// Nil while the server can't say.
    private var hasQuestion: Bool? = false
    /// From which check of the login on the homeserver says yes.
    private var acceptsFrom: Int?
    private var whileItLooks: () -> Void = { }
    /// Whether the pages were open each time that the server was asked about the question.
    private var timesAskedAboutQuestion = [Bool]()
    private var cancellables = Set<AnyCancellable>()
    
    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }
    
    @Test("Without a newer login the homeserver has signed this phone out")
    func signedOut() async {
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(saved.isEmpty)
        #expect(timesAskedAboutQuestion == [false])
    }
    
    // MARK: The question "Was this you?"
    
    @Test("While the server asks this phone, the chats stay. Once the others are signed out, they open with the new login")
    func waitsForTheQuestion() async {
        hasQuestion = true
        onQuestion { [unowned self] in
            Task { [unowned self] in
                _ = try? await makeChatLogin().renew()
                makeChatLogin().othersSignedOut()
            }
        }
        #expect(await makeChatLogin().end() == .renewed)
        #expect(saved == ["invented-new"])
        #expect(defaults.object(forKey: WitlyChatLogin.waitingKey(userID)) == nil)
    }
    
    @Test("If the account isn't taken back, the end is a sign-out after all")
    func questionClosed() async {
        hasQuestion = true
        onQuestion { [userID] in WitlyChatLogin.questionClosed(userID: userID) }
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAsked == 0)
    }
    
    @Test("While the account is taken back a newer login doesn't open the chats again before the others are signed out")
    func endsWhileTakingBack() async throws {
        hasQuestion = true
        WitlyChatLogin.questionOpened(userID: userID)
        _ = try await makeChatLogin().renew()
        var isOver = false
        onQuestion { [unowned self] in
            Task { [unowned self] in
                try? await Task.sleep(for: .milliseconds(20))
                isOver = true
                makeChatLogin().othersSignedOut()
            }
        }
        #expect(await makeChatLogin().end() == .renewed)
        #expect(isOver)
        #expect(timesAskedAboutQuestion == [true])
    }
    
    @Test("If the server says no, nothing waits, also while the pages are open")
    func noQuestion() async {
        WitlyChatLogin.questionOpened(userID: userID)
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAskedAboutQuestion == [true])
        WitlyChatLogin.forget(userID: userID, defaults: defaults)
    }
    
    @Test("If the server can't say, it is asked again for two minutes", arguments: [false, true])
    func noAnswerAboutTheQuestion(comesBack: Bool) async {
        hasQuestion = nil
        whileItLooks = { [unowned self] in
            time += 50
            if comesBack, timesAskedAboutQuestion.count == 3 {
                hasQuestion = true
            }
        }
        var hasOpened = false
        onQuestion { [userID] in
            hasOpened = true
            WitlyChatLogin.questionClosed(userID: userID)
        }
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAskedAboutQuestion.count == 3)
        #expect(hasOpened == comesBack)
    }
    
    @Test("Once the user has left the phone, nobody is asked any more")
    func leavesWhileItAsks() async {
        hasQuestion = nil
        whileItLooks = { [unowned self] in WitlyChatLogin.forget(userID: userID, defaults: defaults) }
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAskedAboutQuestion.count == 1)
        
        answers = Array(repeating: .failure(URLError(.timedOut)), count: 3)
        _ = try? await makeChatLogin().renew()
        whileItAsks = { [unowned self] in WitlyChatLogin.forget(userID: userID, defaults: defaults) }
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAsked == 2)
        #expect(timesAskedAboutQuestion.count == 1)
    }
    
    @Test("A login that works starts the hour anew for the next time. One that doesn't work leaves it as it was", arguments: [true, false])
    func hourStartsAnew(isWorking: Bool) async throws {
        self.isWorking = isWorking
        _ = try await makeChatLogin().renew()
        #expect(await makeChatLogin().end() == .renewed)
        
        time += 90 * 60
        hasQuestion = true
        onQuestion { [userID] in WitlyChatLogin.questionClosed(userID: userID) }
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAskedAboutQuestion == (isWorking ? [false] : []))
    }
    
    @Test("Without an answer the homeserver is asked three times whether the new login works", arguments: [2, 3, nil])
    func asksAgainWhetherItWorks(acceptsFrom: Int?) async throws {
        (isWorking, self.acceptsFrom) = (nil, acceptsFrom)
        _ = try await makeChatLogin().renew()
        #expect(await makeChatLogin().end() == .renewed)
        #expect(timesCheckedLogin == acceptsFrom ?? 3)
        #expect((defaults.object(forKey: WitlyChatLogin.waitingKey(userID)) == nil) == (acceptsFrom != nil))
    }
    
    @Test("A new login opens the chats again, however long ago they first had none")
    func newLoginAfterTheLimit() async throws {
        isWorking = false
        _ = try await makeChatLogin().renew()
        #expect(await makeChatLogin().end() == .renewed)
        #expect(timesCheckedLogin == 1, "A clear no is enough")
        
        time += 21 * 24 * 60 * 60
        _ = try await makeChatLogin().renew()
        #expect(await makeChatLogin().end() == .renewed)
        #expect(await makeChatLogin().end() == .signedOut)
    }
    
    @Test("Once a sign-out starts, no login is asked for any more")
    func signOutStarts() async {
        answers = Array(repeating: .failure(URLError(.timedOut)), count: 5)
        _ = try? await makeChatLogin().renew()
        whileItAsks = { [userID] in
            _ = WitlySignOut { }.start(ClientProxyMock(.init(userID: userID)))
        }
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAsked == 2)
    }
    
    @Test("The chats never stay for more than two hours without a login, also if one is asked for shortly before")
    func twoHours() async {
        let start = time
        hasQuestion = true
        answers = Array(repeating: .failure(URLError(.timedOut)), count: 30)
        onQuestion { [unowned self] in
            time += 50 * 60
            Task { [unowned self] in
                _ = try? await makeChatLogin().renew()
                WitlyChatLogin.questionClosed(userID: userID)
            }
        }
        var hasAskedAgain = false
        whileItAsks = { [unowned self] in
            time += 10 * 60
            guard !hasAskedAgain, time.timeIntervalSince(start) >= 110 * 60 else { return }
            // Counts for an hour of its own, so only the limit can end it.
            hasAskedAgain = true
            _ = try? await makeChatLogin().renew()
        }
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(hasAskedAgain)
        #expect(time.timeIntervalSince(start) == 120 * 60)
        #expect(timesAskedAboutQuestion.count == 1)
    }
    
    @Test("What our server says decides: a phone that was signed out loses its chats at once, and one that it asks keeps them for the question", arguments: [true, false])
    func serverDecides(isSignedOut: Bool) async {
        QuestionURLProtocol.answers.withLock {
            $0["Bearer \(userID)"] = isSignedOut ? (403, #"{"detail": {"code": "device_signed_out", "message": "invented"}}"#)
                : (200, #"{"resets": [{"id": "r1", "device_id": "B", "device_name": null, "reset_at": "2027-01-02T09:41:07Z"}]}"#)
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [QuestionURLProtocol.self]
        let session = WitlySession(authService: SupabaseAuthService(),
                                   persistence: WitlyMemorySessionPersistence(identifier: "witly.tests.\(UUID().uuidString)", initial: WitlyMadeUp.account))
        await session.establish(from: .init(accessToken: userID, refreshToken: "invented", expiresIn: 3600, user: .init(id: "user", email: nil, phone: nil)))
        let chatLogin = WitlyChatLogin(userID: userID, deviceID: "FIRST", session: session,
                                       apiClient: AGChatAPIClient(session: session, urlSession: URLSession(configuration: configuration), matrixDeviceID: "FIRST"),
                                       keychain: KeychainControllerMock(), defaults: defaults)
        var hasOpened = false
        onQuestion { [userID] in
            hasOpened = true
            WitlyChatLogin.questionClosed(userID: userID)
        }
        #expect(await chatLogin.end() == .signedOut)
        #expect(hasOpened == !isSignedOut)
        WitlyWasThisYou.forget(userID: userID, defaults: .standard)
    }
    
    @Test("The chats wait for an hour at most, and a restart of the app doesn't make it longer")
    func questionRunsOut() async {
        hasQuestion = true
        onQuestion { [unowned self] in time += 40 * 60 }
        let first = Task { await makeChatLogin().end() }
        for _ in 0..<1000 where timesAskedAboutQuestion.isEmpty {
            await Task.yield()
        }
        try? await Task.sleep(for: .milliseconds(20))
        #expect(defaults.object(forKey: WitlyChatLogin.waitingKey(userID)) != nil)
        // As after a restart.
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(await first.value == .signedOut)
        #expect(timesAskedAboutQuestion.count == 2)
        
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAskedAboutQuestion.count == 2, "Nobody is asked any more")
        WitlyChatLogin.forget(userID: userID, defaults: defaults)
        hasQuestion = false
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAskedAboutQuestion.count == 3, "Only for the next sign-in")
    }
    
    // MARK: A newer login
    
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
        #expect(await makeChatLogin().end() == .renewed)
        #expect(timesAsked == 3)
        #expect(saved == ["invented-new"])
    }
    
    @Test("A lost answer only counts for an hour. Asking again at the end of the login doesn't make it longer, and after it the end is a sign-out")
    func lostAnswerRunsOut() async {
        answers = Array(repeating: .failure(URLError(.timedOut)), count: 4)
        whileItAsks = { [unowned self] in time += 25 * 60 }
        await #expect(throws: URLError.self) { try await makeChatLogin().renew() }
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAsked == 3, "Nothing is asked for after the hour")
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
        #expect(await makeChatLogin().end() == (isRefused ? .signedOut : .renewed))
        #expect(timesAsked == (isRefused ? 2 : 4))
    }
    
    @Test("A login that couldn't be kept isn't a sign-out either")
    func notSaved() async throws {
        canSave = false
        _ = try await makeChatLogin().renew()
        whileItAsks = { [unowned self] in canSave = timesAsked == 3 }
        #expect(await makeChatLogin().end() == .renewed)
        #expect(timesAsked == 3)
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
        #expect(await makeChatLogin().end() == .signedOut)
        #expect(timesAsked == 3)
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
        }, isWorking: { [unowned self] in
            timesCheckedLogin += 1
            if timesCheckedLogin == acceptsFrom {
                isWorking = true
            }
            return isWorking
        }, hasQuestion: { [unowned self] in
            timesAskedAboutQuestion.append($0)
            whileItLooks()
            return hasQuestion
        }, checkDelay: .milliseconds(1), questionDelay: .milliseconds(1), retryDelay: .milliseconds(1)), defaults: defaults) { [unowned self] in time }
    }
    
    private var defaults: UserDefaults {
        UserDefaults(suiteName: suite) ?? .standard
    }
    
    /// What happens once the question has to open.
    private func onQuestion(_ action: @escaping () -> Void) {
        WitlyChatLogin.questions
            .filter { [userID] in $0 == userID }
            .sink { _ in action() }
            .store(in: &cancellables)
    }
}

private extension InstallationSessionResponse {
    static func invented(userID: String = "@sam:one.example.com", deviceID: String = "FIRST", token: String = "invented-new") -> Self {
        .init(homeserverUrl: "https://elsewhere.example.com", matrixUserId: userID, matrixAccessToken: token, matrixDeviceId: deviceID, matrixRefreshToken: nil, isFirstInstall: false)
    }
}

/// What our server says about "Was this you?", for each sign-in.
private final nonisolated class QuestionURLProtocol: URLProtocol {
    static let answers = OSAllocatedUnfairLock<[String: (status: Int, body: String)]>(initialState: [:])
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        let bearer = request.value(forHTTPHeaderField: "Authorization") ?? ""
        guard let url = request.url, url.path().hasSuffix("/account/identity-resets"), let answer = Self.answers.withLock({ $0[bearer] }),
              let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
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

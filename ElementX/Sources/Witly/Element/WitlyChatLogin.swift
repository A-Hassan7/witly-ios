//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import MatrixRustSDK

/// Gets the chat login of this phone once more while the chats are open. Homeservers before Tuwunel 1.8 end the login that the chats have
/// then. That must never count as a sign-out, as everything on this phone would go.
final class WitlyChatLogin {
    struct Actions {
        var logIn: () async throws -> InstallationSessionResponse
        /// Keeps the new login for the next time that the chats are opened.
        /// - Returns: Whether the phone has it now.
        var save: (InstallationSessionResponse) -> Bool
        /// Whether the homeserver accepts the login that the phone has now. Nil if it can't say right now.
        var isWorking: () async -> Bool? = { false }
        /// Whether the server wants to know from this phone if a fresh start was the user. Nil if it can't say right now.
        var hasQuestion: (_ isOpen: Bool) async -> Bool? = { _ in false }
        var checkDelay = Duration.seconds(1)
        var questionDelay = Duration.seconds(5)
        var retryDelay = Duration.seconds(30)
    }
    
    /// Why the homeserver doesn't know the login of the open chats any more.
    nonisolated enum End: Equatable {
        /// Not because of this phone.
        case signedOut
        /// This phone has a newer one, so the chats only have to be opened again.
        case renewed
        /// This phone has just asked for a newer one and doesn't have it. Nothing may be removed for now.
        case unclear
    }
    
    /// The users whose chats are still open with the login from before.
    private static var renewed = Set<String>()
    private static var running = [String: Task<String, any Error>]()
    /// The users who see "Was this you?" or take their account back, until the others are signed out.
    private static var asking = Set<String>()
    /// Those of them whose chats have no login and only stay for that.
    private static var waiting = Set<String>()
    /// How often each user has left this phone, so that nothing goes on for them afterwards.
    private static var departures = [String: Int]()
    
    /// The chats of this user have lost their login, and only stay for the question. So it has to open now.
    static let questions = PassthroughSubject<String, Never>()
    
    private let userID: String
    private let deviceID: String?
    private let actions: Actions
    private let defaults: UserDefaults
    private let now: () -> Date
    
    /// How long a request without a clear answer can be why the old login has ended. After that the end is a sign-out.
    /// Also how long the chats wait for an answer to "Was this you?", counted from the first end, across restarts. They never stay for more
    /// than twice as long without a login that works.
    static let patience: TimeInterval = 60 * 60
    /// How long the server can take to say whether it asks this phone.
    static let questionPatience: TimeInterval = 2 * 60
    
    init(userID: String, deviceID: String?, actions: Actions, defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.userID = userID
        self.deviceID = deviceID
        self.actions = actions
        self.defaults = defaults
        self.now = now
    }
    
    static func key(_ userID: String) -> String {
        "witly.chatLogin.\(userID)"
    }
    
    /// Since when the chats have no login that works.
    static func waitingKey(_ userID: String) -> String {
        "witly.chatsWaiting.\(userID)"
    }
    
    static func forget(userID: String, defaults: UserDefaults) {
        defaults.removeObject(forKey: key(userID))
        defaults.removeObject(forKey: waitingKey(userID))
        renewed.remove(userID)
        asking.remove(userID)
        leaves(userID: userID)
    }
    
    /// Call when the user starts to leave this phone: nothing is asked for any more, though the rest is only forgotten at the end.
    static func leaves(userID: String) {
        departures[userID, default: 0] += 1
    }
    
    static func isWaiting(userID: String) -> Bool {
        waiting.contains(userID)
    }
    
    static func questionOpened(userID: String) {
        asking.insert(userID)
    }
    
    /// Nothing waits for the question any more: it is answered or put off, or can't be shown.
    static func questionClosed(userID: String) {
        asking.remove(userID)
    }
    
    /// From here on the phone can use the login that it has now.
    func othersSignedOut() {
        Self.questionClosed(userID: userID)
    }
    
    /// - Returns: The ID of the device that it is for.
    func renew() async throws -> String {
        try await renew(remembersTime: true)
    }
    
    /// Call when the homeserver doesn't know the login of the open chats, before anything is removed. It can take as long as the chats may stay.
    func end() async -> End {
        let departures = Self.departures[userID]
        let since = defaults.object(forKey: Self.waitingKey(userID)) as? Date ?? now()
        defaults.set(since, forKey: Self.waitingKey(userID))
        
        while true {
            _ = try? await Self.running[userID]?.value
            // A new login counts however long the chats had none.
            guard Self.renewed.contains(userID) || isLess(than: 2 * Self.patience, since: since) else { return .signedOut }
            let isOwnDoing = Self.renewed.contains(userID) || askedAt != nil
            if !isOwnDoing || Self.asking.contains(userID) {
                await waitForAnswer(since: since)
                _ = try? await Self.running[userID]?.value
            }
            guard Self.departures[userID] == departures else { return .signedOut }
            if Self.renewed.remove(userID) != nil {
                let isWorking = await isWorking()
                guard Self.departures[userID] == departures else { return .signedOut }
                if isWorking {
                    defaults.removeObject(forKey: Self.waitingKey(userID))
                }
                return .renewed
            }
            guard askedAt != nil else { return .signedOut }
            do {
                // With the time of the first request, or the mark would never run out.
                _ = try await renew(remembersTime: false)
            } catch let error as AGChatAPIError where error.status == 403 && error.code == "device_signed_out" {
                Self.forget(userID: userID, defaults: defaults)
                return .signedOut
            } catch {
                WitlyLog.warning("The chats have no login for now, and everything stays")
            }
            guard Self.departures[userID] == departures else { return .signedOut }
            if !Self.renewed.contains(userID) {
                guard await (try? Task.sleep(for: actions.retryDelay)) != nil else { return .unclear }
            }
        }
    }
    
    // MARK: - Private
    
    private func isLess(than time: TimeInterval, since date: Date) -> Bool {
        abs(now().timeIntervalSince(date)) < time // Also if the clock was wrong then.
    }
    
    /// Asked three times at most, as the chats stay closed meanwhile.
    private func isWorking() async -> Bool {
        for _ in 0..<2 {
            if let answer = await actions.isWorking() { return answer }
            try? await Task.sleep(for: actions.checkDelay)
        }
        return await actions.isWorking() ?? false
    }
    
    /// Somebody else can have ended the login, and only who still has the chats can take the account back from here. Without the server's
    /// word that it asks this phone, nothing waits for longer than the server may take to give it.
    private func waitForAnswer(since: Date) async {
        guard isLess(than: Self.patience, since: since), await hasQuestion() else { return }
        
        WitlyLog.warning("The chats have no login, and stay until the question is answered")
        Self.questionOpened(userID: userID)
        Self.waiting.insert(userID)
        defer { Self.waiting.remove(userID) }
        Self.questions.send(userID)
        while Self.asking.contains(userID), isLess(than: Self.patience, since: since) {
            guard await (try? Task.sleep(for: actions.checkDelay)) != nil else { return }
        }
    }
    
    private func hasQuestion() async -> Bool {
        let departures = Self.departures[userID]
        let wasOpen = Self.asking.contains(userID)
        let start = now()
        while true {
            let answer = await actions.hasQuestion(wasOpen)
            // The pages can have ended meanwhile, or the user has left.
            guard Self.departures[userID] == departures, !wasOpen || Self.asking.contains(userID) else { return false }
            if let answer {
                return answer
            }
            guard isLess(than: Self.questionPatience, since: start),
                  await (try? Task.sleep(for: actions.questionDelay)) != nil else { return false }
        }
    }
    
    /// When a new one was asked for that this phone doesn't have. Nil if that is too long ago.
    private var askedAt: Date? {
        guard let date = defaults.object(forKey: Self.key(userID)) as? Date, isLess(than: Self.patience, since: date) else { return nil }
        return date
    }
    
    private func renew(remembersTime: Bool) async throws -> String {
        let task = Task { try await logIn(remembersTime: remembersTime) }
        Self.running[userID] = task
        defer { Self.running[userID] = nil }
        return try await task.value
    }
    
    private func logIn(remembersTime: Bool) async throws -> String {
        let askedBefore = askedAt
        // Before the request: the answer can get lost, or come after the chats have heard of it.
        if remembersTime {
            defaults.set(now(), forKey: Self.key(userID))
        }
        let login: InstallationSessionResponse
        do {
            login = try await actions.logIn()
        } catch {
            if Self.isRefusal(error) {
                defaults.set(askedBefore, forKey: Self.key(userID))
            }
            throw error
        }
        guard login.matrixDeviceId == deviceID else {
            defaults.set(askedBefore, forKey: Self.key(userID))
            return login.matrixDeviceId
        }
        if actions.save(login) {
            Self.renewed.insert(userID)
            defaults.removeObject(forKey: Self.key(userID))
        } else {
            WitlyLog.error("The new chat login couldn't be kept")
        }
        return login.matrixDeviceId
    }
    
    /// Certain that the homeserver wasn't asked.
    private static func isRefusal(_ error: Error) -> Bool {
        guard let error = error as? AGChatAPIError else { return error is WitlyOtherDevices.MissingSecret || error is SupabaseAuthError }
        return (400..<500).contains(error.status) && error.status != 408
    }
}

extension WitlyChatLogin {
    convenience init(userID: String, deviceID: String?, session: WitlySession = WitlySession(), apiClient: AGChatAPIClient? = nil,
                     secrets: WitlyInstallationCredentialStore = WitlyInstallationCredentialStore(),
                     keychain: KeychainControllerProtocol = KeychainController(service: .sessions, accessGroup: InfoPlistReader.main.keychainAccessGroupIdentifier),
                     defaults: UserDefaults = .standard) {
        let apiClient = apiClient ?? AGChatAPIClient(session: session, matrixDeviceID: deviceID)
        self.init(userID: userID, deviceID: deviceID, actions: .init(logIn: {
            guard let witlyUserID = await session.userID, let secret = try secrets.savedSecret(forSupabaseUserID: witlyUserID) else {
                throw WitlyOtherDevices.MissingSecret()
            }
            return try await apiClient.createInstallationSession(installationSecret: secret)
        }, save: { Self.save($0, of: userID, in: keychain) }, isWorking: {
            guard let session = Self.token(of: userID, in: keychain)?.session else { return false }
            return await Self.isAccepted(session)
        }, hasQuestion: { isOpen in
            let wasThisYou = WitlyWasThisYou(userID: userID, session: session, apiClient: apiClient, secrets: secrets)
            return switch await wasThisYou.look() {
            case .known: wasThisYou.mayTakeBack(includesPutOff: isOpen)
            case .signInNeeded: false
            case .later: nil
            }
        }), defaults: defaults)
    }
    
    static func save(_ login: InstallationSessionResponse, of userID: String, in keychain: KeychainControllerProtocol) -> Bool {
        guard login.matrixUserId == userID, let old = token(of: userID, in: keychain),
              old.session.deviceId == login.matrixDeviceId else { return false }
        let session = Session(accessToken: login.matrixAccessToken, refreshToken: login.matrixRefreshToken, userId: userID,
                              deviceId: login.matrixDeviceId, homeserverUrl: old.session.homeserverUrl, oauthData: old.session.oauthData,
                              slidingSyncVersion: old.session.slidingSyncVersion)
        keychain.setRestorationToken(.init(session: session, sessionDirectories: old.sessionDirectories, passphrase: old.passphrase,
                                           pusherNotificationClientIdentifier: old.pusherNotificationClientIdentifier), forUsername: userID)
        // Storing it says nothing when it fails.
        return token(of: userID, in: keychain)?.session.accessToken == login.matrixAccessToken
    }
    
    private static func isAccepted(_ session: Session) async -> Bool? {
        guard let url = URL(string: session.homeserverUrl)?.appending(path: "_matrix/client/v3/account/whoami") else { return false }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        let response = try? await URLSession.witly.data(for: request).1 as? HTTPURLResponse
        return switch response?.statusCode {
        case 200: true
        case 401, 403: false
        default: nil
        }
    }
    
    private static func token(of userID: String, in keychain: KeychainControllerProtocol) -> RestorationToken? {
        keychain.restorationTokens().first { $0.userID == userID }?.restorationToken
    }
}

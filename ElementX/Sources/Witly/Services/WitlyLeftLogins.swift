//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The logins to chat apps that this phone has started and that haven't ended yet, kept for when `WitlyOpenLogins`
/// can't end one: the user left it without a connection, or iOS closed the app.
///
/// One that was still on its page when the app was closed goes on, as the user may be approving it in the other app, or
/// has just done so. iOS closing the app looks the same as the user doing it. Such a login is ended only before the next
/// one for the same app, or runs out.
///
/// Only logins of this phone are in here, so one that the user is doing on another phone is never touched. An ID opens
/// nothing without the user's sign-in.
final class WitlyLeftLogins {
    static let shared = WitlyLeftLogins()
    /// As long as the bridge keeps a login.
    static let lifetime: TimeInterval = 30 * 60
    
    private struct Login: Codable {
        let id: String
        let service: BridgeService
        let startedAt: Date
        /// Whether the user left it, so that it has to end.
        var isLeft = false
    }
    
    static let key = "witlyOpenLogins"
    
    private let defaults: UserDefaults
    private let now: () -> Date
    /// Those that a page still shows or is ending. Empty when the app has just been opened.
    private var onPage: Set<String> = []
    private var isEnding = false
    
    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
    }
    
    /// For a sign-out: the logins are the old account's.
    static func forget(defaults: UserDefaults) {
        defaults.removeObject(forKey: key)
    }
    
    func started(_ id: String, service: BridgeService) {
        onPage.insert(id)
        logins = logins.filter { $0.id != id } + [Login(id: id, service: service, startedAt: now())]
    }
    
    /// The user has left it, and it is about to be ended. Kept at once, as the app may be closed before that is done.
    func leaving(_ id: String) {
        logins = logins.map { login in
            var login = login
            login.isLeft = login.isLeft || login.id == id
            return login
        }
    }
    
    /// Nothing is being done about it any more. One that couldn't be ended, without a connection for instance, stays for
    /// the next time.
    func left(_ id: String, isOver: Bool) {
        onPage.remove(id)
        if isOver {
            logins = logins.filter { $0.id != id }
        }
    }
    
    /// Ends those that the user left and that couldn't be ended then. For when the app comes to the front.
    func endLeft(api: any WitlyBridgeLoginAPI, recentConnections: WitlyRecentConnections) async {
        guard !isEnding else { return }
        isEnding = true
        defer { isEnding = false }
        
        for login in logins where login.isLeft && !onPage.contains(login.id) {
            WitlyLog.info("Ending a \(login.service.rawValue) login that was left earlier")
            if await end(login, api: api), let platform = WitlyPlatform.allCases.first(where: { $0.service == login.service }) {
                recentConnections.record(platform)
            }
        }
    }
    
    /// Ends the earlier ones for an app in which the user is starting another.
    ///
    /// Returns whether one of them had finished, so that the app is connected.
    func endEarlier(service: BridgeService, api: any WitlyBridgeLoginAPI) async -> Bool {
        var hadFinished = false
        for login in logins where login.service == service && !onPage.contains(login.id) {
            WitlyLog.info("Ending an earlier \(service.rawValue) login before the next one")
            leaving(login.id)
            if await end(login, api: api) {
                hadFinished = true
            }
        }
        return hadFinished
    }
    
    // MARK: - Private
    
    private func end(_ login: Login, api: any WitlyBridgeLoginAPI) async -> Bool {
        let ending = await api.endLogin(login.id, service: login.service)
        left(login.id, isOver: ending != .failed)
        return ending == .hadFinished
    }
    
    private var logins: [Login] {
        get {
            let stored = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Login].self, from: $0) } ?? []
            return stored.filter { (0..<Self.lifetime).contains(now().timeIntervalSince($0.startedAt)) }
        }
        set {
            guard !newValue.isEmpty else { return Self.forget(defaults: defaults) }
            defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.key)
        }
    }
}

nonisolated enum WitlyLoginEnding {
    case ended
    /// The app is connected.
    case hadFinished
    /// The login may still go on.
    case failed
}

nonisolated extension WitlyBridgeLoginAPI {
    func endLogin(_ id: String, service: BridgeService) async -> WitlyLoginEnding {
        do {
            return try await cancelBridgeLogin(service: service, loginId: id).loginStatus == "CONNECTED" ? .hadFinished : .ended
        } catch {
            // A server that can't end logins yet, or an app that was removed: asking again helps with neither.
            return (error as? AGChatAPIError)?.status == 404 ? .ended : .failed
        }
    }
}

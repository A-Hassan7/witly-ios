//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The logins to chat apps that this phone has started and that haven't ended yet, kept so that one which was left by
/// closing the app is ended when the app is opened again (`WitlyOpenLogins` ends the others).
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
    
    /// The page is done with it. One that couldn't be ended, without a connection for instance, stays for the next time.
    func left(_ id: String, isOver: Bool) {
        onPage.remove(id)
        if isOver {
            logins = logins.filter { $0.id != id }
        }
    }
    
    /// Ends what nobody is looking at any more. Call it only when the app comes to the front: in the background the user
    /// may still be approving the login in the other app.
    func endAll(api: any WitlyBridgeLoginAPI, recentConnections: WitlyRecentConnections) async {
        guard !isEnding else { return }
        isEnding = true
        defer { isEnding = false }
        
        for login in logins where !onPage.contains(login.id) {
            WitlyLog.info("Ending a \(login.service.rawValue) login that was left by closing the app")
            let ending = await api.endLogin(login.id, service: login.service)
            left(login.id, isOver: ending != .failed)
            if ending == .hadFinished, let platform = WitlyPlatform.allCases.first(where: { $0.service == login.service }) {
                recentConnections.record(platform)
            }
        }
    }
    
    // MARK: - Private
    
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

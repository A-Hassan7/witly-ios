//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// One fresh start of another device, from `GET /account/identity-resets`.
nonisolated struct WitlyIdentityResetEntry: Decodable, Equatable, Sendable {
    let id: String
    let deviceID: String
    let deviceName: String?
    let date: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case deviceID = "device_id"
        case deviceName = "device_name"
        case date = "reset_at"
    }
}

nonisolated struct WitlyIdentityResetList: Decodable, Sendable {
    let resets: [WitlyIdentityResetEntry]
}

/// What "Was this you?" asks about: a device that started fresh, at the time of its last try.
nonisolated struct WitlyFreshStart: Codable, Equatable, Sendable {
    let deviceID: String
    let deviceName: String?
    let date: Date
    /// Of all its tries. One answer counts for them together.
    let resetIDs: [String]
    
    /// One for each device, the newest first.
    static func all(of entries: [WitlyIdentityResetEntry]) -> [Self] {
        Dictionary(grouping: entries, by: \.deviceID).values
            .compactMap { entries in
                guard let newest = entries.max(by: { $0.date < $1.date }) else { return nil }
                return .init(deviceID: newest.deviceID, deviceName: newest.deviceName, date: newest.date, resetIDs: entries.map(\.id))
            }
            .sorted { $0.date > $1.date }
    }
}

/// Asks after a fresh start on another device whether it was the user, and remembers on this phone what they said. The contract is "Was this
/// you?" in AGChat's `docs/mobile-integration.md`.
final class WitlyWasThisYou {
    struct Actions {
        var load: () async throws -> [WitlyIdentityResetEntry]
        var answer: (_ resetID: String) async throws -> Void
        /// Whether the app has a sign-in to Witly.
        var isSignedIn: () async -> Bool = { true }
    }
    
    /// What a look has found out.
    nonisolated enum Look: Equatable {
        case known
        /// A later try can tell.
        case later
        /// The sign-in to Witly is gone or refused, so nothing can be asked before there is a new one.
        case signInNeeded
    }
    
    /// What the phone remembers. IDs go once the server doesn't name them any more.
    nonisolated struct Memory: Codable, Equatable {
        /// The page isn't shown again for these. Chats and the page for the new code still offer the answer.
        var putOff = Set<String>()
        /// Sent at every look until the server doesn't ask about them any more.
        var answered = Set<String>()
        /// The devices of these were signed out, but the new start didn't begin.
        var signedOut = Set<String>()
        /// The user is taking the account back from this one. It has the IDs of all that the server listed then, which are answered together
        /// once that is finished.
        var takingBack: WitlyFreshStart?
        /// When the last one was that the user said was theirs, or that this phone did. One from before has nothing to take back any more.
        var ownStart: Date?
        /// When the account was taken back on this phone. Those from before are answered by that.
        var tookBack: Date?
    }
    
    private let userID: String
    private let actions: Actions
    private let defaults: UserDefaults
    private var starts = [WitlyFreshStart]()
    /// The server doesn't know this phone, so it isn't asked again before the next start of the app.
    private var isOver = false
    /// The same for the answers. A new fresh start is still asked about.
    private var isAnsweringOver = false
    
    init(userID: String, actions: Actions, defaults: UserDefaults = .standard) {
        self.userID = userID
        self.actions = actions
        self.defaults = defaults
    }
    
    static func key(_ userID: String) -> String {
        "witly.wasThisYou.\(userID)"
    }
    
    static func forget(userID: String, defaults: UserDefaults) {
        defaults.removeObject(forKey: key(userID))
    }
    
    /// For the page, which comes once for each.
    var next: WitlyFreshStart? {
        unanswered.first { !isPutOff($0) }
    }
    
    /// For the notice in Chats, and the quiet button on the page for the new code.
    var lastPutOff: WitlyFreshStart? {
        unanswered.first { isPutOff($0) }
    }
    
    /// The user has started fresh since. Doing it once more would only cost what that one made.
    func isReplaced(_ start: WitlyFreshStart) -> Bool {
        memory.ownStart.map { start.date < $0 } ?? false
    }
    
    /// Whether one is left that the account can be taken back from.
    func mayTakeBack(includesPutOff: Bool) -> Bool {
        unanswered.contains { !isReplaced($0) && (includesPutOff || !isPutOff($0)) }
    }
    
    var takingBack: WitlyFreshStart? {
        memory.takingBack
    }
    
    @discardableResult
    func look() async -> Look {
        guard !isOver else { return .known }
        await sendAnswers()
        do {
            let entries = try await actions.load()
            let ids = Set(entries.map(\.id))
            change {
                if let tookBack = $0.tookBack {
                    $0.answered.formUnion(entries.filter { $0.date < tookBack }.map(\.id))
                }
                $0.putOff.formIntersection(ids)
                $0.answered.formIntersection(ids)
                $0.signedOut.formIntersection(ids)
            }
            starts = WitlyFreshStart.all(of: entries)
            return .known
        } catch {
            let look = await look(after: error)
            WitlyLog.warning("No answer about fresh starts: \(look)")
            return look
        }
    }
    
    private func look(after error: Error) async -> Look {
        if await isSignInRefused(error) {
            return .signInNeeded
        }
        if Self.isTemporary(error) {
            return .later
        }
        // Anything else, as a 404 while the server is updated, is asked again when Witly comes back to the front.
        if let error = error as? AGChatAPIError, error.status == 409 {
            isOver = true
        }
        return .known
    }
    
    /// A refused refresh deletes the sign-in. One that was only overtaken by a newer sign-in looks the same, but that one is there then.
    private func isSignInRefused(_ error: Error) async -> Bool {
        if let error = error as? SupabaseAuthError {
            guard [400, 401].contains(error.status) else { return false }
            let signedIn = await actions.isSignedIn()
            return !signedIn
        }
        guard let error = error as? AGChatAPIError, error.status == 403 else { return false }
        return error.code == "device_signed_out" || error.code == "sign_in_required"
    }
    
    func itWasMe(_ start: WitlyFreshStart) {
        change { $0.ownStart = max($0.ownStart ?? start.date, start.date) }
        answer(start)
    }
    
    /// Without saying whose it was.
    func answer(_ start: WitlyFreshStart) {
        change { $0.answered.formUnion(start.resetIDs) }
        Task { await sendAnswers() }
    }
    
    func putOff(_ start: WitlyFreshStart) {
        change { $0.putOff.formUnion(start.resetIDs) }
    }
    
    func isSignedOut(_ start: WitlyFreshStart) -> Bool {
        memory.signedOut.isSuperset(of: start.resetIDs)
    }
    
    /// Right before the new start, so that a phone that is closed in the middle still knows what it was for.
    func beginTakingBack(_ start: WitlyFreshStart) {
        let listed = Set(start.resetIDs + starts.flatMap(\.resetIDs)).sorted()
        change { $0.takingBack = .init(deviceID: start.deviceID, deviceName: start.deviceName, date: start.date, resetIDs: listed) }
    }
    
    /// Nothing has begun.
    func stopTakingBack(isSignedOut: Bool) {
        change {
            if isSignedOut, let start = $0.takingBack {
                $0.signedOut.formUnion(start.resetIDs)
            }
            $0.takingBack = nil
        }
    }
    
    /// The account has started fresh on this phone, maybe to take it back.
    /// - Parameter date: When, by the server's clock. Nil if it didn't say.
    func startedFresh(at date: Date?) {
        let start = memory.takingBack
        change {
            $0.ownStart = [$0.ownStart, date, start?.date].compactMap(\.self).max()
            if start != nil {
                $0.takingBack = nil
                $0.tookBack = date
            }
        }
        if let start {
            answer(start)
        }
    }
    
    // MARK: - Private
    
    /// Those that the user hasn't answered.
    private var unanswered: [WitlyFreshStart] {
        let answered = memory.answered
        return starts.filter { !answered.isSuperset(of: $0.resetIDs) }
    }
    
    private func isPutOff(_ start: WitlyFreshStart) -> Bool {
        memory.putOff.isSuperset(of: start.resetIDs)
    }
    
    /// Also those that the server has confirmed: a look that was on its way can still name them. Repeating it is safe.
    private func sendAnswers() async {
        for id in memory.answered.sorted() where !isAnsweringOver {
            do {
                try await actions.answer(id)
            } catch {
                WitlyLog.warning("An answer about a fresh start didn't get through")
                isAnsweringOver = await !isSignInRefused(error) && !Self.isTemporary(error)
            }
        }
    }
    
    private static func isTemporary(_ error: Error) -> Bool {
        guard let error = error as? AGChatAPIError else { return error is URLError || error is CancellationError || error is SupabaseAuthError }
        return error.status >= 500 || [-1, 401, 408, 429].contains(error.status)
    }
    
    private var memory: Memory {
        defaults.data(forKey: Self.key(userID)).flatMap { try? JSONDecoder().decode(Memory.self, from: $0) } ?? .init()
    }
    
    private func change(_ change: (inout Memory) -> Void) {
        let before = memory
        var memory = before
        change(&memory)
        guard memory != before else { return }
        if memory == .init() {
            Self.forget(userID: userID, defaults: defaults)
        } else {
            defaults.set(try? JSONEncoder().encode(memory), forKey: Self.key(userID))
        }
    }
}

extension WitlyWasThisYou {
    convenience init(userID: String, session: WitlySession, apiClient: AGChatAPIClient,
                     secrets: WitlyInstallationCredentialStore = WitlyInstallationCredentialStore()) {
        self.init(userID: userID, actions: .init(load: { try await apiClient.identityResets() }, answer: { id in
            // Never a new one: it is the proof that this phone answers.
            guard let userID = await session.userID, let secret = try secrets.savedSecret(forSupabaseUserID: userID) else { throw WitlyOtherDevices.MissingSecret() }
            try await apiClient.answerIdentityReset(id: id, installationSecret: secret)
        }, isSignedIn: { await session.isAuthenticated }))
    }
}

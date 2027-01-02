//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import MatrixRustSDK

/// Takes chats out of the lists that the homeserver no longer has, as after a chat app was removed.
///
/// It looks once after the first sync of a start, and whenever a chat app was removed. `leave()` on a chat that still exists would really
/// leave it, so whatever isn't certain keeps its row until the next start. Only counts are logged.
final class WitlyLeftoverChats {
    struct Actions {
        /// Those that the phone says the user is in.
        var chats: () -> [WitlyLeftoverChat]
        /// Those that the homeserver says the user is in. Nil without a complete answer.
        var joined: () async -> Set<String>?
        /// Whether the homeserver clearly says that the user isn't in this chat. Nil if nothing came back at all.
        var isOut: (String) async -> Bool?
        /// The chat apps that our server clearly says aren't connected to this account. Empty if anything about that is uncertain.
        var appsNotConnected: () async -> Set<WitlyPlatformIdentity>
    }
    
    /// A chat that is newer than this in any way is left alone.
    nonisolated static let minimumAge: TimeInterval = 10 * 60
    /// How long a removal explains that most chats are missing. The app may have been closed right after it.
    nonisolated static let removalCounts: TimeInterval = 24 * 60 * 60
    
    private static let removalKey = "witly.chatAppRemoved"
    
    private let actions: Actions
    private let userID: String
    private let defaults: UserDefaults
    private let now: () -> Date
    
    private var cancellables = Set<AnyCancellable>()
    /// What is under way, for the tests to wait for.
    @CancellableTask private(set) var task: Task<Void, Never>?
    private var isWanted = false
    
    /// - Parameters:
    ///   - actions: What it asks and does.
    ///   - userID: The Matrix ID.
    ///   - syncs: Sends whenever a sync has run. Only the first one counts.
    ///   - notificationCenter: Says when a chat app was removed.
    ///   - defaults: Where the time of the last removal is kept.
    ///   - now: The time.
    init(actions: Actions,
         userID: String,
         syncs: AnyPublisher<Void, Never>,
         notificationCenter: NotificationCenter = .default,
         defaults: UserDefaults = .standard,
         now: @escaping () -> Date = { Date() }) {
        self.actions = actions
        self.userID = userID
        self.defaults = defaults
        self.now = now
        
        syncs
            .first()
            .sink { [weak self] in self?.look() }
            .store(in: &cancellables)
        
        notificationCenter.publisher(for: .witlyChatAppRemoved)
            .sink { [weak self] _ in
                self?.noteRemoval()
                self?.look()
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Private
    
    private func look() {
        isWanted = true
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled, await self?.clearIfWanted() == true { }
        }
    }
    
    /// - Returns: Whether there was something to do.
    private func clearIfWanted() async -> Bool {
        guard isWanted else {
            task = nil
            return false
        }
        isWanted = false
        await clear()
        return true
    }
    
    private func clear() async {
        // The phone's list comes first: a chat joined after it can't look as if the homeserver didn't have it.
        let chats = actions.chats()
        guard !chats.isEmpty else { return }
        guard let joined = await actions.joined() else {
            WitlyLog.warning("Couldn't compare the chats with the homeserver's")
            return
        }
        
        var missing = chats.filter { !joined.contains($0.id) }
        guard !missing.isEmpty else { return }
        // A homeserver that is starting or was restored may know few chats or none. Only a removal takes more than half away at once.
        if missing.count * 2 > chats.count, !wasAppJustRemoved {
            WitlyLog.warning("The homeserver lacks \(missing.count) of \(chats.count) chats, so only those of a removed app can go")
            missing = await chatsOfRemovedApps(in: missing)
            guard !missing.isEmpty else { return }
        }
        
        var cleared = 0
        for chat in missing {
            guard let newestChange = await chat.newestChange(), now().timeIntervalSince(newestChange) >= Self.minimumAge else { continue }
            // Without a connection the others would only wait for nothing.
            guard let isOut = await actions.isOut(chat.id), !Task.isCancelled else { break }
            guard isOut, chat.leavesNoOther() else { continue }
            do {
                try await chat.leave()
                cleared += 1
            } catch {
                // The next start tries again. The error can name the chat, so it isn't logged.
            }
        }
        WitlyLog.info("Took away \(cleared) of \(missing.count) chats that the homeserver no longer has")
    }
    
    /// Of apps that were removed on another device, or before the app kept the time of a removal. Without those whose app isn't certain.
    private func chatsOfRemovedApps(in chats: [WitlyLeftoverChat]) async -> [WitlyLeftoverChat] {
        let apps = await actions.appsNotConnected().subtracting([.unknown])
        guard !apps.isEmpty else { return [] }
        var result = [WitlyLeftoverChat]()
        for chat in chats {
            let app = await chat.app()
            if apps.contains(app) {
                result.append(chat)
            }
        }
        return result
    }
    
    private var wasAppJustRemoved: Bool {
        guard let removals = defaults.dictionary(forKey: Self.removalKey) as? [String: Date], let removal = removals[userID] else { return false }
        return (0...Self.removalCounts).contains(now().timeIntervalSince(removal))
    }
    
    private func noteRemoval() {
        defaults.set([userID: now()], forKey: Self.removalKey)
    }
}

/// A chat that the user is in, as far as the phone knows.
nonisolated struct WitlyLeftoverChat: Sendable {
    let id: String
    /// When the chat was made or the user came into it, whichever is later. Nil if the phone doesn't know when the user did.
    let newestChange: @Sendable () async -> Date?
    /// The chat app it is from, `unknown` unless the chat proves it.
    let app: @Sendable () async -> WitlyPlatformIdentity
    /// Whether the user is still in it on the phone, and `leave` takes no other chat along.
    let leavesNoOther: @Sendable () -> Bool
    let leave: @Sendable () async throws -> Void
}

/// Asks the user's own homeserver which chats they are in.
nonisolated struct WitlyOwnChats: Sendable {
    var send: @Sendable (URLRequest) async throws -> (Data, URLResponse) = {
        // The request carries the access token, so it only ever goes to the homeserver itself.
        try await URLSession.witly.data(for: $0, delegate: WitlyMatrix4SDefaultKeyRemoteProbe.RejectRedirects())
    }
    
    /// Nil unless the homeserver gave the whole list.
    func joined(_ session: Session) async -> Set<String>? {
        guard let (data, status) = await answer(to: ["joined_rooms"], session: session), status == 200 else { return nil }
        return (try? JSONDecoder().decode(Joined.self, from: data)).map { Set($0.rooms) }
    }
    
    /// Nil if nothing came back at all.
    func isOut(of roomID: String, session: Session) async -> Bool? {
        guard let (data, status) = await answer(to: ["rooms", roomID, "state", "m.room.member", session.userId], session: session) else { return nil }
        switch status {
        case 200:
            return (try? JSONDecoder().decode(Member.self, from: data))?.membership == "leave"
        case 404:
            // Tuwunel says so of a chat that was deleted. A 404 of anything in between has no such code.
            return (try? JSONDecoder().decode(Failure.self, from: data))?.code == "M_NOT_FOUND"
        default:
            return false
        }
    }
    
    private func answer(to path: [String], session: Session) async -> (Data, Int)? {
        guard let url = Self.url(path, homeserver: session.homeserverUrl) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await send(request), let status = (response as? HTTPURLResponse)?.statusCode else { return nil }
        return (data, status)
    }
    
    private static func url(_ path: [String], homeserver: String) -> URL? {
        guard var components = URLComponents(string: homeserver), components.scheme == "https" else { return nil }
        let base = components.percentEncodedPath.hasSuffix("/") ? String(components.percentEncodedPath.dropLast()) : components.percentEncodedPath
        // An ID can have a slash in it.
        components.percentEncodedPath = base + "/_matrix/client/v3/" + path.map(AGChatAPIClient.pathComponent).joined(separator: "/")
        return components.url
    }
    
    private struct Joined: Decodable {
        let rooms: [String]
        
        enum CodingKeys: String, CodingKey {
            case rooms = "joined_rooms"
        }
    }
    
    private struct Member: Decodable {
        let membership: String
    }
    
    private struct Failure: Decodable {
        let code: String
        
        enum CodingKeys: String, CodingKey {
            case code = "errcode"
        }
    }
}

/// Asks our server which chat apps the account doesn't have.
nonisolated struct WitlyMissingApps: Sendable {
    var account: @Sendable () async throws -> ProvisionStatusResponse = { try await AGChatAPIClient(session: WitlySession()).provisionStatus() }
    var apps: @Sendable () async throws -> WitlyBridgeList = { try await AGChatAPIClient(session: WitlySession()).bridgeList() }
    
    /// Empty unless the answers are about this Matrix ID, and every row of the list can be read and is settled.
    func notConnected(userID: String) async -> Set<WitlyPlatformIdentity> {
        // The list is empty too for an account whose homeserver our server doesn't know, or for another account.
        guard let answer = try? await account(), answer.status == .ready, answer.matrixUserId == userID,
              let list = try? await apps() else { return [] }
        return await list.surelyMissingApps
    }
}

@MainActor
private extension WitlyBridgeList {
    /// Without any row. One that stopped, failed or is logged out still has its chats.
    var surelyMissingApps: Set<WitlyPlatformIdentity> {
        var missing = Set(WitlyPlatform.allCases)
        for entry in entries {
            switch entry {
            case .unsupportedService: break
            case .unidentifiable, .platform(_, nil): return []
            case .platform(let platform, _): missing.remove(platform)
            }
        }
        guard statuses().values.allSatisfy({ $0 != .settingUp && $0 != .removing }) else { return [] }
        return Set(missing.map(\.identity))
    }
}

extension WitlyLeftoverChats.Actions {
    init(client: ClientProtocol, server: WitlyOwnChats = .init(), missingApps: WitlyMissingApps = .init()) {
        self.init(chats: {
            guard let userID = try? client.userId() else { return [] }
            // Not the invitations: the homeserver's list doesn't have them.
            return client.rooms().filter { $0.membership() == .joined }.map { WitlyLeftoverChat(room: $0, client: client, userID: userID) }
        }, joined: {
            guard let session = try? client.session() else { return nil }
            return await server.joined(session)
        }, isOut: { roomID in
            guard let session = try? client.session() else { return nil }
            return await server.isOut(of: roomID, session: session)
        }, appsNotConnected: {
            guard let userID = try? client.userId() else { return [] }
            return await missingApps.notConnected(userID: userID)
        })
    }
}

private nonisolated extension WitlyLeftoverChat {
    init(room: Room, client: ClientProtocol, userID: String) {
        id = room.id()
        newestChange = {
            guard let members = try? await room.stateEvents(eventType: .roomMember),
                  let joined = members.first(where: { $0.stateKey == userID })?.timestamp else { return nil }
            let created = await (try? room.stateEvents(eventType: .roomCreate))?.first?.timestamp ?? 0
            return Date(timeIntervalSince1970: Double(max(joined, created)) / 1000)
        }
        app = {
            guard let info = try? await room.roomInfo() else { return .unknown }
            return .classify(creators: info.creators ?? [], serviceMembers: info.serviceMembers, isSpace: info.isSpace, ownUserID: userID)
        }
        leavesNoOther = {
            guard room.membership() == .joined else { return false }
            // The SDK also leaves every chat that this one replaced, so all of those have to be over already.
            var seen: Set = [room.id()]
            var next = room.predecessorRoom()?.roomId
            while let id = next {
                guard seen.insert(id).inserted else { return false }
                do {
                    guard let earlier = try client.getRoom(roomId: id) else { return true }
                    guard [.left, .banned].contains(earlier.membership()) else { return false }
                    next = earlier.predecessorRoom()?.roomId
                } catch {
                    return false
                }
            }
            return true
        }
        leave = { try await room.leave() }
    }
}

extension Notification.Name {
    /// The server has accepted or finished the removal of a chat app that the user asked for.
    static let witlyChatAppRemoved = Notification.Name("WitlyChatAppRemoved")
}

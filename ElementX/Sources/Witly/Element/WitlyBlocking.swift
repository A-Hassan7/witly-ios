//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

extension WitlyRedesign {
    /// Block and Unblock also do so in WhatsApp and Instagram, in a chat between two. Off in the normal app, and in Witly Dev until it was
    /// tried with real accounts, except for a tester who switches it on. A debug build can be started with `WITLY_BLOCK=1`.
    static let blocksInOtherApps = isOn("WITLY_BLOCK")
}

/// Blocks and unblocks people: in Witly, and in a chat between two on WhatsApp or Instagram also there, through the bridge.
///
/// Only the bridge's note in the chat says that somebody is blocked in the other app. That the homeserver took the request doesn't, and a
/// refusal can't be told from no answer. Nothing is stored: where somebody is blocked is asked each time.
struct WitlyBlocking {
    /// A chat with one other person, in an app whose bridge can block them.
    nonisolated struct Chat: Equatable {
        let roomID: String
        let person: UserProfile
        let platform: WitlyPlatformIdentity
        let appName: String
        
        var userID: String {
            person.id
        }
        
        /// Nil for every other chat, such as a group, one on Slack or one of Witly's own.
        init?(_ summary: RoomSummary) {
            let people = summary.heroes.filter { !WitlyBridgeIdentity.isBridgeBot(userID: $0.id) }
            guard Self.platforms.contains(summary.platform), let appName = summary.platform.displayName,
                  summary.isDirect, summary.joinRequestType == nil, people.count == 1 else { return nil }
            roomID = summary.id
            person = people[0]
            platform = summary.platform
            self.appName = appName
        }
        
        private static let platforms: Set<WitlyPlatformIdentity> = [.whatsapp, .instagram]
    }
    
    nonisolated enum Answer: Equatable {
        /// All that was asked for has happened.
        case done
        /// The bridge hasn't confirmed it, so only Witly's own block has changed for certain.
        case onlyInWitly(appName: String)
    }
    
    let clientProxy: ClientProxyProtocol
    var bridge: WitlyBlockBridge
    var isOn = WitlyRedesign.blocksInOtherApps
    /// Before each look at the bridge's note. It is usually there within a second.
    var waits: [Duration] = [.milliseconds(500), .milliseconds(500), .seconds(1), .seconds(1), .seconds(2), .seconds(2), .seconds(2)]
    /// No further look after this, however long each one took.
    var timeLimit: Duration = .seconds(10)
    
    init(clientProxy: ClientProxyProtocol, bridge: WitlyBlockBridge? = nil) {
        self.clientProxy = clientProxy
        self.bridge = bridge ?? .current(clientProxy)
    }
    
    /// Nil unless blocking this person in this chat also concerns the other app.
    func chat(_ roomID: String, with userID: String) -> Chat? {
        guard isOn, let chat = clientProxy.roomSummaryForIdentifier(roomID).flatMap(Chat.init), chat.userID == userID else { return nil }
        return chat
    }
    
    // MARK: - Block and unblock
    
    /// The other app first, so that Witly's own block can't hide what the bridge answers. Witly's own comes in any case.
    func block(_ userID: String, in chat: Chat?) async -> Result<Answer, ClientProxyError> {
        var isConfirmed = true
        if let chat {
            isConfirmed = await ask(chat, toBlock: true)
            WitlyOpenBlocks.setUnblock(chat.roomID, isOpen: false)
        }
        if case .failure(let error) = await clientProxy.ignoreUser(userID) {
            return .failure(error)
        }
        return .success(answer(isConfirmed, chat))
    }
    
    /// The other app is only asked if the bridge says that they are blocked there through it. Else this could undo a block that the user
    /// made in Instagram itself, which the bridge doesn't know of.
    /// - Parameter isBlockedInWitly: false for somebody who is only blocked in the other app.
    func unblock(_ userID: String, in chat: Chat?, isBlockedInWitly: Bool = true) async -> Result<Answer, ClientProxyError> {
        var isConfirmed = true
        if let chat {
            let note = await bridge.notes([chat.roomID])[chat.roomID]
            if note?.isBlocked == true || WitlyOpenBlocks.blocks.contains(chat.roomID) {
                isConfirmed = await ask(chat, toBlock: false)
            } else {
                isConfirmed = note != nil
            }
            WitlyOpenBlocks.setUnblock(chat.roomID, isOpen: !isConfirmed)
        }
        if isBlockedInWitly, case .failure(let error) = await clientProxy.unignoreUser(userID) {
            return .failure(error)
        }
        return .success(answer(isConfirmed, chat))
    }
    
    private func answer(_ isConfirmed: Bool, _ chat: Chat?) -> Answer {
        guard !isConfirmed, let chat else { return .done }
        return .onlyInWitly(appName: chat.appName)
    }
    
    /// Whether the bridge confirms it in time.
    private func ask(_ chat: Chat, toBlock isBlocked: Bool) async -> Bool {
        let end = ContinuousClock.now + timeLimit
        guard await bridge.send(chat.roomID, isBlocked) else { return false }
        WitlyOpenBlocks.setBlock(chat.roomID, isOpen: isBlocked)
        for wait in waits where ContinuousClock.now < end {
            try? await Task.sleep(for: wait)
            if let note = await bridge.notes([chat.roomID])[chat.roomID], note.isBlocked == isBlocked {
                WitlyOpenBlocks.setBlock(chat.roomID, isOpen: false)
                return true
            }
        }
        return false
    }
    
    // MARK: - Where somebody is blocked
    
    /// Of one person who is blocked in Witly. Nil while the switch is off.
    func place(of userID: String, in chat: Chat?) async -> WitlyBlockPlace? {
        guard isOn else { return nil }
        guard let chat else {
            // Somebody from these apps in a group may be blocked in their own chat too.
            return Self.canBeBlockedElsewhere(userID) ? nil : .onlyInWitly
        }
        let note = await bridge.notes([chat.roomID])[chat.roomID]
        let since = note?.isBlocked == true && chat.platform == .instagram ? await bridge.blockedSince(chat.roomID) : nil
        return WitlyBlockPlace(note, chat: chat, isBlockedInWitly: true, since: since)
    }
    
    private static func canBeBlockedElsewhere(_ userID: String) -> Bool {
        [.whatsapp, .instagram].contains(WitlyBridgeIdentity.platform(ofGhost: userID))
    }
    
    /// Everybody who is blocked, in Witly or as far as the bridges say in another app.
    /// - Parameter known: what was found before, so that no date is asked for twice.
    func people(blockedInWitly userIDs: [String], known: WitlyBlockedPeople = .init()) async -> WitlyBlockedPeople {
        guard isOn else { return .init() }
        let chats = clientProxy.staticRoomSummaryProvider.roomListPublisher.value.compactMap(Chat.init)
        let notes = await bridge.notes(chats.map(\.roomID))
        
        var people = WitlyBlockedPeople(isRead: true)
        people.uncheckedApp = chats.first { notes[$0.roomID] == nil }?.appName
        let blockedInWitly = Set(userIDs)
        for userID in userIDs {
            people.places[userID] = .onlyInWitly
        }
        // One person can have several chats, if their app was connected again. One where they are blocked goes first.
        let sorted = chats.filter { notes[$0.roomID]?.isBlocked == true } + chats.filter { notes[$0.roomID] == nil } + chats
        for chat in sorted where people.chats[chat.userID] == nil {
            let note = notes[chat.roomID]
            if note != nil {
                WitlyOpenBlocks.setUnblock(chat.roomID, isOpen: false)
            }
            let isInWitly = blockedInWitly.contains(chat.userID)
            guard isInWitly || note?.isBlocked == true || WitlyOpenBlocks.unblocks.contains(chat.roomID) else { continue }
            people.chats[chat.userID] = chat
            var since: Date?
            if note?.isBlocked == true, chat.platform == .instagram {
                if case .fromWitly(let date?) = known.places[chat.userID] {
                    since = date
                } else {
                    since = await bridge.blockedSince(chat.roomID)
                }
            }
            people.places[chat.userID] = WitlyBlockPlace(note, chat: chat, isBlockedInWitly: isInWitly, since: since)
        }
        return people
    }
}

/// What the bridge can be asked, and how. The app's own goes to the user's homeserver.
struct WitlyBlockBridge {
    /// Asks it to block or unblock the person in this chat. False if the request certainly didn't get out.
    var send: (_ roomID: String, _ isBlocked: Bool) async -> Bool
    /// Leaves out what it got no answer for.
    var notes: (_ roomIDs: [String]) async -> [String: WitlyBridgeNote]
    var blockedSince: (_ roomID: String) async -> Date?
    
    static let eventType = "com.beeper.block_user"
    
    static func content(isBlocked: Bool) -> String {
        #"{"block":\#(isBlocked)}"#
    }
    
    /// That of the user's homeserver, or on made-up data an invented one.
    static func current(_ clientProxy: ClientProxyProtocol) -> WitlyBlockBridge {
        #if DEBUG
        if ProcessInfo.testScreenID == .witlyMadeUp {
            return WitlyMadeUp.blockBridge
        }
        #endif
        return .init { roomID, isBlocked in
            guard clientProxy.homeserverReachabilityPublisher.value == .reachable,
                  let room = clientProxy.roomSummaryForIdentifier(roomID)?.room else { return false }
            do {
                // Tried once: a second one that comes late could undo what the user did meanwhile.
                _ = try await room.sendRaw(eventType: eventType, content: content(isBlocked: isBlocked),
                                           requestConfigOverride: RequestConfigOverride(retryLimit: 0, timeout: nil))
                return true
            } catch {
                WitlyLog.warning("block: couldn't ask the bridge: \(type(of: error))")
                return !WitlyResender.isRefusal(error)
            }
        } notes: { roomIDs in
            // The page waits for it.
            await (clientProxy as? ClientProxy)?.witlyBridgeNotes(of: roomIDs, timeLimit: 4) ?? [:]
        } blockedSince: { roomID in
            await (clientProxy as? ClientProxy)?.witlyBlockedSince(in: roomID)
        }
    }
}

/// What the bridge was asked and hasn't confirmed, by chat, until the app is closed. After that its notes say all there is to know.
enum WitlyOpenBlocks {
    private(set) static var blocks: Set<String> = []
    private(set) static var unblocks: Set<String> = []
    
    static func setBlock(_ roomID: String, isOpen: Bool) {
        if isOpen {
            blocks.insert(roomID)
        } else {
            blocks.remove(roomID)
        }
    }
    
    static func setUnblock(_ roomID: String, isOpen: Bool) {
        if isOpen {
            unblocks.insert(roomID)
        } else {
            unblocks.remove(roomID)
        }
    }
}

/// Where somebody is blocked.
nonisolated enum WitlyBlockPlace: Equatable {
    case onlyInWitly
    /// In Witly and in WhatsApp.
    case alsoOnWhatsApp
    case onlyInWhatsApp
    /// On Instagram, through Witly. How things stand there now nobody knows, as the bridge isn't told of changes made in Instagram.
    case fromWitly(since: Date?)
    /// There was no answer.
    case unchecked(appName: String)
    
    /// Nil for somebody who isn't blocked.
    init?(_ note: WitlyBridgeNote?, chat: WitlyBlocking.Chat, isBlockedInWitly: Bool, since: Date? = nil) {
        guard let note else {
            self = .unchecked(appName: chat.appName)
            return
        }
        switch (note.isBlocked, chat.platform) {
        case (true, .instagram): self = .fromWitly(since: since)
        case (true, _): self = isBlockedInWitly ? .alsoOnWhatsApp : .onlyInWhatsApp
        case (false, _) where isBlockedInWitly: self = .onlyInWitly
        case (false, _): return nil
        }
    }
    
    /// Whether unblocking them also goes to the other app, as far as is known.
    var isInOtherApp: Bool {
        switch self {
        case .alsoOnWhatsApp, .onlyInWhatsApp, .fromWitly: true
        case .onlyInWitly, .unchecked: false
        }
    }
}

/// For the page "Blocked people".
struct WitlyBlockedPeople {
    /// By person.
    var places: [String: WitlyBlockPlace] = [:]
    /// By person, if unblocking them can also concern the other app.
    var chats: [String: WitlyBlocking.Chat] = [:]
    /// One of whose chats some couldn't be asked about, so somebody may be missing.
    var uncheckedApp: String?
    var isRead = false
    
    /// Those who are blocked in another app, or may be. They stay on the page also when Witly's own block is gone.
    var inOtherApps: [UserProfile] {
        chats.values.filter { places[$0.userID] != .onlyInWitly }.map(\.person)
    }
    
    var hasInstagram: Bool {
        places.values.contains { if case .fromWitly = $0 { true } else { false } }
    }
}

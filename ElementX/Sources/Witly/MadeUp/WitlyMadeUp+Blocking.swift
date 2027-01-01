//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import Foundation

/// Bridges that block nobody, and people who are blocked in different places.
extension WitlyMadeUp {
    /// Confirms at once. With `WITLY_BRIDGE=refuses` it never does, with `late` after 15 seconds, and with `silent` it says nothing at all.
    static var blockBridge: WitlyBlockBridge {
        let behaviour = ProcessInfo.witlySetting("WITLY_BRIDGE")
        return .init { roomID, isBlocked in
            switch behaviour {
            case "refuses", "silent":
                break
            case "late":
                Task {
                    try? await Task.sleep(for: .seconds(15))
                    WitlyMadeUpBlocks.set(roomID, isBlocked: isBlocked)
                }
            default:
                WitlyMadeUpBlocks.set(roomID, isBlocked: isBlocked)
            }
            return true
        } notes: { roomIDs in
            guard behaviour != "silent" else { return [:] }
            return Dictionary(uniqueKeysWithValues: roomIDs.map { ($0, WitlyBridgeNote(isBlocked: WitlyMadeUpBlocks.chats.contains($0))) })
        } blockedSince: { _ in
            Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 12))
        }
    }
    
    /// Everybody whom `clientProxy(blocking:)` has something about: on Instagram, on WhatsApp with and without the block there, only in
    /// WhatsApp, and on Slack.
    static let blockedPeople = [
        Person(name: "Robin Vale", id: "@instagram_1001:example.com"),
        Person(name: "Nadia", id: "@whatsapp_447700900142:example.com"),
        Person(name: "Omar", id: "@whatsapp_447700900143:example.com"),
        Person(name: "Theo", id: "@whatsapp_447700900144:example.com"),
        Person(name: "Vera", id: "@slack_t1-u2:example.com")
    ]
    
    /// Theo is only blocked in WhatsApp, and Omar only in Witly.
    static var clientProxyWithBlockedPeople: ClientProxyMock {
        let chats = blockedPeople.map { person in
            Chat(id: blockedChatID(person), name: person.name, platform: WitlyBridgeIdentity.platform(ofGhost: person.id), people: [person], messages: [])
        }
        for person in blockedPeople where !["Omar", "Vera"].contains(person.name) {
            WitlyMadeUpBlocks.set(blockedChatID(person), isBlocked: true)
        }
        let clientProxy = clientProxy
        clientProxy.staticRoomSummaryProvider = roomList(chats.map(\.summary))
        clientProxy.roomSummaryForIdentifierClosure = { id in chats.first { $0.id == id }?.summary }
        clientProxy.profileForClosure = { id in
            .success(.init(userID: id, displayName: blockedPeople.first { $0.id == id }?.name))
        }
        let blocked = CurrentValueSubject<[String]?, Never>(blockedPeople.filter { $0.name != "Theo" }.map(\.id))
        clientProxy.ignoredUsersPublisher = blocked.asCurrentValuePublisher()
        clientProxy.unignoreUserClosure = { id in
            blocked.send(blocked.value?.filter { $0 != id })
            return .success(())
        }
        return clientProxy
    }
    
    private static func blockedChatID(_ person: Person) -> String {
        "!blocked-\(person.name.lowercased().filter(\.isLetter)):example.com"
    }
}

/// Where the made-up bridges have blocked somebody.
private enum WitlyMadeUpBlocks {
    private(set) static var chats: Set<String> = []
    
    static func set(_ roomID: String, isBlocked: Bool) {
        if isBlocked {
            chats.insert(roomID)
        } else {
            chats.remove(roomID)
        }
    }
}
#endif

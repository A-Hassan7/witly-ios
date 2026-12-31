//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// "Try again" for a message or an edit that didn't reach the other app. The bridge takes no event twice, so the same content goes out
/// as a new one that names the one it is for, and only then is a failed message deleted. The bridge doesn't know that one, so the other
/// app hears nothing of it.
nonisolated enum WitlyResend {
    /// In the new event, the ID of the very first one, also after several tries: the bridge keeps count by that.
    static let field = "com.witly.retry_of"
    
    struct Event: Equatable {
        let type: String
        let content: String
    }
    
    /// What to send. Nil if the event can't be read.
    /// - Parameters:
    ///   - original: The message as it was first sent.
    ///   - latestEdit: Its newest edit, if it has one.
    static func event(for undelivered: WitlyUndelivered, original: String?, latestEdit: String?) -> Event? {
        guard let event = object(original), let type = event["type"] as? String, var content = event["content"] as? [String: Any] else { return nil }
        let editContent = object(latestEdit)?["content"] as? [String: Any]
        let firstEventID: String?
        switch undelivered.what {
        case .message:
            firstEventID = content[field] as? String
            if let newContent = editContent?["m.new_content"] as? [String: Any] {
                // What it answers is only in the original.
                let relation = content["m.relates_to"]
                content = newContent
                content["m.relates_to"] = relation
            }
        case .edit:
            guard let editContent else { return nil }
            firstEventID = editContent[field] as? String
            content = editContent
        case .deletion:
            return nil
        }
        content[field] = firstEventID ?? undelivered.failedEventID
        // A deleted message has no content any more, and one that couldn't be read is still encrypted.
        guard type != "m.room.encrypted", type != "m.room.message" || content["msgtype"] != nil,
              let data = try? JSONSerialization.data(withJSONObject: content), let json = String(data: data, encoding: .utf8) else { return nil }
        return .init(type: type, content: json)
    }
    
    /// The very first event that this one was sent again for.
    static func firstEventID(in json: String?) -> String? {
        // Most have none, and there can be many.
        guard let json, json.contains(field), let content = object(json)?["content"] as? [String: Any] else { return nil }
        return content[field] as? String
    }
    
    static func eventID(in json: String?) -> String? {
        object(json)?["event_id"] as? String
    }
    
    private static func object(_ json: String?) -> [String: Any]? {
        json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }
}

/// Sends again, one at a time for each event.
final class WitlyResender {
    private let send: (WitlyResend.Event) async -> Bool
    private let delete: (_ eventID: String) async -> Void
    private var running = Set<String>()
    
    /// - Parameters:
    ///   - send: Whether the user's own server has it.
    ///   - delete: The failed message.
    init(send: @escaping (WitlyResend.Event) async -> Bool, delete: @escaping (String) async -> Void) {
        self.send = send
        self.delete = delete
    }
    
    convenience init(roomID: String, clientProxy: ClientProxyProtocol) {
        self.init { event in
            guard let room = clientProxy.roomSummaryForIdentifier(roomID)?.room else { return false }
            do {
                _ = try await room.sendRaw(eventType: event.type, content: event.content)
                return true
            } catch {
                WitlyLog.warning("notices: couldn't send again: \(type(of: error))")
                return false
            }
        } delete: { eventID in
            do {
                try await clientProxy.roomSummaryForIdentifier(roomID)?.room.redact(eventId: eventID, reason: nil)
            } catch {
                // It stays hidden all the same, as the new one names it.
                WitlyLog.warning("notices: couldn't delete what was sent again: \(type(of: error))")
            }
        }
    }
    
    /// False if the user has to know that it didn't work. A second tap meanwhile does nothing.
    func resend(_ undelivered: WitlyUndelivered, original: String?, latestEdit: String?) async -> Bool {
        guard running.insert(undelivered.failedEventID).inserted else { return true }
        defer { running.remove(undelivered.failedEventID) }
        guard let event = WitlyResend.event(for: undelivered, original: original, latestEdit: latestEdit), await send(event) else { return false }
        if undelivered.what == .message {
            await delete(undelivered.failedEventID)
        }
        return true
    }
}

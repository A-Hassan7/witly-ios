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
        case .deletion, .reactionRemoval:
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
    
    /// The event that deleted this one.
    static func deletionID(in json: String?) -> String? {
        let unsigned = object(json)?["unsigned"] as? [String: Any]
        return (unsigned?["redacted_because"] as? [String: Any])?["event_id"] as? String
    }
    
    private static func object(_ json: String?) -> [String: Any]? {
        json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }
}

/// The events that were sent again from this phone, so that none ever is twice, from whichever page and also after a start of the app.
/// Every page asks the same list. Only IDs are kept.
struct WitlySentAgain {
    /// There is an answer, or there won't be one: a mark has other words from now on, or a reaction goes.
    static let changed = Notification.Name("witly.sentAgain.changed")
    
    private static let limit = 1000
    /// On their way right now, from any page.
    private static var sending = Set<String>()
    
    let userID: String
    var defaults: UserDefaults = .standard
    
    func contains(_ eventID: String) -> Bool {
        eventIDs.contains(eventID)
    }
    
    /// False if it was there.
    func insert(_ eventID: String) -> Bool {
        guard !contains(eventID) else { return false }
        Self.sending.insert(eventID)
        defaults.set(Array((eventIDs + [eventID]).suffix(Self.limit)), forKey: Self.key(userID))
        // From the start, as the app can be closed before there is an answer.
        defaults.set(Array((unansweredIDs + [eventID]).suffix(Self.limit)), forKey: Self.unansweredKey(userID))
        return true
    }
    
    /// It can be sent again once more.
    func remove(_ eventID: String) {
        defaults.set(eventIDs.filter { $0 != eventID }, forKey: Self.key(userID))
        setAnswered(eventID)
    }
    
    func setAnswered(_ eventID: String) {
        Self.sending.remove(eventID)
        defaults.set(unansweredIDs.filter { $0 != eventID }, forKey: Self.unansweredKey(userID))
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }
    
    /// Nobody knows whether the user's server has it.
    func setAnswerLost(_ eventID: String) {
        Self.sending.remove(eventID)
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }
    
    /// Those that may or may not have been sent again.
    var unanswered: Set<String> {
        Set(unansweredIDs).subtracting(Self.sending)
    }
    
    /// Those that the user's server has.
    var answered: Set<String> {
        Set(eventIDs).subtracting(unansweredIDs)
    }
    
    /// The account leaves this phone.
    static func forget(userID: String, defaults: UserDefaults) {
        defaults.removeObject(forKey: key(userID))
        defaults.removeObject(forKey: unansweredKey(userID))
    }
    
    private var eventIDs: [String] {
        defaults.stringArray(forKey: Self.key(userID)) ?? []
    }
    
    private var unansweredIDs: [String] {
        defaults.stringArray(forKey: Self.unansweredKey(userID)) ?? []
    }
    
    private static func key(_ userID: String) -> String {
        "witly.sentAgain.\(userID)"
    }
    
    private static func unansweredKey(_ userID: String) -> String {
        "witly.sentAgain.unanswered.\(userID)"
    }
}

/// Sends again, each event at most once.
struct WitlyResender {
    enum Answer {
        /// The user's own server has it.
        case sent
        /// It certainly doesn't.
        case refused
        /// The connection broke off, so it may have it.
        case unknown
    }
    
    let sentAgain: WitlySentAgain
    let send: (WitlyResend.Event) async -> Answer
    /// The failed message, or once more a reaction that is deleted already: the user's server passes that on again.
    let delete: (_ eventID: String) async -> Answer
    
    /// False if the user has to know that it didn't work, and can try once more.
    func resend(_ undelivered: WitlyUndelivered, original: String?, latestEdit: String?) async -> Bool {
        let event = WitlyResend.event(for: undelivered, original: original, latestEdit: latestEdit)
        let reactionID = undelivered.what == .reactionRemoval ? undelivered.reactionID : nil
        guard event != nil || reactionID != nil else { return false }
        // Noted before it goes out: another page may ask meanwhile, and the app can be closed before there is an answer.
        guard sentAgain.insert(undelivered.failedEventID) else { return true }
        let answer = if let event { await send(event) } else if let reactionID { await delete(reactionID) } else { Answer.refused }
        switch answer {
        case .sent:
            sentAgain.setAnswered(undelivered.failedEventID)
            if undelivered.what == .message {
                // It stays hidden also if that fails, as the new one names it.
                _ = await delete(undelivered.failedEventID)
            }
            return true
        case .refused:
            sentAgain.remove(undelivered.failedEventID)
            return false
        case .unknown:
            // If it did arrive, the next sync shows it in the place of the failed one. Until then the mark says that nobody knows.
            sentAgain.setAnswerLost(undelivered.failedEventID)
            return true
        }
    }
}

extension WitlyResender {
    init(roomID: String, clientProxy: ClientProxyProtocol) {
        sentAgain = .init(userID: clientProxy.userID)
        send = { event in
            // Without a connection nothing goes out, and the user can try again later.
            guard clientProxy.homeserverReachabilityPublisher.value == .reachable,
                  let room = clientProxy.roomSummaryForIdentifier(roomID)?.room else { return .refused }
            do {
                _ = try await room.sendRaw(eventType: event.type, content: event.content)
                return .sent
            } catch {
                WitlyLog.warning("notices: couldn't send again: \(type(of: error))")
                return Self.isRefusal(error) ? .refused : .unknown
            }
        }
        delete = { eventID in
            guard clientProxy.homeserverReachabilityPublisher.value == .reachable,
                  let room = clientProxy.roomSummaryForIdentifier(roomID)?.room else { return .refused }
            do {
                try await room.redact(eventId: eventID, reason: nil)
                return .sent
            } catch {
                WitlyLog.warning("notices: couldn't delete after trying again: \(type(of: error))")
                return Self.isRefusal(error) ? .refused : .unknown
            }
        }
    }
    
    /// Whether the server answered with a reason of its own. Anything else can come after it has taken the event.
    static func isRefusal(_ error: Error) -> Bool {
        guard case ClientError.MatrixApi(let kind, _, _, _) = error else { return false }
        return switch kind {
        case .forbidden, .limitExceeded, .tooLarge, .badJson, .unknownToken: true
        default: false
        }
    }
}

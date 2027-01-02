//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation
import MatrixRustSDK

/// When the account last started fresh (`WitlyStartFresh`). A message from before that which this phone can't open isn't on its way.
///
/// Neither the SDK nor the homeserver can tell that time, so it stands in the account's own account data, by the homeserver's clock, and
/// counts on every phone. The phone remembers it too: until the homeserver has it, and for the time without a connection.
nonisolated struct WitlyNewStart {
    /// What the account remembers. Anything else in it is left to whoever wrote it.
    struct Entry: Codable, Equatable {
        /// In milliseconds since 1970, as in the time of a message.
        let at: Int64
    }
    
    static let eventType = "com.witly.start_fresh"
    /// The time is another one now, so what is on the screen may have to say something else. Its object is the user's ID, and it comes on the main thread.
    static let changed = Notification.Name("WitlyNewStart.changed")
    
    /// The same for one user.
    static func changes(for userID: String) -> some Publisher<Notification, Never> {
        NotificationCenter.default.publisher(for: changed).filter { $0.object as? String == userID }
    }
    
    let userID: String
    var defaults: UserDefaults = .standard
    
    /// Nil for an account that never started fresh, and while this phone doesn't know.
    var date: Date? {
        known.map { Date(timeIntervalSince1970: TimeInterval($0.at) / 1000) }
    }
    
    func isLater(than messageDate: Date) -> Bool {
        date.map { messageDate < $0 } ?? false
    }
    
    /// This phone has just started fresh. The homeserver has to hear of it with `send`.
    func begin(at milliseconds: Int64) {
        remember(.init(at: milliseconds), isSent: false)
    }
    
    /// What the account data says. Anything that can't be read says nothing, and neither does a time more than a day ahead.
    func heard(_ content: Data, now: Date = .now) {
        guard let entry = try? JSONDecoder().decode(Entry.self, from: content), entry.at > 0,
              TimeInterval(entry.at) / 1000 <= now.timeIntervalSince1970 + 86400 else { return }
        remember(entry, isSent: true)
    }
    
    /// Tells the homeserver what it doesn't have yet. If that fails it stays to be sent, and nothing else depends on it.
    func send(to session: Session, with ownKeys: WitlyOwnKeys = .init()) async {
        guard let entry = known, isToBeSent else { return }
        switch await ownKeys.accountData(Self.eventType, for: session) {
        case .unclear: return
        case .content(let content): heard(content) // A newer one of another phone stays.
        case .missing: break
        }
        guard !isSent, known == entry, await ownKeys.setAccountData(Self.eventType, entry, for: session) else { return }
        remember(entry, isSent: true)
    }
    
    var isToBeSent: Bool {
        known != nil && !isSent
    }
    
    /// The account leaves this phone.
    static func forget(userID: String, defaults: UserDefaults) {
        defaults.removeObject(forKey: key(userID))
    }
    
    // MARK: - Private
    
    /// Only ever a newer time, or the same one once the homeserver has it.
    private func remember(_ entry: Entry, isSent: Bool) {
        let old = known
        guard old.map({ $0.at < entry.at || $0 == entry && isSent && !self.isSent }) ?? true else { return }
        defaults.set(["at": NSNumber(value: entry.at), "isSent": NSNumber(value: isSent)], forKey: Self.key(userID))
        guard old != entry else { return }
        DispatchQueue.main.async { [userID] in
            NotificationCenter.default.post(name: Self.changed, object: userID)
        }
    }
    
    private var saved: [String: Any]? {
        defaults.dictionary(forKey: Self.key(userID))
    }
    
    private var known: Entry? {
        (saved?["at"] as? NSNumber).map { .init(at: $0.int64Value) }
    }
    
    private var isSent: Bool {
        (saved?["isSent"] as? NSNumber)?.boolValue == true
    }
    
    private static func key(_ userID: String) -> String {
        "witly.newStart.\(userID)"
    }
}

nonisolated extension EncryptedMessage {
    /// Whether a message of this time that can't be opened is one from before the account started fresh. Where the SDK knows another
    /// reason, such as that it was sent before the user joined, that one stays.
    func witlyIsLocked(from date: Date, ownUserID: String) -> Bool {
        switch self {
        case .megolmV1AesSha2(_, .unknown), .megolmV1AesSha2(_, .malformed),
             .megolmV1AesSha2(_, .historicalMessageAndBackupIsDisabled), .megolmV1AesSha2(_, .historicalMessageAndDeviceIsUnverified):
            WitlyNewStart(userID: ownUserID).isLater(than: date)
        default:
            false
        }
    }
}

nonisolated extension TimelineItemContent {
    /// What a row in Chats says for such a message, and nil for any other. It has no name in front.
    func witlyLockedText(from date: Date, ownUserID: String) -> AttributedString? {
        guard case .msgLike(let content) = self, case .unableToDecrypt(let message) = content.kind,
              message.witlyIsLocked(from: date, ownUserID: ownUserID) else { return nil }
        return AttributedString(UntranslatedL10n.screenWitlyNoticeLockedShort)
    }
}

extension ClientProxy {
    /// Takes the time from what the sync has brought, and sends what the homeserver doesn't have yet. Only the second needs a connection.
    func witlyLookForNewStart() async {
        let newStart = WitlyNewStart(userID: userID)
        if case .success(let content?) = await witlyAccountDataEvent(eventType: WitlyNewStart.eventType) {
            newStart.heard(Data(content.utf8))
        }
        if newStart.isToBeSent, let session = witlyFirstDeviceRecovery?.session {
            await newStart.send(to: session)
        }
    }
}

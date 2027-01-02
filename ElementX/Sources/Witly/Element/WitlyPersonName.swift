//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// How a person is called: by the name from their app, else by the phone number, else "Unknown person". Never by an ID.
///
/// Each answer can be put in again and stays the same, as Element hands names from one model to the next.
nonisolated enum WitlyPersonName {
    /// For somebody without a name and number. The same for everybody: to tell several in a group apart, change `shown`.
    static let unknown = UntranslatedL10n.screenWitlySettingsBlockedUnknown
    
    /// The name or the phone number, else nil. Ask this where a sentence can do without a name.
    static func known(_ name: String?, of userID: String) -> String? {
        given(name, of: userID) ?? number(from: userID)
    }
    
    /// What a page shows.
    static func shown(_ name: String?, of userID: String) -> String {
        known(name, of: userID) ?? unknown
    }
    
    /// The same in an open chat, where somebody's entry may still be loading. Between people on Matrix the ID stays for somebody
    /// without a name, as there is nothing else to know them by, but only once it is sure that there is no name.
    /// - Parameter isLoaded: Whether `name` is final, also if it is nil.
    static func inChat(_ name: String?, of userID: String, isLoaded: Bool, platform: WitlyPlatformIdentity) -> String {
        guard isLoaded, platform == .unknown, !WitlyBridgeIdentity.isFromAnotherApp(userID: userID) else { return shown(name, of: userID) }
        return name ?? userID
    }
    
    #if IS_MAIN_APP
    /// Who VoiceOver says a message or a quote is from. In the new look never an ID, which is long to listen to, also on Matrix.
    @MainActor static func spoken(_ name: String?, of userID: String, isOwn: Bool, isNewLook: Bool = WitlyRedesign.chatAccent() != nil) -> String {
        guard isNewLook else { return name ?? userID }
        return known(name, of: userID) ?? (isOwn ? L10n.commonYou : unknown)
    }
    #endif
    
    /// What Element's models hold as the name of a person. Only people from other apps change: on Matrix a person without a name
    /// stays without one, as Element's pages for writing to somebody new need to know that.
    static func modelName(_ name: String?, of userID: String) -> String? {
        WitlyBridgeIdentity.isFromAnotherApp(userID: userID) ? shown(name, of: userID) : name
    }
    
    /// Whether this is a name, and so has a first letter for a picture. A phone number has none.
    static func isName(_ name: String?, of userID: String) -> Bool {
        given(name, of: userID).map { !isNumber($0) } ?? false
    }
    
    /// Also one that WhatsApp hides in part, such as "+4∙∙∙∙∙∙42".
    static func isNumber(_ name: String) -> Bool {
        name.hasPrefix("+") || name.contains(where: \.isNumber) && name.allSatisfy { $0.isNumber || $0.isWhitespace || "()-./∙".contains($0) }
    }
    
    // MARK: - Chats
    
    /// The name of a chat, in which the bridge or the SDK may have put the raw names of its people.
    /// - Parameters:
    ///   - displayName: from the SDK, which makes one from the people if the chat has none.
    ///   - rawName: the chat's own.
    ///   - people: those that the SDK goes by, `heroes`.
    static func chatName(_ displayName: String?, rawName: String?, isDirect: Bool, people: [(id: String, name: String?)]) -> String? {
        let others = people.filter { WitlyBridgeIdentity.isFromAnotherApp(userID: $0.id) }
        if isDirect, people.count == 1, let person = others.first {
            // The bridge named the chat after the person, maybe before it knew the name.
            let names = [given(rawName, of: person.id), given(person.name, of: person.id)].compactMap(\.self)
            return names.first { !isNumber($0) } ?? names.first ?? shown(nil, of: person.id)
        }
        guard rawName?.isBlank ?? true, let displayName, !others.isEmpty else { return displayName }
        // The SDK puts empty names side by side.
        guard displayName.contains(where: { !", ".contains($0) }) else { return others.map { shown($0.name, of: $0.id) }.joined(separator: ", ") }
        // The longest first, as an ID can be the start of another.
        return others.map { (raw: $0.name ?? String(localpart(of: $0.id)), shown: shown($0.name, of: $0.id)) }
            .filter { !$0.raw.isBlank }
            .sorted { $0.raw.count > $1.raw.count }
            .reduce(displayName) { $0.replacingOccurrences(of: $1.raw, with: $1.shown) }
    }
    
    // MARK: - Private
    
    /// What the app of the person gives, a name or a number, else nil.
    private static func given(_ name: String?, of userID: String) -> String? {
        guard let name = WitlyBridgeIdentity.knownName(name, of: userID)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty, name != userID, name != unknown else { return nil }
        // Only a bridge puts the first part of the ID there for want of a name. On Matrix itself "sam" is the name of @sam:example.com.
        guard name != localpart(of: userID) || !WitlyBridgeIdentity.isFromAnotherApp(userID: userID) else { return nil }
        return name.hasPrefix("+") ? WitlyContactText.phone(name) : name
    }
    
    /// WhatsApp's bridge names a person after the number, unless WhatsApp hides that.
    fileprivate static func number(from userID: String) -> String? {
        let whatsApp = "whatsapp_"
        let part = localpart(of: userID)
        let number = part.dropFirst(whatsApp.count)
        guard part.hasPrefix(whatsApp), number.count >= 7, number.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return WitlyContactText.phone("+\(number)")
    }
    
    private static func localpart(of userID: String) -> Substring {
        userID.dropFirst().prefix { $0 != ":" }
    }
}

nonisolated extension RoomInfo {
    /// The SDK's, without the raw names of people.
    var witlyDisplayName: String? {
        WitlyPersonName.chatName(displayName, rawName: rawName, isDirect: isDirect, people: heroes.map { ($0.userId, $0.displayName) })
    }
}

#if IS_MAIN_APP

nonisolated extension TimelineItemSender {
    /// In a chat from another app nobody has an ID beside the name, not even the user, who is on Matrix like the people whose ID says
    /// nothing about an app. In any other chat the ID stays where two people have the same name.
    func witlyNamed(in platform: WitlyPlatformIdentity) -> TimelineItemSender {
        guard isDisplayNameAmbiguous, platform != .unknown else { return self }
        return .init(id: id, displayName: displayName, avatarURL: avatarURL, status: status)
    }
    
    /// The same, and whether this is the bot of one of the user's own bridges. Goes last, as a new sender isn't marked.
    func witlyMarked(ownUserID: String) -> TimelineItemSender {
        var sender = self
        sender.witlyIsBot = WitlyBridgeIdentity.isOwnBridgeBot(id, ownUserID: ownUserID)
        return sender
    }
}

/// Somebody in one of Element's lists that has a second line under the name.
nonisolated struct WitlyListedPerson: Equatable {
    /// An ID only for somebody on Matrix without a name, and never in a chat from another app.
    let name: String
    /// The ID, for the second line: only between people on Matrix, and only if two have the same name.
    let address: String?
    /// The same line where the user has to choose one of two people: the ID, or the phone number of somebody in a chat from WhatsApp.
    let distinction: String?
    
    /// - Parameters:
    ///   - name: Nil also for somebody whose entry hasn't loaded.
    ///   - hasSameName: Whether somebody else in the chat has the name too.
    ///   - platform: The app that the chat is from.
    init(id: String, name: String?, hasSameName: Bool, platform: WitlyPlatformIdentity) {
        let isFromAnotherApp = platform != .unknown || WitlyBridgeIdentity.isFromAnotherApp(userID: id)
        self.name = isFromAnotherApp ? WitlyPersonName.shown(name, of: id) : name ?? id
        address = hasSameName && !isFromAnotherApp && name != nil ? id : nil
        let number = platform == .whatsapp ? WitlyPersonName.number(from: id) : nil
        distinction = hasSameName && isFromAnotherApp && number != self.name ? number : address
    }
}

extension RoomMemberProxyProtocol {
    /// Whether Element would put the ID beside the name. Never for somebody from another app.
    var witlyHasSameName: Bool {
        disambiguatedDisplayName != displayName
    }
}

extension [RoomMemberProxyProtocol] {
    /// The names that more than one of them has, also of people from other apps.
    var witlySameNames: Set<String> {
        Set(Dictionary(grouping: compactMap(\.displayName)) { $0 }.filter { $0.value.count > 1 }.keys)
    }
}

extension [RoomMemberProxyProtocol] {
    /// The app first has only the people that are stored on the phone.
    func witlyIsEverybody(in roomInfo: RoomInfoProxyProtocol) -> Bool {
        let joined = count { $0.membership == .join }
        return joined > 0 && joined >= roomInfo.joinedMembersCount
    }
}

extension TimelineViewState {
    /// The text of a mention in the new look, nil in today's. Somebody who isn't in a chat on Matrix can be mentioned by their ID there,
    /// and keeps it.
    func witlyMention(of userID: String) -> String? {
        guard witlyHasNewLook else { return nil }
        let member = members[userID]
        if member == nil, userID == ownUserID {
            return PillUtilities.userPillDisplayText(username: L10n.commonYou, userID: userID)
        }
        let name = WitlyPersonName.inChat(member?.displayName, of: userID, isLoaded: member != nil || witlyKnowsEverybody, platform: witlyPlatform)
        return PillUtilities.userPillDisplayText(username: name == userID ? nil : name, userID: userID)
    }
    
    /// Who has read a message, for VoiceOver: in the new look as in the list "Seen by".
    func witlyReader(_ userID: String) -> String {
        witlyHasNewLook ? WitlySeenBySheet.name(of: userID, in: members) : members[userID]?.displayName ?? userID
    }
}
#endif

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// Invented people, chats and messages, mostly those of the drawing, to show a screen without a server.
/// Never put anything from a real chat or account here. None of it is in a release build.
///
/// Data for a new area goes into a file of its own, `WitlyMadeUp+<Area>.swift`.
nonisolated enum WitlyMadeUp {
    struct Person: Identifiable, Hashable {
        let name: String
        let id: String
        
        /// - Parameter id: for somebody whose app matters. Else it comes from the name.
        init(name: String, id: String? = nil) {
            self.name = name
            self.id = id ?? "@\(name.lowercased()):example.com"
        }
    }
    
    struct Message: Identifiable, Hashable {
        let id: String
        /// Nil for the user's own.
        let sender: Person?
        let text: String
        /// Today, such as "18:42".
        let time: String
    }
    
    struct Chat: Identifiable, Hashable {
        let id: String
        let name: String
        let platform: WitlyPlatformIdentity
        /// Everyone but the user.
        let people: [Person]
        /// The oldest first.
        let messages: [Message]
        var unread = 0
        var isFavourite = false
        var isMuted = false
        /// Typed and not sent.
        var draft: String?
        
        var isGroup: Bool {
            people.count > 1
        }
    }
    
    static let me = Person(name: "Sam")
    static let priya = Person(name: "Priya")
    static let jonah = Person(name: "Jonah")
    static let tess = Person(name: "Tess")
    static let kofi = Person(name: "Kofi")
    static let leila = Person(name: "Leila")
    static let maya = Person(name: "Maya")
    static let mum = Person(name: "Mum")
    
    /// The newest first, as in the inbox.
    static let chats = [
        chat("Priya", .whatsapp, [priya], unread: 3, isFavourite: true, [
            (priya, "so. karaoke friday", "18:31"),
            (nil, "i'm listening", "18:33"),
            (priya, "jonah's already told everyone he's doing bohemian rhapsody", "18:40"),
            (priya, "the WHOLE thing", "18:41"),
            (priya, "ok but who's telling him 😭", "18:42")
        ]),
        chat("Flat 4 (no drama)", .whatsapp, [tess, jonah, kofi, leila, maya, priya], unread: 12, isMuted: true, [
            (jonah, "bins are out", "18:02"),
            (nil, "hero", "18:03"),
            (tess, "whoever took my oat milk, i know", "18:30")
        ]),
        chat("Kofi", .instagram, [kofi], unread: 1, [(nil, "are you around on sunday?", "17:58"), (kofi, "always", "18:05")]),
        chat("Mum", .whatsapp, [mum], [(mum, "Are you eating with us tonight?", "17:44"), (nil, "home by 8, promise", "17:51")]),
        chat("Sunday five-a-side", .whatsapp, [jonah, kofi, tess], [(kofi, "i'm in", "16:12"), (jonah, "need one more. ONE", "16:20")]),
        chat("Design team", .slack, [maya, leila], [(leila, "Is the crit still at 2?", "14:58"), (maya, "moved crit to 3", "15:02")]),
        chat("Leila", .instagram, [leila], [(leila, "i fed the cat with a fork", "14:47"), (nil, "that's actually unhinged", "14:48")])
    ]
    
    /// Reads an answer as the app does.
    static func decode<Answer: Decodable>(_ type: Answer.Type, from json: String) -> Answer {
        do {
            return try JSONDecoder().decode(type, from: Data(json.utf8))
        } catch {
            fatalError("The made-up answer doesn't fit \(type): \(error)")
        }
    }
    
    private static func chat(_ name: String, _ platform: WitlyPlatformIdentity, _ people: [Person], unread: Int = 0,
                             isFavourite: Bool = false, isMuted: Bool = false, _ lines: [(Person?, String, String)]) -> Chat {
        let key = name.lowercased().filter(\.isLetter)
        let messages = lines.enumerated().map { Message(id: "$\(key)-\($0.offset)", sender: $0.element.0, text: $0.element.1, time: $0.element.2) }
        return Chat(id: "!\(key):example.com", name: name, platform: platform, people: people, messages: messages,
                    unread: unread, isFavourite: isFavourite, isMuted: isMuted)
    }
}
#endif

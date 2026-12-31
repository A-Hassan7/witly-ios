//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Algorithms
import Foundation

/// One of the things that shaped the replies, with where it comes from.
struct WitlyKnowsWhyNote: Identifiable, Equatable {
    enum Source: Equatable {
        /// The messages behind it, the newest first and never none. The others show only when asked for, and never in place of the newest.
        case messages([WitlyContextSource])
        /// One of the user's rules.
        case rules
        /// What the user wrote about the chat.
        case words
        /// The backend names no message.
        case unknown
    }
    
    /// The same after loading again, so that the note that is open stays open.
    let id: String
    let title: String
    /// What there is to add once it is open. Never the title in other words, as far as the words tell.
    var text: String?
    var isGuess = false
    let source: Source
}

struct WitlyKnowsWhyGroup: Identifiable, Equatable {
    enum Kind: Hashable {
        /// What happened in the chat, and how the two talk.
        case chat
        case rules
        /// The person, or the group.
        case about
        case you
    }
    
    let kind: Kind
    let notes: [WitlyKnowsWhyNote]
    
    var id: Kind {
        kind
    }
}

extension WitlyKnowsTrace {
    /// Whether anything the user wrote was used, and not only the messages.
    var usesInstructions: Bool {
        !rules.isEmpty || !words.isEmpty
    }
    
    /// For replies, in the order of the page and without empty ones.
    var whyGroups: [WitlyKnowsWhyGroup] {
        var notes: [WitlyKnowsWhyGroup.Kind: [WitlyKnowsWhyNote]] = [:]
        // What happened comes before how the two talk.
        for topic in topics.filter({ $0.kind == .happened }) + topics.filter({ $0.kind != .happened }) {
            let kind: WitlyKnowsWhyGroup.Kind = switch topic.kind {
            case .relationship, .people, .group: .about
            case .me: .you
            case .talk, .jokes, .happened, .other: .chat
            }
            notes[kind, default: []] += topic.lines.map { Self.whyNote(for: $0, in: topic.kind) }
        }
        notes[.rules] = WitlyKnowsLoader.rows(of: rules).enumerated().map { index, rule in
            WitlyKnowsWhyNote(id: "rule-\(index)-\(rule)", title: rule, source: .rules)
        }
        if !words.isEmpty {
            notes[.about, default: []].append(.init(id: "words", title: words, source: .words))
        }
        return [.chat, .rules, .about, .you].compactMap { kind in
            notes[kind].flatMap { $0.isEmpty ? nil : .init(kind: kind, notes: $0) }
        }
    }
    
    private static func whyNote(for line: WitlyKnowsLine, in kind: WitlyKnowsTopic.Kind) -> WitlyKnowsWhyNote {
        // Without an ID of its own a line only has its place, which another one can take.
        let id = line.memoryID ?? "\(line.id)-\(line.text)"
        return .init(id: "\(kind.rawValue)-\(id)", title: line.headline, text: line.title.flatMap { added(by: line.text, to: $0) },
                     isGuess: line.isGuess, source: line.sources.isEmpty ? .unknown : .messages(Array(line.sources.uniqued())))
    }
    
    /// The sentences of a text that say more than the title does. A sentence repeats it when at least half of its words are the title's.
    static func added(by text: String, to title: String) -> String? {
        let said = words(of: title)
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            guard let sentence else { return }
            let words = words(of: sentence)
            if words.intersection(said).count * 2 < words.count {
                sentences.append(sentence.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
        return sentences.isEmpty ? nil : sentences.joined(separator: " ")
    }
    
    /// Without short words such as "the", unless there are no others.
    private static func words(of text: String) -> Set<String> {
        var words: Set<String> = []
        text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { word, _, _, _ in
            guard let word else { return }
            words.insert(word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil))
        }
        let long = words.filter { $0.count > 3 }
        return long.isEmpty ? words : long
    }
}

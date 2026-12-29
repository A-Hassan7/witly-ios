//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Lines about the same thing. The backend's sections, grouped for the user.
nonisolated struct WitlyKnowsTopic: Identifiable, Equatable, Sendable {
    enum Kind: String, Hashable, Sendable {
        case relationship, group, people, talk, jokes, happened, me
        /// Sections this version doesn't know. They can change on the backend at any time, and their lines must still show.
        case other
        
        init(section: String) {
            self = switch section {
            case "relationship": .relationship
            case "group": .group
            case "members", "people": .people
            case "tone", "style": .talk
            case "in_jokes": .jokes
            // Loose ends belong with what happened.
            case "history", "now", "open": .happened
            case "me", "about": .me
            default: .other
            }
        }
    }
    
    let kind: Kind
    var lines: [WitlyKnowsLine]
    
    var id: Kind {
        kind
    }
    
    /// Never a guess when there is something Witly is sure of.
    var best: WitlyKnowsLine? {
        lines.first { !$0.isGuess } ?? lines.first
    }
    
    /// The two latest things with a date, or the two latest when none has one.
    var latest: [WitlyKnowsLine] {
        let dated = lines.filter { $0.date != nil }
        return Array((dated.isEmpty ? lines : dated).prefix(2))
    }
    
    /// In the order they are listed, without empty ones.
    static func topics(of sections: WitlyContextSections, about subject: WitlyKnowsSubject,
                       isIncluded: (_ section: String) -> Bool = { _ in true }) -> [Self] {
        var lines: [Kind: [WitlyKnowsLine]] = [:]
        // The order of a dictionary changes, that of the lines shouldn't. This one has the history before the loose ends.
        for (name, section) in sections.sections.sorted(by: { $0.key < $1.key }) where isIncluded(name) {
            let new = section.enumerated().map { index, line in
                WitlyKnowsLine(id: line.memoryID ?? "\(name)-\(index)", memoryID: line.memoryID, title: line.title, text: line.text, date: line.date,
                               isGuess: line.isGuess, sources: line.sources, lastSeen: line.lastSeen)
            }
            // The backend writes the history oldest first.
            lines[.init(section: name), default: []] += name == "history" ? new.reversed() : new
        }
        // The latest first. Those without a date keep their order after them.
        lines[.happened]?.sort { $0.date ?? .distantPast > $1.date ?? .distantPast }
        
        return order(for: subject).compactMap { kind in
            lines[kind].flatMap { $0.isEmpty ? nil : .init(kind: kind, lines: $0) }
        }
    }
    
    private static func order(for subject: WitlyKnowsSubject) -> [Kind] {
        switch subject {
        case .you: [.me, .people, .talk, .jokes, .happened, .relationship, .group, .other]
        case .chat: [.relationship, .group, .people, .talk, .jokes, .happened, .me, .other]
        }
    }
}

/// One box on a page, besides the user's own words.
nonisolated enum WitlyKnowsWidget: Identifiable, Equatable, Sendable {
    /// Words such as "Warm", from the title of the line.
    case chips([String], line: WitlyKnowsLine)
    case highlight(WitlyKnowsTopic.Kind, line: WitlyKnowsLine)
    case timeline([WitlyKnowsLine])
    /// The people in a group. This device knows them, so it has no lines.
    case people
    
    var id: WitlyKnowsTopic.Kind {
        kind
    }
    
    /// The topic that a tap opens.
    var kind: WitlyKnowsTopic.Kind {
        switch self {
        case .chips: .talk
        case .highlight(let kind, _): kind
        case .timeline: .happened
        case .people: .people
        }
    }
    
    /// The lines that can be read on it.
    var lines: [WitlyKnowsLine] {
        switch self {
        case .chips(_, let line), .highlight(_, let line): [line]
        case .timeline(let lines): lines
        case .people: []
        }
    }
    
    /// Small ones share a row. A whole sentence needs one of its own.
    var isSmall: Bool {
        switch self {
        case .chips: true
        case .highlight(_, let line): line.title != nil
        case .timeline, .people: false
        }
    }
    
    /// Four with the user's own words. Their place is kept when there are none, so that writing some moves nothing else.
    private static let maxCount = 3
    
    /// The boxes of a page. The same lines always give the same boxes in the same order.
    static func widgets(for card: WitlyKnowsCard, isGroup: Bool = false, hasPeople: Bool = false) -> [Self] {
        let preferred: [WitlyKnowsTopic.Kind] = isGroup
            ? [.people, .happened, .group, .talk, .jokes, .me, .relationship, .other]
            : [.happened, .talk, .jokes, .relationship, .me, .people, .group, .other]
        let picked = preferred.lazy
            .compactMap { kind in kind == .people && hasPeople ? .people : card.topic(kind).flatMap(widget) }
            .prefix(maxCount)
        
        let places: [WitlyKnowsTopic.Kind] = [.people, .relationship, .group, .talk, .jokes, .me, .other, .happened]
        return places.compactMap { place in picked.first { $0.kind == place } }
    }
    
    private static func widget(for topic: WitlyKnowsTopic) -> Self? {
        if topic.kind == .happened {
            return .timeline(topic.latest)
        }
        guard let line = topic.best else { return nil }
        if topic.kind == .talk, let title = line.title {
            let words = title.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if !words.isEmpty {
                return .chips(words.prefix(3).map { $0.prefix(1).localizedUppercase + $0.dropFirst() }, line: line)
            }
        }
        return .highlight(topic.kind, line: line)
    }
}

nonisolated extension WitlyKnowsCard {
    /// Who someone is to the user, such as "Close friend". Never a guess, as it stands right under their name.
    var role: WitlyKnowsLine? {
        guard let line = topic(.relationship)?.lines.first, line.title != nil, !line.isGuess else { return nil }
        return line
    }
}

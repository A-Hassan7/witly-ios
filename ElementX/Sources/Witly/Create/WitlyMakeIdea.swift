//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// What the first two pictures of the Make sheet fill in: ideas of Witly for this chat and, where there are none, two that are the same
/// for everybody. None of them costs anything before Make.
enum WitlyMakeIdea: Identifiable, Equatable, Sendable {
    case witly(WitlyIdea)
    case cat
    case snail
    
    /// How many stand before "Popular".
    static let count = 2
    
    var id: String {
        switch self {
        case .witly(let idea): idea.id
        case .cat: "cat"
        case .snail: "snail"
        }
    }
    
    /// Nil for one that is the same for everybody.
    var witlyIdea: WitlyIdea? {
        guard case .witly(let idea) = self else { return nil }
        return idea
    }
    
    /// Below the picture.
    var caption: String {
        switch self {
        case .witly(let idea): idea.words
        case .cat: UntranslatedL10n.screenWitlyCreateSheetIdeaCat
        case .snail: UntranslatedL10n.screenWitlyCreateSheetIdeaSnail
        }
    }
    
    var prompt: String {
        switch self {
        case .witly(let idea): idea.prompt
        case .cat: UntranslatedL10n.screenWitlyCreateSheetIdeaCatScene
        case .snail: UntranslatedL10n.screenWitlyCreateSheetIdeaSnailScene
        }
    }
    
    /// Nil if it isn't for a meme.
    var lettering: String? {
        switch self {
        case .witly(let idea): idea.format == .meme ? idea.lettering : nil
        case .cat: UntranslatedL10n.screenWitlyCreateSheetIdeaCatLettering
        case .snail: UntranslatedL10n.screenWitlyCreateSheetIdeaSnailLettering
        }
    }
    
    /// What Witly had in mind. Nil if it goes with any.
    var kind: WitlyCreationKind? {
        witlyIdea?.format.kind
    }
    
    /// The best two of Witly's ideas, each in its place. Without one its place has the one for everybody that belongs there, so nothing
    /// else moves.
    /// - Parameter gone: those that turned out not to be there any more.
    static func shown(of ideas: [WitlyIdea], without gone: Set<WitlyIdea.ID> = [], at date: Date = .now) -> [WitlyMakeIdea] {
        // One that people know is never made.
        let usable = ideas.filter { $0.format.kind != nil && !$0.hasEnded(at: date) }.prefix(count)
        return [cat, snail].enumerated().map { place, usual in
            guard let idea = usable.dropFirst(place).first, !gone.contains(idea.id) else { return usual }
            return .witly(idea)
        }
    }
}

/// Witly's ideas on a Make sheet that is open. Those that come later are taken in only until the user does something there, so that
/// nothing changes under the finger.
@Observable
final class WitlyMakeSheetIdeas {
    /// The best first.
    private(set) var ideas: [WitlyIdea]
    /// Whatever comes now is neither shown nor filled in.
    @ObservationIgnored private(set) var isSettled = false
    
    init(_ ideas: [WitlyIdea]) {
        self.ideas = ideas
    }
    
    /// Fills only the places that Witly had no idea for. One that is there stays, also if it isn't among the latest any more.
    func take(_ latest: [WitlyIdea]) {
        guard !isSettled, ideas.count < WitlyMakeIdea.count else { return }
        let new = latest.filter { idea in !ideas.contains { $0.id == idea.id } }.prefix(WitlyMakeIdea.count - ideas.count)
        if !new.isEmpty {
            ideas += new
        }
    }
    
    /// The user has tapped or typed.
    func settle() {
        isSettled = true
    }
}

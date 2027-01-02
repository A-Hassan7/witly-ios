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
    
    /// How many stand before "GIFs & memes".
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
    /// Whatever comes now is neither shown nor filled in, but for the first idea of the look for this sheet, which gets a picture.
    private(set) var isSettled = false
    /// Witly looks for an idea for this sheet, and nothing has come yet.
    private(set) var isLooking: Bool
    /// Witly looked when the sheet came up. What it finds often has two lines, so there is room for them from then on and the sheet keeps its height.
    let hasLooked: Bool
    /// The look for this sheet has brought an idea.
    private var hasFound = false
    /// Witly looked for this sheet and found no idea, whatever the reason, and the empty note says so.
    private(set) var saysNothingFound = false
    /// Once it was said, an idea that comes after all is only there to be tapped.
    private var hasSaidNothingFound = false
    /// Somebody has begun with something, so the note says no such thing, also when it is cleared again.
    private var wasNoteFilled = false
    /// How often a finger has left the screen.
    private(set) var lifts = 0
    
    init(_ ideas: [WitlyIdea], isLooking: Bool = false) {
        self.ideas = ideas
        let isLooking = isLooking && ideas.count < WitlyMakeIdea.count
        self.isLooking = isLooking
        hasLooked = isLooking
    }
    
    /// The first place without an idea, while Witly looks for one.
    var waitingPlace: Int? {
        isLooking ? ideas.count : nil
    }
    
    /// Whether an idea that comes now may go into the note by itself.
    var canFillIn: Bool {
        !isSettled && !hasSaidNothingFound
    }
    
    /// Fills only the places that Witly had no idea for. One that is there stays, also if it isn't among the latest any more.
    /// - Parameter isLooking: Witly still looks for this sheet. The first that it finds gets a picture also after a tap or a letter, however
    ///   late it comes, as it has been paid for. Once the place has stopped waiting it doesn't begin again.
    func take(_ latest: [WitlyIdea], isLooking isStillLooking: Bool = false) {
        let places = isSettled ? (hasLooked && !hasFound ? 1 : 0) : WitlyMakeIdea.count - ideas.count
        let new = latest.filter { idea in !ideas.contains { $0.id == idea.id } }.prefix(max(places, 0))
        if !new.isEmpty {
            ideas += new
            hasFound = true
            saysNothingFound = false
        }
        if isLooking, !new.isEmpty || !isStillLooking {
            isLooking = false
            if new.isEmpty, !wasNoteFilled {
                saysNothingFound = true
                hasSaidNothingFound = true
            }
        }
    }
    
    /// There are words or a photo in the note now.
    func noteWasFilled() {
        wasNoteFilled = true
        saysNothingFound = false
    }
    
    /// The user has tapped or typed.
    func settle() {
        isSettled = true
    }
    
    func lifted() {
        lifts += 1
    }
}

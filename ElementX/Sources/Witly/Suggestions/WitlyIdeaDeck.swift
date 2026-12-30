//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Which idea of a round is on the card, and where the user has been.
nonisolated struct WitlyIdeaDeck: Equatable, Sendable {
    /// Nil for the first of the round.
    fileprivate(set) var topID: WitlySuggestion.ID?
    /// Whether the one on the card comes after the one before it, for the side that it comes in from.
    fileprivate(set) var movesForward = true
    /// The server has switched these off since the round was made. Their ideas stay, but there are no more.
    fileprivate(set) var endedMoods: Set<WitlyMood.ID> = []
    fileprivate var seen: Set<WitlySuggestion.ID> = []
    /// Where the user left each mood, to come back to.
    fileprivate var lastInMood: [WitlyMood.ID: WitlySuggestion.ID] = [:]
}

nonisolated extension WitlyRoomSuggestionsState {
    /// The moods that this round has ideas in, in the server's order. They come with the ideas and not from the catalog: a mood that
    /// got no idea could only be tapped for credits, while going to another mood is free.
    var moods: [WitlyMood] {
        suggestions.compactMap(\.mood).reduce(into: []) { moods, mood in
            if !moods.contains(where: { $0.id == mood.id }) {
                moods.append(mood)
            }
        }
    }
    
    /// The ideas in the order of the swipes: mood by mood, then those without one. Usually each mood has one, but the user can ask
    /// for more, and the reply that refers back to something is a second one in the first mood or has none.
    var cards: [WitlySuggestion] {
        moods.flatMap { mood in suggestions.filter { $0.mood?.id == mood.id } } + suggestions.filter { $0.mood == nil }
    }
    
    var topCard: WitlySuggestion? {
        suggestions.first { $0.id == deck.topID } ?? cards.first
    }
    
    /// Goes on by one, or back with -1. After the last comes the first, but there is nothing before the first.
    mutating func step(by direction: Int) {
        let cards = cards
        guard cards.count > 1, let index = cards.firstIndex(where: { $0.id == topCard?.id }), index + direction >= 0 else { return }
        show(cards[(index + direction) % cards.count], movesForward: direction > 0)
    }
    
    /// Goes to the idea in a mood that the user saw last, or to its first.
    mutating func show(_ mood: WitlyMood.ID) {
        let cards = cards
        let inMood = cards.filter { $0.mood?.id == mood }
        guard let card = inMood.first(where: { $0.id == deck.lastInMood[mood] }) ?? inMood.first,
              let new = cards.firstIndex(where: { $0.id == card.id }),
              let old = cards.firstIndex(where: { $0.id == topCard?.id }), new != old else { return }
        show(card, movesForward: new > old)
    }
    
    // MARK: - One more
    
    /// For the server, which must not write them again: what the user has seen in a mood, the oldest first. Never one without a
    /// mood, as that can be from another chat.
    func seenTexts(in mood: WitlyMood.ID) -> [String] {
        suggestions.filter { $0.mood?.id == mood && (deck.seen.contains($0.id) || $0.id == topCard?.id) }.map(\.text)
    }
    
    func canMakeMore(in mood: WitlyMood.ID) -> Bool {
        !deck.endedMoods.contains(mood)
    }
    
    /// Adds an idea to the round, which stays as it is.
    /// - Parameter comesUp: false when the user looks at another mood by now. It is then what they come back to.
    /// - Returns: false if it was there already.
    mutating func addOneMore(_ suggestion: WitlySuggestion, comesUp: Bool) -> Bool {
        guard !suggestions.contains(where: { $0.id == suggestion.id }) else { return false }
        suggestions.append(suggestion)
        if phase != .streaming {
            phase = .ready
        }
        if comesUp {
            show(suggestion, movesForward: true)
        } else if let mood = suggestion.mood {
            deck.lastInMood[mood.id] = suggestion.id
        }
        return true
    }
    
    mutating func endMood(_ mood: WitlyMood.ID) {
        deck.endedMoods.insert(mood)
    }
    
    /// - Parameter moods: all that are on now.
    mutating func endMoods(except moods: [WitlyMood]) {
        deck.endedMoods.formUnion(Set(self.moods.map(\.id)).subtracting(moods.map(\.id)))
    }
    
    // MARK: - Private
    
    private mutating func show(_ card: WitlySuggestion, movesForward: Bool) {
        if let topCard {
            markAsSeen(topCard)
        }
        deck.topID = card.id
        deck.movesForward = movesForward
        markAsSeen(card)
    }
    
    private mutating func markAsSeen(_ card: WitlySuggestion) {
        deck.seen.insert(card.id)
        if let mood = card.mood {
            deck.lastInMood[mood.id] = card.id
        }
    }
}

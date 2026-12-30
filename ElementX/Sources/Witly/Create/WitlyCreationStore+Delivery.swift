//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

extension WitlyRedesign {
    /// "Ready" in the chat, the finished creation, "Your creations" in the new look, and counting.
    static let showsCreations = isOn("WITLY_CREATIONS")
}

/// A creation in its chat, and what the user does with it.
extension WitlyCreationStore {
    /// What to show above the message field of a chat: the newest that was asked for on this phone for that chat, being made,
    /// done or failed, until the user sends it or puts it away. After a restart too.
    func delivery(in roomID: String) -> WitlyCreation? {
        creations.first { creation in
            memory.isAwaited(creation.id) && self.roomID(of: creation) == roomID
                // Not one that is gone, or that was cancelled on another phone.
                && creation.problem != .expired && creation.reason != "cancelled" && creation.result.map { $0.expiresAt > .now } != false
        }
    }
    
    /// What was made for this chat only, or everything.
    func creations(madeFor roomID: String?) -> [WitlyCreation] {
        guard let roomID else { return creations }
        return creations.filter { self.roomID(of: $0) == roomID }
    }
    
    /// "Meme", "Picture" or "Video", as the server names it.
    func name(of kind: WitlyCreationKind) -> String {
        if let name = makeKinds?.first(where: { $0.id == kind })?.name {
            return name
        }
        return switch kind {
        case .meme: UntranslatedL10n.screenWitlyCreationsKindMeme
        case .image: UntranslatedL10n.screenWitlyCreationsKindPicture
        case .video: L10n.commonVideo
        }
    }
    
    func canMake(_ kind: WitlyCreationKind) -> Bool {
        makeKinds?.contains { $0.id == kind } ?? false
    }
    
    func sent(_ creation: WitlyCreation) {
        memory.putAway(creation.id)
        count(.sent, of: creation)
    }
    
    /// The same again takes it back. What was counted stays: it is the first impression.
    func rate(_ rating: WitlyCreationMemory.Rating, _ creation: WitlyCreation) {
        guard memory.rating(of: creation.id) != rating else {
            memory.rate(nil, creation.id)
            return
        }
        memory.rate(rating, creation.id)
        count(rating == .good ? .good : .notFunny, of: creation)
    }
    
    /// Also those that got ready while the app was closed. One that another phone asked for is counted there.
    func countMade() {
        for creation in creations where creation.status == .done && memory.isAwaited(creation.id) {
            count(.made, of: creation)
        }
    }
    
    private func count(_ event: WitlyIdeaEvent, of creation: WitlyCreation) {
        guard memory.isFirst(event, of: creation.id) else { return }
        counts.count(event, of: creation.kind)
    }
}

/// Part of "Your creations", by when they go.
nonisolated struct WitlyCreationShelf: Identifiable, Equatable {
    nonisolated enum Place: CaseIterable {
        case justMade
        case goesToday
        case goesTomorrow
        case thisWeek
    }
    
    /// Something counts as just made for this long.
    static let justMade: TimeInterval = 24 * 60 * 60
    
    let id: Place
    let creations: [WitlyCreation]
    
    /// Only what is finished and still there. What is being made has a row of its own, and why something failed was said
    /// where it was asked for.
    static func shelves(of creations: [WitlyCreation], at now: Date = .now, calendar: Calendar = .current) -> [WitlyCreationShelf] {
        let places = Dictionary(grouping: creations) { creation -> Place? in
            guard creation.status == .done, let result = creation.result, result.expiresAt > now else { return nil }
            if calendar.isDate(result.expiresAt, inSameDayAs: now) {
                return .goesToday
            }
            if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(result.expiresAt, inSameDayAs: tomorrow) {
                return .goesTomorrow
            }
            return (creation.finishedAt ?? creation.createdAt) > now.addingTimeInterval(-justMade) ? .justMade : .thisWeek
        }
        return Place.allCases.compactMap { place in
            places[place].map { .init(id: place, creations: $0) }
        }
    }
}

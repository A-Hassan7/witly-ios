//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import Observation

/// The three shapes that the Make sheet offers, of those that the server lists.
nonisolated enum WitlyMakeShape: String, CaseIterable, Sendable {
    case square = "1:1"
    case tall = "9:16"
    case wide = "16:9"
    
    /// The one that is closest to a shape that Ask Witly or an older app chose, such as `4:3`.
    init?(closestTo aspectRatio: String) {
        let sides = aspectRatio.split(separator: ":").compactMap { Int($0) }
        guard sides.count == 2 else { return nil }
        self = sides[0] == sides[1] ? .square : sides[0] < sides[1] ? .tall : .wide
    }
}

/// What the Make sheet is filled in with, what that costs, and what is still missing. Kinds, prices and limits come from the
/// server; see `WitlyMakeKind`.
@Observable
final class WitlyMakeForm {
    struct Content: Equatable {
        var kind: WitlyCreationKind
        var prompt: String
        var lettering: String
        /// Kept when switching to a kind that takes fewer, which uses only the first.
        var photos: [WitlyCreationPhoto]
        /// Everyone in the photos agrees.
        var isAgreed = false
        /// Nil until one is chosen.
        var aspectRatio: String?
        /// Nil until one is chosen.
        var seconds: Int?
    }
    
    enum Balance: Equatable {
        /// Not loaded, or there is nothing to count.
        case unknown
        case plenty
        case largeShare(left: Int)
        case short(by: Int)
    }
    
    /// One that costs this part of the credits left, or more, is a large share. No server sends a limit of its own yet.
    static let largeShare = 0.25
    
    let scope: WitlyAskScope
    let requestID: String?
    /// It was opened from a photo, so it needs one.
    let isFromPhoto: Bool
    
    /// Everything that the user can change.
    var content: Content {
        didSet {
            guard content != oldValue else { return }
            isPriceNew = false
            problem = nil
            if content.isAgreed, usedPhotos(of: content) != usedPhotos(of: oldValue) {
                content.isAgreed = false
            }
        }
    }
    
    /// How the price is made up is open, below it.
    var showsSum = false
    private(set) var isStarting = false
    /// Why it wasn't made. A new price isn't one: see `changedPriceLine`.
    private(set) var problem: WitlyCreationProblem?
    
    /// Prices that the server gave in place of those in its list.
    private var newPrices: [WitlyCreationKind: WitlyCreationPrice] = [:]
    /// The price changed when the user tapped Make, and nothing was tapped or typed since.
    private var isPriceNew = false
    /// What was offered when the user tapped Make, so that the sheet stays when making is switched off just then.
    private var lastKinds: [WitlyMakeKind] = []
    @ObservationIgnored private var isCancelled = false
    
    @ObservationIgnored private let store: WitlyCreationStore
    @ObservationIgnored private let credits: WitlyCredits
    
    init(draft: WitlyCreationDraft, store: WitlyCreationStore, credits: WitlyCredits) {
        scope = draft.scope
        requestID = draft.requestID
        isFromPhoto = draft.needsPhoto
        content = .init(kind: draft.kind, prompt: draft.prompt, lettering: draft.lettering, photos: draft.photos,
                        aspectRatio: draft.aspectRatio, seconds: draft.seconds)
        self.store = store
        self.credits = credits
    }
    
    // MARK: - What can be made
    
    /// A photo can't become a meme, so with one that isn't offered.
    var offeredKinds: [WitlyMakeKind] {
        offeredKinds(for: content)
    }
    
    /// The chosen one, or the first if that isn't offered. Nil if nothing can be made.
    var kind: WitlyMakeKind? {
        kind(of: content)
    }
    
    /// The photos that this kind uses.
    var usedPhotos: [WitlyCreationPhoto] {
        usedPhotos(of: content)
    }
    
    var remainingPhotos: Int {
        max((kind?.maxPhotos ?? 0) - content.photos.count, 0)
    }
    
    /// The shapes to choose from. None if it has the shape of its photo.
    var shapes: [WitlyMakeShape] {
        guard let kind, !(kind.hasShapeOfPhoto && !usedPhotos.isEmpty) else { return [] }
        return WitlyMakeShape.allCases.filter { kind.shapes.contains($0.rawValue) }
    }
    
    /// Nil if it will be like the photo.
    var shape: WitlyMakeShape? {
        aspectRatio.flatMap(WitlyMakeShape.init(closestTo:))
    }
    
    /// How long it will be. Nil if it has no length.
    var seconds: Int? {
        kind?.seconds.map { min(max(content.seconds ?? $0.default, $0.min), $0.max) }
    }
    
    // MARK: - What it costs
    
    /// The price on the screen, which is also the one that is sent.
    var price: WitlyCreationPrice? {
        guard let kind else { return nil }
        guard let new = newPrices[kind.id] else {
            return kind.price(seconds: seconds).map { .init(credits: $0, seconds: seconds) }
        }
        // It is for one length. The others follow from it.
        guard let seconds, let pricedSeconds = new.seconds, pricedSeconds > 0 else { return new }
        return .init(credits: new.credits * seconds / pricedSeconds, seconds: seconds)
    }
    
    /// Nil if they aren't loaded, or there is nothing to count.
    var creditsLeft: Int? {
        credits.remaining
    }
    
    var balance: Balance {
        guard let price, let creditsLeft else { return .unknown }
        let left = creditsLeft - price.credits
        guard left >= 0 else { return .short(by: -left) }
        return Double(price.credits) >= Double(creditsLeft) * Self.largeShare ? .largeShare(left: left) : .plenty
    }
    
    // MARK: - What is missing
    
    var canMake: Bool {
        guard let kind, price != nil, !isStarting, !credits.isUsedUp else { return false }
        if case .short = balance {
            return false
        }
        guard kind.boxes.allSatisfy({ !text(of: $0.id).isEmpty && $0.left(in: text(of: $0.id)) >= 0 }) else { return false }
        return usedPhotos.isEmpty ? !isFromPhoto : content.isAgreed
    }
    
    /// The one quiet line: what is missing, or that the price changed.
    var quietLine: String? {
        missingLine ?? changedPriceLine
    }
    
    /// Not shown when the new price is more than what is left: "Short by" says enough then.
    var changedPriceLine: String? {
        guard isPriceNew, let price else { return nil }
        if case .short = balance {
            return nil
        }
        return UntranslatedL10n.screenWitlyCreateSheetPriceChanged(price.credits.formatted())
    }
    
    /// Such as "195 / 200", for the last 20 letters and for those that are too many.
    func counter(for box: WitlyMakeKind.Box) -> String? {
        let left = box.left(in: text(of: box.id))
        return left > 20 ? nil : "\((box.limit - left).formatted()) / \(box.limit.formatted())"
    }
    
    // MARK: - Photos
    
    /// Nil is a photo that can't be read.
    func addPhoto(_ data: Data?) async {
        do {
            guard let data else { throw WitlyCreationProblem.photoUnreadable }
            let photo = try await WitlyCreationPhoto.load(data)
            guard remainingPhotos > 0 else { return }
            content.photos.append(photo)
        } catch {
            problem = WitlyCreationProblem(error)
        }
    }
    
    // MARK: - Making
    
    /// Starts making it for the price on the screen. Nil if that didn't work, with everything still filled in.
    func make() async -> WitlyCreation? {
        guard canMake, let kind, let price else { return nil }
        lastKinds = offeredKinds
        isPriceNew = false
        problem = nil
        isStarting = true
        defer { isStarting = false }
        do {
            let creation = try await store.make(kind: kind.id, prompt: text(of: .prompt),
                                                lettering: kind.boxes.contains { $0.id == .lettering } ? text(of: .lettering) : nil,
                                                agreedCredits: price.credits,
                                                origin: .init(photos: usedPhotos, scope: scope, aspectRatio: aspectRatio, seconds: seconds, requestID: requestID))
            guard isCancelled else { return creation }
            _ = await store.delete(id: creation.id)
            return nil
        } catch {
            await fail(WitlyCreationProblem(error), making: kind)
            return nil
        }
    }
    
    /// The user gave up. What Make is starting just now is stopped, and then it costs nothing.
    func cancel() {
        isCancelled = true
    }
    
    // MARK: - Private
    
    /// The shape to ask for. Nil is like the photo.
    private var aspectRatio: String? {
        guard let kind else { return nil }
        if let chosen = content.aspectRatio, kind.shapes.contains(chosen), usedPhotos.isEmpty || !kind.hasShapeOfPhoto {
            return chosen
        }
        return usedPhotos.isEmpty ? kind.defaultShape : nil
    }
    
    private var missingLine: String? {
        guard let kind, !isStarting else { return nil }
        let tooLong = kind.boxes.first { $0.left(in: text(of: $0.id)) < 0 }?.id
        let hasPrompt = !text(of: .prompt).isEmpty
        let hasLettering = !kind.boxes.contains { $0.id == .lettering } || !text(of: .lettering).isEmpty
        if tooLong == .prompt {
            return UntranslatedL10n.screenWitlyCreateSheetDescriptionTooLong
        }
        if !hasPrompt, kind.boxes.contains(where: { $0.id == .prompt }) {
            guard kind.boxes.count > 1 else { return UntranslatedL10n.screenWitlyCreateSheetDescriptionMissing(kind.name.lowercased()) }
            return hasLettering ? UntranslatedL10n.screenWitlyCreateSheetSceneMissing : UntranslatedL10n.screenWitlyCreateSheetSceneAndLetteringMissing
        }
        if !hasLettering {
            return UntranslatedL10n.screenWitlyCreateSheetLetteringMissing
        }
        if tooLong == .lettering {
            return UntranslatedL10n.screenWitlyCreateSheetLetteringTooLong
        }
        guard !usedPhotos.isEmpty, !content.isAgreed else { return nil }
        return usedPhotos.count > 1 ? UntranslatedL10n.screenWitlyCreateSheetAgreePhotosMissing : UntranslatedL10n.screenWitlyCreateSheetAgreePhotoMissing
    }
    
    private func offeredKinds(for content: Content) -> [WitlyMakeKind] {
        let kinds = store.makeKinds.flatMap { $0.isEmpty ? nil : $0 } ?? lastKinds
        return isFromPhoto || !content.photos.isEmpty ? kinds.filter(\.takesPhotos) : kinds
    }
    
    private func kind(of content: Content) -> WitlyMakeKind? {
        let kinds = offeredKinds(for: content)
        return kinds.first { $0.id == content.kind } ?? kinds.first
    }
    
    private func usedPhotos(of content: Content) -> [WitlyCreationPhoto] {
        Array(content.photos.prefix(kind(of: content)?.maxPhotos ?? 0))
    }
    
    /// As it is sent. The server leaves out the spaces around it too.
    private func text(of field: WitlyMakeKind.Box.Field) -> String {
        switch field {
        case .prompt: content.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        case .lettering: content.lettering.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
    
    private func fail(_ problem: WitlyCreationProblem, making kind: WitlyMakeKind) async {
        switch problem {
        case .priceFirst(let price):
            newPrices[kind.id] = price
            if let seconds = price.seconds {
                content.seconds = seconds
            }
            isPriceNew = true
        case .outOfCredits:
            await credits.refresh()
            // Then the price says it.
            if case .short = balance { } else {
                self.problem = problem
            }
        default:
            self.problem = problem
        }
    }
}

extension WitlyCreationPhoto: Equatable {
    nonisolated static func == (lhs: WitlyCreationPhoto, rhs: WitlyCreationPhoto) -> Bool {
        lhs === rhs
    }
}

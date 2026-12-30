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
    
    /// What a card says.
    enum Notice: Equatable {
        case problem(WitlyCreationProblem)
        /// The sheet couldn't load.
        case noSignal
        /// It isn't known whether it was ordered. Until it is, only the same order can be sent.
        case noAnswer
        /// It may still be made and charged.
        case notCancelled
    }
    
    /// An order without an answer.
    private struct LostOrder {
        let order: WitlyCreationOrder
        let origin: WitlyCreationStore.Origin
        /// What there was before it.
        let known: Set<WitlyCreation.ID>
        /// What the form was filled in with.
        let content: Content
    }
    
    private enum Search {
        case found(WitlyCreation), missing, unknown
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
    /// The user gave up, and what was ordered is being stopped.
    private(set) var isCancelling = false
    private(set) var isCancelFailed = false
    /// Why it wasn't made. A new price isn't one: see `changedPriceLine`.
    private(set) var problem: WitlyCreationProblem?
    
    /// Prices that the server gave in place of those in its list.
    private var newPrices: [WitlyCreationKind: WitlyCreationPrice] = [:]
    /// The price changed when the user tapped Make, and nothing was tapped or typed since.
    private var isPriceNew = false
    /// What was offered when the user tapped Make, so that the sheet stays when making is switched off just then.
    private var lastKinds: [WitlyMakeKind] = []
    private var lostOrder: LostOrder?
    /// It wasn't made as far as the list knows, but never got an answer. The next tap on Make sends the very same order if nothing
    /// was changed, so that the server can tell.
    @ObservationIgnored private var unansweredOrder: LostOrder?
    /// It is being made, and the sheet closes.
    private var isDone = false
    @ObservationIgnored private var isCancelled = false
    /// From here on it can only be deleted.
    @ObservationIgnored private var isOrdered = false
    @ObservationIgnored private var preparing: Task<WitlyCreationOrder, Error>?
    @ObservationIgnored private var starting: Task<WitlyCreation?, Never>?
    
    @ObservationIgnored private let store: WitlyCreationStore
    @ObservationIgnored private let credits: WitlyCredits
    @ObservationIgnored private let retryDelay: Duration
    
    /// - Parameter retryDelay: before something is asked again. The second time it is twice as long.
    init(draft: WitlyCreationDraft, store: WitlyCreationStore, credits: WitlyCredits, retryDelay: Duration = .seconds(1)) {
        scope = draft.scope
        requestID = draft.requestID
        isFromPhoto = draft.needsPhoto
        content = .init(kind: draft.kind, prompt: draft.prompt, lettering: draft.lettering, photos: draft.photos,
                        aspectRatio: draft.aspectRatio, seconds: draft.seconds)
        self.store = store
        self.credits = credits
        self.retryDelay = retryDelay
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
    
    /// Without those that something being made will take, as the server counts. Nil if they aren't loaded, or there is nothing to count.
    var creditsLeft: Int? {
        credits.remaining.map { max($0 - creditsTiedUp, 0) }
    }
    
    var balance: Balance {
        // The server just said that there aren't enough, so nothing here may say otherwise.
        guard let price, let creditsLeft, problem != .outOfCredits else { return .unknown }
        let left = creditsLeft - price.credits
        guard left >= 0 else { return .short(by: -left) }
        return Double(price.credits) >= Double(creditsLeft) * Self.largeShare ? .largeShare(left: left) : .plenty
    }
    
    // MARK: - What is missing
    
    var canMake: Bool {
        guard let kind, price != nil, !isStarting, !isDone, lostOrder == nil, !isCancelFailed, !credits.isUsedUp else { return false }
        if case .short = balance {
            return false
        }
        guard kind.boxes.allSatisfy({ !text(of: $0.id).isEmpty && $0.left(in: text(of: $0.id)) >= 0 }) else { return false }
        return usedPhotos.isEmpty ? !isFromPhoto : content.isAgreed
    }
    
    /// The card. Nil while there is nothing to say.
    var notice: Notice? {
        if isCancelFailed {
            return .notCancelled
        }
        return lostOrder != nil && !isStarting ? .noAnswer : problem.map(Notice.problem)
    }
    
    /// It isn't known yet whether it is being made, so nothing can be changed and the sheet can't just be swiped away.
    var isUnsettled: Bool {
        isStarting || lostOrder != nil && !isCancelFailed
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
        let unanswered = unansweredOrder.flatMap { $0.content == content && $0.order.agreedCredits == price.credits ? $0 : nil }
        unansweredOrder = nil
        if let unanswered {
            preparing = Task { unanswered.order }
            return await start { await self.order(kind.id, origin: unanswered.origin, known: unanswered.known) }
        }
        let origin = WitlyCreationStore.Origin(photos: usedPhotos, scope: scope, aspectRatio: aspectRatio, seconds: seconds, requestID: requestID)
        preparing = Task { [store, prompt = text(of: .prompt), lettering = kind.boxes.contains { $0.id == .lettering } ? text(of: .lettering) : nil] in
            try await store.prepare(kind: kind.id, prompt: prompt, lettering: lettering, agreedCredits: price.credits, orderID: UUID(), origin: origin)
        }
        return await start { await self.order(kind.id, origin: origin) }
    }
    
    /// Looks once more for an order without an answer, and sends it again if it isn't there. Its creation, if there is one.
    func findLostOrder() async -> WitlyCreation? {
        guard lostOrder != nil, !isStarting else { return nil }
        return await start { await self.settleLostOrder() }
    }
    
    /// The user gave up. Nothing more is uploaded or ordered, and what was ordered is stopped, which takes a moment. False if the
    /// sheet has to stay, to say that it couldn't be.
    func cancel() async -> Bool {
        guard !isCancelFailed, !isDone else { return true }
        isCancelled = true
        preparing?.cancel()
        guard isOrdered || lostOrder != nil else { return true }
        isCancelling = true
        defer { isCancelling = false }
        if let starting {
            _ = await starting.value
        } else {
            _ = await findLostOrder()
        }
        return !isCancelFailed
    }
    
    // MARK: - Private
    
    /// The shape to ask for, which is the one on the screen. Nil is like the photo.
    private var aspectRatio: String? {
        guard let kind, usedPhotos.isEmpty || !kind.hasShapeOfPhoto else { return nil }
        let offered = { (ratio: String) -> String? in
            WitlyMakeShape(closestTo: ratio).map(\.rawValue).flatMap { kind.shapes.contains($0) ? $0 : nil }
        }
        if let chosen = content.aspectRatio.flatMap(offered) {
            return chosen
        }
        return usedPhotos.isEmpty ? offered(kind.defaultShape) ?? kind.defaultShape : nil
    }
    
    private var creditsTiedUp: Int {
        store.creations.filter(\.isInProgress).reduce(0) { sum, creation in
            sum + (store.makeKinds?.first { $0.id == creation.kind }?.price(seconds: creation.seconds) ?? 0)
        }
    }
    
    private func start(_ work: @escaping () async -> WitlyCreation?) async -> WitlyCreation? {
        isStarting = true
        let task = Task { await work() }
        starting = task
        let creation = await task.value
        starting = nil
        isStarting = false
        return creation
    }
    
    /// - Parameter known: what there was before it was ordered for the first time. Nil if this is the first time.
    private func order(_ kind: WitlyCreationKind, origin: WitlyCreationStore.Origin, known: Set<WitlyCreation.ID>? = nil) async -> WitlyCreation? {
        do {
            guard let order = try await preparing?.value, !isCancelled else { return nil }
            isOrdered = true
            defer { isOrdered = false }
            let known = known ?? Set(store.creations.map(\.id))
            do {
                return try await finish(store.place(order, origin: origin) { self.isCancelled })
            } catch where WitlyCreationStore.isAnswerLost(error) {
                lostOrder = .init(order: order, origin: origin, known: known, content: content)
                return await settleLostOrder()
            }
        } catch {
            guard !isCancelled else { return nil }
            await fail(store.problem(of: error, photos: origin.photos), making: kind)
            return nil
        }
    }
    
    /// Finds out what came of an order without an answer. If it isn't in the list the same order is sent once more, unless the user
    /// gave up. A server that doesn't know `order_id` would make a second one, so the list comes first.
    private func settleLostOrder() async -> WitlyCreation? {
        guard let lost = lostOrder else { return nil }
        for canRepeat in [true, false] {
            switch await search(for: lost) {
            case .found(let creation):
                lostOrder = nil
                return await finish(creation)
            case .unknown:
                isCancelFailed = isCancelled
                return nil
            case .missing:
                guard canRepeat, !isCancelled else {
                    lostOrder = nil
                    unansweredOrder = lost
                    problem = isCancelled ? nil : .failed
                    return nil
                }
            }
            do {
                let creation = try await store.place(lost.order, origin: lost.origin) { self.isCancelled }
                lostOrder = nil
                return await finish(creation)
            } catch where WitlyCreationStore.isAnswerLost(error) {
                continue
            } catch {
                lostOrder = nil
                guard !isCancelled else { return nil }
                await fail(store.problem(of: error, photos: lost.origin.photos), making: lost.order.kind)
                return nil
            }
        }
        return nil
    }
    
    /// It may still be on its way, so it is missing only when two looks didn't find it.
    private func search(for lost: LostOrder) async -> Search {
        var isMissing = false
        for attempt in 0..<3 {
            try? await Task.sleep(for: retryDelay * attempt)
            do {
                if let found = try await store.find(lost.order, origin: lost.origin, besides: lost.known) {
                    return .found(found)
                }
            } catch {
                continue
            }
            if isMissing {
                return .missing
            }
            isMissing = true
        }
        return .unknown
    }
    
    /// It is being made. If the user gave up meanwhile it is stopped, and then it costs nothing.
    private func finish(_ creation: WitlyCreation) async -> WitlyCreation? {
        guard isCancelled else {
            isDone = true
            return creation
        }
        for attempt in 0..<3 {
            try? await Task.sleep(for: retryDelay * attempt)
            if await store.delete(id: creation.id) {
                return nil
            }
        }
        isCancelFailed = true
        return nil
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
    
    private func fail(_ problem: WitlyCreationProblem, making kind: WitlyCreationKind) async {
        switch problem {
        case .priceFirst(let price):
            newPrices[kind] = price
            if let seconds = price.seconds {
                content.seconds = seconds
            }
            isPriceNew = true
        case .outOfCredits:
            await credits.refresh()
            await store.refresh()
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

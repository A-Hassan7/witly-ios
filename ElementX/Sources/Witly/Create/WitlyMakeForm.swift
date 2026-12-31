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
        /// It was done before it could be stopped. The server says what it cost, if anything.
        case alreadyMade(isCharged: Bool)
    }
    
    /// An order without an answer.
    private struct LostOrder {
        let order: WitlyCreationOrder
        let origin: WitlyCreationStore.Origin
        /// What there was before it.
        let known: Set<WitlyCreation.ID>
    }
    
    private enum Search {
        case found(WitlyCreation), missing, unknown
    }
    
    /// One that costs this part of the credits left, or more, is a large share. No server sends a limit of its own yet.
    static let largeShare = 0.25
    /// How long the sheet stays after Cancel for what was ordered to be stopped. A connection that hangs would take minutes.
    static let cancelLimit = Duration.seconds(10)
    /// How long Make stays off at the day's limit. The server counts the last 24 hours, so there can be room again at any moment, and
    /// one that is refused again costs nothing.
    static let limitPause = Duration.seconds(300)
    
    let scope: WitlyAskScope
    let requestID: String?
    /// It was opened from a photo, so it needs one.
    let isFromPhoto: Bool
    /// It was opened from this idea of Witly.
    let idea: WitlyIdea?
    
    /// Everything that the user can change.
    var content: Content {
        didSet {
            guard content != oldValue else { return }
            isPriceNew = false
            refusal = nil
            if shortage?.creditsLeft == nil {
                // Without a balance nothing would tell that there are more.
                shortage = nil
            }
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
    /// What came of Cancel, when that has to be said. From then on the sheet can only be closed.
    private var cancelNotice: Notice?
    /// The idea it was opened from isn't there any more, so there is nothing to make. Nothing the user wrote is lost, as only an
    /// unchanged idea is ordered by its ID, and nothing can be changed while it is.
    private(set) var isIdeaGone = false
    /// Why it wasn't made. A new price isn't one: see `changedPriceLine`.
    var problem: WitlyCreationProblem? {
        isShortOfCredits ? .outOfCredits : limit ?? refusal
    }
    
    /// Prices that the server gave in place of those in its list.
    private var newPrices: [WitlyCreationKind: WitlyCreationPrice] = [:]
    /// The price changed when the user tapped Make, and nothing was tapped or typed since.
    private var isPriceNew = false
    /// What was offered when the user tapped Make, so that the sheet stays when making is switched off just then.
    private var lastKinds: [WitlyMakeKind] = []
    private var refusal: WitlyCreationProblem?
    /// The kinds of which the server makes no more today. Other words or photos don't help, so these stay for `limitPause`.
    private var limits: [WitlyCreationKind: WitlyCreationProblem] = [:]
    /// The photos of which the server took no more today.
    private var photosOverLimit: [WitlyCreationPhoto] = []
    /// What the server said there aren't enough credits for, though the balance looked fine.
    private var shortage: (price: WitlyCreationPrice, creditsLeft: Int?)?
    private var lostOrder: LostOrder?
    /// How long the server makes the idea, once it said so.
    private var ideaSeconds: Int?
    /// It is being made, or can't be any more, and the sheet closes.
    private var isDone = false
    @ObservationIgnored private var isCancelled = false
    /// From here on it can only be deleted.
    @ObservationIgnored private var isOrdered = false
    @ObservationIgnored private var preparing: Task<WitlyCreationOrder, Error>?
    @ObservationIgnored private var starting: Task<WitlyCreation?, Never>?
    
    @ObservationIgnored private let store: WitlyCreationStore
    @ObservationIgnored private let credits: WitlyCredits
    @ObservationIgnored private let retryDelay: Duration
    @ObservationIgnored private let cancelLimit: Duration
    @ObservationIgnored private let priceReadingTime: Duration
    /// Until then a tap on Make may be the second of a double tap, by somebody who hasn't read the price yet.
    @ObservationIgnored private var priceIsReadAt: ContinuousClock.Instant?
    @ObservationIgnored private let limitPause: Duration
    
    /// - Parameter retryDelay: before something is asked again. The second time it is twice as long.
    init(draft: WitlyCreationDraft, store: WitlyCreationStore, credits: WitlyCredits, retryDelay: Duration = .seconds(1),
         cancelLimit: Duration = WitlyMakeForm.cancelLimit, priceReadingTime: Duration = .seconds(1),
         limitPause: Duration = WitlyMakeForm.limitPause) {
        scope = draft.scope
        requestID = draft.requestID
        isFromPhoto = draft.needsPhoto
        idea = draft.idea
        content = .init(kind: draft.kind, prompt: draft.prompt, lettering: draft.lettering, photos: draft.photos,
                        aspectRatio: draft.aspectRatio, seconds: draft.seconds)
        self.store = store
        self.credits = credits
        self.retryDelay = retryDelay
        self.cancelLimit = cancelLimit
        self.priceReadingTime = priceReadingTime
        self.limitPause = limitPause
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
        guard let price, let creditsLeft, !isShortOfCredits else { return .unknown }
        let left = creditsLeft - price.credits
        guard left >= 0 else { return .short(by: -left) }
        return Double(price.credits) >= Double(creditsLeft) * Self.largeShare ? .largeShare(left: left) : .plenty
    }
    
    // MARK: - What is missing
    
    var canMake: Bool {
        guard let kind, price != nil, !isStarting, !isDone, lostOrder == nil, cancelNotice == nil, !credits.isUsedUp else { return false }
        if case .short = balance {
            return false
        }
        guard !isShortOfCredits, limit == nil,
              kind.boxes.allSatisfy({ !text(of: $0.id).isEmpty && $0.left(in: text(of: $0.id)) >= 0 }) else { return false }
        return usedPhotos.isEmpty ? !isFromPhoto : content.isAgreed
    }
    
    /// The card. Nil while there is nothing to say.
    var notice: Notice? {
        if let cancelNotice {
            return cancelNotice
        }
        return lostOrder != nil && !isStarting ? .noAnswer : problem.map(Notice.problem)
    }
    
    /// It isn't known yet whether it is being made, so the sheet can't just be swiped away.
    var isUnsettled: Bool {
        cancelNotice == nil && (isStarting || lostOrder != nil)
    }
    
    /// Nothing can be changed: an order is open, or the sheet can only be closed.
    var isLocked: Bool {
        isUnsettled || cancelNotice != nil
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
            refusal = WitlyCreationProblem(error)
        }
    }
    
    // MARK: - Making
    
    /// Starts making it for the price on the screen. Nil if that didn't work, with everything still filled in.
    func make() async -> WitlyCreation? {
        guard canMake, let kind, let price else { return nil }
        if let priceIsReadAt, priceIsReadAt > .now { return nil }
        lastKinds = offeredKinds
        isPriceNew = false
        refusal = nil
        shortage = nil
        let origin = WitlyCreationStore.Origin(photos: usedPhotos, scope: scope, aspectRatio: aspectRatio, seconds: seconds, requestID: requestID)
        let ideaID = unchangedIdeaID
        preparing = Task { [store, prompt = text(of: .prompt), lettering = kind.boxes.contains { $0.id == .lettering } ? text(of: .lettering) : nil] in
            try await store.prepare(kind: kind.id, prompt: prompt, lettering: lettering, agreedCredits: price.credits,
                                    orderID: ideaID == nil ? UUID() : nil, ideaID: ideaID, origin: origin)
        }
        return await start { await self.order(kind.id, isIdea: ideaID != nil, origin: origin) }.value
    }
    
    /// Whether a tap on Make may order. Not while the keyboard cuts the price: that tap only shows it, and the next one orders, but not
    /// if it is the second of a double tap.
    func canOrder(whilePriceIsCut isCut: Bool) -> Bool {
        if isCut {
            priceIsReadAt = .now + priceReadingTime
        }
        return !isCut
    }
    
    /// Looks once more for an order without an answer, and sends it again if it isn't there. Its creation, if there is one.
    func findLostOrder() async -> WitlyCreation? {
        guard lostOrder != nil, !isStarting else { return nil }
        return await start { await self.settleLostOrder() }.value
    }
    
    /// The user gave up. Nothing more is uploaded or ordered, and what was ordered is stopped, which takes a moment. False if the
    /// sheet has to stay, to say that it couldn't be. After `cancelLimit` it says so too, and stopping it goes on.
    func cancel() async -> Bool {
        guard cancelNotice == nil, !isDone else { return true }
        isCancelled = true
        preparing?.cancel()
        guard isOrdered || lostOrder != nil else { return true }
        isCancelling = true
        defer { isCancelling = false }
        let isOver = await ends(starting ?? start { await self.settleLostOrder() }, within: cancelLimit)
        if !isOver, cancelNotice == nil {
            cancelNotice = .notCancelled
            isStarting = false
        }
        return cancelNotice == nil
    }
    
    // MARK: - Private
    
    /// The shape to ask for, which is the one on the screen. Nil is like the photo.
    private var aspectRatio: String? {
        guard let kind, usedPhotos.isEmpty || !kind.hasShapeOfPhoto else { return nil }
        if let chosen = content.aspectRatio.flatMap({ offered($0, for: kind) }) {
            return chosen
        }
        return usedPhotos.isEmpty ? defaultAspectRatio(of: kind) : nil
    }
    
    private func offered(_ ratio: String, for kind: WitlyMakeKind) -> String? {
        WitlyMakeShape(closestTo: ratio).map(\.rawValue).flatMap { kind.shapes.contains($0) ? $0 : nil }
    }
    
    private func defaultAspectRatio(of kind: WitlyMakeKind) -> String {
        offered(kind.defaultShape, for: kind) ?? kind.defaultShape
    }
    
    /// Nil once anything on the screen isn't as the idea has it: the server makes an idea with its own words, in the usual shape
    /// and length. Changed back it counts as the idea again.
    private var unchangedIdeaID: WitlyIdea.ID? {
        guard let idea, let kind, kind.id == idea.format.kind, usedPhotos.isEmpty,
              text(of: .prompt) == Self.trimmed(idea.prompt), kind.id != .meme || text(of: .lettering) == Self.trimmed(idea.lettering),
              aspectRatio == defaultAspectRatio(of: kind), seconds == (ideaSeconds ?? kind.seconds?.default) else { return nil }
        return idea.id
    }
    
    /// Until the price or the balance is another one.
    private var isShortOfCredits: Bool {
        shortage.map { $0.price == price && $0.creditsLeft == creditsLeft } ?? false
    }
    
    /// Only for the kind that the server refused. It doesn't say which others count towards the same limit, so they can be tried.
    private var limit: WitlyCreationProblem? {
        if let kind, let limit = limits[kind.id] {
            return limit
        }
        return !usedPhotos.isEmpty && usedPhotos == photosOverLimit ? .dailyLimit : nil
    }
    
    private var creditsTiedUp: Int {
        store.creations.filter(\.isInProgress).reduce(0) { sum, creation in
            sum + (store.makeKinds?.first { $0.id == creation.kind }?.price(seconds: creation.seconds) ?? 0)
        }
    }
    
    private func start(_ work: @escaping () async -> WitlyCreation?) -> Task<WitlyCreation?, Never> {
        isStarting = true
        let task = Task {
            let creation = await work()
            starting = nil
            isStarting = false
            return creation
        }
        starting = task
        return task
    }
    
    private func ends(_ work: Task<WitlyCreation?, Never>, within limit: Duration) async -> Bool {
        let (ends, end) = AsyncStream.makeStream(of: Bool.self)
        Task {
            _ = await work.value
            end.yield(true)
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            end.yield(false)
        }
        defer { timer.cancel() }
        for await isOver in ends {
            return isOver
        }
        return false
    }
    
    private func order(_ kind: WitlyCreationKind, isIdea: Bool, origin: WitlyCreationStore.Origin) async -> WitlyCreation? {
        var isUploaded = false
        do {
            guard let order = try await preparing?.value, !isCancelled else { return nil }
            isUploaded = true
            isOrdered = true
            defer { isOrdered = false }
            let known = Set(store.creations.map(\.id))
            do {
                return try await finish(store.place(order, origin: origin) { self.isCancelled })
            } catch where WitlyCreationStore.isAnswerLost(error) {
                lostOrder = .init(order: order, origin: origin, known: known)
                return await settleLostOrder()
            }
        } catch {
            guard !isCancelled else { return nil }
            let problem = store.problem(of: error, photos: origin.photos)
            if problem == .dailyLimit, !isUploaded {
                // Without these photos it can still be made.
                photosOverLimit = origin.photos
                afterLimitPause { $0.photosOverLimit = [] }
            } else {
                await fail(problem, making: kind, isIdea: isIdea)
            }
            return nil
        }
    }
    
    /// Finds out what came of an order without an answer. If it isn't in the list the same order is sent once more, unless the user
    /// gave up. A server that doesn't know `order_id` would make a second one, so the list comes first. Without an answer the order
    /// stays open, also when the list doesn't have it: it may still arrive.
    private func settleLostOrder() async -> WitlyCreation? {
        guard let lost = lostOrder else { return nil }
        for canRepeat in [true, false] {
            switch await search(for: lost) {
            case .found(let creation):
                lostOrder = nil
                return await finish(creation)
            case .unknown:
                cancelNotice = isCancelled ? .notCancelled : nil
                return nil
            case .missing where isCancelled:
                lostOrder = nil
                return nil
            case .missing:
                guard canRepeat else { return nil }
            }
            do {
                let creation = try await store.place(lost.order, origin: lost.origin) { self.isCancelled }
                lostOrder = nil
                return await finish(creation)
            } catch where WitlyCreationStore.isAnswerLost(error) {
                continue
            } catch {
                lostOrder = nil
                // Made, and deleted by the user since: there is nothing to say.
                guard !isCancelled, (error as? AGChatAPIError)?.code != "creation_deleted" else { return nil }
                await fail(store.problem(of: error, photos: lost.origin.photos), making: lost.order.kind, isIdea: lost.order.ideaID != nil)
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
    
    /// It is being made. If the user gave up meanwhile it is stopped, and then it costs nothing. One that is done stays, as the
    /// user paid for it.
    private func finish(_ creation: WitlyCreation) async -> WitlyCreation? {
        guard isCancelled else {
            isDone = true
            return creation
        }
        for attempt in 0..<3 {
            try? await Task.sleep(for: retryDelay * attempt)
            do {
                if let made = try await store.stop(creation) {
                    cancelNotice = .alreadyMade(isCharged: made.credits ?? 0 > 0)
                }
                return nil
            } catch {
                WitlyLog.warning("create: couldn't stop it: \(type(of: error))")
            }
        }
        cancelNotice = .notCancelled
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
        case .prompt: Self.trimmed(content.prompt)
        case .lettering: Self.trimmed(content.lettering)
        }
    }
    
    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private func fail(_ problem: WitlyCreationProblem, making kind: WitlyCreationKind, isIdea: Bool) async {
        switch problem {
        case .priceFirst(let price):
            newPrices[kind] = price
            if let seconds = price.seconds {
                content.seconds = seconds
                if isIdea {
                    ideaSeconds = seconds
                }
            }
            isPriceNew = true
            priceIsReadAt = .now + priceReadingTime
        case .outOfCredits:
            await credits.refresh()
            await store.refresh()
            // Then the price says it.
            if case .short = balance { } else if let price {
                shortage = (price, creditsLeft)
            }
        case .ideaGone:
            isDone = true
            isIdeaGone = true
        case .dailyLimit, .totalLimit:
            limits[kind] = problem
            afterLimitPause { $0.limits[kind] = nil }
        default:
            refusal = problem
        }
    }
    
    private func afterLimitPause(_ forget: @escaping (WitlyMakeForm) -> Void) {
        Task { [weak self, limitPause] in
            // It goes on while the app is in the background.
            try? await Task.sleep(for: limitPause)
            guard let self else { return }
            forget(self)
        }
    }
}

extension WitlyCreationPhoto: Equatable {
    nonisolated static func == (lhs: WitlyCreationPhoto, rhs: WitlyCreationPhoto) -> Bool {
        lhs === rhs
    }
}

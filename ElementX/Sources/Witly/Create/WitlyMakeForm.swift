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
        
        /// Worth a second look.
        var isDear: Bool {
            switch self {
            case .largeShare, .short: true
            case .unknown, .plenty: false
            }
        }
    }
    
    /// What the user has to fill in yet. A tap on Make goes there.
    enum Gap: Equatable {
        case prompt, lettering, consent
    }
    
    /// What the line above the price says, or the card after Cancel.
    enum Notice: Equatable {
        case problem(WitlyCreationProblem)
        /// The sheet couldn't load, or nothing was sent for want of a connection.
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
    /// How long a chosen photo may take, such as from iCloud. Then it counts as one that can't be read, as Make waits for it.
    static let readingLimit = Duration.seconds(60)
    /// A kind can take fewer photos. With 1 the sheet is for a single photo.
    static let maxPhotos = WitlyCreationDraft.maxPhotos
    
    let scope: WitlyAskScope
    let requestID: String?
    /// The idea of Witly that is filled in: the one that the sheet was opened from, or one that was chosen in it.
    private(set) var idea: WitlyIdea?
    /// Ideas chosen in the sheet that aren't there any more.
    private(set) var goneIdeas: Set<WitlyIdea.ID> = []
    
    /// Everything that the user can change.
    var content: Content {
        didSet {
            guard content != oldValue else { return }
            isPriceNew = false
            isGoneIdeaNew = false
            hasNoSignal = false
            refusal = nil
            if shortage?.creditsLeft == nil {
                // Without a balance nothing would tell that there are more.
                shortage = nil
            }
            if content.photos != oldValue.photos {
                switch missingPhotos {
                case .one, .several, .finished:
                    // Until one is added.
                    if content.photos.contains(where: { !oldValue.photos.contains($0) }) {
                        missingPhotos = nil
                    }
                case .replaced:
                    // The line is about the finished picture, which was there alone.
                    missingPhotos = nil
                case nil:
                    break
                }
            }
            if content.isAgreed, usedPhotos(of: content) != usedPhotos(of: oldValue) {
                content.isAgreed = false
            }
            if content.aspectRatio != nil, content.photos.isEmpty != oldValue.photos.isEmpty {
                // The usual one without a photo, and that of the photo with one.
                content.aspectRatio = nil
            }
            if hasTried, gap == nil {
                hasTried = false
            }
        }
    }
    
    /// Make was tapped before everything was filled in, so the sheet says what is missing.
    private(set) var hasTried = false
    private(set) var isStarting = false
    /// Chosen photos that aren't in `content` yet, as they are still being read.
    private(set) var readingCount = 0
    /// The user gave up, and what was ordered is being stopped.
    private(set) var isCancelling = false
    /// What came of Cancel, when that has to be said. From then on the sheet can only be closed.
    private var cancelNotice: Notice?
    /// What was ordered by the time the user gave up.
    private var cancelledID: WitlyCreation.ID?
    /// The idea it was opened from isn't there any more, so there is nothing to make. Nothing the user wrote is lost, as only an
    /// unchanged idea is ordered by its ID, and nothing can be changed while it is.
    private(set) var isIdeaGone = false
    /// Why it wasn't made. A new price isn't one: see `changedPriceLine`.
    var problem: WitlyCreationProblem? {
        isShortOfCredits || isUsedUpWithoutNumber ? .outOfCredits : limit ?? refusal
    }
    
    /// Prices that the server gave in place of those in its list.
    private var newPrices: [WitlyCreationKind: WitlyCreationPrice] = [:]
    /// The price changed when the user tapped Make, and nothing was tapped or typed since.
    private var isPriceNew = false
    /// The idea chosen in the sheet was gone when the user tapped Make, and nothing was tapped or typed since.
    private var isGoneIdeaNew = false
    /// Nothing was sent for want of a connection.
    private var hasNoSignal = false
    /// It was opened from a photo, and that is still wanted.
    private(set) var needsPhoto: Bool
    /// Photos of the creation that is changed couldn't be loaded, and none was added since.
    private var missingPhotos: WitlyCreationDraft.MissingPhotos?
    /// Something stood in the note when it was opened. Without that there are no words it could start from.
    private let hadWords: Bool
    /// The description that an idea filled in. While it is unchanged nobody has typed there.
    @ObservationIgnored private var ideaPrompt: String?
    /// The idea that the sheet was opened from.
    private let openedIdeaID: WitlyIdea.ID?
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
    private(set) var isDone = false
    /// Said once the others are read too, as each of those changes the form.
    @ObservationIgnored private var readingProblem: WitlyCreationProblem?
    @ObservationIgnored private var isCancelled = false
    /// From here on it can only be deleted.
    @ObservationIgnored private var isOrdered = false
    @ObservationIgnored private var preparing: Task<WitlyCreationOrder, Error>?
    @ObservationIgnored private var starting: Task<WitlyCreation?, Never>?
    
    /// What it was opened with.
    @ObservationIgnored private let firstContent: Content
    @ObservationIgnored private let store: WitlyCreationStore
    @ObservationIgnored private let credits: WitlyCredits
    @ObservationIgnored private let retryDelay: Duration
    @ObservationIgnored private let cancelLimit: Duration
    @ObservationIgnored private let priceReadingTime: Duration
    /// Until then a tap on Make may be the second of a double tap, by somebody who hasn't read the price yet.
    @ObservationIgnored private var priceIsReadAt: ContinuousClock.Instant?
    /// The idea of `fillIn(_:)`, until the sheet is there.
    @ObservationIgnored private var filledInIdea: WitlyIdea?
    @ObservationIgnored private let limitPause: Duration
    @ObservationIgnored private let readingLimit: Duration
    
    /// - Parameter retryDelay: before something is asked again. The second time it is twice as long.
    init(draft: WitlyCreationDraft, store: WitlyCreationStore, credits: WitlyCredits, retryDelay: Duration = .seconds(1),
         cancelLimit: Duration = WitlyMakeForm.cancelLimit, priceReadingTime: Duration = .seconds(1),
         limitPause: Duration = WitlyMakeForm.limitPause, readingLimit: Duration = WitlyMakeForm.readingLimit) {
        scope = draft.scope
        requestID = draft.requestID
        needsPhoto = draft.needsPhoto
        missingPhotos = draft.missingPhotos
        hadWords = !draft.trimmedPrompt.isEmpty
        idea = draft.idea
        openedIdeaID = draft.idea?.id
        ideaPrompt = draft.idea == nil ? nil : draft.prompt
        let content = Content(kind: draft.kind, prompt: draft.prompt, lettering: draft.lettering, photos: draft.photos,
                              aspectRatio: draft.aspectRatio, seconds: draft.seconds)
        self.content = content
        firstContent = content
        self.store = store
        self.credits = credits
        self.retryDelay = retryDelay
        self.cancelLimit = cancelLimit
        self.priceReadingTime = priceReadingTime
        self.limitPause = limitPause
        self.readingLimit = readingLimit
    }
    
    // MARK: - What can be made
    
    /// With a photo only those that take one. An older server makes no meme from a photo.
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
        max(photoLimit(of: kind) - content.photos.count - readingCount, 0)
    }
    
    /// Make waits for it, or it would be made and charged without the photo that was just chosen.
    var isReadingPhoto: Bool {
        readingCount > 0
    }
    
    /// A single photo gives its place to the next one.
    var canAddPhoto: Bool {
        remainingPhotos > 0 || (usedPhotos.count == 1 && photoLimit(of: kind) == 1 && !isReadingPhoto)
    }
    
    /// A meme can be the photo as it is, with only the words written on it. So with a photo it needs no scene.
    var canKeepPhoto: Bool {
        guard let kind, kind.id == .meme, kind.takesPhotos else { return false }
        return !usedPhotos.isEmpty || isReadingPhoto
    }
    
    /// There is a photo, or one is on its way, or it was opened for one. Then Witly fills in no idea by itself.
    var startsFromPhoto: Bool {
        needsPhoto || isReadingPhoto || !content.photos.isEmpty
    }
    
    /// The shapes to choose from. None if it has the shape of its photo.
    var shapes: [WitlyMakeShape] {
        guard let kind, !(kind.hasShapeOfPhoto && !usedPhotos.isEmpty), !keepsPhoto else { return [] }
        return WitlyMakeShape.allCases.filter { kind.shapes.contains($0.rawValue) }
    }
    
    /// Nil if it will be like the photo.
    var shape: WitlyMakeShape? {
        aspectRatio.flatMap(WitlyMakeShape.init(closestTo:))
    }
    
    /// The lengths to choose from: those of the design that the server allows, and the one it has now.
    var lengths: [Int] {
        guard let range = kind?.seconds, let seconds else { return [] }
        return Set([5, 10, 15].filter { (range.min...max(range.min, range.max)).contains($0) } + [seconds]).sorted()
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
        canTry && gap == nil
    }
    
    /// Nothing is in the way but what isn't filled in. Then a tap on Make says what that is.
    var canTry: Bool {
        guard kind != nil, price != nil, !isStarting, !isReadingPhoto, !isDone, lostOrder == nil, cancelNotice == nil, !credits.isUsedUp, !isBusy else { return false }
        if case .short = balance {
            return false
        }
        // The photo it was opened from is on its way, or couldn't be read.
        return !isShortOfCredits && limit == nil && !(needsPhoto && usedPhotos.isEmpty)
    }
    
    /// What comes first of what is missing or too long. Nil if everything is as it has to be.
    var gap: Gap? {
        missing?.gap
    }
    
    /// As many are being made as the server makes at the same time. Make comes back by itself once one is done.
    var isBusy: Bool {
        store.isBusy
    }
    
    /// The card. Nil while there is nothing to say.
    var notice: Notice? {
        if let cancelNotice {
            return cancelNotice
        }
        guard !isStarting, !isDone else { return nil }
        if lostOrder != nil {
            return .noAnswer
        }
        return isBusy ? .problem(.busy) : hasNoSignal ? .noSignal : problem.map(Notice.problem)
    }
    
    /// What Cancel couldn't stop, if it is known which one that is. The page Make then says what `notice` does, and the sheet has no card.
    var notStoppedID: WitlyCreation.ID? {
        cancelNotice == nil ? nil : cancelledID
    }
    
    /// Make was tapped too early. Says what is missing from then on.
    /// - Returns: where to go. Nil if nothing is missing.
    func explainGap() -> Gap? {
        guard canTry, let gap else { return nil }
        hasTried = true
        return gap
    }
    
    /// It isn't known yet whether it is being made, so the sheet can't just be swiped away.
    var isUnsettled: Bool {
        cancelNotice == nil && (isStarting || lostOrder != nil)
    }
    
    /// Nothing can be changed: an order is open, or the sheet closes or can only be closed.
    var isLocked: Bool {
        isUnsettled || cancelNotice != nil || isDone
    }
    
    /// The quiet line below the note: what is missing, but only once Make was tapped, or what is too long.
    var quietLine: String? {
        guard !isStarting, let missing, hasTried || missing.isTooLong else { return nil }
        return missing.line
    }
    
    /// Right under the note, where the photo would be. It doesn't keep anybody from making it without.
    var missingPhotosLine: String? {
        guard kind?.takesPhotos == true else { return nil }
        return switch missingPhotos {
        case .one: UntranslatedL10n.screenWitlyCreateSheetPhotoMissing
        case .several: UntranslatedL10n.screenWitlyCreateSheetPhotosMissing
        case .replaced(wereSeveral: false): UntranslatedL10n.screenWitlyCreateSheetPhotoReplaced
        case .replaced(wereSeveral: true): UntranslatedL10n.screenWitlyCreateSheetPhotosReplaced
        case .finished(isMeme: false):
            hadWords ? UntranslatedL10n.screenWitlyCreateSheetPictureMissing : UntranslatedL10n.screenWitlyCreateSheetPictureMissingNoWords
        case .finished(isMeme: true):
            hadWords ? UntranslatedL10n.screenWitlyCreateSheetMemeMissing : UntranslatedL10n.screenWitlyCreateSheetMemeMissingNoWords
        case nil: nil
        }
    }
    
    /// What changed when the user tapped Make, for the line above the price. What is missing comes first.
    var changeLine: String? {
        guard !isStarting, quietLine == nil else { return nil }
        return isGoneIdeaNew ? UntranslatedL10n.screenWitlyCreateSheetIdeaGone : changedPriceLine
    }
    
    /// Not shown when the new price is more than what is left: "Short by" says enough then.
    var changedPriceLine: String? {
        guard isPriceNew, let price else { return nil }
        if case .short = balance {
            return nil
        }
        return UntranslatedL10n.screenWitlyCreateSheetPriceChanged(price.credits.formatted())
    }
    
    /// Such as "5 left", for the last 20 letters. Below 0 for those that are too many.
    func counter(for box: WitlyMakeKind.Box) -> String? {
        let left = box.left(in: text(of: box.id))
        return left > 20 ? nil : UntranslatedL10n.screenWitlyCreationsLeft(left.formatted())
    }
    
    // MARK: - Ideas
    
    /// Fills it in. The kind stays, as the user chose it, but for a meme that the idea has no words for.
    func choose(_ choice: WitlyMakeIdea) {
        guard !isLocked else { return }
        var new = content
        if kind?.id == .meme, choice.lettering == nil, let other = choice.kind, offeredKinds.contains(where: { $0.id == other }) {
            new.kind = other
        }
        new.prompt = choice.prompt
        if let lettering = choice.lettering {
            new.lettering = lettering
        }
        idea = choice.witlyIdea
        ideaPrompt = choice.prompt
        content = new
    }
    
    /// All that is filled in stays, and nothing is ordered. An idea that comes later was looked for with the kind from before, so it fills in nothing:
    /// VoiceOver and a keyboard change the kind without a finger that says so.
    func change(to kind: WitlyCreationKind, beside ideas: WitlyMakeSheetIdeas) {
        ideas.settle()
        content.kind = kind
    }
    
    /// "Use these words" beside the message that the sheet was opened from. They take the place of an idea, and go on a new line after what was
    /// typed, so that nothing is lost. They count as typed from then on.
    func use(words: String) {
        guard !isLocked else { return }
        let typed = text(of: .prompt)
        let isTyped = !typed.isEmpty && typed != ideaPrompt.map(Self.trimmed)
        content.prompt = isTyped ? "\(typed)\n\(words)" : words
    }
    
    /// Whether they are the last that stands there, until they are changed.
    func isUsing(words: String) -> Bool {
        let (typed, words) = (text(of: .prompt), Self.trimmed(words))
        return typed == words || typed.hasSuffix("\n\(words)")
    }
    
    /// For a kind that was tapped in the chat, before the sheet comes up. SwiftUI can make a form that is never shown, so what follows
    /// from it waits for `sheetCameUp()`.
    func fillIn(_ idea: WitlyIdea) {
        guard !startsFromPhoto else { return }
        choose(.witly(idea))
        filledInIdea = idea
    }
    
    /// The user chose the kind with its idea in it, so that counts as a tap on the idea. A second tap there can land on Make, which must not
    /// order yet.
    func sheetCameUp() {
        guard let idea = filledInIdea else { return }
        filledInIdea = nil
        priceIsReadAt = .now + priceReadingTime
        store.counts.tapped(idea)
    }
    
    /// For an idea that comes while the sheet is open and nobody has begun with anything there. Somebody can be about to tap Make for what was
    /// there before, so it orders nothing yet. It doesn't count as tapped, as nobody chose it.
    /// - Returns: false if there is something already, also a photo.
    func fillInLate(_ idea: WitlyIdea) -> Bool {
        guard !isLocked, !startsFromPhoto, text(of: .prompt).isEmpty, text(of: .lettering).isEmpty else { return false }
        choose(.witly(idea))
        priceIsReadAt = .now + priceReadingTime
        return true
    }
    
    /// Until something in it is changed.
    func isChosen(_ choice: WitlyMakeIdea) -> Bool {
        guard text(of: .prompt) == Self.trimmed(choice.prompt) else { return false }
        guard kind?.id == .meme else { return !choice.prompt.isEmpty }
        return choice.lettering.map { text(of: .lettering) == Self.trimmed($0) } ?? false
    }
    
    /// Nothing would be lost without the sheet: it is empty, or an idea is filled in as it was. Also what the kind that is chosen doesn't show counts.
    var isUntouched: Bool {
        guard !isLocked, !isReadingPhoto, content.photos.isEmpty,
              content.aspectRatio == firstContent.aspectRatio, content.seconds == firstContent.seconds else { return false }
        let (prompt, lettering) = (text(of: .prompt), text(of: .lettering))
        let ideas: [WitlyMakeIdea] = [.cat, .snail] + [idea].compactMap(\.self).map(WitlyMakeIdea.witly)
        return (prompt.isEmpty || ideas.contains { Self.trimmed($0.prompt) == prompt })
            && (lettering.isEmpty || ideas.contains { Self.trimmed($0.lettering ?? "") == lettering })
    }
    
    // MARK: - Photos
    
    /// Reads the chosen photos one after the other and puts them in. Until the last one is there, or has failed and that is said,
    /// nothing can be made. For a kind that takes a single photo the new one takes the place of the one that is there.
    /// - Parameter loads: nil is a photo that can't be read.
    /// - Returns: what was put in. Cancelled, it puts nothing more in and says nothing.
    @discardableResult
    func readPhotos(_ loads: [() async -> Data?]) -> Task<[WitlyCreationPhoto], Never> {
        readingCount += loads.count
        // It would stand in front of what comes of these, and "Try again" would then order without one that couldn't be read.
        hasNoSignal = false
        // Of the kind they were chosen for. With another one now, those that it doesn't use are kept.
        let limit = photoLimit(of: kind)
        return Task {
            var photos: [WitlyCreationPhoto] = []
            for load in loads {
                if let photo = await readPhoto(load, limit: limit) {
                    photos.append(photo)
                }
            }
            return photos
        }
    }
    
    func addPhoto(_ data: Data?) async {
        _ = await readPhotos([{ data }]).value
    }
    
    /// Without its photo what was opened from one is like any other.
    func removePhoto(_ photo: WitlyCreationPhoto) {
        content.photos.removeAll { $0 == photo }
        if content.photos.isEmpty {
            needsPhoto = false
        }
    }
    
    // MARK: - Making
    
    /// Starts making it for the price on the screen. Nil if that didn't work, with everything still filled in.
    func make() async -> WitlyCreation? {
        await startMaking()?.value
    }
    
    /// The form is locked when this returns, so a page that is drawn next has Make grey from its first picture on. Nil if nothing can be made.
    ///
    /// What is ordered is read only after that, in the task: iOS puts a waiting correction into a field as it gives up the keyboard, and what
    /// is on the sheet then has to be what is paid for.
    func startMaking() -> Task<WitlyCreation?, Never>? {
        guard canMake, let kind, let price else { return nil }
        if let priceIsReadAt, priceIsReadAt > .now { return nil }
        lastKinds = offeredKinds
        isPriceNew = false
        isGoneIdeaNew = false
        hasNoSignal = false
        refusal = nil
        shortage = nil
        return start { await self.prepareAndOrder(kind, price: price) }
    }
    
    private func prepareAndOrder(_ kind: WitlyMakeKind, price: WitlyCreationPrice) async -> WitlyCreation? {
        // A correction can make the words too long, and the line below the fields says so then.
        guard !isCancelled, gap == nil else { return nil }
        let origin = WitlyCreationStore.Origin(photos: usedPhotos, scope: scope, aspectRatio: aspectRatio, seconds: seconds, requestID: requestID)
        let ideaID = unchangedIdeaID
        preparing = Task { [store, prompt = text(of: .prompt), lettering = kind.boxes.contains { $0.id == .lettering } ? text(of: .lettering) : nil] in
            try await store.prepare(kind: kind.id, prompt: prompt, lettering: lettering, agreedCredits: price.credits,
                                    orderID: ideaID == nil ? UUID() : nil, ideaID: ideaID, origin: origin)
        }
        return await order(kind.id, isIdea: ideaID != nil, origin: origin)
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
        await startFindingLostOrder()?.value
    }
    
    /// Locks the form at once, as `startMaking` does.
    func startFindingLostOrder() -> Task<WitlyCreation?, Never>? {
        guard lostOrder != nil, !isStarting else { return nil }
        return start { await self.settleLostOrder() }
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
    
    private func readPhoto(_ load: @escaping () async -> Data?, limit: Int) async -> WitlyCreationPhoto? {
        defer {
            readingCount -= 1
            if readingCount == 0, let readingProblem {
                refusal = readingProblem
                self.readingProblem = nil
            }
        }
        do {
            guard let data = await data(from: load) else { throw WitlyCreationProblem.photoUnreadable }
            let photo = try await WitlyCreationPhoto.load(data)
            guard !Task.isCancelled else { return nil }
            if content.photos.count < limit {
                content.photos.append(photo)
            } else if limit == 1 {
                content.photos[0] = photo
            }
            return photo
        } catch {
            if !Task.isCancelled {
                readingProblem = WitlyCreationProblem(error)
            }
            return nil
        }
    }
    
    /// Nil after `readingLimit`, or when it is cancelled.
    private func data(from load: @escaping () async -> Data?) async -> Data? {
        let (answers, answer) = AsyncStream.makeStream(of: Data?.self)
        let loading = Task { await answer.yield(load()) }
        let timer = Task {
            try? await Task.sleep(for: readingLimit)
            answer.yield(nil)
        }
        defer {
            loading.cancel()
            timer.cancel()
        }
        for await data in answers {
            return data
        }
        return nil
    }
    
    /// Nothing but the words changes on the photo, so it isn't cut to another shape either.
    private var keepsPhoto: Bool {
        canKeepPhoto && text(of: .prompt).isEmpty
    }
    
    /// The shape to ask for, which is the one on the screen. Nil is like the photo.
    private var aspectRatio: String? {
        guard let kind, usedPhotos.isEmpty || !kind.hasShapeOfPhoto, !keepsPhoto else { return nil }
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
    
    /// The server said that there are none left, and not how many. Otherwise "Short by" says it.
    private var isUsedUpWithoutNumber: Bool {
        if case .short = balance {
            return false
        }
        return credits.isUsedUp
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
            } else if !isUploaded, WitlyCreationStore.hasNoConnection(error) {
                hasNoSignal = true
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
        cancelledID = creation.id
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
    
    private var missing: (gap: Gap, line: String, isTooLong: Bool)? {
        guard let kind else { return nil }
        let tooLong = kind.boxes.first { $0.left(in: text(of: $0.id)) < 0 }?.id
        let hasPrompt = !text(of: .prompt).isEmpty
        let hasLettering = !kind.boxes.contains { $0.id == .lettering } || !text(of: .lettering).isEmpty
        if tooLong == .prompt {
            return (.prompt, UntranslatedL10n.screenWitlyCreateSheetDescriptionTooLong, true)
        }
        // Also while something else is missing, as it shows at once.
        if tooLong == .lettering {
            return (.lettering, UntranslatedL10n.screenWitlyCreateSheetLetteringTooLong, true)
        }
        if !hasPrompt, !canKeepPhoto, kind.boxes.contains(where: { $0.id == .prompt }) {
            guard kind.boxes.count > 1 else {
                return (.prompt, UntranslatedL10n.screenWitlyCreateSheetDescriptionMissing(kind.name.lowercased()), false)
            }
            return (.prompt, hasLettering ? UntranslatedL10n.screenWitlyCreateSheetSceneMissing : UntranslatedL10n.screenWitlyCreateSheetSceneAndLetteringMissing, false)
        }
        if !hasLettering {
            return (.lettering, UntranslatedL10n.screenWitlyCreateSheetLetteringMissing, false)
        }
        guard !usedPhotos.isEmpty, !content.isAgreed else { return nil }
        return (.consent, usedPhotos.count > 1 ? UntranslatedL10n.screenWitlyCreateSheetAgreePhotosMissing : UntranslatedL10n.screenWitlyCreateSheetAgreePhotoMissing,
                false)
    }
    
    private func offeredKinds(for content: Content) -> [WitlyMakeKind] {
        let kinds = store.makeKinds.flatMap { $0.isEmpty ? nil : $0 } ?? lastKinds
        return needsPhoto || isReadingPhoto || !content.photos.isEmpty ? kinds.filter(\.takesPhotos) : kinds
    }
    
    private func kind(of content: Content) -> WitlyMakeKind? {
        let kinds = offeredKinds(for: content)
        return kinds.first { $0.id == content.kind } ?? kinds.first
    }
    
    private func usedPhotos(of content: Content) -> [WitlyCreationPhoto] {
        Array(content.photos.prefix(photoLimit(of: kind(of: content))))
    }
    
    private func photoLimit(of kind: WitlyMakeKind?) -> Int {
        min(kind?.maxPhotos ?? 0, Self.maxPhotos)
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
            guard let gone = idea?.id, gone != openedIdeaID else {
                isDone = true
                isIdeaGone = true
                return
            }
            // Chosen in the sheet, so the sheet stays. Its words go, as what they rest on can have been forgotten.
            goneIdeas.insert(gone)
            idea = nil
            content.prompt = ""
            content.lettering = ""
            isGoneIdeaNew = true
        case .busy:
            // Then the list says so, and also when one of them is done.
            await store.refresh()
            if !isBusy {
                refusal = problem
            }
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

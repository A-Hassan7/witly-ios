//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Observation
import SwiftUI

/// What the pill under the title of a page says: what is being made, what is ready and wasn't opened yet, and what wasn't made.
/// One for the session, so it says the same on every page, and its time goes on while the user goes from one to another.
///
/// Only what was asked for on this phone, until the user opens it, sends it or puts it away.
@Observable
final class WitlyMakingStatus {
    /// How long it says in words that something is ready. Then only its picture stays.
    static let wordsStay = Duration.seconds(3)
    /// The newest ones. The server makes no more at once.
    static let limit = 2
    
    enum Content: Equatable {
        /// Goes before the others, so that it isn't missed.
        case failed(WitlyCreation)
        /// The words, and what they open. In the order in which they were asked for, whatever is ready first.
        case words([WitlyCreation], title: String, opens: WitlyCreation)
        /// Ready for a while.
        case pictures([WitlyCreation])
        
        var creations: [WitlyCreation] {
            switch self {
            case .failed(let creation): [creation]
            case .words(let creations, _, _), .pictures(let creations): creations
            }
        }
    }
    
    enum Retry {
        case made
        /// The user has to look first, such as at another price. Everything is filled in.
        case needsSheet(WitlyMakeForm)
        /// The same again would end the same. Its page says why, and what can be changed.
        case needsPage
    }
    
    /// Said in words just now.
    private(set) var newID: WitlyCreation.ID?
    /// Ordered again just now.
    private(set) var retriedID: WitlyCreation.ID?
    /// What there was before that.
    @ObservationIgnored private var knownIDs: Set<WitlyCreation.ID> = []
    
    @ObservationIgnored private var openedIDs: [WitlyCreation.ID] = []
    @ObservationIgnored private var words: Task<Void, Never>?
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    @ObservationIgnored private let store: WitlyCreationStore
    @ObservationIgnored private let isOn: Bool
    @ObservationIgnored private let canStartNew: Bool
    @ObservationIgnored private let wordsStay: Duration
    @ObservationIgnored private let announce: (String) -> Void
    
    init(store: WitlyCreationStore, isOn: Bool = WitlyRedesign.showsCreations, canStartNew: Bool = WitlyRedesign.showsMakeSheet,
         wordsStay: Duration = WitlyMakingStatus.wordsStay,
         announce: @escaping (String) -> Void = { AccessibilityNotification.Announcement($0).post() }) {
        self.store = store
        self.isOn = isOn
        self.canStartNew = canStartNew
        self.wordsStay = wordsStay
        self.announce = announce
        guard isOn else { return }
        store.readyPublisher
            .sink { [weak self] in self?.gotReady($0) }
            .store(in: &cancellables)
        store.failedPublisher
            .sink { [weak self] in self?.failed($0) }
            .store(in: &cancellables)
    }
    
    deinit {
        words?.cancel()
    }
    
    /// Nil if there is nothing to say.
    var content: Content? {
        let shown = Array(waiting.suffix(Self.limit))
        guard let first = shown.first else { return nil }
        if let failed = shown.first(where: isFailed) {
            return .failed(failed)
        }
        let making = shown.filter { !isReady($0) }
        let new = shown.first { $0.id == newID }
        guard let subject = making.first ?? new else { return .pictures(shown) }
        let title = if shown.count > 1, making.count == 1 {
            UntranslatedL10n.screenWitlyCreationsCardSeveralBoth(shown.count - 1, 1)
        } else if making.count > 1 {
            UntranslatedL10n.screenWitlyCreationsCardSeveralMaking(making.count)
        } else {
            title(of: making.first ?? new ?? first)
        }
        return .words(shown, title: title, opens: subject)
    }
    
    /// Whether anything is being made, also something that was put away. The mascot in the message field thinks meanwhile.
    var isMaking: Bool {
        isOn && (retriedID != nil || store.creations.contains { $0.isInProgress && store.memory.isOwn($0.id) })
    }
    
    /// "Making your picture", "Picture ready" or "Nothing was made".
    func title(of creation: WitlyCreation) -> String {
        let name = store.name(of: creation.kind)
        return if isFailed(creation) {
            UntranslatedL10n.screenWitlyCreateSheetFailedTitle
        } else if isReady(creation) {
            UntranslatedL10n.screenWitlyCreationsCardReady(name)
        } else {
            UntranslatedL10n.screenWitlyMakingTitle(name.lowercased())
        }
    }
    
    func isReady(_ creation: WitlyCreation) -> Bool {
        creation.status == .done
    }
    
    /// Only hides it: what is being made goes on, and is in "Your creations". One that wasn't made goes alone, as the others were behind it.
    func putAway() {
        guard let content else { return }
        if case .failed(let creation) = content {
            store.putAway([creation])
        } else {
            store.putAway(waiting.filter { !isFailed($0) })
        }
    }
    
    /// Its page is on the screen, from wherever it was opened. One that is over doesn't have to be told any more.
    func pageOpened(_ id: WitlyCreation.ID) {
        openedIDs.append(id)
        if let creation = store.creation(id: id), !creation.isInProgress {
            store.putAway([creation])
        }
    }
    
    func pageClosed(_ id: WitlyCreation.ID) {
        if let index = openedIDs.firstIndex(of: id) {
            openedIDs.remove(at: index)
        }
    }
    
    /// Orders the same once more, for the price that the user agreed to when they asked for it. That is known as long as the app runs.
    /// In any other case the Make sheet asks, as nothing is made for a price that the user hasn't seen.
    func tryAgain(_ creation: WitlyCreation, credits: WitlyCredits) async -> Retry {
        guard retriedID == nil, canStartNew, creation.problem?.canTryAgain == true else { return .needsPage }
        knownIDs = Set(store.creations.map(\.id))
        retriedID = creation.id
        defer { retriedID = nil }
        let origin = store.origin(of: creation.id)
        let draft = await WitlyCreationDraft(scope: origin?.scope ?? creation.roomID.map { .room(id: $0) } ?? .inbox, kind: creation.kind,
                                             prompt: creation.prompt ?? "", lettering: creation.lettering ?? "",
                                             photos: store.originalPhotos(of: creation.id), aspectRatio: origin?.aspectRatio ?? creation.aspectRatio,
                                             seconds: origin?.seconds ?? creation.seconds, requestID: creation.requestID ?? origin?.requestID)
        let form = WitlyMakeForm(draft: draft, store: store, credits: credits)
        guard let origin, let agreed = origin.agreedCredits, form.price?.credits == agreed, form.kind?.id == creation.kind,
              form.usedPhotos == origin.photos else { return .needsSheet(form) }
        // They said so for these very photos.
        form.content.isAgreed = true
        guard await form.make() != nil else { return .needsSheet(form) }
        store.putAway([creation])
        return .made
    }
    
    // MARK: - Private
    
    /// Oldest first.
    private var waiting: [WitlyCreation] {
        guard isOn else { return [] }
        let waiting = Array(store.waiting.reversed())
        // Its new one is there, a moment before the old one goes.
        guard let retriedID, waiting.contains(where: { !knownIDs.contains($0.id) }) else { return waiting }
        return waiting.filter { $0.id != retriedID }
    }
    
    private func isFailed(_ creation: WitlyCreation) -> Bool {
        creation.problem != nil && creation.id != retriedID
    }
    
    private func gotReady(_ creation: WitlyCreation) {
        guard store.memory.isAwaited(creation.id) else { return }
        announce(title(of: creation))
        guard !openedIDs.contains(creation.id) else {
            store.putAway([creation])
            return
        }
        newID = creation.id
        words?.cancel()
        words = Task { [weak self, wordsStay] in
            try? await Task.sleep(for: wordsStay)
            guard !Task.isCancelled else { return }
            self?.newID = nil
        }
    }
    
    private func failed(_ creation: WitlyCreation) {
        guard waiting.contains(where: { $0.id == creation.id }) else { return }
        if openedIDs.contains(creation.id) {
            announce(title(of: creation))
            store.putAway([creation])
        } else {
            announce(UntranslatedL10n.screenWitlyMakingFailedLabel)
        }
    }
}

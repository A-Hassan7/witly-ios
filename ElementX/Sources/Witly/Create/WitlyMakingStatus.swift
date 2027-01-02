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
/// Only what was asked for on this phone, until the user opens or sends it. Once the pill was swiped away a small sign in the title line
/// says the same.
@Observable
final class WitlyMakingStatus {
    /// How long it says in words that something is ready. Then only its picture stays.
    static let wordsStay = Duration.seconds(3)
    /// So many show. The server makes no more at once, and of more that wait the words say how many.
    static let limit = 2
    
    enum Content: Equatable {
        /// Goes before the others, so that it isn't missed.
        case failed(WitlyCreation)
        /// The words, and what they open: nil for "Your creations", as more wait than show. One or two are in the order in which they were
        /// asked for, whatever is ready first.
        case words([WitlyCreation], title: String, opens: WitlyCreation?)
        /// Ready for a while.
        case pictures([WitlyCreation])
        
        var creations: [WitlyCreation] {
            switch self {
            case .failed(let creation): [creation]
            case .words(let creations, _, _), .pictures(let creations): creations
            }
        }
    }
    
    /// The sign in the title line of each page, after the pill was swiped away.
    struct Small: Equatable {
        enum Sign: Equatable {
            /// For as long as anything is being made.
            case making
            /// The one that was finished last.
            case ready(WitlyCreation)
            /// Goes before the others, as in the pill.
            case failed(WitlyCreation)
        }
        
        let sign: Sign
        /// So many are ready. The dot says it from two on.
        let readyCount: Int
        let title: String
        /// Nil for "Your creations".
        let opens: WitlyCreation?
    }
    
    /// Said in words just now.
    private(set) var newID: WitlyCreation.ID?
    
    /// How the pill comes up after a tap on Make.
    @ObservationIgnored let travel = WitlyPillTravel()
    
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
    
    /// Nil if there is nothing to say. It is the same while the pill is small.
    var content: Content? {
        content(of: waiting)
    }
    
    /// What the pill says. Nil also while it is small.
    var pill: Content? {
        isSmall ? nil : content
    }
    
    /// What the pill would say without this one, which is still on its way to it.
    func pill(besides id: WitlyCreation.ID) -> Content? {
        let others = waiting.filter { $0.id != id }
        return isSmall(others) ? nil : content(of: others)
    }
    
    /// Whether the user has swiped away all that waits. A new one brings the pill back.
    var isSmall: Bool {
        isSmall(waiting)
    }
    
    /// Nil while the pill shows, and without anything to say.
    var small: Small? {
        isSmall ? sign : nil
    }
    
    /// The small sign also while the pill shows, for You, which has no pill. Nil without anything to say.
    var sign: Small? {
        let waiting = waiting
        return waiting.isEmpty ? nil : small(of: waiting)
    }
    
    /// - Parameter shown: oldest first, and at least one.
    func small(of shown: [WitlyCreation]) -> Small {
        let ready = shown.filter(isReady)
        if let failed = shown.first(where: isFailed) {
            return .init(sign: .failed(failed), readyCount: ready.count, title: title(of: failed), opens: failed)
        }
        let newest = ready.max { ($0.finishedAt ?? $0.createdAt) < ($1.finishedAt ?? $1.createdAt) }
        let sign: Small.Sign = if let newest, ready.count == shown.count { .ready(newest) } else { .making }
        let only = shown.count == 1 ? shown.first : nil
        return .init(sign: sign, readyCount: ready.count, title: only.map(title) ?? countTitle(of: shown), opens: only)
    }
    
    /// - Parameter shown: oldest first.
    func content(of shown: [WitlyCreation]) -> Content? {
        guard !shown.isEmpty else { return nil }
        if let failed = shown.first(where: isFailed) {
            return .failed(failed)
        }
        guard shown.count <= Self.limit else { return several(shown) }
        let making = shown.filter { !isReady($0) }
        let new = shown.first { $0.id == newID }
        guard let subject = making.first ?? new else { return .pictures(shown) }
        let title = if shown.count > 1, making.count == 1 {
            UntranslatedL10n.screenWitlyCreationsCardSeveralBoth(shown.count - 1, 1)
        } else if making.count > 1 {
            UntranslatedL10n.screenWitlyCreationsCardSeveralMaking(making.count)
        } else if shown.count > 1 {
            UntranslatedL10n.screenWitlyCreationsCardSeveralReady(shown.count)
        } else {
            title(of: subject)
        }
        return .words(shown, title: title, opens: subject)
    }
    
    /// What the page Make has a tab for, in the order in which they were asked for: the one it opens at, what the pill shows, or would show
    /// without one that wasn't made, and whatever else is being made.
    func tabs(openedAt id: WitlyCreation.ID) -> [WitlyCreation.ID] {
        let waiting = waiting
        let pill = waiting.count > Self.limit ? several(waiting.filter { !isFailed($0) }).creations : waiting
        let shown = Set(pill.map(\.id) + [id])
        let tabs = store.creations.reversed().filter { shown.contains($0.id) || $0.isInProgress }.map(\.id)
        // It isn't loaded yet.
        return tabs.contains(id) ? tabs : tabs + [id]
    }
    
    /// Whether anything is being made, also something that was put away. The mascot in the message field thinks meanwhile.
    var isMaking: Bool {
        !inProgress.isEmpty
    }
    
    var inProgress: [WitlyCreation] {
        isOn ? store.creations.filter { $0.isInProgress && store.memory.isOwn($0.id) } : []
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
    
    /// Only makes it small, with all that waits: what is being made goes on, and nothing counts as opened.
    func putAway() {
        waiting.forEach { store.memory.setSmall(true, $0.id) }
    }
    
    func showInFull() {
        waiting.forEach { store.memory.setSmall(false, $0.id) }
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
    
    /// The Make sheet with everything filled in, for one that wasn't made. It shows the price, and the user taps Make. It never orders by
    /// itself: a photo may be missing, which the sheet says.
    /// Nil if the same again would end the same, or nothing can be started: its page says why, and what can be changed.
    func formToTryAgain(_ creation: WitlyCreation, credits: WitlyCredits) async -> WitlyMakeForm? {
        guard canStartNew, creation.problem?.canTryAgain == true else { return nil }
        let origin = store.origin(of: creation.id)
        let (photos, missing) = await store.ownPhotos(of: creation)
        let draft = WitlyCreationDraft(scope: origin?.scope ?? creation.roomID.map { .room(id: $0) } ?? .inbox, kind: creation.kind,
                                       prompt: creation.prompt ?? "", lettering: creation.lettering ?? "",
                                       photos: photos, aspectRatio: origin?.aspectRatio ?? creation.aspectRatio,
                                       seconds: origin?.seconds ?? creation.seconds, missingPhotos: missing,
                                       requestID: creation.requestID ?? origin?.requestID)
        return WitlyMakeForm(draft: draft, store: store, credits: credits)
    }
    
    // MARK: - Private
    
    /// Oldest first.
    private var waiting: [WitlyCreation] {
        guard isOn else { return [] }
        return store.waiting.reversed()
    }
    
    /// More than can show: what is being made, then what was finished last. The words stay, as only they say that there are more.
    private func several(_ all: [WitlyCreation]) -> Content {
        let making = all.filter { !isReady($0) }
        let ready = all.reversed().filter(isReady).sorted { ($0.finishedAt ?? $0.createdAt) > ($1.finishedAt ?? $1.createdAt) }
        return .words(Array((making + ready).prefix(Self.limit)), title: countTitle(of: all), opens: nil)
    }
    
    /// "3 ready", "Making 2" or "1 ready · 1 making".
    private func countTitle(of creations: [WitlyCreation]) -> String {
        let ready = creations.count(where: isReady)
        let making = creations.count - ready
        return if making == 0 {
            UntranslatedL10n.screenWitlyCreationsCardSeveralReady(ready)
        } else if ready == 0 {
            UntranslatedL10n.screenWitlyCreationsCardSeveralMaking(making)
        } else {
            UntranslatedL10n.screenWitlyCreationsCardSeveralBoth(ready, making)
        }
    }
    
    private func isSmall(_ creations: [WitlyCreation]) -> Bool {
        !creations.isEmpty && creations.allSatisfy { store.memory.isSmall($0.id) }
    }
    
    private func isFailed(_ creation: WitlyCreation) -> Bool {
        creation.problem != nil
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

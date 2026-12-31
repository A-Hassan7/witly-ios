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
    
    /// What came of "Stop", if it didn't stop it.
    private struct NotStopped {
        let notice: WitlyMakeForm.Notice
        let id: WitlyCreation.ID
    }
    
    /// Said in words just now.
    private(set) var newID: WitlyCreation.ID?
    private var lastNotStopped: NotStopped?
    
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
        let shown = waiting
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
    
    /// "Already made" or "Couldn’t stop it", and what it is about. Nil once the pill doesn't show that one any more, or once one that
    /// couldn't be stopped is over.
    var notStopped: (notice: WitlyMakeForm.Notice, creation: WitlyCreation)? {
        guard let lastNotStopped, let creation = waiting.first(where: { $0.id == lastNotStopped.id }), !isBehindFailed,
              lastNotStopped.notice != .notCancelled || creation.isInProgress else { return nil }
        return (lastNotStopped.notice, creation)
    }
    
    /// Whether anything is being made, also something that was put away. The mascot in the message field thinks meanwhile.
    var isMaking: Bool {
        isOn && store.creations.contains { $0.isInProgress && store.memory.isOwn($0.id) }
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
    
    /// "Stop" on the page that opened from the pill didn't stop it. Then that page closes, and this says so below the pill.
    /// - Returns: false if the pill doesn't have it any more, so that the page has to say it.
    func couldNotStop(_ notice: WitlyMakeForm.Notice, _ creation: WitlyCreation) -> Bool {
        guard waiting.contains(where: { $0.id == creation.id && $0.isInProgress }) else { return false }
        // It is still there while it closes, and mustn't take the pill along if it hears that this one is ready.
        openedIDs.removeAll { $0 == creation.id }
        lastNotStopped = .init(notice: notice, id: creation.id)
        announce(WitlyMakeNotice.spoken(notice))
        return true
    }
    
    /// The user went where it leads to.
    func forgetNotStopped() {
        lastNotStopped = nil
    }
    
    /// Its page is on the screen, from wherever it was opened. One that is over doesn't have to be told any more.
    func pageOpened(_ id: WitlyCreation.ID) {
        openedIDs.append(id)
        if lastNotStopped?.id == id {
            lastNotStopped = nil
        }
        if let creation = store.creation(id: id), !creation.isInProgress {
            store.putAway([creation])
        }
    }
    
    func pageClosed(_ id: WitlyCreation.ID) {
        if let index = openedIDs.firstIndex(of: id) {
            openedIDs.remove(at: index)
        }
    }
    
    /// The Make sheet with everything filled in, for one that wasn't made. It shows the price, and the user taps Make.
    /// Nil if the same again would end the same, or nothing can be started: its page says why, and what can be changed.
    func formToTryAgain(_ creation: WitlyCreation, credits: WitlyCredits) async -> WitlyMakeForm? {
        guard canStartNew, creation.problem?.canTryAgain == true else { return nil }
        let origin = store.origin(of: creation.id)
        let draft = await WitlyCreationDraft(scope: origin?.scope ?? creation.roomID.map { .room(id: $0) } ?? .inbox, kind: creation.kind,
                                             prompt: creation.prompt ?? "", lettering: creation.lettering ?? "",
                                             photos: store.originalPhotos(of: creation.id), aspectRatio: origin?.aspectRatio ?? creation.aspectRatio,
                                             seconds: origin?.seconds ?? creation.seconds, requestID: creation.requestID ?? origin?.requestID)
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
        let title = if making.isEmpty {
            UntranslatedL10n.screenWitlyCreationsCardSeveralReady(ready.count)
        } else if ready.isEmpty {
            UntranslatedL10n.screenWitlyCreationsCardSeveralMaking(making.count)
        } else {
            UntranslatedL10n.screenWitlyCreationsCardSeveralBoth(ready.count, making.count)
        }
        return .words(Array((making + ready).prefix(Self.limit)), title: title, opens: nil)
    }
    
    private func isFailed(_ creation: WitlyCreation) -> Bool {
        creation.problem != nil
    }
    
    /// The pill says that another one wasn't made, and nothing of the rest.
    private var isBehindFailed: Bool {
        if case .failed = content {
            true
        } else {
            false
        }
    }
    
    private func gotReady(_ creation: WitlyCreation) {
        guard store.memory.isAwaited(creation.id) else { return }
        // "Already made" has said it.
        if lastNotStopped?.id != creation.id || lastNotStopped?.notice == .notCancelled {
            announce(title(of: creation))
        }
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

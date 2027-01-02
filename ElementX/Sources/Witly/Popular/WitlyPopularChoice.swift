//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// The popular meme or GIF that is open, whole, before it is sent or reported, and what came of a report.
@Observable
final class WitlyPopularChoice {
    nonisolated struct Opened: Equatable {
        let item: WitlyKlipyItem
        /// Its place among the results.
        let index: Int
        /// The search that found it.
        let words: String
        var isReport = false
    }
    
    private(set) var opened: Opened?
    /// What came of a report.
    private(set) var notice: String?
    
    @ObservationIgnored private let popular: WitlyPopular
    
    init(popular: WitlyPopular) {
        self.popular = popular
    }
    
    func open(_ item: WitlyKlipyItem, at index: Int, foundWith words: String, isReport: Bool = false) {
        // When the finger that held one lifts, its button takes that for a tap.
        guard opened == nil else { return }
        opened = .init(item: item, index: index, words: words, isReport: isReport)
    }
    
    /// Back to the results.
    func close() {
        opened = nil
    }
    
    /// Reports it, or sends it to the chat.
    /// - Parameters:
    ///   - opened: The one that the button was for.
    ///   - roomID: Nil only for a report.
    ///   - target: The message whose quote shows when Send is tapped. One of another chat is never answered here.
    ///   - actions: Those of `WitlyAssistant`, which open the chat.
    func confirm(_ opened: Opened, to roomID: String?, replyingTo target: WitlyPopularTarget = .init(),
                 through actions: PassthroughSubject<WitlyAssistantAction, Never>) async throws {
        if opened.isReport {
            notice = nil
            var words = UntranslatedL10n.screenWitlyPopularReported
            do {
                try await popular.report(opened.item)
            } catch {
                words = UntranslatedL10n.screenWitlyInboxActionFailed
            }
            // The user may have gone back meanwhile, and opened another one.
            try Task.checkCancellation()
            close()
            notice = words
        } else if let roomID {
            try await target.send { reply, check in
                try await popular.send(opened.item, foundWith: opened.words, to: roomID, replyingTo: reply?.roomID == roomID ? reply?.eventID : nil,
                                       check: check, through: actions)
            }
        }
    }
    
    fileprivate func endNotice() {
        notice = nil
    }
}

/// How far the results were scrolled when one of them was opened. They are taken away while it is: hidden with `opacity(0)` and
/// `accessibilityHidden`, VoiceOver and tests still found them, also with `accessibilityElement(children: .ignore)`.
final class WitlyPopularPlace {
    /// How far they are scrolled now.
    var now: CGFloat = 0
    fileprivate var isMoving = false
    private var left: CGFloat?
    
    /// Nothing was left further down.
    var isAtStart: Bool {
        left == nil && now == 0
    }
    
    /// Right before one is opened.
    func leave() {
        left = now
    }
    
    /// Where they were left, once: they also appear again after the chat's info, which moved nothing, and may be scrolled further by then.
    func take() -> CGFloat? {
        guard let left else { return nil }
        self.left = nil
        now = 0
        isMoving = false
        return left > 0 ? left : nil
    }
}

private struct WitlyComesBack<Results: Equatable>: ViewModifier {
    let place: WitlyPopularPlace
    let results: Results
    
    /// It starts anew with the list. Kept beside it, it would still have the place from last time, and the same one again moves nothing.
    @State private var position = ScrollPosition(edge: .top)
    
    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { [place] in place.now = $1 }
            .onScrollPhaseChange { [place] _, phase in
                place.isMoving = phase != .idle
            }
            .onChange(of: results) { position.scrollTo(edge: .top) }
            .task {
                guard let left = place.take() else { return }
                position.scrollTo(y: left)
                // Again once the results have their height, if it was too early.
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled, !place.isMoving, abs(place.now - left) > 1 else { return }
                // Not exactly the same, which would be no change.
                position.scrollTo(y: left.nextUp)
            }
    }
}

extension View {
    /// For the `ScrollView` of the results, which is gone while one of them is open: it comes back where it was. Other results start at the top.
    func witlyComesBack(to place: WitlyPopularPlace, among results: some Equatable) -> some View {
        modifier(WitlyComesBack(place: place, results: results))
    }
    
    /// The phone answers when one is held to report it. Not on its tile, which is gone by then.
    func witlyAnswersHold(of choice: WitlyPopularChoice) -> some View {
        sensoryFeedback(.impact(weight: .heavy), trigger: choice.opened?.isReport == true) { _, isReport in isReport }
    }
    
    /// Takes what came of a report away after a moment.
    func witlyEndsNotice(of choice: WitlyPopularChoice) -> some View {
        task(id: choice.notice) {
            guard choice.notice != nil else { return }
            try? await Task.sleep(for: WitlyTokens.Stay.shortMessage)
            guard !Task.isCancelled else { return }
            choice.endNotice()
        }
    }
}

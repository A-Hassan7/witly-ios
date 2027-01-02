//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// The popular meme or GIF that is open, whole, before it is sent or reported, and what came of a report. The same on the page and on the card.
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
    ///   - actions: Those of `WitlyAssistant`, which open the chat.
    func confirm(_ opened: Opened, to roomID: String?, through actions: PassthroughSubject<WitlyAssistantAction, Never>) async throws {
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
            try await popular.send(opened.item, foundWith: opened.words, to: roomID, through: actions)
        }
    }
    
    fileprivate func endNotice() {
        notice = nil
    }
}

extension View {
    /// For the results while one of them is open. They are kept, so that they are still where the user left them, but can't be seen or tapped, and
    /// VoiceOver doesn't find them. Hidden from it alone, a test still found the way back of the card, so they are also no elements then, as in
    /// `witlyKeepsPlace()`. That one can't be switched without losing the place in the list.
    func witlyIsUnderPicture(_ isUnder: Bool) -> some View {
        opacity(isUnder ? 0 : 1)
            .allowsHitTesting(!isUnder)
            .accessibilityElement(children: isUnder ? .ignore : .contain)
            .accessibilityHidden(isUnder)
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

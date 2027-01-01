//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// Longer in a UI test, which can need a second for the next tap.
    @Entry var witlyQuestionRest = WitlyQuestionRest.time
}

/// When one of our small questions takes a tap. The second of two taps would answer a question that nobody has read yet, or press what lies
/// below the card once it has gone. So it takes none at first, and its place none for as long after the answer. Each tap that isn't taken
/// starts that time again, as for Send (`WitlyTapRest`). Only taps wait: not a scroll, and not VoiceOver, Switch Control or a keyboard.
final class WitlyQuestionRest {
    /// For all of our small questions, before the first answer and after it.
    nonisolated static let time: Duration = .milliseconds(700)
    
    /// Hears of every touch on the screen.
    let finger = WitlyFinger()
    
    private let taps = WitlyTapRest()
    private var hasOpened = false
    private var answeredAt: ContinuousClock.Instant?
    
    func opened(for time: Duration = WitlyQuestionRest.time, at now: ContinuousClock.Instant = .now) {
        guard !hasOpened else { return }
        hasOpened = true
        start(for: time, at: now)
    }
    
    /// Asked once for each answer.
    func takesAnswer(at now: ContinuousClock.Instant = .now) -> Bool {
        !isTap(at: now) || taps.takesPress(of: finger, at: now)
    }
    
    /// It was taken, and the card goes.
    func answered(for time: Duration = WitlyQuestionRest.time, at now: ContinuousClock.Instant = .now) {
        guard isTap(at: now) else { return }
        answeredAt = now
        start(for: time, at: now)
    }
    
    /// How long the place of the card still takes every tap after the answer. By the clock, so that it always ends. A scroll ends it at once.
    func left(at now: ContinuousClock.Instant = .now) -> Duration? {
        guard let answeredAt else { return nil }
        if let touchedAt = finger.touchedAt, touchedAt > answeredAt {
            guard !finger.isScrolling(at: now) else { return nil }
            _ = taps.takesPress(begunAt: touchedAt)
        }
        return taps.left(at: now)
    }
    
    private func start(for time: Duration, at now: ContinuousClock.Instant) {
        taps.began()
        taps.shown(for: time, at: now)
    }
    
    /// Switch Control can tap with a made-up finger.
    private func isTap(at now: ContinuousClock.Instant) -> Bool {
        finger.isDownOrJustLifted(at: now) && !UIAccessibility.isSwitchControlRunning
    }
}

/// A question over the page, with what keeps every finger off the page around its card. Does what was chosen once its place takes taps again.
struct WitlyRestingQuestion<Card: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.witlyQuestionRest) private var time
    
    let question: WitlyQuestion
    var fades = true
    /// Whether an answer still counts if the question goes before its time is over, as its page has changed.
    var actsWhenGone = false
    let onAnswer: (WitlyQuestion.Answer) -> Void
    /// The card in its place. It gets what to do with an answer.
    @ViewBuilder let card: (_ choose: @escaping (WitlyQuestion.Answer) -> Void) -> Card
    
    @State private var rest = WitlyQuestionRest()
    @State private var hasAppeared = false
    @State private var chosen: WitlyQuestion.Answer?
    @State private var isDone = false
    
    private var isVisible: Bool {
        chosen == nil && (hasAppeared || !fades)
    }
    
    var body: some View {
        ZStack {
            // Still there when the card can't be seen any more.
            Color.clear
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture { }
                .accessibilityHidden(true)
            ZStack {
                WitlyQuestionVeil { choose(question.wayOut) }
                card(choose)
            }
            .opacity(isVisible ? 1 : 0)
            .accessibilityHidden(chosen != nil)
        }
        .background { WitlyFingerMoveWatch(finger: rest.finger) }
        .onAppear {
            rest.opened(for: time)
            change { hasAppeared = true }
        }
        // Goes with the question, so nothing waits for an answer that nobody can give any more.
        .task(id: chosen != nil) {
            guard chosen != nil else { return }
            while let left = rest.left() {
                // Looks again soon, as another tap makes it longer and a scroll ends it.
                try? await Task.sleep(for: min(left, .milliseconds(50)))
                guard !Task.isCancelled else { return }
            }
            finish()
        }
        .onDisappear {
            if actsWhenGone {
                finish()
            }
        }
    }
    
    /// Only the first counts, also while the card is going. The buttons look the same all the time.
    private func choose(_ answer: WitlyQuestion.Answer) {
        guard chosen == nil, rest.takesAnswer() else { return }
        rest.answered(for: time)
        change { chosen = answer }
    }
    
    private func finish() {
        guard let chosen, !isDone else { return }
        isDone = true
        onAnswer(chosen)
    }
    
    private func change(_ change: () -> Void) {
        withAnimation(fades && !reduceMotion ? .easeOut(duration: 0.15) : nil, change)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// The button that `witlyStopQuestion(about:named:onStop:)` stands beside.
    func witlyAsksToStop() -> some View {
        anchorPreference(key: WitlyStopButtonKey.self, value: .bounds) { $0 }
    }
    
    /// Asks before something that is being made is stopped, in a small card beside the button. Goes on the page and not on the button. If the
    /// button goes, as the creation is ready, so does the question.
    /// - Parameter name: "picture", as it stands in the title.
    func witlyStopQuestion(about creation: Binding<WitlyCreation?>, named name: @escaping (WitlyCreation) -> String,
                           onStop: @escaping (WitlyCreation) -> Void) -> some View {
        overlayPreferenceValue(WitlyStopButtonKey.self) { button in
            if let asked = creation.wrappedValue, let button {
                GeometryReader { geometry in
                    WitlyStopQuestion(name: name(asked), button: geometry[button]) {
                        withAnimation(WitlyQuestionFade.animation) { creation.wrappedValue = nil }
                    } onStop: {
                        withAnimation(WitlyQuestionFade.animation) { creation.wrappedValue = nil }
                        // The page can close at once, and the card would go with it without fading. By the clock, so it is stopped also if the
                        // page goes meanwhile.
                        Task {
                            try? await Task.sleep(for: WitlyQuestionFade.time)
                            onStop(asked)
                        }
                    }
                }
                .transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
        }
    }
}

private struct WitlyStopButtonKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Not an `alert`, which can't stand beside a button. The card is the one of all our small questions.
private struct WitlyStopQuestion: View {
    let name: String
    let button: CGRect
    let onKeep: () -> Void
    let onStop: () -> Void
    
    var body: some View {
        // The card fades where it is shown, above.
        WitlyQuestionOverPage(question: question, fades: false) { $0.action() } card: { choose in
            WitlyStopQuestionLayout(button: button) {
                WitlyQuestionCard(question: question, identifier: "witly-stop-question", onAnswer: choose)
            }
        }
    }
    
    private var question: WitlyQuestion {
        .init(id: "stop",
              title: UntranslatedL10n.screenWitlyCreationsStopTitle(name),
              message: UntranslatedL10n.screenWitlyCreationsStopMessage,
              answers: [.init(title: L10n.actionStop, isDanger: true, action: onStop)],
              wayOut: .init(title: UntranslatedL10n.screenWitlyCreationsStopKeep, action: onKeep))
    }
}

/// Puts the card below the button, or above it if there is no room.
nonisolated struct WitlyStopQuestionLayout: Layout {
    /// Between the button and the card.
    static let gap: CGFloat = 6
    /// Left free at the bottom and at the top of the page.
    static let edges = (top: CGFloat(8), bottom: CGFloat(12))
    
    let button: CGRect
    
    /// Where neither side has room, it stands at the bottom of the page and may cover the button.
    static func origin(of card: CGSize, beside button: CGRect, on page: CGSize) -> CGPoint {
        let lowest = page.height - edges.bottom - card.height
        let below = button.maxY + gap
        let above = button.minY - gap - card.height
        let y = if below <= lowest {
            below
        } else if above >= edges.top {
            above
        } else {
            max(edges.top, lowest)
        }
        return .init(x: (page.width - card.width) / 2, y: y)
    }
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = WitlyQuestionCard.width(on: bounds.size)
        let most = bounds.height - Self.edges.top - Self.edges.bottom
        for card in subviews {
            let height = card.sizeThatFits(.init(width: width, height: most)).height
            let origin = Self.origin(of: .init(width: width, height: height), beside: button, on: bounds.size)
            card.place(at: .init(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .init(width: width, height: height))
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What one of our small questions says and offers. Only a few questions are a card of ours, all others are an `alert` (§13).
struct WitlyQuestion: Identifiable {
    struct Answer {
        let title: String
        var isDanger = false
        var action: () -> Void = { }
    }
    
    let id: AnyHashable
    let title: String
    let message: String
    /// Without the way out.
    var answers: [Answer] = []
    /// Changes nothing. It is also what a tap beside the card, Return, Escape, and Command and full stop do.
    let wayOut: Answer
    /// VoiceOver reads the question first, and not the way out. For one whose words have to be heard before the answer.
    var startsAtTitle = false
}

extension WitlyQuestion {
    /// - Parameter alert: One whose way out has the role `.cancel`, or is its main button.
    init<T>(_ alert: AlertInfo<T>) {
        let buttons = (alert.verticalButtons ?? []) + [alert.primaryButton, alert.secondaryButton].compactMap(\.self)
        let wayOut = buttons.first { $0.role == .cancel } ?? alert.primaryButton
        self.init(id: AnyHashable(alert.id),
                  title: alert.title,
                  message: alert.message ?? "",
                  answers: buttons.filter { $0.id != wayOut.id }.map { Answer($0) },
                  wayOut: Answer(wayOut))
    }
}

private extension WitlyQuestion.Answer {
    init(_ button: AlertInfoButton) {
        self.init(title: button.title, isDanger: button.role == .destructive, action: button.action ?? { })
    }
}

/// The card itself: solid, so that nothing shines through, with the same quiet fill for all of its buttons. Whoever shows it gives it its
/// place in a `WitlyQuestionOverPage`, which keeps every finger off the page and stops late taps.
struct WitlyQuestionCard: View {
    let question: WitlyQuestion
    let identifier: String
    let onAnswer: (WitlyQuestion.Answer) -> Void
    
    private enum Part {
        case title, wayOut
    }
    
    /// The same at every text size.
    private static let fadeHeight: CGFloat = 44
    
    @AccessibilityFocusState private var focus: Part?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        // Only the largest text on a small phone has to scroll.
        ViewThatFits(in: .vertical) {
            card
            ScrollView { card }
                // Says that there is more. Without it a card that was cut right below "Cancel" looked complete. It fades to the colour of the card
                // and ends at its round corners, as both are around it.
                .witlyFadesWhereCut(height: Self.fadeHeight, isInCard: true)
        }
        .background(WitlyTokens.input, in: .rect(cornerRadius: WitlyTokens.Radius.group))
        .clipShape(.rect(cornerRadius: WitlyTokens.Radius.group))
        .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(question.title)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, leave)
        .accessibilityIdentifier(identifier)
        .background { keys }
        .onAppear { focus = question.startsAtTitle ? .title : .wayOut }
    }
    
    nonisolated static func width(on page: CGSize) -> CGFloat {
        min(288, page.width * 0.94)
    }
    
    // MARK: - Private
    
    private var card: some View {
        VStack(spacing: 8) {
            VStack(spacing: 6) {
                Text(question.title)
                    .font(WitlyTokens.Fonts.barTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focus, equals: .title)
                if !question.message.isEmpty {
                    Text(question.message)
                        .font(WitlyTokens.Fonts.preview)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            
            buttons
        }
        .padding(.top, 14)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .witlySteadyButtons()
    }
    
    /// Three don't fit side by side. Then the way out is the last, as in an alert.
    @ViewBuilder
    private var buttons: some View {
        if question.answers.count > 1 {
            VStack(spacing: 6) {
                answers
                wayOut
            }
        } else {
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
            layout {
                wayOut
                answers
            }
        }
    }
    
    private var wayOut: some View {
        button(question.wayOut)
            // Return never does what the question is about.
            .keyboardShortcut(.defaultAction)
            .accessibilityFocused($focus, equals: .wayOut)
    }
    
    private var answers: some View {
        ForEach(question.answers.indices, id: \.self) { button(question.answers[$0]) }
    }
    
    private func button(_ answer: WitlyQuestion.Answer) -> some View {
        WitlySteadyButton(role: answer.isDanger ? .destructive : nil) { onAnswer(answer) } label: {
            Text(answer.title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(answer.isDanger ? WitlyTokens.danger : WitlyTokens.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                .background(WitlyTokens.quietButton, in: .rect(cornerRadius: 22))
                .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(WitlyBoardPressedStyle())
    }
    
    /// An alert closes with these by itself.
    private var keys: some View {
        ZStack {
            Button("", action: leave).keyboardShortcut(.cancelAction)
            Button("", action: leave).keyboardShortcut(".", modifiers: .command)
        }
        .opacity(0)
        .accessibilityHidden(true)
    }
    
    private func leave() {
        onAnswer(question.wayOut)
    }
}

extension EnvironmentValues {
    /// Longer in a UI test, which can need a second for the next tap.
    @Entry var witlyQuestionRest = WitlyRestTime.question
}

/// How one of our small questions goes, with the dimming behind it. Also with Reduce Motion, as nothing moves. It is over long before taps count
/// again (`WitlyRestTime.question`), as both start with the answer.
enum WitlyQuestionFade {
    nonisolated static let time: Duration = .milliseconds(150)
    static let animation = Animation.easeOut(duration: 0.15)
}

/// A question over the page, with what keeps every finger off the page around its card. The second of two taps would answer a question that
/// nobody has read yet, or press what lies below the card once it has gone, so for a moment no tap counts, before and after the answer.
struct WitlyQuestionOverPage<Card: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.witlyQuestionRest) private var time
    
    let question: WitlyQuestion
    /// False if whoever shows it does that.
    var fades = true
    let onAnswer: (WitlyQuestion.Answer) -> Void
    /// The card in its place. It gets what to do with an answer.
    @ViewBuilder let card: (_ choose: @escaping (WitlyQuestion.Answer) -> Void) -> Card
    
    @State private var isVisible = false
    @State private var isAnswered = false
    
    var body: some View {
        ZStack {
            WitlyQuestionVeil { choose(question.wayOut) }
            card(choose)
        }
        .opacity(isVisible || !fades ? 1 : 0)
        .onAppear {
            WitlyLateTaps.shared.stop(for: time)
            withAnimation(reduceMotion ? nil : WitlyQuestionFade.animation) { isVisible = true }
        }
    }
    
    /// Only the first one counts, also for VoiceOver and a keyboard while the card fades.
    private func choose(_ answer: WitlyQuestion.Answer) {
        guard !isAnswered else { return }
        isAnswered = true
        WitlyLateTaps.shared.stop(for: time)
        withAnimation(WitlyQuestionFade.animation) { isVisible = false }
        onAnswer(answer)
    }
}

/// Keeps every finger off the page behind a question. A tap beside the card changes nothing, as the way out.
struct WitlyQuestionVeil: View {
    let onTap: () -> Void
    
    var body: some View {
        WitlyTokens.veil
            .ignoresSafeArea()
            .contentShape(.rect)
            .onTapGesture(perform: onTap)
            .accessibilityHidden(true)
    }
}

// MARK: - In the middle of the screen

extension View {
    /// Asks in the middle of the screen, over everything, as an alert does. What was chosen happens as soon as the card has faded.
    /// - Parameter hold: the view model, if the actions only hold it weakly (`context.witlyHold`). Without it an answer is lost if the page goes
    ///   in that time.
    func witlyQuestion(_ question: Binding<WitlyQuestion?>, holding hold: @escaping () -> AnyObject? = { nil }) -> some View {
        modifier(WitlyQuestionModifier(question: question, hold: hold))
    }
    
    /// Shows Element's alerts of a page. Those with `witlyIsCard` are our card.
    func witlyAlert<T: Hashable>(item: Binding<AlertInfo<T>?>, holding hold: @escaping () -> AnyObject? = { nil }) -> some View {
        alert(item: item.witlyShown(asCard: false))
            .witlyQuestion(.init {
                item.witlyShown(asCard: true).wrappedValue.map { WitlyQuestion($0) }
            } set: { _ in
                item.witlyShown(asCard: true).wrappedValue = nil
            }, holding: hold)
    }
}

extension Binding {
    /// Only what one of the two shows, so that neither closes what the other one is showing.
    func witlyShown<T: Hashable>(asCard isCard: Bool) -> Self where Value == AlertInfo<T>? {
        .init {
            wrappedValue?.witlyIsCard == isCard ? wrappedValue : nil
        } set: { new in
            guard wrappedValue?.witlyIsCard == isCard else { return }
            wrappedValue = new
        }
    }
}

private struct WitlyQuestionModifier: ViewModifier {
    @Binding var question: WitlyQuestion?
    let hold: () -> AnyObject?
    
    @Environment(\.witlyQuestionRest) private var time
    
    /// The same, but it comes and goes without the movement from below.
    @State private var shown: WitlyQuestion?
    @State private var given = WitlyGivenAnswer()
    
    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $shown, onDismiss: closed) { shown in
                WitlyQuestionPage(question: shown) { answer in
                    given.give(answer.action, holding: hold())
                    question = nil
                    // By the clock, so nothing can keep a card there that nobody sees any more.
                    Task {
                        try? await Task.sleep(for: WitlyQuestionFade.time)
                        show(nil)
                    }
                }
            }
            .onChange(of: question?.id, initial: true) {
                if question != nil {
                    // The second of two taps can also come before the card is there, on what opened it.
                    WitlyLateTaps.shared.stop(for: time)
                }
                // After an answer the card fades first, and then `closed()` shows what has come meanwhile.
                if !given.isWaiting {
                    show(question)
                }
            }
    }
    
    private func show(_ question: WitlyQuestion?) {
        withTransaction(\.disablesAnimations, true) { shown = question }
    }
    
    private func closed() {
        given.carryOut()
        if let question {
            show(question)
        }
    }
}

/// An answer on its way. It is carried out as soon as the card is gone and not before, as it can lead to another page, which iOS doesn't open
/// while the card is closing. It is never lost: if the page goes while the card fades, nobody says that the card is gone, and it is carried out
/// anyway.
final class WitlyGivenAnswer {
    private var action: (() -> Void)?
    /// What the action needs and only holds weakly itself.
    private var held: AnyObject?
    private var limit: Task<Void, Never>?
    
    var isWaiting: Bool {
        action != nil
    }
    
    /// Only the first one counts.
    func give(_ action: @escaping () -> Void, holding held: AnyObject?, limit: Duration = .seconds(1)) {
        guard self.action == nil else { return }
        self.action = action
        self.held = held
        self.limit = Task {
            try? await Task.sleep(for: limit)
            if !Task.isCancelled {
                self.carryOut()
            }
        }
    }
    
    func carryOut() {
        guard let action else { return }
        limit?.cancel()
        self.action = nil
        withExtendedLifetime(held, action)
        held = nil
    }
}

private struct WitlyQuestionPage: View {
    let question: WitlyQuestion
    let onAnswer: (WitlyQuestion.Answer) -> Void
    
    var body: some View {
        WitlyQuestionOverPage(question: question, onAnswer: onAnswer) { choose in
            GeometryReader { geometry in
                WitlyQuestionCard(question: question, identifier: WitlyQuestionA11yIdentifiers.card, onAnswer: choose)
                    .frame(width: WitlyQuestionCard.width(on: geometry.size))
                    .padding(.vertical, 8)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .background { WitlyQuestionMark() }
        .presentationBackground(.clear)
    }
}

enum WitlyQuestionA11yIdentifiers {
    static let card = "witly-question"
}

/// Says that what lies over a page is only a question, for `WitlyInboxesOnScreen`: the page behind it still counts as seen.
struct WitlyQuestionMark: UIViewRepresentable {
    final class MarkView: UIView { }
    
    static func isIn(_ view: UIView) -> Bool {
        view is MarkView || view.subviews.contains { isIn($0) }
    }
    
    func makeUIView(context: Context) -> MarkView {
        let view = MarkView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ uiView: MarkView, context: Context) { }
}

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

extension EnvironmentValues {
    /// How long a card that has just opened takes no answer. Longer in a UI test, which can need more than 0.4 seconds for a second tap.
    @Entry var witlyQuestionRest = WitlyQuestion.rest
}

extension WitlyQuestion {
    /// How long the card in the middle of the screen takes every tap without an answer: once it opens, and once it was answered. The second
    /// of two quick taps would answer a question that nobody has read yet, or press what lies below the card.
    nonisolated static let rest: Duration = .milliseconds(400)
    
    /// By the clock, so that nothing can leave the card without an answer for longer.
    static func takesAnswer(openedAt: ContinuousClock.Instant?, now: ContinuousClock.Instant = .now, rest: Duration = WitlyQuestion.rest) -> Bool {
        guard let openedAt else { return true }
        return openedAt.duration(to: now) >= rest
    }
    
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
/// place and keeps every finger off the page.
struct WitlyQuestionCard: View {
    let question: WitlyQuestion
    let identifier: String
    let onAnswer: (WitlyQuestion.Answer) -> Void
    
    private enum Part {
        case title, wayOut
    }
    
    @AccessibilityFocusState private var focus: Part?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        // Only the largest text on a small phone has to scroll.
        ViewThatFits(in: .vertical) {
            card
            ScrollView { card }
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
        WitlySteadyButton { onAnswer(answer) } label: {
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
    /// Asks in the middle of the screen, over everything, as an alert does. What was chosen happens once the card is gone.
    func witlyQuestion(_ question: Binding<WitlyQuestion?>) -> some View {
        modifier(WitlyQuestionModifier(question: question))
    }
    
    /// Shows Element's alerts of a page. Those with `witlyIsCard` are our card.
    func witlyAlert<T: Hashable>(item: Binding<AlertInfo<T>?>) -> some View {
        alert(item: item.witlyShown(asCard: false))
            .witlyQuestion(.init {
                item.witlyShown(asCard: true).wrappedValue.map { WitlyQuestion($0) }
            } set: { _ in
                item.witlyShown(asCard: true).wrappedValue = nil
            })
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
    
    /// The same, but it comes and goes without the movement from below.
    @State private var shown: WitlyQuestion?
    @State private var chosen: WitlyQuestion.Answer?
    
    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $shown, onDismiss: act) { shown in
                WitlyQuestionPage(question: shown) { answer in
                    chosen = answer
                    question = nil
                }
            }
            .onChange(of: question?.id, initial: true) {
                withTransaction(\.disablesAnimations, true) { shown = question }
            }
    }
    
    /// Not while the card is still there, as an answer can lead to another page.
    private func act() {
        let action = chosen?.action
        chosen = nil
        action?()
    }
}

private struct WitlyQuestionPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.witlyQuestionRest) private var restAtFirst
    
    let question: WitlyQuestion
    let onAnswer: (WitlyQuestion.Answer) -> Void
    
    @State private var isVisible = false
    @State private var openedAt: ContinuousClock.Instant?
    @State private var chosen: WitlyQuestion.Answer?
    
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
                GeometryReader { geometry in
                    WitlyQuestionCard(question: question, identifier: WitlyQuestionA11yIdentifiers.card, onAnswer: choose)
                        .frame(width: WitlyQuestionCard.width(on: geometry.size))
                        .padding(.vertical, 8)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
            .opacity(isVisible ? 1 : 0)
            .accessibilityHidden(chosen != nil)
        }
        .onAppear {
            openedAt = openedAt ?? .now
            show(true)
        }
        // Goes with the page, so nothing waits for an answer that nobody can give any more.
        .task(id: chosen != nil) {
            guard let chosen else { return }
            try? await Task.sleep(for: WitlyQuestion.rest)
            if !Task.isCancelled {
                onAnswer(chosen)
            }
        }
        .background { WitlyQuestionMark() }
        .presentationBackground(.clear)
    }
    
    /// Only the first counts, also while the card is going, and none as soon as it opens. The buttons look the same all the time.
    private func choose(_ answer: WitlyQuestion.Answer) {
        guard chosen == nil, WitlyQuestion.takesAnswer(openedAt: openedAt, rest: restAtFirst) else { return }
        chosen = answer
        show(false)
    }
    
    private func show(_ isShown: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { isVisible = isShown }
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

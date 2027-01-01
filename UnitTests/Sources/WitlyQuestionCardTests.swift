//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Our own card for a small question: what it takes over from an alert, and which alerts it leaves to the system.
@MainActor
struct WitlyQuestionCardTests {
    @MainActor private final class Page {
        var alert: AlertInfo<String>?
        var log: [String] = []
        
        var binding: Binding<AlertInfo<String>?> {
            .init { self.alert } set: { self.alert = $0 }
        }
    }
    
    private let page = Page()
    
    @Test
    func theWayOutIsTheCancelOfTheAlert() {
        let question = WitlyQuestion(AlertInfo(id: "a", title: "Might not have sent", message: "Look first",
                                               primaryButton: .init(title: "Cancel", role: .cancel) { [page] in page.log.append("cancel") },
                                               verticalButtons: [.init(title: "Try again") { [page] in page.log.append("again") }]))
        #expect(question.title == "Might not have sent")
        #expect(question.message == "Look first")
        #expect(question.wayOut.title == "Cancel")
        #expect(question.answers.map(\.title) == ["Try again"])
        question.answers.first?.action()
        question.wayOut.action()
        #expect(page.log == ["again", "cancel"])
    }
    
    @Test
    func aRedButtonStaysRedAndTheOrderStays() {
        let question = WitlyQuestion(AlertInfo(id: "a", title: "Save changes?",
                                               primaryButton: .init(title: "Save", action: nil),
                                               secondaryButton: .init(title: "Cancel", role: .cancel, action: nil),
                                               verticalButtons: [.init(title: "Discard", role: .destructive, action: nil)]))
        #expect(question.answers.map(\.title) == ["Discard", "Save"])
        #expect(question.answers.map(\.isDanger) == [true, false])
        #expect(question.wayOut.title == "Cancel")
    }
    
    @Test("With one button that is the way out")
    func oneButton() {
        let question = WitlyQuestion(AlertInfo(id: "a", title: "Edit not sent", primaryButton: .init(title: "OK", action: nil)))
        #expect(question.answers.isEmpty)
        #expect(question.wayOut.title == "OK")
    }
    
    @Test("An answer is carried out once the card is gone, and only once")
    func givenAnswer() {
        let given = WitlyGivenAnswer()
        given.carryOut()
        #expect(!given.isWaiting)
        given.give({ [page] in page.log.append("block") }, holding: nil)
        given.give({ [page] in page.log.append("cancel") }, holding: nil)
        #expect(given.isWaiting)
        #expect(page.log.isEmpty, "Another page can't open before the card is gone.")
        given.carryOut()
        #expect(!given.isWaiting)
        given.carryOut()
        #expect(page.log == ["block"])
    }
    
    @Test("If the page goes with the card, the answer is carried out all the same, with what it needs")
    func answerOfAPageThatIsGone() async throws {
        final class Model { }
        var model: Model? = Model()
        weak var held = model
        var given: WitlyGivenAnswer? = WitlyGivenAnswer()
        given?.give({ [page] in page.log.append(held == nil ? "lost" : "block") }, holding: model, limit: .milliseconds(50))
        model = nil
        given = nil
        for _ in 0..<300 where page.log.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(page.log == ["block"])
        #expect(held == nil, "It is let go afterwards.")
    }
    
    @Test("Each alert is shown by one of the two only, and the other one can't close it", arguments: [true, false])
    func onlyOneShowsIt(isCard: Bool) {
        page.alert = AlertInfo(id: "a", title: "Title", primaryButton: .init(title: "OK", action: nil), witlyIsCard: isCard)
        let (its, other) = (page.binding.witlyShown(asCard: isCard), page.binding.witlyShown(asCard: !isCard))
        #expect(its.wrappedValue?.id == "a")
        #expect(other.wrappedValue == nil)
        other.wrappedValue = nil
        #expect(page.alert != nil)
        its.wrappedValue = nil
        #expect(page.alert == nil)
    }
    
    @Test("A card that is cut fades at its foot until it is scrolled to its end, 44 high at every text size, and one that fits doesn't",
          arguments: [(DynamicTypeSize.large, 90, true), (.accessibility5, 300, true), (.large, 700, false)] as [(DynamicTypeSize, CGFloat, Bool)])
    func fade(size: DynamicTypeSize, height: CGFloat, isCut: Bool) async throws {
        let question = WitlyQuestion(id: "a", title: "Block Nadia?", message: "You won’t see their messages in Witly. Also blocks them on WhatsApp.",
                                     answers: [.init(title: "Block", isDanger: true)], wayOut: .init(title: "Cancel"))
        let card = WitlyQuestionCard(question: question, identifier: "card") { _ in }
            .frame(width: 288)
            .frame(maxHeight: height)
            .dynamicTypeSize(size)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: card)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        // Until the fade is there.
        try await Task.sleep(for: .milliseconds(700))
        
        let scrollView = Self.first(UIScrollView.self, in: window)
        try #require((scrollView != nil) == isCut)
        let fades = try #require(Self.first(WitlyFingerMoveWatch.WindowView.self, in: window)).recognizer.fades
        #expect(fades.count == (isCut ? 1 : 0))
        guard isCut, let scrollView, let fade = fades.first else { return }
        #expect(fade.edges == WitlyFadedEdges(bottom: 44))
        #expect(fade.inset == 0)
        #expect(!fade.stopsTaps, "“Cancel” works in all of it")
        
        let end = scrollView.contentSize.height - scrollView.bounds.height
        try #require(end > 12)
        scrollView.setContentOffset(.init(x: 0, y: end - 10), animated: false)
        try await Task.sleep(for: .milliseconds(700))
        #expect(fade.edges.bottom == 44, "There is still more")
        scrollView.setContentOffset(.init(x: 0, y: end), animated: false)
        try await Task.sleep(for: .milliseconds(700))
        #expect(fade.edges == WitlyFadedEdges(bottom: 0))
    }
    
    private static func first<V: UIView>(_ type: V.Type, in view: UIView) -> V? {
        (view as? V) ?? view.subviews.lazy.compactMap { first(type, in: $0) }.first
    }
    
    @Test("The page behind a question still counts as seen, by this mark")
    func mark() {
        let (view, inner) = (UIView(), UIView())
        view.addSubview(inner)
        #expect(!WitlyQuestionMark.isIn(view))
        inner.addSubview(WitlyQuestionMark.MarkView())
        #expect(WitlyQuestionMark.isIn(view))
    }
    
    @Test
    func anAlertIsTheSystemsUnlessItSaysSo() {
        page.alert = AlertInfo(id: "a", title: "Title", primaryButton: .init(title: "OK", action: nil))
        #expect(page.binding.witlyShown(asCard: true).wrappedValue == nil)
    }
}

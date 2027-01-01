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
    
    @Test("The second of two quick taps doesn't answer the question that the first one opened, and later every answer counts")
    func noAnswerAtFirst() {
        let start = ContinuousClock.now
        #expect(!WitlyQuestion.takesAnswer(openedAt: start, now: start))
        #expect(!WitlyQuestion.takesAnswer(openedAt: start, now: start + .milliseconds(399)))
        #expect(WitlyQuestion.takesAnswer(openedAt: start, now: start + .milliseconds(400)))
        #expect(WitlyQuestion.takesAnswer(openedAt: start, now: start + .seconds(3600)))
        #expect(WitlyQuestion.takesAnswer(openedAt: nil))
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// What the question before Witly is turned off says, in the new look, and where the buttons of the
/// checks before Off and Forget stand. `WitlyKnowsOffTests` has what it does.
@MainActor
struct WitlyTurnOffTests {
    @Test
    func whatWitlyLearnedIsOneSentenceInPlaceOfTheList() {
        let words = WitlyTurnOffWords(phase: .ready(.init(code: "1", things: 23, media: ["photo": 3], aboutYou: 2, askAnswers: 1)))
        #expect(words.title == "Turn Witly off in this chat?")
        #expect(words.before == ["Witly stops reading this chat. No suggested replies, and Ask Witly won’t use it."])
        #expect(words.learned == "The 23 things Witly learned here are deleted, with everything made from them.")
        #expect(words.goes.isEmpty)
        #expect(words.answers == "1 saved Ask Witly answer based on this chat is deleted too.")
        #expect(words.after == ["Ask Witly conversations that used this chat, or may have, end for good.",
                                "Some older Ask Witly answers may still mention it.",
                                "What you wrote in “In your words” stays, but isn’t used.",
                                "You can turn it on again. Witly then reads this chat afresh, except what you told it to forget."])
        #expect(words.button == .turnOff(deletes: true))
        #expect(words.dismissTitle == "Keep Witly on")
        
        let one = WitlyTurnOffWords(phase: .ready(.init(code: "1", things: 1)))
        #expect(one.learned == "The 1 thing Witly learned here is deleted, with everything made from it.")
    }
    
    @Test
    func withNothingLearnedTheRestIsListed() {
        let words = WitlyTurnOffWords(phase: .ready(.init(code: "1", media: ["photo": 3], aboutYou: 2, askAnswers: 1)))
        #expect(words.learned == nil)
        #expect(words.goes == ["What it noted about 3 photos", "2 lines about you", "1 saved Ask Witly answer"])
        #expect(words.answers == nil, "Said once, and not below the list too")
        #expect(words.button == .turnOff(deletes: true))
        
        let several = WitlyTurnOffWords(phase: .ready(.init(code: "1", media: ["photo": 3], askAnswers: 3)))
        #expect(several.goes == ["What it noted about 3 photos", "3 saved Ask Witly answers"])
        #expect(several.answers == nil)
        let without = WitlyTurnOffWords(phase: .ready(.init(code: "1", media: ["photo": 3])))
        #expect(without.goes == ["What it noted about 3 photos"])
        #expect(without.answers == nil)
    }
    
    /// Where there is no list. The older look shows the same two, `answersWithOff` and `goesWithOff`.
    @Test(arguments: [(0, nil), (1, "1 saved Ask Witly answer based on this chat is deleted too."),
                      (3, "3 saved Ask Witly answers based on this chat are deleted too.")] as [(count: Int, sentence: String?)], [0, 12])
    func howManySavedAnswersGo(answers: (count: Int, sentence: String?), things: Int) {
        let check = WitlyForgetCheck(code: "1", things: things, askAnswers: answers.count)
        let words = WitlyTurnOffWords(phase: .ready(check))
        #expect(words.answers == answers.sentence)
        #expect(check.answersWithOff == answers.sentence)
        #expect(words.goes.isEmpty, "Without anything else there is no list")
        #expect(words.button == .turnOff(deletes: answers.count > 0 || things > 0))
        // A conversation can end though no saved answer goes.
        #expect(words.after.first == "Ask Witly conversations that used this chat, or may have, end for good.")
    }
    
    @Test
    func whereNothingIsDeletedNothingSaysSo() {
        let words = WitlyTurnOffWords(phase: .ready(.init(code: "1")))
        #expect(words.learned == nil)
        #expect(words.goes.isEmpty)
        #expect(words.answers == nil)
        #expect(words.button == .turnOff(deletes: false))
    }
    
    @Test
    func whileItIsTurnedOffTheWordsStay() {
        let check = WitlyForgetCheck(code: "1", things: 2)
        #expect(WitlyTurnOffWords(phase: .forgetting(check)) == WitlyTurnOffWords(phase: .ready(check)))
    }
    
    @Test("Nothing can be confirmed before the user has seen what goes")
    func nothingToConfirmYet() {
        #expect(WitlyTurnOffWords(phase: .checking).button == nil)
        #expect(WitlyTurnOffWords(phase: .failed(.nothingDone, confirmed: nil)).button == .tryAgain)
    }
    
    @Test
    func aFailureSaysWhatIsKnown() {
        let check = WitlyForgetCheck(code: "1", things: 2)
        func words(_ failure: WitlyKnowsForgetModel.Failure, _ confirmed: WitlyForgetCheck?) -> [String] {
            let words = WitlyTurnOffWords(phase: .failed(failure, confirmed: confirmed))
            return [words.title] + words.before + [words.dismissTitle]
        }
        #expect(words(.nothingDone, nil) == ["Couldn’t check what goes with it", "Nothing has been forgotten.", "Keep Witly on"])
        #expect(words(.nothingDone, check) == ["Couldn’t turn Witly off", "It’s still on in this chat.", "Keep Witly on"])
        #expect(words(.offline, nil) == ["No signal", "This needs a connection.", "Keep Witly on"])
        // It may be off already, so nothing promises that it stays on.
        #expect(words(.unconfirmed, check) == ["Couldn’t confirm this", "Witly may or may not be off in this chat. Try again to make sure.", "Close"])
    }
}

// MARK: - Where the buttons stand

extension WitlyTurnOffTests {
    nonisolated enum Check: CaseIterable {
        case off
        case forget
    }
    
    @Test("At the accessibility sizes nobody can delete before the text has come by, and otherwise the buttons stay in view",
          arguments: Check.allCases, [DynamicTypeSize.large, .xxxLarge, .accessibility5])
    func redButton(check: Check, size: DynamicTypeSize) async throws {
        let shown = try await Shown(check, size: size)
        defer { shown.end() }
        // One that is further down may not be told of.
        let top = shown.confirm?.accessibilityFrame.minY ?? .infinity
        #expect((top < shown.window.bounds.maxY) == !size.isAccessibilitySize)
    }
    
    /// As an iPhone SE on its side, at the usual text size. `WitlyInChatUITests` turns a real one.
    @Test(arguments: Check.allCases)
    func onItsSideTheButtonsScrollToo(check: Check) async throws {
        let shown = try await Shown(check, size: .large, onItsSide: .init(width: 667, height: 375))
        defer { shown.end() }
        let end = shown.keep?.accessibilityFrame.maxY ?? .infinity
        #expect(end > shown.window.frame.maxY + 1, "The last button is further down")
    }
    
    @Test
    func onItsSideTheButtonsStayWhereAllOfItFits() async throws {
        let shown = try await Shown(.off, size: .large, onItsSide: .init(width: 667, height: 640))
        defer { shown.end() }
        let end = try #require(shown.keep).accessibilityFrame.maxY
        #expect(end <= shown.window.frame.maxY + 0.5)
        #expect(end > shown.window.frame.maxY - 60, "At the lower edge, and not right below the text")
        #expect(shown.confirm != nil)
    }
    
    /// The check in a window, once it says what goes.
    private final class Shown {
        private struct NothingToConfirm: Error { }
        
        let window: UIWindow
        private let title: String
        private let keepTitle: String
        /// Until the end, or SwiftUI tells of no button.
        private let automation: WitlyTestAutomation
        
        var confirm: NSObject? {
            window.accessibleButton(title)
        }
        
        var keep: NSObject? {
            window.accessibleButton(keepTitle)
        }
        
        /// - Parameter side: the size of an iPhone on its side.
        init(_ check: Check, size: DynamicTypeSize, onItsSide side: CGSize? = nil) async throws {
            let model: WitlyKnowsForgetModel
            let view: AnyView
            switch check {
            case .off:
                model = WitlyKnows.preview(service: .samples).loader.turnOffModel(roomID: "!sam:example.com")
                view = AnyView(WitlyTurnOffSheet(model: model, lock: nil))
                title = UntranslatedL10n.screenWitlyOffConfirm
                keepTitle = UntranslatedL10n.screenWitlyOffKeep
            case .forget:
                model = WitlyKnowsForgetModel(roomID: "!sam:example.com", chatName: "Sam", line: nil, service: WitlyPreviewContextService.samples)
                view = AnyView(WitlyKnowsForgetScreen(model: model, lock: nil))
                title = UntranslatedL10n.screenWitlyKnowsForgetEverything
                keepTitle = UntranslatedL10n.screenWitlyKnowsForgetKeep
            }
            window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
            if let side {
                window.frame = .init(origin: .zero, size: side)
                window.traitOverrides.verticalSizeClass = .compact
            }
            window.rootViewController = UIHostingController(rootView: view.environment(\.witlyShowsNewKnows, true).dynamicTypeSize(size))
            automation = try WitlyTestAutomation()
            window.isHidden = false
            
            for _ in 0..<300 where model.phase == .checking {
                try await Task.sleep(for: .milliseconds(10))
            }
            guard case .ready = model.phase else {
                end()
                throw NothingToConfirm()
            }
            // Until the text stands.
            try await Task.sleep(for: .milliseconds(500))
        }
        
        func end() {
            automation.end()
            window.isHidden = true
        }
    }
}

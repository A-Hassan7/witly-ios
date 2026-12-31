//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// What the question before Witly is turned off says, in the new look. `WitlyKnowsOffTests` has what it does.
@MainActor
struct WitlyTurnOffTests {
    @Test
    func whatWitlyLearnedIsOneSentenceInPlaceOfTheList() {
        let words = WitlyTurnOffWords(phase: .ready(.init(code: "1", things: 23, media: ["photo": 3], aboutYou: 2, askAnswers: 1)))
        #expect(words.title == "Turn Witly off in this chat?")
        #expect(words.before == ["Witly stops reading this chat. No suggested replies, and Ask Witly won’t use it."])
        #expect(words.learned == "The 23 things Witly learned here are deleted, with everything made from them.")
        #expect(words.goes.isEmpty)
        #expect(words.after == ["Some older Ask Witly answers may still mention it.",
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
        #expect(words.goes == ["What it noted about 3 photos", "1 saved Ask Witly answer", "2 lines about you"])
        #expect(words.button == .turnOff(deletes: true))
    }
    
    @Test
    func whereNothingIsDeletedNothingSaysSo() {
        let words = WitlyTurnOffWords(phase: .ready(.init(code: "1")))
        #expect(words.learned == nil)
        #expect(words.goes.isEmpty)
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

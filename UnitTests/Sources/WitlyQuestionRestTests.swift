//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

/// When our question card takes a tap. Each time is in milliseconds.
struct WitlyQuestionRestTests {
    private let rest = WitlyQuestionRest()
    private let start = ContinuousClock.now
    
    @Test("The second of two slow taps doesn't answer the question that the first one opened",
          arguments: [(0, false), (500, false), (650, false), (699, false), (700, true), (5000, true)] as [(Int, Bool)])
    func firstAnswer(at time: Int, isTaken: Bool) {
        rest.opened(at: start)
        #expect(tapIsTaken(at: time) == isTaken)
    }
    
    @Test("A tap that isn't taken starts the time again, from when the finger went down")
    func startsAgain() {
        rest.opened(at: start)
        let taken = [500, 1100, 1799, 2499].map { tapIsTaken(at: $0) }
        #expect(taken == [false, false, false, true])
    }
    
    @Test("A card that appears again doesn't start anew")
    func opensOnce() {
        rest.opened(at: start)
        rest.opened(at: moment(600))
        #expect(tapIsTaken(at: 700))
    }
    
    @Test("A keyboard and VoiceOver answer at once, and what was chosen is done at once")
    func withoutAFinger() {
        rest.opened(at: start)
        let isTaken = rest.takesAnswer(at: start)
        #expect(isTaken)
        rest.answered(at: start)
        #expect(rest.left(at: start) == nil)
    }
    
    @Test("After an answer its place takes every tap for as long")
    func afterAnAnswer() {
        answer(at: 1000)
        #expect(rest.left(at: moment(1000)) == .milliseconds(700))
        #expect(rest.left(at: moment(1650)) == .milliseconds(50))
        #expect(rest.left(at: moment(1700)) == nil)
    }
    
    @Test("A tap in that time starts it again", arguments: [500, 650])
    func tapAfterAnAnswer(at time: Int) {
        answer(at: 1000)
        touch(at: 1000 + time)
        #expect(rest.left(at: moment(1000 + time + 20)) == .milliseconds(680))
        // However often it is asked.
        #expect(rest.left(at: moment(1000 + time + 699)) == .milliseconds(1))
        #expect(rest.left(at: moment(1000 + time + 700)) == nil)
    }
    
    @Test("A scroll ends it at once")
    func scrollAfterAnAnswer() {
        answer(at: 1000)
        rest.finger.touched(at: 400, time: moment(1200))
        #expect(rest.left(at: moment(1210)) != nil)
        rest.finger.moved(to: 360)
        #expect(rest.left(at: moment(1220)) == nil)
    }
    
    private func moment(_ time: Int) -> ContinuousClock.Instant {
        start + .milliseconds(time)
    }
    
    private func touch(at time: Int) {
        rest.finger.touched(at: 400, time: moment(time))
        rest.finger.lifted(at: moment(time))
    }
    
    private func tapIsTaken(at time: Int) -> Bool {
        touch(at: time)
        return rest.takesAnswer(at: moment(time))
    }
    
    /// By a tap, on a card that has been open for long enough.
    private func answer(at time: Int) {
        rest.opened(at: start)
        let isTaken = tapIsTaken(at: time)
        #expect(isTaken)
        rest.answered(at: moment(time))
    }
}

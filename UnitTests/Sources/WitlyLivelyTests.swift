//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import SwiftUI
import Testing

@Suite("How the mascot in the message field moves")
struct WitlyLivelyScoreTests {
    @Test("Each movement takes as long as drawn, with every mascot", arguments: [(WitlyLivelyMoment.entry, 0.84), (.arrival, 0.62), (.typing, 0.56), (.ready, 0.64), (.thinking, 0.84),
                                                                                 (.tap, 0.51), (.hold, 0.97), (.sent, 0.61), (.quiet, 1.48)])
    func duration(moment: WitlyLivelyMoment, duration: TimeInterval) throws {
        for mascot in WitlyMascot.allCases {
            let score = try #require(mascot.lively.scores[moment])
            #expect(abs(score.duration - duration) < 0.0001)
            let dub = try #require(WitlyLively.dub.scores[moment])
            #expect(score.keys.map(\.at) == dub.keys.map(\.at))
            #expect(score.keys.map(\.pose.face) == dub.keys.map(\.pose.face), "only the poses differ")
        }
    }
    
    @Test("Every key is reached, and between two keys it is slow at both ends")
    func poses() throws {
        let tap = try #require(WitlyLively.dub.scores[.tap])
        for key in tap.keys {
            let pose = tap.pose(at: key.at / 1000)
            #expect(abs(pose.y - key.pose.y) < 0.0001)
            #expect(abs(pose.width - key.pose.width) < 0.0001)
            #expect(abs(pose.height - key.pose.height) < 0.0001)
        }
        // A quarter of the way from 1.9 to -6, eased: 0.25² × (3 − 0.5).
        let quarter = tap.pose(at: 0.095 + 0.035)
        #expect(abs(quarter.y - (1.9 - 7.9 * 0.15625)) < 0.0001)
        #expect(tap.pose(at: 60) == tap.end)
    }
    
    @Test("The face changes in the middle of a part")
    func faces() throws {
        let tap = try #require(WitlyLively.dub.scores[.tap])
        #expect(tap.pose(at: 0.040).face == .rest)
        #expect(tap.pose(at: 0.050).face == .press)
        #expect(tap.pose(at: 0.160).face == .press)
        #expect(tap.pose(at: 0.170).face == .happy)
    }
    
    @Test("While it is held it stays down", arguments: [(WitlyMascot.dub, 2.6), (.bloom, 1.7), (.kit, 1.8), (.mochi, 2.2)])
    func plateau(mascot: WitlyMascot, y: Double) throws {
        let hold = try #require(mascot.lively.scores[.hold])
        #expect(hold.pose(at: 0.2) == hold.pose(at: 0.4))
        #expect(hold.pose(at: 0.4).y == y)
        #expect(hold.keys.contains { $0.at / 1000 == WitlyLivelyDirector.holdTime })
    }
    
    @Test("The three dots jump one after the other, and then nothing moves")
    func dots() {
        for index in 0..<3 {
            let highest = WitlyLivelyDots.pose(at: 0.25 + Double(index) * 0.18)
            #expect(abs(highest.dots[index] - 7) < 0.0001)
            #expect(highest.face == .dots)
        }
        #expect(WitlyLivelyDots.pose(at: 0).dots == [0, 0, 0])
        #expect(WitlyLivelyDots.pose(at: WitlyLivelyDots.duration).dots.allSatisfy { abs($0) < 0.0001 })
        #expect(WitlyLivelyDots.pose(at: 1).dots == [0, 0, 0])
        #expect(abs(WitlyLivelyDots.duration - 0.86) < 0.0001)
        #expect(WitlyLivelyDots.interval == 2.5)
    }
    
    @Test("Each mascot has every movement, still face and face", arguments: WitlyMascot.allCases)
    func isComplete(mascot: WitlyMascot) {
        let lively = mascot.lively
        #expect(Set(lively.scores.keys) == Set(WitlyLivelyMoment.allCases))
        #expect(Set(lively.stillFaces.keys) == Set(WitlyLivelyMoment.allCases))
        #expect(Set(lively.faces.keys) == Set(WitlyLivelyFace.allCases).subtracting([.dots, .dot1, .dot2, .dot3]))
        for score in lively.scores.values {
            #expect(score.keys.first?.at == 0)
            #expect(score.keys.map(\.at) == score.keys.map(\.at).sorted())
        }
    }
    
    @Test("The card comes at the top of the hop", arguments: [(WitlyMascot.dub, -7.0), (.bloom, -6), (.kit, -7.5), (.mochi, -5)])
    func cardDelay(mascot: WitlyMascot, y: Double) throws {
        let ready = try #require(mascot.lively.scores[.ready])
        #expect(abs(ready.pose(at: WitlyTokens.Motion.cardDelay).y - y) < 0.0001)
        #expect(ready.keys.map(\.pose.y).min() == y)
    }
    
    @Test("With Reduce Motion each movement has the still face of the design")
    func stillFaces() {
        #expect(WitlyLively.dub.stillFaces == [.entry: .look, .arrival: .up, .typing: .left, .ready: .wink, .thinking: .dots, .tap: .wink,
                                               .hold: .up, .sent: .smile, .quiet: .sleep])
        for lively in [WitlyLively.bloom, .kit, .mochi] {
            #expect(lively.stillFaces[.sent] == .happy)
            #expect(lively.stillFaces.filter { $0.key != .sent } == WitlyLively.dub.stillFaces.filter { $0.key != .sent })
        }
    }
    
    @Test("Every face looks different", arguments: WitlyMascot.allCases)
    @MainActor
    func pictures(mascot: WitlyMascot) throws {
        var pictures = Set<Data>()
        for face in WitlyLivelyFace.allCases {
            let drawing = WitlyLivelyDrawing(mascot: mascot, lively: mascot.lively, pose: .init(face), bodyColor: .orange, faceColor: .black, size: 100)
            let renderer = ImageRenderer(content: Canvas { drawing.draw(in: $0, canvas: $1) }.frame(width: 190, height: 190))
            try pictures.insert(#require(renderer.uiImage?.pngData()))
        }
        #expect(pictures.count == WitlyLivelyFace.allCases.count)
    }
    
    @Test("The mascot can leave the field at the top, and nothing else can")
    func clip() {
        let field = CGRect(x: 0, y: 0, width: 200, height: 44)
        let clip = WitlyChatFieldClip(cornerRadius: 22, hasMascot: true).path(in: field)
        #expect(clip.contains(.init(x: 172, y: -5)))
        #expect(clip.contains(.init(x: 198, y: 2)))
        #expect(!clip.contains(.init(x: 100, y: -5)))
        #expect(!clip.contains(.init(x: 1, y: 1)))
        #expect(!clip.contains(.init(x: 199, y: 43)))
        #expect(!WitlyChatFieldClip(cornerRadius: 22, hasMascot: false).path(in: field).contains(.init(x: 172, y: -5)))
    }
}

@Suite("Which movement the mascot in the message field makes")
final class WitlyLivelyDirectorTests {
    private var date = Date(timeIntervalSinceReferenceDate: 0)
    private var isCovered = false
    
    @Test("It breathes once when the chat opens, and not again when a page over it closes")
    func entry() {
        let director = makeDirector()
        director.appeared(.dub, in: .init())
        #expect(moment(of: director) == .entry)
        director.disappeared()
        #expect(!director.isMoving)
        director.appeared(.dub, in: .init())
        #expect(!director.isMoving)
        #expect(face(of: director) == .rest)
    }
    
    @Test("Nothing moves before it is there, or once it has gone")
    func hidden() {
        let director = makeDirector()
        director.messageArrived()
        director.fingerDown()
        director.tapped()
        #expect(!director.isMoving)
        director.appeared(.dub, in: .init(jobs: ["round"]))
        director.disappeared()
        director.suggestionsArrived()
        #expect(!director.isMoving)
        #expect(face(of: director) == .dots)
    }
    
    @Test("The old view goes after the new one has come, as when the text size changes")
    func otherView() {
        let director = makeDirector()
        director.appeared(.dub, in: .init(), view: "field")
        director.appeared(.dub, in: .init(), view: "row")
        director.disappeared(view: "field")
        director.messageArrived()
        #expect(moment(of: director) == .arrival)
    }
    
    @Test("Messages less than two seconds apart are one")
    func burst() {
        let director = openedDirector()
        director.messageArrived()
        #expect(moment(of: director) == .arrival)
        director.messageSent()
        date += 1.9
        director.messageArrived()
        #expect(moment(of: director) == .sent)
        date += 1.9
        director.messageArrived()
        #expect(moment(of: director) == .sent, "the group goes on")
        date += 2
        director.messageArrived()
        #expect(moment(of: director) == .arrival)
    }
    
    @Test("The first letter of a draft moves it once")
    func typing() {
        let director = openedDirector()
        director.textChanged(isFirst: true, isEmpty: false)
        #expect(moment(of: director) == .typing)
        director.messageArrived()
        date += 5
        director.textChanged(isFirst: false, isEmpty: false)
        #expect(moment(of: director) == .arrival, "not the first letter")
    }
    
    @Test("A new draft right after the last change doesn't count, but one after a message was sent does")
    func typingAgain() {
        let director = openedDirector()
        director.textChanged(isFirst: true, isEmpty: false)
        date += 0.5
        director.textChanged(isFirst: false, isEmpty: true)
        #expect(!director.isMoving)
        date += 1
        director.textChanged(isFirst: true, isEmpty: false)
        #expect(!director.isMoving)
        
        director.messageSent()
        date += 0.5
        director.textChanged(isFirst: true, isEmpty: false)
        #expect(moment(of: director) == .typing)
    }
    
    @Test("Fast typing stops everything until a pause")
    func fastTyping() async throws {
        let director = openedDirector(times: .init(pause: 0.05))
        director.textChanged(isFirst: true, isEmpty: false)
        director.changed(to: .init(hasDraft: true))
        date += 0.18
        director.textChanged(isFirst: false, isEmpty: false)
        #expect(!director.isMoving)
        #expect(face(of: director) == .soft)
        director.messageArrived()
        #expect(!director.isMoving)
        
        try await Task.sleep(for: .seconds(0.2))
        date += 3
        director.messageArrived()
        #expect(moment(of: director) == .arrival)
    }
    
    @Test("Each request and each creation opens with a movement, and then only the dots jump")
    func thinking() async throws {
        let director = openedDirector()
        director.changed(to: .init(jobs: ["round"]))
        #expect(moment(of: director) == .thinking)
        try await waitUntil { if case .dots = director.show { true } else { false } }
        #expect(face(of: director) == .dots)
        try await waitUntil { !director.isMoving }
        
        director.changed(to: .init(jobs: ["round", "creation 1"]))
        #expect(moment(of: director) == .thinking)
        director.changed(to: .init(jobs: ["creation 1"]))
        try await waitUntil { if case .dots = director.show { true } else { false } }
        director.changed(to: .init())
        #expect(!director.isMoving, "the last one is done")
        #expect(face(of: director) == .rest)
    }
    
    @Test("What was being made already when the chat opened has no opening")
    func thinkingOnEntry() async throws {
        let director = openedDirector(in: .init(jobs: ["creation 1"]))
        #expect(moment(of: director) == .entry)
        try await waitUntil { if case .dots = director.show { true } else { false } }
    }
    
    @Test("Suggestions end in a wink that stays while they are there")
    func ready() async throws {
        let director = openedDirector(in: .init(jobs: ["round"]))
        director.suggestionsArrived()
        #expect(moment(of: director) == .ready)
        director.changed(to: .init(hasIdea: true))
        #expect(moment(of: director) == .ready)
        try await waitUntil { !director.isMoving }
        #expect(face(of: director) == .wink)
        director.changed(to: .init())
        #expect(face(of: director) == .rest)
    }
    
    @Test("A tap goes on from the press, at most from its lowest point", arguments: [(0.04, 0.04), (0.3, 0.095)])
    func tap(pressed: TimeInterval, offset: TimeInterval) {
        let director = openedDirector()
        director.fingerDown()
        #expect(moment(of: director) == .hold)
        date += pressed
        director.fingerLifted()
        director.tapped()
        guard case .moving(.tap, _, let start) = director.show else {
            Issue.record("no tap")
            return
        }
        #expect(abs(start - offset) < 0.0001)
    }
    
    @Test("A tap that shows an idea ends in a wink that stays")
    func tapShows() async throws {
        let director = openedDirector()
        director.tapped()
        director.changed(to: .init(hasIdea: true))
        try await waitUntil { !director.isMoving }
        #expect(face(of: director) == .wink)
        #expect(director.pose(at: date + 60).face == .wink)
    }
    
    @Test("A tap that puts it away ends at rest, without a wink on the way", arguments: [(false, WitlyLivelyFace.rest), (true, .soft)])
    func tapPutsAway(hasDraft: Bool, last: WitlyLivelyFace) async throws {
        let director = openedDirector(in: .init(hasIdea: true, hasDraft: hasDraft))
        director.tapped(showsIdea: false)
        #expect(director.pose(at: date + 0.235).face == .happy)
        #expect(director.pose(at: date + 0.5).face == last)
        director.changed(to: .init(hasDraft: hasDraft))
        try await waitUntil { !director.isMoving }
        #expect(face(of: director) == last)
        
        director.reducesMotion = true
        director.tapped(showsIdea: false)
        #expect(face(of: director) == last)
        director.tapped()
        #expect(face(of: director) == .wink, "the next one has its own face")
    }
    
    @Test("A tap that brings no idea, as without credits, leaves no wink", arguments: [false, true], [false, true])
    func tapWithoutIdea(reducesMotion: Bool, isExpected: Bool) async throws {
        let director = openedDirector()
        director.reducesMotion = reducesMotion
        director.tapped(showsIdea: isExpected)
        if !isExpected {
            #expect(director.pose(at: date + 0.5).face == .rest)
        }
        try await waitUntil { !director.isMoving && self.face(of: director) == .rest }
    }
    
    @Test("The wink ends as soon as no idea waits", arguments: [false, true])
    func ideaGone(reducesMotion: Bool) async throws {
        let director = openedDirector(in: .init(hasIdea: true))
        director.reducesMotion = reducesMotion
        director.tapped()
        try await waitUntil { !director.isMoving }
        #expect(face(of: director) == .wink)
        director.changed(to: .init())
        #expect(face(of: director) == .rest)
    }
    
    @Test("It moves again as soon as the chat is back at its end")
    func backAtTheEnd() {
        let director = openedDirector()
        director.isReading = true
        director.messageSent()
        #expect(!director.isMoving)
        director.isReading = false
        director.messageSent()
        #expect(moment(of: director) == .sent)
        
        director.isReading = true
        director.changed(to: .init(jobs: ["round"]))
        #expect(!director.isMoving)
        director.isReading = false
        #expect(director.isMoving, "the dots go on at once")
    }
    
    @Test("Without a finger the tap has all of its movement")
    func tapWithoutFinger() {
        let director = openedDirector()
        director.tapped()
        #expect(director.show == .moving(.tap, start: date, offset: 0))
    }
    
    @Test("It stays down until the menu opens, and then hops and looks up")
    func hold() async throws {
        let director = openedDirector()
        director.fingerDown()
        try await waitUntil { !director.isMoving }
        #expect(face(of: director) == .press)
        director.held()
        #expect(director.show == .moving(.hold, start: date, offset: WitlyLivelyDirector.holdTime))
        // The menu can be a sheet, which covers the chat.
        isCovered = true
        director.changed(to: .init(isMenuShown: true))
        #expect(moment(of: director) == .hold)
        try await waitUntil { !director.isMoving }
        #expect(face(of: director) == .up)
        director.changed(to: .init())
        #expect(face(of: director) == .rest)
    }
    
    @Test("A finger that moves away lets it up again")
    func cancelledPress() async throws {
        let director = openedDirector()
        director.fingerDown()
        director.pressCancelled()
        #expect(!director.isMoving)
        #expect(face(of: director) == .rest)
        
        director.fingerDown()
        director.fingerLifted()
        try await waitUntil { !director.isMoving }
        #expect(face(of: director) == .rest)
    }
    
    @Test("Nothing moves behind another app, further up in the chat or under a sheet")
    func suspended() {
        let director = openedDirector(in: .init(jobs: ["round"]))
        director.isActive = false
        #expect(!director.isMoving)
        #expect(face(of: director) == .dots)
        director.isActive = true
        #expect(director.isMoving)
        
        director.isReading = true
        #expect(!director.isMoving)
        director.messageArrived()
        #expect(!director.isMoving)
        director.isReading = false
        #expect(director.isMoving)
        
        isCovered = true
        date += 5
        director.messageArrived()
        #expect(!director.isMoving)
    }
    
    @Test("After a while without anything it yawns once, until something happens")
    func quiet() async throws {
        let director = openedDirector(times: .init(quiet: 0.05))
        try await waitUntil { self.moment(of: director) == .quiet }
        try await waitUntil { !director.isMoving }
        #expect(face(of: director) == .soft)
        try await Task.sleep(for: .seconds(0.2))
        #expect(!director.isMoving, "only once")
        director.somethingHappened()
        #expect(face(of: director) == .rest)
        try await waitUntil { self.moment(of: director) == .quiet }
    }
    
    @Test("Slow writing wakes it, also in the middle of the yawn", arguments: [false, true])
    func wakesForText(isYawning: Bool) async throws {
        let director = openedDirector(times: .init(quiet: 0.05), in: .init(hasDraft: true))
        try await waitUntil { self.moment(of: director) == .quiet }
        if !isYawning {
            try await waitUntil { !director.isMoving }
        }
        date += 20
        director.textChanged(isFirst: false, isEmpty: false)
        #expect(!director.isMoving)
        #expect(director.pose(at: date + 5).face == .soft)
        #expect(director.show == .still(.init(.soft)), "not the pose of its sleep")
        try await waitUntil { self.moment(of: director) == .quiet }
    }
    
    @Test("It doesn't yawn beside an idea, a menu or while something is made", arguments: [
        WitlyLivelyDirector.Situation(hasIdea: true), .init(isMenuShown: true), .init(jobs: ["round"])
    ])
    func notQuiet(situation: WitlyLivelyDirector.Situation) async throws {
        let director = openedDirector(times: .init(quiet: 0.05), in: situation)
        for _ in 0..<20 {
            try await Task.sleep(for: .seconds(0.02))
            #expect(moment(of: director) != .quiet)
        }
    }
    
    @Test("With Reduce Motion every change is one still face, and the dots stay down")
    func reduceMotion() async throws {
        let director = makeDirector()
        director.reducesMotion = true
        director.appeared(.dub, in: .init())
        #expect(face(of: director) == .look)
        director.messageArrived()
        #expect(face(of: director) == .up)
        director.messageSent()
        #expect(face(of: director) == .smile)
        director.fingerDown()
        #expect(face(of: director) == .press)
        director.held()
        #expect(face(of: director) == .up)
        director.tapped()
        #expect(face(of: director) == .wink)
        director.changed(to: .init(jobs: ["round"]))
        #expect(face(of: director) == .dots)
        director.suggestionsArrived()
        director.changed(to: .init(hasIdea: true))
        #expect(face(of: director) == .wink)
        try await Task.sleep(for: .seconds(0.1))
        #expect(!director.isMoving)
    }
    
    @Test("What it stands for while it is still")
    func situations() {
        typealias Situation = WitlyLivelyDirector.Situation
        #expect(Situation().face == .rest)
        #expect(Situation(hasDraft: true).face == .soft)
        #expect(Situation(hasIdea: true, hasDraft: true).face == .wink)
        #expect(Situation(isMenuShown: true, hasIdea: true).face == .up)
        #expect(Situation(jobs: ["round"], isMenuShown: true, hasIdea: true).face == .dots)
    }
    
    // MARK: - The card
    
    @Test("The card tells it of drafts, ideas and the place in the chat")
    @MainActor
    func card() {
        let composer = ComposerToolbarViewModel.mock()
        let card = WitlyIdeaCard(composer: composer.context, undoStay: .seconds(3600))
        card.lively.appeared(.dub, in: .init())
        
        card.roundStarted(isAsked: false, isForNews: true)
        card.ideaArrived()
        #expect(moment(of: card.lively) == .ready)
        
        #expect(!card.hasDraft)
        composer.context.plainComposerText = .init(string: "O")
        #expect(moment(of: card.lively) == .typing)
        #expect(card.hasDraft)
        
        card.ideaArrived()
        #expect(moment(of: card.lively) == .typing, "beside a draft only the face changes")
        
        card.isChatAtBottom = false
        #expect(!card.lively.isMoving)
        card.isChatAtBottom = true
        card.use("On my way")
        #expect(moment(of: card.lively) == .typing)
        
        #expect(!card.hasJustSent)
        composer.context.plainComposerText = .init(string: "")
        #expect(card.hasJustSent)
        #expect(!card.hasDraft)
    }
    
    // MARK: - Private
    
    private func makeDirector(times: WitlyLivelyDirector.Times = .init()) -> WitlyLivelyDirector {
        let director = WitlyLivelyDirector(times: times) { [unowned self] in date }
        director.isCovered = { [unowned self] in isCovered }
        return director
    }
    
    private func openedDirector(times: WitlyLivelyDirector.Times = .init(), in situation: WitlyLivelyDirector.Situation = .init()) -> WitlyLivelyDirector {
        let director = makeDirector(times: times)
        director.appeared(.dub, in: situation)
        return director
    }
    
    private func moment(of director: WitlyLivelyDirector) -> WitlyLivelyMoment? {
        if case .moving(let moment, _, _) = director.show { moment } else { nil }
    }
    
    private func face(of director: WitlyLivelyDirector) -> WitlyLivelyFace {
        director.pose(at: date).face
    }
    
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}

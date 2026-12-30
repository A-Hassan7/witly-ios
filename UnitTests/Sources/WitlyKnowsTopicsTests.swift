//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

@MainActor
struct WitlyKnowsTopicsTests {
    // MARK: - Widgets
    
    @Test
    func someoneKnownWellHasThreeBoxesBesidesTheUsersWords() async {
        let sam = await page("!sam:example.com")
        
        #expect(sam.widgets.map(\.kind) == [.talk, .jokes, .happened])
        guard case .chips(let words, _) = sam.widgets[0], case .highlight(_, let joke) = sam.widgets[1],
              case .timeline(let latest) = sam.widgets[2] else { Issue.record("Not the right boxes"); return }
        #expect(words == ["Quick", "Warm", "Teasing"])
        #expect(joke.title == "The great paper heist")
        // Only what has a date, the latest first.
        #expect(latest.map(\.title) == ["Sam borrowed your drill", "You picked up a parcel"])
        #expect(sam.everythingCount == 12)
        
        // The same the next time, also when the user's words are gone.
        #expect(await page("!sam:example.com").widgets == sam.widgets)
        #expect(await page("!sam:example.com", notes: []).widgets == sam.widgets)
    }
    
    @Test
    func someoneNewHasOnlyWhatThereIs() async {
        let priya = await page("!priya:example.com")
        #expect(priya.widgets.map(\.kind) == [.relationship])
        // A guess isn't who they are.
        #expect(priya.subtitle == "Instagram")
        // The box shows all there is.
        #expect(priya.everythingCount == nil)
        
        let alex = await page("!new:example.com")
        #expect(alex.widgets.isEmpty)
        #expect(alex.everythingCount == nil)
    }
    
    @Test
    func aGroupStartsWithItsPeople() async {
        let group = await page("!football:example.com")
        #expect(group.widgets.map(\.kind) == [.people, .group, .happened])
        #expect(group.widgets.first == .people)
        #expect(group.everythingCount == 3)
        
        // Its people are known without Witly knowing anything.
        #expect(await page("!football:example.com", briefs: [:]).widgets == [.people])
    }
    
    @Test
    func theUsersPageHasTheSameParts() async {
        let you = await page(nil)
        #expect(you.subtitle == "Your own page")
        #expect(you.widgets.map(\.kind) == [.talk, .me, .happened])
        #expect(you.everythingCount == 5)
    }
    
    @Test
    func notesWithoutTitlesFallBackToTheirText() async {
        let mum = await page("!mum:example.com")
        
        #expect(mum.subtitle == "WhatsApp")
        #expect(mum.widgets.map(\.kind) == [.relationship, .talk, .happened])
        guard case .highlight(.talk, let tone) = mum.widgets[1], case .timeline(let latest) = mum.widgets[2] else { Issue.record("Not the right boxes"); return }
        #expect(tone.headline.hasPrefix("Long, warm messages"))
        // Without dates it's the end of the history, which the backend writes oldest first.
        #expect(latest.map(\.text.localizedLowercase).first?.hasPrefix("5 december") == true)
        #expect(latest.count == 2)
    }
    
    @Test
    func onlyGuessesAreShownAsGuesses() async {
        let guess = WitlyContextLine(title: "Neighbour", text: "Lives next door", isGuess: true)
        let page = await page("!jo:example.com", briefs: ["!jo:example.com": .init(sections: ["relationship": [guess], "tone": [guess]])])
        
        #expect(page.subtitle == "WhatsApp")
        #expect(page.widgets.count == 2)
        #expect(page.widgets.flatMap(\.lines).map(\.isGuess) == [true, true])
    }
    
    @Test
    func somethingSureComesBeforeAGuess() {
        let card = card(["in_jokes": [.init(title: "Maybe", text: "a", isGuess: true), .init(title: "Sure", text: "b")]])
        #expect(WitlyKnowsWidget.widgets(for: card).flatMap(\.lines).map(\.title) == ["Sure"])
        // Only the first line says who someone is, even when a later one is certain.
        let relationship = self.card(["relationship": [.init(title: "Maybe", text: "a", isGuess: true), .init(title: "Sure", text: "b")]])
        #expect(relationship.role == nil)
    }
    
    @Test
    func thereAreNeverMoreThanThreeBesidesTheUsersWords() {
        let all = ["relationship", "group", "members", "tone", "me", "history", "in_jokes", "open", "new_section"]
        let card = card(.init(uniqueKeysWithValues: all.map { ($0, [.init(text: $0)]) }))
        
        #expect(WitlyKnowsWidget.widgets(for: card).map(\.kind) == [.talk, .jokes, .happened])
        #expect(WitlyKnowsWidget.widgets(for: card, isGroup: true, hasPeople: true).map(\.kind) == [.people, .group, .happened])
        #expect(WitlyKnowsWidget.widgets(for: .init()).isEmpty)
    }
    
    // MARK: - Topics
    
    @Test
    func looseEndsAreWithWhatHappenedAndNothingIsLeftOut() {
        let card = card(["open": [.init(text: "Might owe you")], "history": [.init(text: "Old"), .init(text: "New")], "new_section": [.init(text: "Surprise")],
                         "tone": []])
        #expect(card.topics.map(\.kind) == [.happened, .other])
        #expect(card.topics.first?.lines.map(\.text) == ["New", "Old", "Might owe you"])
        #expect(card.topics.last?.lines.map(\.text) == ["Surprise"])
    }
    
    @Test
    func datesComeFirstWithTheLatestOnTop() throws {
        func line(_ text: String, _ day: String?) -> WitlyContextLine {
            .init(text: text, date: day.flatMap(Date.init(witlyDay:)))
        }
        let card = card(["history": [line("a", "2026-09-18"), line("b", nil), line("c", "2026-11-14")], "open": [line("d", "2026-12-20")]])
        let topic = try #require(card.topics.first)
        #expect(topic.lines.map(\.text) == ["d", "c", "a", "b"])
        #expect(topic.latest.map(\.text) == ["d", "c"])
    }
    
    @Test
    func aTopicIsPreviewedInAFewWords() async {
        let topics = await page("!sam:example.com").card.topics
        #expect(topics.first { $0.kind == .jokes }?.preview == "The great paper heist")
        #expect(topics.first { $0.kind == .happened }?.preview.hasPrefix("Sam borrowed your drill, ") == true)
        #expect(topics.map { $0.kind.title(for: WitlyPreviewKnowsDirectory.samples.chat(roomID: "!sam:example.com")) }
            == ["You two", "How you talk", "In-jokes", "What’s happened", "You with Sam"])
    }
    
    // MARK: - Helpers
    
    private func card(_ sections: [String: [WitlyContextLine]]) -> WitlyKnowsCard {
        .init(topics: WitlyKnowsTopic.topics(of: .init(sections: sections), about: .chat(roomID: "!a:b")))
    }
    
    /// That of the user without a room.
    private func page(_ roomID: String?, notes: [WitlyContextNote]? = nil, briefs: [String: WitlyContextSections]? = nil) async -> WitlyKnowsCardModel {
        var service = WitlyPreviewContextService.samples
        service.notes = notes ?? service.notes
        service.briefs = briefs ?? service.briefs
        let loader = WitlyKnowsLoader(service: service, directory: WitlyPreviewKnowsDirectory.samples)
        let model = WitlyKnowsCardModel(subject: roomID.map { .chat(roomID: $0) } ?? .you, loader: loader)
        await model.load()
        return model
    }
}

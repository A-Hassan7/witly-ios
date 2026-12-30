//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import SwiftUI
import Testing

/// The new look of What Witly knows changes how it looks and some of its words, and nothing else.
@MainActor
struct WitlyKnowsLookTests {
    private let today = WitlyKnowsLook()
    private let new = WitlyKnowsLook(isNew: true, accent: .mint)
    private let priya = WitlyKnowsChat(id: "!priya:example.com", name: "Priya", avatar: .room(id: "!priya:example.com", name: "Priya", avatarURL: nil))
    private let team = WitlyKnowsChat(id: "!team:example.com", name: "Five-a-side", avatar: .room(id: "!team:example.com", name: nil, avatarURL: nil),
                                      isGroup: true, peopleCount: 7)
    private let kinds: [WitlyKnowsTopic.Kind] = [.relationship, .group, .people, .talk, .jokes, .happened, .me, .other]
    
    @Test
    func theAppShowsTodaysLookUntilItIsSwitchedOn() {
        #expect(!WitlyRedesign.showsKnows)
        #expect(!EnvironmentValues().witlyShowsNewKnows)
        #expect(EnvironmentValues().witlyKnowsLook == today)
    }
    
    @Test
    func todaysLookKeepsItsWordsAndColours() {
        for kind in kinds {
            for chat in [nil, priya, team] {
                #expect(today.title(of: kind, for: chat) == kind.title(for: chat))
            }
            #expect(today.style(of: kind).systemImage == kind.style.systemImage)
            #expect(today.style(of: kind).color == kind.style.color)
            #expect(today.style(of: kind).tint == kind.style.color.opacity(0.14))
        }
        #expect(today.guess == "guess")
        #expect(today.text(of: .saved) == "Saved.")
        #expect(today.describeTitle(for: team) == "Describe this group")
        #expect(today.ink == Color.compound.textPrimary)
        #expect(today.accentText == WitlyBrand.colorScheme.accentText)
        #expect(today.box == Color.compound.bgCanvasDefaultLevel1)
    }
    
    /// Letter for letter, with the drawing's apostrophes.
    @Test
    func theNewLookHasTheWordsOfTheDrawing() {
        #expect(new.title(of: .people, for: team) == "Who’s in it")
        #expect(new.title(of: .people, for: nil) == "Your people")
        #expect(new.title(of: .happened, for: priya) == "What’s happened")
        #expect(new.title(of: .happened, for: nil) == "What’s going on")
        #expect(new.title(of: .relationship, for: priya) == "You two")
        #expect(new.title(of: .talk, for: priya) == "How you talk")
        #expect(new.title(of: .jokes, for: priya) == "In-jokes")
        #expect(new.title(of: .me, for: priya) == "You with Priya")
        #expect(new.guess == "Guess")
        #expect(new.text(of: .saved) == "Saved")
        #expect(new.text(of: .forgotten) == WitlyKnowsCardModel.Message.forgotten.text)
        #expect(new.describeTitle(for: priya) == "Describe Priya")
        #expect(new.describeTitle(for: team) == "Describe Five-a-side")
        #expect(new.describeTitle(for: nil) == "Describe yourself")
    }
    
    @Test
    func largeTextIsNotCut() {
        #expect(new.lineLimit(2, at: .xxxLarge) == 2)
        #expect(new.lineLimit(2, at: .accessibility1) == nil)
        #expect(today.lineLimit(2, at: .accessibility5) == 2)
        #expect(new.subtitle("Close friend · WhatsApp", at: .large) == "Close friend · WhatsApp")
        #expect(new.subtitle("Close friend · WhatsApp", at: .accessibility5) == "Close friend\nWhatsApp")
        #expect(today.subtitle("Close friend · WhatsApp", at: .accessibility5) == "Close friend · WhatsApp")
    }
    
    @Test
    func nobodyIsOnThePageOfAGroupTwice() {
        func line(_ title: String?) -> WitlyKnowsLine {
            .init(id: title ?? "none", title: title, text: "Books the pitch")
        }
        let jo = WitlyKnowsChat(id: "!jo:example.com", name: "Jo", avatar: .room(id: "!jo:example.com", name: "Jo", avatarURL: nil))
        let people = WitlyKnowsPeople(talkMost: [.init(chat: priya, firstLine: "")], others: ["Jonah", "Tess Hall", "Tom Reed", "Tom West", "Zoë"])
        
        #expect(people.leavingOut(peopleIn: []) == people)
        #expect(people.leavingOut(peopleIn: [line("Tess"), line("zoe"), line(nil)]).others == ["Jonah", "Tom Reed", "Tom West"])
        // It could be either.
        #expect(people.leavingOut(peopleIn: [line("Tom")]) == people)
        #expect(people.leavingOut(peopleIn: [line("Tom West")]).others == ["Jonah", "Tess Hall", "Tom Reed", "Zoë"])
        // Two with the same name.
        let twins = WitlyKnowsPeople(others: ["Tess", "Tess", "Tess Hall"])
        #expect(twins.leavingOut(peopleIn: [line("Tess")]) == twins)
        // Those with a page of their own stay, as they lead to it.
        let withPages = WitlyKnowsPeople(talkMost: [.init(chat: priya, firstLine: "")], alsoHere: [.init(chat: jo, firstLine: "")], others: ["Tess"])
        let left = withPages.leavingOut(peopleIn: [line("Priya"), line("Jo"), line("Tess")])
        #expect(left.talkMost == withPages.talkMost)
        #expect(left.alsoHere == withPages.alsoHere)
        #expect(left.others.isEmpty)
    }
    
    /// It once compared everybody with everybody for each line, which would take minutes here.
    @Test
    func aLargeGroupIsQuick() {
        let people = WitlyKnowsPeople(others: (0..<5000).map { "Person\($0) Name" })
        let lines = (0..<500).map { WitlyKnowsLine(id: "\($0)", title: "person\($0)", text: "Books the pitch") }
        var left = people
        let duration = ContinuousClock().measure { left = people.leavingOut(peopleIn: lines) }
        
        #expect(left.others == Array(people.others.dropFirst(500)))
        #expect(duration < .seconds(2))
    }
    
    /// A chat that isn't in the inbox has none, and "Describe " alone says nothing.
    @Test
    func aChatWithoutANameIsNotNamed() {
        let unnamed = WitlyKnowsChat(id: "!x:example.com", name: "", avatar: .room(id: "!x:example.com", name: nil, avatarURL: nil), isGroup: true)
        #expect(new.describeTitle(for: unnamed) == "Describe this group")
    }
    
    @Test
    func theNewLookFollowsTheChosenColour() {
        #expect(Self.resolved(new.accentText) == Self.resolved(WitlyAccent.mint.text))
        #expect(Self.resolved(new.tint) == Self.resolved(WitlyAccent.mint.tint))
        #expect(Self.resolved(new.accentText) != Self.resolved(WitlyAccent.coral.text))
        #expect(Self.resolved(new.tint) != Self.resolved(WitlyAccent.coral.tint))
        #expect(new.fill == WitlyAccent.mint.fill)
        #expect(new.onFill == WitlyAccent.mint.onFill)
        // The topics keep theirs.
        #expect(new.style(of: .happened).color == WitlyTokens.Knows.jade)
        #expect(new.style(of: .happened).tint == WitlyTokens.Knows.jade.opacity(0.15))
    }
    
    /// In light and in dark. Two colours that differ between those are never equal themselves, even with the same values.
    private static func resolved(_ color: Color) -> [UIColor] {
        [.light, .dark].map { UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: $0)) }
    }
    
    #if DEBUG
    /// The pictures are compared with the drawing, so the made-up pages have to show what is drawn.
    @Test
    func theMadeUpPagesShowWhatIsDrawn() async {
        let knows = WitlyMadeUp.knows()
        func page(_ subject: WitlyKnowsSubject) async -> WitlyKnowsCardModel {
            let model = WitlyKnowsCardModel(subject: subject, loader: knows.loader, seen: knows.seen)
            await model.load()
            return model
        }
        
        let priya = await page(.chat(roomID: WitlyMadeUp.chats[0].id))
        #expect(priya.subtitle == "Close friend · WhatsApp")
        #expect(priya.widgets.map(\.kind) == [.talk, .jokes, .happened])
        #expect(priya.everythingCount == 11)
        #expect(priya.card.lines.filter(priya.isNew).map(\.title) == ["The six-minute solo"])
        
        let you = await page(.you)
        #expect(you.card.words.isEmpty && you.card.rules.isEmpty)
        #expect(you.everythingCount == 8)
        
        let team = await page(.chat(roomID: WitlyMadeUp.chat("Sunday five-a-side").id))
        #expect(team.widgets.map(\.kind) == [.people, .group, .happened])
        #expect(team.everythingCount == 3)
        #expect(team.peopleBesideLines == nil)
        await team.loadPeople()
        #expect(team.people?.others == ["Jonah", "Tess"])
        #expect(team.peopleBesideLines?.others == ["Jonah"])
        
        let off = await page(.chat(roomID: WitlyMadeUp.offChat.id))
        #expect(off.isOff)
        #expect(!off.hasUnusedWords)
        let offLong = WitlyKnowsCardModel(subject: off.subject, loader: WitlyMadeUp.knows(offWords: WitlyMadeUp.longOffWords).loader)
        await offLong.load()
        #expect(offLong.hasUnusedWords)
        
        let list = WitlyKnowsListModel(loader: knows.loader)
        await list.load()
        #expect(list.entries.map(\.chat.name) == ["Priya", "Flat 4 (no drama)", "Kofi", "Mum"])
        #expect(list.seeAllCount == 6)
        #expect(list.offChats.map(\.name) == ["Design team"])
    }
    #endif
}

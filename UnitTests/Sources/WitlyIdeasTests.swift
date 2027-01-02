//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
import SwiftUI
import Testing
import UIKit

/// Ideas beside suggested replies: `POST /ideas` and their own stream. Every idea here is invented.
@MainActor @Suite(.serialized)
struct WitlyIdeasTests {
    private let end = Date(timeIntervalSince1970: 1_798_632_000) // 2026-12-30T12:00:00Z
    private let start = Date.now
    private let composer = ComposerToolbarViewModel.mock()
    
    init() {
        IdeasURLProtocol.server = .init()
    }
    
    // MARK: - Reading an idea
    
    @Test
    func anIdeaHasItsWordsAndItsEnd() throws {
        let meme = try #require(WitlyIdea(Self.event(Self.meme("i1"))))
        #expect(meme == .init(id: "i1", format: .meme, emoji: "👜", words: "Sam's gym bag. Never used.", expiresAt: end, scene: "A gym bag in a museum case"))
        
        // Nothing but the scene says what an image or video would show.
        let video = try #require(WitlyIdea(Self.event(#"{"index":1,"id":"i2","format":"video","scene":"A cat signs for a parcel"}"#)))
        #expect(video == .init(id: "i2", format: .video, words: "A cat signs for a parcel", scene: "A cat signs for a parcel"))
    }
    
    @Test
    func wordsAreShownWholeOrNotAtAll() {
        func idea(_ format: String, _ field: String, length: Int) -> WitlyIdea? {
            WitlyIdea(Self.event(#"{"id":"i1","format":"\#(format)","\#(field)":"\#(String(repeating: "a", count: length))"}"#))
        }
        #expect(idea("meme", "lettering", length: 70)?.words.count == 70)
        #expect(idea("meme", "lettering", length: 71) == nil)
        #expect(idea("image", "scene", length: 70)?.words.count == 70)
        #expect(idea("image", "scene", length: 71) == nil)
    }
    
    @Test
    func aLongSceneHasAShortDescription() {
        let scene = String(repeating: "a", count: 200)
        let idea = WitlyIdea(Self.event(#"{"id":"i1","format":"video","scene":"\#(scene)","short_description":"A treadmill gathers dust"}"#))
        #expect(idea?.words == "A treadmill gathers dust")
        // Not every image or video has one.
        #expect(WitlyIdea(Self.event(#"{"id":"i1","format":"video","scene":"\#(scene)"}"#)) == nil)
    }
    
    @Test("A popular one is the words to search for", arguments: [("popular_meme", WitlyIdea.Format.popularMeme, WitlyKlipyKind.meme),
                                                                  ("popular_gif", .popularGIF, .gif)])
    func popularIdea(name: String, format: WitlyIdea.Format, kind: WitlyKlipyKind) throws {
        let idea = try #require(WitlyIdea(Self.event(#"{"id":"i1","format":"\#(name)","emoji":"👏","search":"standing ovation"}"#)))
        #expect(idea == .init(id: "i1", format: format, emoji: "👏", words: "standing ovation"))
        #expect(idea.format.popularKind == kind)
        #expect(idea.format.kind == nil)
    }
    
    @Test(arguments: [#"{"id":"i1","format":"popular_gif","emoji":"👏","scene":"standing ovation"}"#,
                      #"{"id":"i1","format":"hologram","emoji":"👏","scene":"A crowd"}"#,
                      #"{"id":"i1","format":"meme","emoji":"👏","scene":"A crowd"}"#,
                      #"{"id":"i1","format":"image","emoji":"👏"}"#,
                      #"{"format":"image","emoji":"👏","scene":"A crowd"}"#])
    func whatCannotBeShownIsSkipped(payload: String) {
        #expect(WitlyIdea(Self.event(payload)) == nil)
    }
    
    @Test
    func theNextIdeaTakesThePlaceOfASkippedOne() async throws {
        IdeasURLProtocol.server.ideas = [#"{"id":"i0","format":"popular_meme","emoji":"👏","search":"slow clap"}"#, Self.meme("i1"), Self.meme("i2")]
        let viewModel = try await finishedRound()
        try await waitUntil { viewModel.state.ideas.count == 2 }
        #expect(viewModel.state.ideas.map(\.id) == ["i1", "i2"])
    }
    
    // MARK: - Asking
    
    @Test
    func theUsersOwnRequestIsARefresh() async throws {
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        let viewModel = makeViewModel()
        viewModel.regenerate()
        try await waitUntil { !viewModel.state.ideas.isEmpty }
        
        let body = try JSONSerialization.jsonObject(with: #require(IdeasURLProtocol.server.asked.first)) as? NSDictionary
        #expect(body == ["request_id": "r1", "refresh": true])
        #expect(viewModel.state.suggestions.map(\.text) == ["Reply"])
        #expect(viewModel.state.ideas.map(\.id) == ["i1"])
    }
    
    @Test
    func showingReplyIdeasKeepsThoseThatAreThere() async throws {
        let viewModel = try await finishedRound()
        viewModel.showIdeas()
        #expect(viewModel.state.phase == .ready)
        
        let untouched = makeViewModel()
        untouched.showIdeas()
        #expect(untouched.state.phase == .generating)
    }
    
    /// Its newest message came in just now and would start a round by itself, or it had its turn long ago.
    @Test(.timeLimit(.minutes(1)), arguments: [100, -100])
    func aChatOpenedForItsReplyIdeasAsksOnceForWhatIsThere(newest: TimeInterval) async throws {
        let assistant = WitlyAssistant.inert()
        assistant.showIdeas(in: "!a:b")
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline, debounce: .milliseconds(50))
        #expect(viewModel.state.phase == .idle)
        
        update(timeline, [message("newest", at: newest)], isSwitchingTimelines: true)
        #expect(viewModel.state.phase == .generating)
        // The user scrolls up. Nothing of that is news, and it must not end the round.
        update(timeline, [message("older", at: newest - 50), message("newest", at: newest)])
        #expect(viewModel.state.phase == .generating)
        
        try await waitForTheRoundOfAnotherChat()
        #expect(IdeasURLProtocol.server.rounds == 2)
        #expect(viewModel.state.phase == .ready)
        
        // Only the first time: replies cost credits. The ones from before are there.
        let again = makeViewModel(assistant: assistant)
        #expect(again.state.phase == .ready)
        try await waitForTheRoundOfAnotherChat()
        #expect(IdeasURLProtocol.server.rounds == 3, "The other chat's two, and one here")
    }
    
    @Test
    func whatIsThereBeforeTheFirstUpdateIsAnsweredToo() {
        let assistant = WitlyAssistant.inert()
        assistant.showIdeas(in: "!a:b")
        let timeline = TimelineControllerMock(.init(timelineItems: [message("newest", at: 100)]))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline)
        #expect(viewModel.state.phase == .generating)
        
        update(timeline, [message("newest", at: 100)], isSwitchingTimelines: true)
        #expect(viewModel.state.phase == .generating)
        // Nor when the chat is opened the next time.
        #expect(assistant.answeredMessages.date(for: "!a:b") == start.addingTimeInterval(100))
        viewModel.stop()
    }
    
    @Test(.timeLimit(.minutes(1)))
    func aMessageThatArrivesLaterStartsAnotherRound() async throws {
        let assistant = WitlyAssistant.inert()
        assistant.showIdeas(in: "!a:b")
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline, debounce: .milliseconds(50))
        update(timeline, [message("newest", at: 100)], isSwitchingTimelines: true)
        #expect(viewModel.state.phase == .generating)
        
        update(timeline, [message("newest", at: 100), message("later", at: 200)])
        #expect(viewModel.state.phase == .idle)
        try await waitUntil { viewModel.state.phase == .ready }
    }
    
    @Test(.timeLimit(.minutes(1)))
    func aMessageThatJustCameInIsNotAnsweredTwice() async throws {
        let assistant = WitlyAssistant.inert()
        let timeline = TimelineControllerMock(.init(timelineItems: [message("old", at: 50)]))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline, debounce: .milliseconds(50))
        update(timeline, [message("old", at: 50), message("new", at: 100)])
        #expect(viewModel.state.phase == .idle)
        assistant.showIdeas(in: "!a:b")
        #expect(viewModel.state.phase == .generating)
        
        try await waitForTheRoundOfAnotherChat()
        #expect(IdeasURLProtocol.server.rounds == 2)
        #expect(viewModel.state.phase == .ready)
    }
    
    @Test("A message starts a round by itself only where the user can write", .timeLimit(.minutes(1)), arguments: [true, false])
    func aMessageInAChatOnlyForReading(hasField: Bool) async throws {
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(timelineController: timeline, ideaCard: .init(composer: composer.context, hasField: hasField), debounce: .milliseconds(50))
        // The chat's own messages after opening it, and then a new one.
        update(timeline, [message("first", at: 50)], isSwitchingTimelines: true)
        update(timeline, [message("first", at: 50), message("new", at: 100)])
        
        try await waitForTheRoundOfAnotherChat()
        if hasField { // On a busy Mac its own round can end after the other one.
            try await waitUntil { viewModel.state.phase == .ready }
        }
        #expect(IdeasURLProtocol.server.rounds == (hasField ? 2 : 1))
        #expect(viewModel.state.phase == (hasField ? .ready : .idle))
    }
    
    @Test("Nothing that the user does starts a round in a chat only for reading", .timeLimit(.minutes(1)))
    func askingInAChatOnlyForReading() async throws {
        let assistant = WitlyAssistant.inert()
        let timeline = TimelineControllerMock(.init(timelineItems: [message("old", at: 50)]))
        let card = WitlyIdeaCard(composer: composer.context, hasField: false)
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline, ideaCard: card)
        viewModel.regenerate()
        viewModel.generate(customIntent: "Say yes")
        viewModel.clearRequest()
        viewModel.suggestReply(toEventID: "old")
        viewModel.composerReplyChanged(eventID: nil)
        viewModel.fieldMascotTapped()
        viewModel.fieldMascotHeld()
        viewModel.showIdeas()
        assistant.showIdeas(in: "!a:b")
        #expect(viewModel.state.phase == .idle)
        #expect(viewModel.ideasAction == nil)
        
        try await waitForTheRoundOfAnotherChat()
        #expect(IdeasURLProtocol.server.rounds == 1)
        
        // The user may write again.
        card.hasField = true
        viewModel.regenerate()
        #expect(viewModel.state.phase == .generating)
        viewModel.stop()
    }
    
    @Test
    func replyIdeasWaitForSomethingToAnswer() {
        let assistant = WitlyAssistant.inert()
        assistant.showIdeas(in: "!a:b")
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline)
        let joined = StateRoomTimelineItem(id: .randomEvent, body: "Sam joined", timestamp: Date(timeIntervalSince1970: 10), isOutgoing: false,
                                           isEditable: false, canBeRepliedTo: false, sender: .init(id: "@sam:b"))
        update(timeline, [joined], isSwitchingTimelines: true)
        #expect(viewModel.state.phase == .idle)
        
        // The user writes first, so there is nothing to answer any more.
        let own = message("own", at: 60, isOutgoing: true)
        update(timeline, [joined, own])
        #expect(viewModel.state.phase == .idle)
        viewModel.stop()
    }
    
    @Test
    func anOldRequestForReplyIdeasSpendsNothing() {
        let assistant = WitlyAssistant.inert()
        assistant.showIdeas(in: "!a:b", now: end)
        #expect(!assistant.takeIdeasRequest(for: "!a:b", now: end.addingTimeInterval(60)))
        assistant.showIdeas(in: "!a:b", now: end)
        #expect(assistant.takeIdeasRequest(for: "!a:b", now: end.addingTimeInterval(5)))
    }
    
    @Test
    func aChatThatIsOpenAlreadyShowsItsReplyIdeas() {
        let assistant = WitlyAssistant.inert()
        let viewModel = makeViewModel(assistant: assistant)
        assistant.showIdeas(in: "!other:b")
        #expect(viewModel.state.phase == .idle)
        
        assistant.showIdeas(in: "!a:b")
        #expect(viewModel.state.phase == .generating)
        #expect(!assistant.takeIdeasRequest(for: "!a:b"))
    }
    
    @Test
    func anotherChatEndsTheRequestForReplyIdeas() {
        let assistant = WitlyAssistant.inert()
        assistant.showIdeas(in: "!other:b")
        #expect(makeViewModel(assistant: assistant).state.phase == .idle)
        #expect(!assistant.takeIdeasRequest(for: "!other:b"))
    }
    
    @Test("Reply ideas wait for the first messages of a chat that was only just opened, and are made once")
    func showingReplyIdeasInAnEmptyChat() async throws {
        let timelineController = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(timelineController: timelineController)
        viewModel.showIdeas()
        #expect(viewModel.state.phase == .idle)
        timelineController.callbacks.send(.updatedTimelineItems(timelineItems: [], isSwitchingTimelines: false))
        #expect(viewModel.state.phase == .idle)
        
        let update = {
            timelineController.timelineItems = TimelineFixtures.default
            timelineController.callbacks.send(.updatedTimelineItems(timelineItems: TimelineFixtures.default, isSwitchingTimelines: false))
        }
        update()
        #expect(viewModel.state.phase == .generating)
        try await waitUntil { viewModel.state.phase == .ready }
        
        viewModel.turnedOff()
        update()
        #expect(viewModel.state.phase == .idle)
    }
    
    @Test
    func anAutomaticRoundIsNoRefresh() async throws {
        let viewModel = makeViewModel()
        viewModel.generate(isAutomatic: true)
        try await waitUntil { !IdeasURLProtocol.server.asked.isEmpty }
        
        let body = try JSONSerialization.jsonObject(with: #require(IdeasURLProtocol.server.asked.first)) as? NSDictionary
        #expect(body == ["request_id": "r1", "refresh": false])
    }
    
    @Test(arguments: [204, 404, 500])
    func withoutIdeasTheRepliesAreAsAlways(status: Int) async throws {
        IdeasURLProtocol.server.ideasStatus = status
        let viewModel = try await finishedRound()
        try await waitUntil { !IdeasURLProtocol.server.asked.isEmpty }
        try await Task.sleep(for: .milliseconds(100))
        
        #expect(viewModel.state.phase == .ready)
        #expect(viewModel.state.suggestions.count == 1)
        #expect(viewModel.state.ideas.isEmpty)
        #expect(IdeasURLProtocol.server.asked.count == 1)
        #expect(IdeasURLProtocol.server.ideaStreams == 0)
    }
    
    @Test
    func repliesDoNotWaitForIdeas() async throws {
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        IdeasURLProtocol.server.ideasDelay = 0.5
        let viewModel = try await finishedRound()
        #expect(viewModel.state.ideas.isEmpty)
        
        let replies = viewModel.state.suggestions
        try await waitUntil { !viewModel.state.ideas.isEmpty }
        #expect(viewModel.state.phase == .ready)
        #expect(viewModel.state.suggestions == replies)
    }
    
    // MARK: - Showing them
    
    @Test
    func thereAreAtMostTwoAndEachOnlyOnce() {
        var state = WitlyRoomSuggestionsState(phase: .ready)
        for id in ["i1", "i1", "i2", "i3"] {
            state.add(.init(id: id, format: .image, words: "A cat"))
        }
        #expect(state.ideas.map(\.id) == ["i1", "i2"])
    }
    
    @Test(arguments: [WitlyRoomSuggestionsPhase.idle, .failed, .outOfCredits])
    func thereAreNoneWithoutReplies(phase: WitlyRoomSuggestionsPhase) {
        var state = WitlyRoomSuggestionsState(phase: phase)
        state.add(.init(id: "i1", format: .image, words: "A cat"))
        #expect(state.ideas.isEmpty)
    }
    
    @Test("But one that the user asked for stays when the replies fail", arguments: [WitlyRoomSuggestionsPhase.idle, .failed, .outOfCredits])
    func askedIdeaWithoutReplies(phase: WitlyRoomSuggestionsPhase) {
        var state = WitlyRoomSuggestionsState(phase: phase)
        var idea = WitlyIdea(id: "i1", format: .image, words: "A cat")
        idea.isAsked = true
        state.add(idea)
        #expect(state.ideas.isEmpty == (phase != .failed))
    }
    
    @Test
    func theyPeekOutWithoutCoveringTheNewestMessage() {
        typealias Peek = WitlyIdeaStickersView.Peek
        #expect(Peek.fitting(2, freeWidth: nil) == .sunk)
        #expect(Peek.fitting(1, freeWidth: nil) == .sunk)
        
        // One takes less room than two.
        #expect(Peek.fitting(2, freeWidth: 271) == .full)
        #expect(Peek.fitting(2, freeWidth: 269) == .small)
        #expect(Peek.fitting(1, freeWidth: 187) == .full)
        #expect(Peek.fitting(1, freeWidth: 184) == .small)
        
        // The least that a bubble leaves is 64.
        #expect(Peek.fitting(2, freeWidth: 64) == .small)
        #expect(Peek.fitting(1, freeWidth: 64) == .small)
        #expect(Peek.fitting(2, freeWidth: 60) == .raised)
    }
    
    // MARK: - Taking them away
    
    @Test
    func theyAreGoneAtTheNextRound() async throws {
        let viewModel = try await finishedRoundWithIdeas()
        IdeasURLProtocol.server.ideasStatus = 204
        viewModel.generate()
        #expect(viewModel.state.ideas.isEmpty)
        
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.state.ideas.isEmpty)
    }
    
    @Test
    func anIdeaOfAnEarlierRoundDoesNotShowInTheNext() async throws {
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        IdeasURLProtocol.server.ideasDelay = 0.3
        let viewModel = try await finishedRound()
        try await waitUntil { IdeasURLProtocol.server.ideaStreams == 1 }
        
        IdeasURLProtocol.server.ideasStatus = 204
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        try await Task.sleep(for: .milliseconds(500))
        #expect(viewModel.state.ideas.isEmpty)
    }
    
    @Test
    func aForgetInThisChatTakesThemAway() async throws {
        let viewModel = try await finishedRoundWithIdeas()
        viewModel.assistant.knows.loader.forgottenRooms.send("!other:b")
        #expect(viewModel.state.ideas.count == 1)
        
        // The replies can rest on what was forgotten too.
        viewModel.assistant.knows.loader.forgottenRooms.send("!a:b")
        #expect(viewModel.state == .idle)
    }
    
    @Test
    func switchingWitlyOffTakesThemAway() async throws {
        let viewModel = try await finishedRoundWithIdeas()
        viewModel.turnedOff()
        #expect(viewModel.state == .idle)
    }
    
    @Test
    func theyGoWhenTheyEnd() async throws {
        let clock = Clock(now: end.addingTimeInterval(-60))
        let viewModel = try await finishedRoundWithIdeas(clock: clock)
        
        clock.now = end
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        #expect(viewModel.state.ideas.isEmpty)
        #expect(viewModel.state.phase == .ready)
        #expect(viewModel.state.suggestions.count == 1)
    }
    
    // MARK: - Coming back to a chat
    
    @Test
    func theLastRoundIsThereWhenTheUserComesBack() async throws {
        let assistant = WitlyAssistant.inert()
        let round = try await roundThatWasLeft(assistant)
        #expect(round.suggestions.count == 1)
        
        let viewModel = makeViewModel(assistant: assistant)
        #expect(viewModel.state == round)
        // They are enough, as new ones cost credits.
        viewModel.showIdeas()
        #expect(viewModel.state == round)
        
        // The chat of another account, or of another start of the app.
        #expect(makeViewModel().state == .idle)
    }
    
    @Test
    func theyWaitForTheMessagesOfTheChat() async throws {
        let assistant = WitlyAssistant.inert()
        let round = try await roundThatWasLeft(assistant)
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline)
        #expect(viewModel.state == .idle)
        update(timeline, [message("old", at: -60)])
        #expect(viewModel.state == round)
    }
    
    @Test
    func aMessageThatCameInMeanwhileEndsThem() async throws {
        let assistant = WitlyAssistant.inert()
        _ = try await roundThatWasLeft(assistant)
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline)
        update(timeline, [message("old", at: -60), message("new", at: 60)])
        #expect(viewModel.state == .idle)
        #expect(assistant.keptRounds.round(in: "!a:b") == nil)
        viewModel.stop()
    }
    
    @Test("Also when the user answered it on another device, and a new round then fails", arguments: [true, false])
    func aMessageThatWasAnsweredElsewhereEndsThem(isThereAtOnce: Bool) async throws {
        let assistant = WitlyAssistant.inert()
        _ = try await roundThatWasLeft(assistant)
        let items = [message("old", at: -60), message("new", at: 60), message("own", at: 70, isOutgoing: true)]
        let timeline = TimelineControllerMock(.init(timelineItems: isThereAtOnce ? items : []))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline)
        update(timeline, items)
        #expect(viewModel.state == .idle)
        #expect(assistant.keptRounds.round(in: "!a:b") == nil)
        
        IdeasURLProtocol.server.replies = []
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .failed }
        viewModel.stop()
        #expect(makeViewModel(assistant: assistant, timelineController: timeline).state == .idle)
    }
    
    @Test("A round that is asked for before the old ideas are back doesn't save them")
    func askingAtOnceEndsOldOnes() async throws {
        let assistant = WitlyAssistant.inert()
        _ = try await roundThatWasLeft(assistant)
        let timeline = TimelineControllerMock(.init(timelineItems: []))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline)
        timeline.timelineItems = [message("new", at: 60), message("own", at: 70, isOutgoing: true)]
        viewModel.generate()
        #expect(assistant.keptRounds.round(in: "!a:b") == nil)
        viewModel.stop()
    }
    
    @Test("In the open chat too, when both messages come at once")
    func aMessageThatIsAnsweredElsewhereEndsThem() async throws {
        let assistant = WitlyAssistant.inert()
        let old = message("old", at: -60)
        let timeline = TimelineControllerMock(.init(timelineItems: [old]))
        let viewModel = makeViewModel(assistant: assistant, timelineController: timeline)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        
        update(timeline, [old, message("new", at: 60), message("own", at: 70, isOutgoing: true)])
        #expect(viewModel.state == .idle)
        #expect(assistant.keptRounds.round(in: "!a:b") == nil)
        viewModel.stop()
    }
    
    @Test("While the chat shows an older part, nobody knows whether they are still about the newest message")
    func anOlderPartOfTheChatBringsNoneBack() async throws {
        let assistant = WitlyAssistant.inert()
        _ = try await roundThatWasLeft(assistant)
        let timeline = TimelineControllerMock(.init(timelineKind: .detached, timelineItems: [message("old", at: -60)]))
        #expect(makeViewModel(assistant: assistant, timelineController: timeline).state == .idle)
        #expect(assistant.keptRounds.round(in: "!a:b") != nil)
    }
    
    @Test("Once one was sent they are over, with today's bar and with the card", arguments: [true, false])
    func aSentIdeaEndsThem(hasCard: Bool) async throws {
        let assistant = WitlyAssistant.inert()
        let items = [message("before", at: -70, isOutgoing: true), message("old", at: -60)]
        let timeline = TimelineControllerMock(.init(timelineItems: items))
        let viewModel = try await roundThatIsOpen(assistant, timeline, hasCard: hasCard)
        try viewModel.insertSuggestion(#require(viewModel.state.suggestions.first))
        #expect(assistant.keptRounds.round(in: "!a:b") != nil, "It isn't sent yet")
        
        update(timeline, items + [message("own", at: 70, isOutgoing: true)])
        #expect(assistant.keptRounds.round(in: "!a:b") == nil)
        // Nor does what happens to the bar's other ideas afterwards.
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        viewModel.stop()
        #expect(makeViewModel(assistant: assistant, timelineController: timeline).state == .idle)
    }
    
    @Test("Also one that waited as a draft while the chat was closed", arguments: [true, false], [true, false])
    func anIdeaSentAfterComingBackEndsThem(hasCard: Bool, isSentWhileOpen: Bool) async throws {
        let assistant = WitlyAssistant.inert()
        let items = [message("old", at: -60), message("before", at: -50, isOutgoing: true)]
        let timeline = TimelineControllerMock(.init(timelineItems: items))
        let first = try await roundThatIsOpen(assistant, timeline, hasCard: hasCard)
        try first.insertSuggestion(#require(first.state.suggestions.first))
        first.stop()
        
        let sent = items + [message("own", at: 70, isOutgoing: true)]
        if isSentWhileOpen {
            let second = hasCard ? makeViewModelWithCard(assistant: assistant, timelineController: timeline)
                : makeViewModel(assistant: assistant, timelineController: timeline)
            // The message from before is no answer.
            update(timeline, items)
            #expect(second.state.phase == .ready)
            #expect(assistant.keptRounds.round(in: "!a:b") != nil)
            update(timeline, sent)
            #expect(assistant.keptRounds.round(in: "!a:b") == nil)
            if hasCard {
                second.fieldMascotTapped()
                #expect(!second.isIdeaShowing)
            }
            second.stop()
        } else {
            timeline.timelineItems = sent
        }
        #expect(makeViewModel(assistant: assistant, timelineController: timeline).state == .idle)
    }
    
    @Test("The user's own words don't end them, nor an idea that was taken back", arguments: [true, false])
    func ownWordsKeepThem(hasCard: Bool) async throws {
        let assistant = WitlyAssistant.inert()
        let items = [message("old", at: -60)]
        let timeline = TimelineControllerMock(.init(timelineItems: items))
        let viewModel = try await roundThatIsOpen(assistant, timeline, hasCard: hasCard)
        composer.context.plainComposerText = .init(string: "My own")
        viewModel.composerDraftTextProvider = { "My own" }
        try viewModel.insertSuggestion(#require(viewModel.state.suggestions.first))
        if hasCard {
            viewModel.ideaCard?.undo()
        } else {
            viewModel.undoInsertion()
        }
        update(timeline, items + [message("own", at: 70, isOutgoing: true)])
        viewModel.stop()
        #expect(makeViewModel(assistant: assistant, timelineController: timeline).state.phase == .ready)
    }
    
    @Test
    func aChatThatWasOffOrForgottenMeanwhileShowsNone() async throws {
        let assistant = WitlyAssistant.inert()
        _ = try await roundThatWasLeft(assistant)
        assistant.knows.loader.chatsOff.changed("!other:b", isOff: true)
        #expect(assistant.keptRounds.round(in: "!a:b") != nil)
        assistant.knows.loader.chatsOff.changed("!a:b", isOff: true)
        assistant.knows.loader.chatsOff.changed("!a:b", isOff: false)
        #expect(makeViewModel(assistant: assistant).state == .idle)
        
        _ = try await roundThatWasLeft(assistant)
        assistant.knows.loader.forgottenRooms.send("!a:b")
        #expect(makeViewModel(assistant: assistant).state == .idle)
    }
    
    @Test
    func whatEndedMeanwhileIsGone() async throws {
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        let assistant = WitlyAssistant.inert()
        let first = makeViewModel(assistant: assistant)
        first.generate()
        try await waitUntil { first.state.phase == .ready && !first.state.ideas.isEmpty }
        first.stop()
        
        let viewModel = makeViewModel(clock: Clock(now: end), assistant: assistant)
        #expect(viewModel.state.suggestions.count == 1)
        #expect(viewModel.state.ideas.isEmpty)
        #expect(assistant.keptRounds.round(in: "!a:b")?.ideas.isEmpty == true)
    }
    
    @Test
    func onlyARoundAboutTheChatWithAnIdeaIsKept() throws {
        let kept = WitlyKeptRounds()
        let suggestion = try #require(WitlyMadeUp.replies.first)
        kept.keep(.init(phase: .generating), in: "!a:b")
        kept.keep(.init(phase: .failed), in: "!a:b")
        kept.keep(.init(phase: .ready, suggestions: [suggestion], replyTo: .init(eventID: "$1", senderID: "@sam:b", body: "Keys?")), in: "!a:b")
        #expect(kept.round(in: "!a:b") == nil)
        
        // The user left before the last one had come.
        kept.keep(.init(phase: .streaming, suggestions: [suggestion]), in: "!a:b")
        #expect(kept.round(in: "!a:b") == .init(phase: .ready, suggestions: [suggestion]))
        // A new one that comes to nothing doesn't take its place.
        kept.keep(.init(phase: .generating), in: "!a:b")
        #expect(kept.round(in: "!a:b") != nil)
        #expect(kept.round(in: "!other:b") == nil)
    }
    
    // MARK: - Beside the idea card
    
    @Test("Two ideas peek out beside the card, and go and come back with it")
    func stickersBesideCard() async throws {
        let viewModel = try await roundWithCard()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.peekingIdeas.map(\.id) == ["i1", "i2"])
        
        viewModel.ideaCard?.putAway()
        #expect(viewModel.peekingIdeas.isEmpty)
        viewModel.fieldMascotTapped()
        #expect(viewModel.peekingIdeas.map(\.id) == ["i1", "i2"])
        
        composer.process(timelineAction: .setMode(mode: .recordVoiceMessage(state: AudioRecorderState())))
        #expect(viewModel.peekingIdeas.isEmpty)
        composer.process(timelineAction: .setMode(mode: .default))
        #expect(viewModel.peekingIdeas.isEmpty)
        viewModel.fieldMascotTapped()
        #expect(viewModel.peekingIdeas.map(\.id) == ["i1", "i2"])
    }
    
    @Test("Where a quiet line leaves no room for two lines of the idea, they go with the card, and come back with it")
    func stickersBesideNote() async throws {
        let viewModel = try await roundWithCard()
        let card = try #require(viewModel.ideaCard)
        card.leastHeight = 83
        card.leastHeightBesideNote = 146
        card.fieldHeight = 60
        card.roomHeight = 300
        #expect(viewModel.peekingIdeas.map(\.id) == ["i1", "i2"])
        
        card.expectIdea()
        card.roundEnded(with: .outOfCredits)
        card.rowHeights[.note] = 120
        #expect(viewModel.peekingIdeas.isEmpty)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.peekingIdeas.map(\.id) == ["i1", "i2"])
    }
    
    @Test("Without a reply there is no card, and nothing peeks out")
    func stickersWithoutReply() async throws {
        IdeasURLProtocol.server.replies = []
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        let viewModel = makeViewModelWithCard()
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .failed && IdeasURLProtocol.server.ideaStreams == 1 }
        viewModel.fieldMascotTapped()
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.peekingIdeas.isEmpty)
        #expect(viewModel.frontIdea == nil)
        viewModel.stop()
    }
    
    @Test("They never stand there without the card: once a reply was used and sent, both are over until the next round")
    func stickersAfterSending() async throws {
        let viewModel = try await roundWithCard()
        try viewModel.insertSuggestion(#require(viewModel.idea))
        #expect(viewModel.peekingIdeas.isEmpty)
        viewModel.ideaCard?.userAnswered()
        #expect(viewModel.fieldMascot == .rest)
        
        IdeasURLProtocol.server.ideas = [Self.meme("i3")]
        viewModel.fieldMascotTapped()
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.peekingIdeas.isEmpty)
        #expect(viewModel.state.phase == .generating, "Without a card the mascot asks for the next round")
        try await waitUntil { viewModel.state.phase == .ready && !viewModel.state.ideas.isEmpty }
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.peekingIdeas.map(\.id) == ["i3"])
    }
    
    @Test("After a message of the user's own words, a tap on the mascot brings both back")
    func stickersAfterOwnWords() async throws {
        let viewModel = try await roundWithCard()
        viewModel.ideaCard?.userAnswered()
        #expect(viewModel.peekingIdeas.isEmpty)
        viewModel.fieldMascotTapped()
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.peekingIdeas.map(\.id) == ["i1", "i2"])
    }
    
    @Test("They go with the reply to one message")
    func stickersAfterAnsweringOneMessage() async throws {
        let timeline = TimelineControllerMock(.init(timelineItems: [message("$1", at: 50)]))
        let viewModel = makeViewModelWithCard(timelineController: timeline)
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        viewModel.suggestReply(toEventID: "$1")
        try await waitUntil { viewModel.state.phase == .ready && viewModel.state.ideas.count == 1 }
        #expect(viewModel.state.replyTo?.eventID == "$1")
        try viewModel.insertSuggestion(#require(viewModel.idea))
        
        // Sending ends the reply first.
        viewModel.composerReplyChanged(eventID: nil)
        viewModel.ideaCard?.userAnswered()
        #expect(viewModel.state == .idle)
        viewModel.fieldMascotTapped()
        #expect(viewModel.peekingIdeas.isEmpty)
        viewModel.stop()
    }
    
    @Test("The first idea has the first colour and the second the other, and each keeps its own until it goes")
    func colourOfSticker() async throws {
        let viewModel = try await roundWithCard()
        #expect(viewModel.peekingIdeas.map(\.place) == [0, 1])
        
        try viewModel.openIdea(#require(viewModel.frontIdea))
        viewModel.ideaToMake = nil
        viewModel.ideaSheetClosed()
        #expect(viewModel.frontIdea?.place == 1, "In front")
        viewModel.removeIdea("i1")
        #expect(viewModel.frontIdea?.place == 1, "And alone")
        
        // Also when the first one has gone before the second one comes.
        var state = WitlyRoomSuggestionsState(phase: .ready)
        state.add(.init(id: "i1", format: .image, words: "A cat"))
        state.ideas.removeAll()
        state.add(.init(id: "i2", format: .image, words: "A dog"))
        #expect(state.ideas.map(\.place) == [1])
    }
    
    @Test("A quiet line under the card doesn't cover the stickers, and the one about credits is above it", arguments: [WitlyIdeaCard.Note.failed, .outOfCredits, .nothing])
    func stickersAboveNote(note: WitlyIdeaCard.Note) async throws {
        let viewModel = try await roundWithCard()
        let card = try #require(viewModel.ideaCard)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: VStack(spacing: 0) {
            Color.white
            WitlyIdeaCardArea(viewModel: viewModel, card: card)
            Color.white.frame(height: 60)
        }
        .ignoresSafeArea())
        window.isHidden = false
        defer { window.isHidden = true }
        let fieldTop = Int(window.bounds.height) - 60
        try await waitUntil { abs(frontStickerEnd(in: window) - fieldTop) <= 2 }
        
        card.expectIdea()
        card.roundEnded(with: note)
        try await waitUntil { card.rowHeights[.note, default: 0] > 20 }
        #expect(viewModel.isIdeaShowing)
        let noteTop = try note == .outOfCredits ? fieldTop : fieldTop - Int(#require(card.rowHeights[.note]))
        try await waitUntil { abs(frontStickerEnd(in: window) - noteTop) <= 2 }
        
        card.clearNote()
        try await waitUntil { abs(frontStickerEnd(in: window) - fieldTop) <= 2 }
    }
    
    @Test("Nothing peeks out beside a warning about somebody's identity, or without the Make sheet")
    func noStickers() async throws {
        #expect(!WitlyIdeaCard(composer: composer.context).offersMaking)
        
        let viewModel = try await roundWithCard()
        #expect(!viewModel.peekingIdeas.isEmpty)
        viewModel.ideaCard?.hasWarning = true
        #expect(viewModel.peekingIdeas.isEmpty)
        viewModel.ideaCard?.hasWarning = false
        viewModel.ideaCard?.offersMaking = false
        #expect(viewModel.peekingIdeas.isEmpty)
        #expect(viewModel.isIdeaShowing)
        viewModel.ideaCard?.offersMaking = true
        viewModel.ideaCard?.showsStickers = false
        #expect(viewModel.peekingIdeas.isEmpty)
    }
    
    @Test("The row under the card has their place, so they show nowhere in the chat and wait for the Make sheet")
    func ideasForTheMakeSheet() async throws {
        let viewModel = try await roundForMakeSheet([Self.meme("i1"), Self.picture("i2")])
        #expect(IdeasURLProtocol.server.asked.count == 1, "Once for each round, as beside today's bar")
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.peekingIdeas.isEmpty)
        #expect(viewModel.ideasToMake.map(\.id) == ["i1", "i2"])
        #expect(viewModel.ideaToFillIn(for: .meme)?.id == "i1")
        #expect(viewModel.ideaToFillIn(for: .image)?.id == "i2")
        #expect(viewModel.ideaToFillIn(for: .video)?.id == "i1", "None is for a video, so the best one")
        
        // The menu of the mascot takes the place of the card.
        viewModel.openMascotCard()
        #expect(!viewModel.isIdeaShowing)
        #expect(viewModel.ideasToMake.map(\.id) == ["i1", "i2"])
        
        viewModel.removeIdea("i1")
        #expect(viewModel.ideasToMake.map(\.id) == ["i2"], "It is being made, or has gone")
        #expect(viewModel.ideaToFillIn(for: .video)?.id == "i2")
        #expect(viewModel.ideaToFillIn(for: .meme) == nil, "A picture has no words for a meme")
    }
    
    @Test("A picture and a video open with an idea for a meme when it is the only one")
    func onlyAMemeForTheMakeSheet() async throws {
        let viewModel = try await roundForMakeSheet([Self.meme("i1")])
        for kind in WitlyCreationKind.allCases {
            #expect(viewModel.ideaToFillIn(for: kind)?.id == "i1", "\(kind)")
        }
    }
    
    @Test("Without the Make sheet the new look has no place for them, so the server isn't asked")
    func noIdeasWithoutTheMakeSheet() async throws {
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        let viewModel = makeViewModel(ideaCard: .init(composer: composer.context))
        #expect(viewModel.ideaCard?.offersMaking == false)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        try await Task.sleep(for: .milliseconds(100))
        #expect(IdeasURLProtocol.server.asked.isEmpty)
        #expect(viewModel.ideasToMake.isEmpty)
    }
    
    @Test("Beside a warning about somebody's identity the server isn't asked, and that round has none later either")
    func noIdeasForTheMakeSheetBesideWarning() async throws {
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        let viewModel = makeViewModelForMakeSheet()
        viewModel.ideaCard?.hasWarning = true
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        try await Task.sleep(for: .milliseconds(100))
        #expect(IdeasURLProtocol.server.asked.isEmpty)
        #expect(viewModel.ideasToMake.isEmpty)
        viewModel.ideaCard?.hasWarning = false
        #expect(viewModel.ideasToMake.isEmpty)
    }
    
    @Test("A warning that comes later hides those that are there")
    func warningAfterIdeasForTheMakeSheet() async throws {
        let viewModel = try await roundForMakeSheet([Self.meme("i1")])
        #expect(viewModel.ideasToMake.count == 1)
        viewModel.ideaCard?.hasWarning = true
        #expect(viewModel.ideasToMake.isEmpty)
    }
    
    @Test("An idea for a popular meme or GIF isn't on the Make sheet either")
    func popularIdeaForTheMakeSheet() async throws {
        IdeasURLProtocol.server.ideas = [Self.popularGIF("i1"), Self.meme("i2")]
        let viewModel = makeViewModelForMakeSheet()
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && !viewModel.state.ideas.isEmpty }
        #expect(viewModel.ideasToMake.map(\.id) == ["i2"])
    }
    
    @Test("Where Witly is switched off, or has forgotten the chat, the Make sheet has none", arguments: [true, false])
    func ideasForTheMakeSheetWhenOff(isForgotten: Bool) async throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = try await roundForMakeSheet([Self.meme("i1")], assistant: assistant)
        #expect(viewModel.ideasToMake.count == 1)
        if isForgotten {
            assistant.knows.loader.forgottenRooms.send("!other:b")
            #expect(viewModel.ideasToMake.count == 1, "That was another chat")
            assistant.knows.loader.forgottenRooms.send("!a:b")
        } else {
            assistant.knows.loader.chatsOff.changed("!other:b", isOff: true)
            #expect(viewModel.ideasToMake.count == 1, "That was another chat")
            assistant.knows.loader.chatsOff.changed("!a:b", isOff: true)
        }
        #expect(viewModel.ideasToMake.isEmpty)
        #expect(viewModel.ideaToFillIn(for: .meme) == nil)
    }
    
    @Test("Another chat never has them, also with the same assistant")
    func ideasOfAnotherChat() async throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = try await roundForMakeSheet([Self.meme("i1")], assistant: assistant)
        #expect(viewModel.ideasToMake.count == 1)
        viewModel.stop()
        let other = makeViewModelForMakeSheet(assistant: assistant, roomID: "!other:b")
        #expect(other.ideasToMake.isEmpty)
        #expect(other.ideaToFillIn(for: .meme) == nil)
    }
    
    @Test("They are over once a reply of their round was sent, and stay after the user's own words")
    func ideasForTheMakeSheetAfterSending() async throws {
        let viewModel = try await roundForMakeSheet([Self.meme("i1")])
        viewModel.ideaCard?.userAnswered()
        #expect(viewModel.ideasToMake.count == 1)
        viewModel.fieldMascotTapped()
        try viewModel.insertSuggestion(#require(viewModel.idea))
        viewModel.ideaCard?.userAnswered()
        #expect(viewModel.ideasToMake.isEmpty)
    }
    
    @Test("After a new message they do what the replies beside them do: those for the whole chat go, those for one message stay", arguments: [true, false])
    func ideasForTheMakeSheetAfterNewMessage(isForOneMessage: Bool) async throws {
        let old = message("$1", at: 50)
        let timeline = TimelineControllerMock(.init(timelineItems: [old]))
        let card = WitlyIdeaCard(composer: composer.context)
        card.offersMaking = true
        let viewModel = makeViewModel(timelineController: timeline, ideaCard: card)
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        if isForOneMessage {
            viewModel.suggestReply(toEventID: "$1")
        } else {
            viewModel.generate()
        }
        try await waitUntil { viewModel.state.phase == .ready && viewModel.state.ideas.count == 1 }
        #expect(viewModel.ideasToMake.count == 1)
        
        update(timeline, [old, message("$2", at: 100)])
        #expect(viewModel.state.suggestions.isEmpty == !isForOneMessage)
        #expect(viewModel.ideasToMake.isEmpty == !isForOneMessage)
        viewModel.stop()
    }
    
    @Test("An idea of a kind that can't be made now doesn't peek out")
    func stickerOfAnotherKind() async throws {
        let kinds = #"{"creations": [], "kind_details": [{"kind": "image", "name": "Picture", "icon": "photo", "credits": 1000, "boxes": [], "# +
            #""aspect_ratios": ["1:1"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 4}]}"#
        let list = try JSONDecoder().decode(WitlyCreationList.self, from: Data(kinds.utf8))
        let assistant = makeAssistant(kinds: list.makeKinds)
        let viewModel = try await roundWithCard([Self.meme("i1"), Self.picture("i2")], assistant: assistant)
        #expect(viewModel.peekingIdeas.map(\.id) == ["i1", "i2"], "Not known yet")
        #expect(viewModel.kindsToMake == [.meme, .image, .video])
        
        await assistant.creations.refresh()
        #expect(assistant.creations.makeKinds?.map(\.id) == [.image])
        #expect(viewModel.kindsToMake == [.image])
        #expect(viewModel.peekingIdeas.map(\.id) == ["i2"])
    }
    
    @Test("A tap opens the sheet for one idea, and a second tap changes nothing")
    func tapSticker() async throws {
        let counted = Counted()
        let assistant = makeAssistant(counts: .init { _, event in await counted.add(event) })
        let viewModel = try await roundWithCard(assistant: assistant)
        let ideas = viewModel.peekingIdeas
        #expect(viewModel.ideaToMake == nil)
        
        viewModel.openIdea(ideas[0])
        #expect(viewModel.ideaToMake == ideas[0])
        #expect(assistant.isPanelPresented)
        viewModel.openIdea(ideas[1])
        viewModel.openIdea(ideas[0])
        #expect(viewModel.ideaToMake == ideas[0])
        #expect(viewModel.state.ideas == ideas)
        try await counted.waitForOne()
        #expect(await counted.events == [.tapped])
        #expect(assistant.creations.creations.isEmpty)
    }
    
    @Test("When the sheet closes without making anything, the other idea comes to the front")
    func otherSticker() async throws {
        let viewModel = try await roundWithCard()
        #expect(viewModel.frontIdea?.id == "i1")
        try viewModel.openIdea(#require(viewModel.frontIdea))
        viewModel.ideaToMake = nil
        #expect(!viewModel.assistant.isPanelPresented)
        #expect(viewModel.frontIdea?.id == "i1", "Not while the sheet still covers them")
        viewModel.ideaSheetClosed()
        #expect(viewModel.frontIdea?.id == "i2")
        #expect(viewModel.peekingIdeas.map(\.id) == ["i1", "i2"])
        
        try viewModel.openIdea(#require(viewModel.frontIdea))
        #expect(viewModel.ideaToMake?.id == "i2")
        viewModel.ideaToMake = nil
        viewModel.ideaSheetClosed()
        #expect(viewModel.frontIdea?.id == "i1")
        #expect(!viewModel.saysIdeaIsGone)
    }
    
    @Test("With a single idea it stays in front")
    func onlySticker() async throws {
        let viewModel = try await roundWithCard([Self.meme("i1")])
        try viewModel.openIdea(#require(viewModel.frontIdea))
        viewModel.ideaToMake = nil
        viewModel.ideaSheetClosed()
        #expect(viewModel.frontIdea?.id == "i1")
    }
    
    @Test("When the idea in the sheet has gone, the chat says so for a moment once the sheet has closed")
    func ideaInSheetGone() async throws {
        let viewModel = try await roundWithCard()
        try viewModel.openIdea(#require(viewModel.frontIdea))
        viewModel.ideaInSheetHasGone("i1")
        viewModel.ideaToMake = nil
        #expect(!viewModel.saysIdeaIsGone)
        #expect(viewModel.frontIdea?.id == "i2")
        
        viewModel.ideaSheetClosed()
        #expect(viewModel.saysIdeaIsGone)
        #expect(UntranslatedL10n.screenWitlyCreateSheetIdeaGone == "That idea is gone.")
        try await waitUntil { !viewModel.saysIdeaIsGone }
        
        // It is said once.
        try viewModel.openIdea(#require(viewModel.frontIdea))
        viewModel.ideaToMake = nil
        viewModel.ideaSheetClosed()
        #expect(!viewModel.saysIdeaIsGone)
    }
    
    @Test("The notice about an idea that has gone stands at the top of the chat, over what is there, and the one about credits doesn't", arguments: [DynamicTypeSize.large, .accessibility5])
    func noticeAtTheTop(size: DynamicTypeSize) async throws {
        let viewModel = try await roundWithCard()
        // As large as the chat of an iPhone on its side. The white is the card, which can reach up to the top bar there.
        let chat = Color.white
            .frame(width: 800, height: 300)
            .overlay {
                WitlyIdeaStickersContainer(viewModel: viewModel, timelineContext: TimelineViewModel.mock.context, composerContext: composer.context,
                                           hasWarning: false, edge: nil)
            }
            .environment(\.dynamicTypeSize, size)
        #expect(try !hasNotice(chat))
        
        try viewModel.openIdea(#require(viewModel.frontIdea))
        viewModel.ideaInSheetHasGone("i1")
        viewModel.ideaToMake = nil
        #expect(try !hasNotice(chat), "Not under the sheet")
        viewModel.ideaSheetClosed()
        #expect(try hasNotice(chat))
        try await waitUntil { !viewModel.saysIdeaIsGone }
        #expect(try !hasNotice(chat))
        
        viewModel.ideaCard?.sayCreditsAreLow()
        #expect(viewModel.ideaCard?.isLowCreditsLineThere == true)
        #expect(try !hasNotice(chat))
    }
    
    @Test("That the credits run low stands right above the card, and only the chat makes room for it", arguments: [DynamicTypeSize.large, .accessibility5])
    func lowCreditsAboveTheCard(size: DynamicTypeSize) async throws {
        // Without anything that peeks out beside the card.
        let viewModel = try await roundWithCard([])
        let card = try #require(viewModel.ideaCard)
        var endOfChat: CGFloat = 0
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: VStack(spacing: 0) {
            Color.white
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { endOfChat = $0 }
            WitlyIdeaCardArea(viewModel: viewModel, card: card)
            Color.white.frame(height: 60)
        }
        .ignoresSafeArea()
        .environment(\.dynamicTypeSize, size))
        window.isHidden = false
        defer { window.isHidden = true }
        try await waitUntil { viewModel.isCardUp }
        // The rows and the card are measured one after the other.
        try await Task.sleep(for: .seconds(0.5))
        
        // The card begins there, and stays there.
        let topOfCard = endOfChat
        let place = (topOfCard - card.lowCreditsHeight)..<topOfCard
        #expect(!hasWords(in: window, rows: place))
        
        card.sayCreditsAreLow()
        try await waitUntil { abs(topOfCard - endOfChat - card.lowCreditsHeight) <= 1 }
        try await waitUntil { hasWords(in: window, rows: place) }
        #expect(viewModel.isCardUp)
        #expect(!hasWords(in: window, rows: 0..<place.lowerBound), "nothing further up")
        
        card.putLowCreditsAway()
        try await waitUntil { abs(topOfCard - endOfChat) <= 1 && !hasWords(in: window, rows: place) }
        #expect(viewModel.isCardUp)
    }
    
    @Test("An idea that goes while no sheet is open leaves without a word")
    func stickerGoesQuietly() async throws {
        let viewModel = try await roundWithCard()
        viewModel.removeIdea("i1")
        #expect(viewModel.frontIdea?.id == "i2")
        #expect(!viewModel.saysIdeaIsGone)
    }
    
    @Test("An idea that is being made, or that has gone, leaves, and the other stays")
    func removeSticker() async throws {
        let viewModel = try await roundWithCard()
        try viewModel.openIdea(#require(viewModel.peekingIdeas.first))
        viewModel.removeIdea("i1")
        viewModel.ideaToMake = nil
        viewModel.ideaSheetClosed()
        #expect(viewModel.peekingIdeas.map(\.id) == ["i2"])
        #expect(viewModel.frontIdea?.id == "i2")
        #expect(!viewModel.saysIdeaIsGone)
        #expect(viewModel.isIdeaShowing)
        #expect(viewModel.state.suggestions.count == 1)
    }
    
    @Test("A new round takes the stickers away, and leaves the open sheet alone")
    func newRoundUnderSheet() async throws {
        let viewModel = try await roundWithCard()
        try viewModel.openIdea(#require(viewModel.peekingIdeas.first))
        IdeasURLProtocol.server.ideasStatus = 204
        viewModel.generate()
        #expect(viewModel.peekingIdeas.isEmpty)
        #expect(viewModel.ideaToMake?.id == "i1")
        
        viewModel.ideaToMake = nil
        try await waitUntil { viewModel.state.phase == .ready }
        #expect(viewModel.state.ideas.isEmpty)
    }
    
    @Test("Going somewhere else from the sheet closes it, and so does leaving the chat")
    func closeSheet() async throws {
        let viewModel = try await roundWithCard()
        try viewModel.openIdea(#require(viewModel.peekingIdeas.first))
        viewModel.assistant.actions.send(.showCredits)
        #expect(viewModel.ideaToMake == nil)
        
        try viewModel.openIdea(#require(viewModel.peekingIdeas.first))
        #expect(viewModel.ideaToMake != nil)
        viewModel.stop()
        #expect(viewModel.ideaToMake == nil)
    }
}

// MARK: - Popular ones

extension WitlyIdeasTests {
    @Test("Witly's idea for a popular one shows nowhere, takes no place from another, and KLIPY hears nothing of it", arguments: [true, false])
    func popularIdeaIsLeftOut(isOn: Bool) async throws {
        let klipy = PopularFake(isOn: isOn)
        let assistant = makeAssistant(popular: .init(client: klipy))
        await assistant.popular.refresh()
        let viewModel = makeViewModelWithCard(assistant: assistant)
        IdeasURLProtocol.server.ideas = [Self.popularGIF("i0"), Self.meme("i1"), Self.meme("i2")]
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && viewModel.state.ideas.count == 2 && (isOn || viewModel.peekingIdeas.count == 2) }
        #expect(viewModel.state.ideas.map(\.id) == ["i1", "i2"])
        #expect(viewModel.peekingIdeas.map(\.id) == (isOn ? [] : ["i1", "i2"]), "With \"GIFs\" the row has no room for any beside it")
        // With the moods in the row there is room again.
        viewModel.ideaCard?.show(.moods)
        try await waitUntil { viewModel.peekingIdeas.count == 2 }
        #expect(viewModel.peekingIdeas.map(\.id) == ["i1", "i2"])
        #expect(await klipy.asked.isEmpty)
    }
    
    @Test("Nor among today's stickers")
    func popularIdeaWithoutCard() async throws {
        let assistant = makeAssistant(popular: .init(client: PopularFake()))
        await assistant.popular.refresh()
        IdeasURLProtocol.server.ideas = [Self.popularGIF("i0"), Self.meme("i1")]
        let viewModel = makeViewModel(assistant: assistant)
        viewModel.generate()
        try await waitUntil { !viewModel.state.ideas.isEmpty }
        #expect(viewModel.state.ideas.map(\.id) == ["i1"])
    }
    
    @Test("The menu of the mascot opens popular memes and GIFs, which close like the other sheets")
    func popularFromMenu() {
        let viewModel = makeViewModel()
        viewModel.openMascotMenu()
        viewModel.choose(.row(.popular))
        #expect(!viewModel.isPopularPresented, "Not while the menu is still there")
        viewModel.mascotMenuClosed()
        #expect(viewModel.isPopularPresented)
        #expect(viewModel.popularPage.kind == .meme, "GIFs only stand first")
        #expect(viewModel.assistant.isPanelPresented)
        
        viewModel.assistant.actions.send(.showCredits)
        #expect(!viewModel.isPopularPresented)
        viewModel.isPopularPresented = true
        viewModel.stop()
        #expect(!viewModel.isPopularPresented)
    }
    
    @Test("Without an answer at the start, opening the menu of the held mascot asks again what can be made, and only until it is known")
    func makeSomethingAfterStartingOffline() async throws {
        let server = MakingServer()
        await server.loseLists()
        let assistant = makeAssistant(creationService: server)
        await assistant.refresh()
        let viewModel = makeViewModel(assistant: assistant, ideaCard: .init(composer: composer.context))
        #expect(viewModel.mascotCardRows == [.chat, .ask])
        
        await server.loseLists(false)
        viewModel.openMascotCard()
        try await waitUntil { viewModel.mascotCardRows == [.make, .chat, .ask] }
        #expect(viewModel.ideaCard?.isMenuShown == true, "It joins the open menu")
        #expect(await server.listCount == 2)
        
        viewModel.ideaCard?.closeMenu()
        viewModel.openMascotCard()
        #expect(viewModel.ideaCard?.isMenuShown == true)
        try await Task.sleep(for: .milliseconds(100))
        #expect(await server.listCount == 2, "It is known")
    }
    
    // MARK: - Helpers
    
    private actor Counted {
        private(set) var events: [WitlyIdeaEvent] = []
        
        func add(_ event: WitlyIdeaEvent) {
            events.append(event)
        }
        
        func waitForOne() async throws {
            for _ in 0..<500 where events.isEmpty {
                try await Task.sleep(for: .milliseconds(10))
            }
        }
    }
    
    /// One the user asked for, so that its card shows, with the Make sheet switched on.
    private func roundWithCard(_ ideas: [String] = [Self.meme("i1"), Self.picture("i2")], assistant: WitlyAssistant = .inert(),
                               clock: Clock? = nil) async throws -> WitlyRoomSuggestionsViewModel {
        IdeasURLProtocol.server.ideas = ideas
        let viewModel = makeViewModelWithCard(clock: clock, assistant: assistant)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && viewModel.state.ideas.count == ideas.count }
        return viewModel
    }
    
    /// As in the app: the row has the place of the stickers.
    private func roundForMakeSheet(_ ideas: [String], assistant: WitlyAssistant = .inert()) async throws -> WitlyRoomSuggestionsViewModel {
        IdeasURLProtocol.server.ideas = ideas
        let viewModel = makeViewModelForMakeSheet(assistant: assistant)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && viewModel.state.ideas.count == ideas.count }
        return viewModel
    }
    
    private func makeViewModelForMakeSheet(clock: Clock? = nil, assistant: WitlyAssistant = .inert(), roomID: String = "!a:b") -> WitlyRoomSuggestionsViewModel {
        let card = WitlyIdeaCard(composer: composer.context)
        card.offersMaking = true
        return makeViewModel(clock: clock, assistant: assistant, ideaCard: card, roomID: roomID)
    }
    
    private func makeViewModelWithCard(clock: Clock? = nil, assistant: WitlyAssistant = .inert(),
                                       timelineController: TimelineControllerMock = .init(.init())) -> WitlyRoomSuggestionsViewModel {
        let viewModel = makeViewModel(clock: clock, assistant: assistant, timelineController: timelineController)
        let card = WitlyIdeaCard(composer: composer.context)
        card.offersMaking = true
        card.showsStickers = true
        viewModel.ideaCard = card
        return viewModel
    }
    
    private func makeAssistant(kinds: [WitlyMakeKind]? = nil, counts: WitlyIdeaCounts = .init(), popular: WitlyPopular = .init(),
                               creationService: WitlyCreationServiceProtocol? = nil) -> WitlyAssistant {
        WitlyAssistant(askService: WitlyPreviewAskService(),
                       creationService: creationService ?? WitlyPreviewCreationService(creations: [], makeKinds: kinds),
                       historyService: WitlyPreviewAskHistoryService(),
                       loadCredits: { throw CancellationError() },
                       sources: WitlyPreviewSourceLoader(),
                       ideaCounts: counts,
                       popular: popular)
    }
    
    /// Where the yellow of the sticker in front ends, from the top of the window. 0 without one.
    private func frontStickerEnd(in window: UIWindow) -> Int {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        // Left of its emoji, and of the card.
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: window.bounds.height), format: format).image { _ in
            window.drawHierarchy(in: window.bounds.offsetBy(dx: -26, dy: 0), afterScreenUpdates: true)
        }
        return image.cgImage.map(Self.yellowEnd) ?? 0
    }
    
    private static func yellowEnd(_ picture: CGImage) -> Int {
        var pixels = [UInt8](repeating: 0, count: picture.width * picture.height * 4)
        pixels.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        }
        let last = Array(stride(from: 0, to: pixels.count, by: 4)).last { pixels[$0] > 230 && 190..<235 ~= pixels[$0 + 1] && pixels[$0 + 2] < 130 }
        return last.map { $0 / 4 / picture.width + 1 } ?? 0
    }
    
    /// Whether something dark is there where a line under the chat has its first words. A short reply on the card doesn't reach that far.
    private func hasWords(in window: UIWindow, rows: Range<CGFloat>) -> Bool {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let size = CGSize(width: 100, height: (rows.upperBound - rows.lowerBound).rounded(.down))
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds.offsetBy(dx: -26, dy: -rows.lowerBound), afterScreenUpdates: true)
        }
        guard let picture = image.cgImage else { return false }
        var pixels = [UInt8](repeating: 0, count: picture.width * picture.height * 4)
        pixels.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        }
        return stride(from: 0, to: pixels.count, by: 4).contains { pixels[$0] < 80 && pixels[$0 + 3] == 255 }
    }
    
    /// Whether the dark pill is there, 8 from the top and in the middle.
    private func hasNotice(_ chat: some View) throws -> Bool {
        let picture = try #require(ImageRenderer(content: chat).uiImage?.cgImage)
        try #require(picture.width == 800 && picture.height == 300)
        /// Above the pill there is only its shadow, and its words begin 13 below its edge.
        func isDark(row: Int) throws -> Bool {
            let point = try #require(picture.cropping(to: CGRect(x: 400, y: row, width: 1, height: 1)))
            var pixel = [UInt8](repeating: 0, count: 4)
            let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(point, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return pixel[0] < 80
        }
        return try !isDark(row: 5) && isDark(row: 12)
    }
    
    private static func picture(_ id: String) -> String {
        #"{"index":1,"id":"\#(id)","format":"image","emoji":"🏆","scene":"A trophy for almost going"}"#
    }
    
    private final class Clock {
        var now: Date
        
        init(now: Date) {
            self.now = now
        }
    }
    
    private static func popularGIF(_ id: String) -> String {
        #"{"index":0,"id":"\#(id)","format":"popular_gif","emoji":"👏","search":"standing ovation"}"#
    }
    
    private static func meme(_ id: String) -> String {
        #"{"index":0,"id":"\#(id)","format":"meme","expires_at":"2026-12-30T12:00:00Z","emoji":"👜","#
            + #""scene":"A gym bag in a museum case","lettering":"Sam's gym bag. Never used."}"#
    }
    
    private static func event(_ payload: String) -> WitlyAIRawStreamEvent {
        .init(name: "suggestion", data: Data(payload.utf8))
    }
    
    private func roundThatIsOpen(_ assistant: WitlyAssistant, _ timeline: TimelineControllerMock, hasCard: Bool) async throws -> WitlyRoomSuggestionsViewModel {
        let viewModel = hasCard ? makeViewModelWithCard(assistant: assistant, timelineController: timeline)
            : makeViewModel(assistant: assistant, timelineController: timeline)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        return viewModel
    }
    
    /// The chat is closed again.
    private func roundThatWasLeft(_ assistant: WitlyAssistant) async throws -> WitlyRoomSuggestionsState {
        let viewModel = makeViewModel(assistant: assistant)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        viewModel.stop()
        return viewModel.state
    }
    
    private func finishedRoundWithIdeas(clock: Clock? = nil) async throws -> WitlyRoomSuggestionsViewModel {
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        let viewModel = try await finishedRound(clock: clock)
        try await waitUntil { !viewModel.state.ideas.isEmpty }
        return viewModel
    }
    
    private func finishedRound(clock: Clock? = nil) async throws -> WitlyRoomSuggestionsViewModel {
        let viewModel = makeViewModel(clock: clock)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready }
        return viewModel
    }
    
    /// - Parameter seconds: after the test began. Older messages count as answered (`WitlyAnsweredMessages`).
    private func message(_ id: String, at seconds: TimeInterval, isOutgoing: Bool = false) -> TextRoomTimelineItem {
        .init(id: .event(uniqueID: .init(id), eventOrTransactionID: .eventID(id)), timestamp: start.addingTimeInterval(seconds), isOutgoing: isOutgoing,
              isEditable: false, canBeRepliedTo: true, sender: .init(id: isOutgoing ? "@me:b" : "@sam:b"), content: .init(body: id))
    }
    
    private func update(_ timeline: TimelineControllerMock, _ items: [RoomTimelineItemProtocol], isSwitchingTimelines: Bool = false) {
        timeline.timelineItems = items
        timeline.callbacks.send(.updatedTimelineItems(timelineItems: items, isSwitchingTimelines: isSwitchingTimelines))
    }
    
    /// A chat that nobody asked in, where a message starts a round after the same wait. Whatever began to wait before is over by then.
    private func waitForTheRoundOfAnotherChat() async throws {
        let timeline = TimelineControllerMock(.init(timelineItems: [message("old", at: 50)]))
        let viewModel = makeViewModel(timelineController: timeline, debounce: .milliseconds(100))
        update(timeline, [message("old", at: 50), message("new", at: 100)])
        try await waitUntil { viewModel.state.phase == .ready }
    }
    
    private func makeViewModel(clock: Clock? = nil, assistant: WitlyAssistant = .inert(),
                               timelineController: TimelineControllerMock = .init(.init()),
                               ideaCard: WitlyIdeaCard? = nil,
                               roomID: String = "!a:b",
                               debounce: Duration = WitlyRoomTimelineWatcher.debounceInterval) -> WitlyRoomSuggestionsViewModel {
        let clock = clock ?? Clock(now: end.addingTimeInterval(-3600))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [IdeasURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(), persistence: ForgetSignedIn())
        return WitlyRoomSuggestionsViewModel(roomID: roomID,
                                             timelineController: timelineController,
                                             apiClient: AGChatAPIClient(session: session, urlSession: urlSession),
                                             streamClient: .init(urlSession: urlSession),
                                             styleControlsStore: WitlyStyleControlsStore(),
                                             assistant: assistant,
                                             ideaCard: ideaCard,
                                             now: { clock.now },
                                             debounce: debounce)
    }
}

/// Ideas that come late: after the user has left the chat, or into a Make sheet that is open.
extension WitlyIdeasTests {
    @Test("The user left before the server had answered: Witly looks beside the replies that they come back to, and once", arguments: [false, true])
    func ideasOfARoundThatWasLeft(isAutomatic: Bool) async throws {
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        IdeasURLProtocol.server.answerDelay = 0.4
        let assistant = WitlyAssistant.inert()
        let left = makeViewModelForMakeSheet(assistant: assistant)
        left.generate(isAutomatic: isAutomatic)
        try await waitUntil { IdeasURLProtocol.server.rounds == 1 }
        left.stop()
        #expect(IdeasURLProtocol.server.asked.isEmpty)
        
        let viewModel = makeViewModelForMakeSheet(assistant: assistant)
        try await waitUntil { viewModel.state.phase == .ready && viewModel.state.ideas.count == 1 }
        #expect(IdeasURLProtocol.server.rounds == 1)
        #expect(IdeasURLProtocol.server.asked.count == 1)
        let body = try JSONSerialization.jsonObject(with: #require(IdeasURLProtocol.server.asked.first)) as? NSDictionary
        #expect(body == ["request_id": "r1", "refresh": !isAutomatic])
    }
    
    @Test("The user left while Witly was looking: the same look is read again")
    func ideasThatWereOnTheirWay() async throws {
        let assistant = WitlyAssistant.inert()
        try await leaveDuringLook(assistant)
        let viewModel = makeViewModelForMakeSheet(assistant: assistant)
        #expect(viewModel.state.suggestions.count == 1)
        try await waitUntil { viewModel.state.ideas.count == 1 }
        #expect(IdeasURLProtocol.server.rounds == 1)
        let bodies = try IdeasURLProtocol.server.asked.map { try JSONSerialization.jsonObject(with: $0) as? NSDictionary }
        #expect(bodies == [["request_id": "r1", "refresh": true], ["request_id": "r1", "refresh": true]])
    }
    
    @Test("Not once the replies are so old that the server gives none")
    func ideasThatWereOnTheirWayLongAgo() async throws {
        let clock = Clock(now: end.addingTimeInterval(-3600))
        let assistant = WitlyAssistant.inert()
        try await leaveDuringLook(assistant, clock: clock)
        clock.now += 120
        let viewModel = makeViewModelForMakeSheet(clock: clock, assistant: assistant)
        #expect(viewModel.state.suggestions.count == 1)
        try await waitUntil { IdeasURLProtocol.server.ideaStreamsOver == 1 }
        #expect(IdeasURLProtocol.server.ideaStreamsOver == 1)
        try await Task.sleep(for: .milliseconds(200))
        #expect(IdeasURLProtocol.server.asked.count == 1)
    }
    
    @Test("Nor when Witly had already said that it has none")
    func aLookThatWasOverIsNotRepeated() async throws {
        let assistant = WitlyAssistant.inert()
        let left = makeViewModelForMakeSheet(assistant: assistant)
        left.generate()
        try await waitUntil { left.state.phase == .ready && IdeasURLProtocol.server.ideaStreams == 1 }
        try await Task.sleep(for: .milliseconds(200))
        left.stop()
        let viewModel = makeViewModelForMakeSheet(assistant: assistant)
        #expect(viewModel.state.suggestions.count == 1)
        try await Task.sleep(for: .milliseconds(200))
        #expect(IdeasURLProtocol.server.asked.count == 1)
    }
    
    @Test("Into a sheet that is open already goes the one of its kind, also when another comes a moment before it")
    func lateIdeaOfTheKind() async throws {
        IdeasURLProtocol.server.ideas = [Self.meme("i1"), Self.picture("i2")]
        let viewModel = makeViewModelForMakeSheet()
        #expect(viewModel.lateIdeaToFillIn(for: .image) == nil)
        // Whatever there was before each change.
        var filledIn: Set<String> = []
        let changes = viewModel.objectWillChange.sink { [unowned viewModel] in
            if let idea = viewModel.lateIdeaToFillIn(for: .image) {
                filledIn.insert(idea.id)
            }
        }
        defer { changes.cancel() }
        viewModel.generate()
        try await waitUntil { viewModel.state.ideas.count == 2 && viewModel.lateIdeaToFillIn(for: .image) != nil }
        #expect(viewModel.lateIdeaToFillIn(for: .image)?.id == "i2")
        #expect(viewModel.lateIdeaToFillIn(for: .meme)?.id == "i1")
        #expect(filledIn.isSubset(of: ["i2"]))
    }
    
    @Test("When Witly has said all of them and none is of its kind, a picture takes the best one and a meme takes none")
    func lateIdeaOfAnotherKind() async throws {
        IdeasURLProtocol.server.ideas = [Self.picture("i1")]
        let viewModel = makeViewModelForMakeSheet()
        viewModel.generate()
        try await waitUntil { viewModel.lateIdeaToFillIn(for: .video) != nil }
        #expect(viewModel.lateIdeaToFillIn(for: .video)?.id == "i1")
        #expect(viewModel.lateIdeaToFillIn(for: .meme) == nil)
    }
    
    @Test("Opened without an idea the Make sheet has Witly look for one, for its kind", arguments: [WitlyCreationKind.meme, .image, .video])
    func makeSheetLooks(kind: WitlyCreationKind) async throws {
        let viewModel = try await roundWithoutIdeas()
        IdeasURLProtocol.server.askedIdeas = [kind == .meme ? Self.meme("i1") : Self.picture("i1").replacing("\"image\"", with: "\"\(kind.rawValue)\"")]
        viewModel.make(kind)
        #expect(viewModel.isLookingForMakeSheet)
        #expect(viewModel.lateIdeaToFillIn(for: kind) == nil)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(viewModel.lateIdeaToFillIn(for: kind)?.id == "i1")
        #expect(IdeasURLProtocol.server.asked.count == 2)
        let body = try JSONSerialization.jsonObject(with: #require(IdeasURLProtocol.server.asked.last)) as? NSDictionary
        #expect(body == ["room_id": "!a:b", "kind": kind.rawValue, "asked": true])
        #expect(IdeasURLProtocol.server.rounds == 1)
    }
    
    @Test("Not when there is one that fits")
    func makeSheetWithAnIdeaDoesNotLook() async throws {
        let viewModel = try await roundForMakeSheet([Self.meme("i1")])
        viewModel.make(.image)
        #expect(!viewModel.isLookingForMakeSheet)
        try await Task.sleep(for: .milliseconds(200))
        #expect(IdeasURLProtocol.server.asked.count == 1)
    }
    
    @Test("Once until there is a new message, also when the chat was left meanwhile")
    func makeSheetLooksOnce() async throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = try await roundWithoutIdeas(assistant)
        viewModel.make(.meme)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        viewModel.draftToMake = nil
        viewModel.make(.image)
        #expect(!viewModel.isLookingForMakeSheet)
        viewModel.stop()
        
        let back = makeViewModelForMakeSheet(assistant: assistant)
        #expect(back.state.suggestions.count == 1)
        back.make(.meme)
        #expect(!back.isLookingForMakeSheet)
        #expect(IdeasURLProtocol.server.asked.count == 2)
        
        // As if it had looked before the newest message.
        assistant.makeSheetLooks.looked(in: "!a:b", at: .init(date: .distantPast, unconfirmedCount: 0))
        back.draftToMake = nil
        back.make(.meme)
        #expect(back.isLookingForMakeSheet)
    }
    
    @Test("With an answer that Witly doesn't look, also from an older server, the sheet stops waiting and doesn't ask again", arguments: [204, 422])
    func makeSheetIsNotLookedFor(status: Int) async throws {
        let viewModel = try await roundWithoutIdeas()
        IdeasURLProtocol.server.ideasStatus = status
        viewModel.make(.meme)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        viewModel.draftToMake = nil
        viewModel.make(.meme)
        #expect(!viewModel.isLookingForMakeSheet)
    }
    
    @Test("When that failed the sheet stops waiting, and the next one asks again", arguments: [false, true])
    func makeSheetLookFailed(isOnTheWay: Bool) async throws {
        let viewModel = try await roundWithoutIdeas()
        if isOnTheWay {
            IdeasURLProtocol.server.isAskedFailing = true
        } else {
            IdeasURLProtocol.server.ideasStatus = 500
        }
        viewModel.make(.meme)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(viewModel.state.phase == .ready)
        viewModel.draftToMake = nil
        viewModel.make(.meme)
        #expect(viewModel.isLookingForMakeSheet)
    }
    
    @Test("The sheet doesn't wait for long. What comes after that is a late idea")
    func makeSheetLookTakesTooLong() async throws {
        let viewModel = try await roundWithoutIdeas()
        viewModel.makeSheetLookLimit = .milliseconds(100)
        IdeasURLProtocol.server.askedIdeas = [Self.meme("i1")]
        IdeasURLProtocol.server.ideasDelay = 0.6
        viewModel.make(.meme)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(viewModel.state.ideas.isEmpty)
        try await waitUntil { viewModel.lateIdeaToFillIn(for: .meme)?.id == "i1" }
    }
    
    @Test("It waits for 10 seconds, counted once from the tap, also when Witly still looks beside the replies")
    func makeSheetLookHasOneLimit() async throws {
        IdeasURLProtocol.server.askedDelay = 0.6
        let viewModel = try await roundWithLookOnItsWay([Self.meme("i1")], delay: 1)
        #expect(viewModel.makeSheetLookLimit == .seconds(10))
        viewModel.makeSheetLookLimit = .milliseconds(200)
        viewModel.make(.meme)
        #expect(viewModel.isLookingForMakeSheet)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(IdeasURLProtocol.server.ideaStreamsOver == 0)
        #expect(viewModel.state.ideas.isEmpty)
        try await waitUntil { viewModel.lateIdeaToFillIn(for: .meme)?.id == "i1" }
        #expect(!viewModel.isLookingForMakeSheet)
    }
    
    @Test("While Witly still looks beside the replies the sheet doesn't wait for that, and asks at once")
    func makeSheetAsksBesideTheLookBesideTheReplies() async throws {
        IdeasURLProtocol.server.askedIdeas = [Self.meme("i2")]
        IdeasURLProtocol.server.askedDelay = 0
        let viewModel = try await roundWithLookOnItsWay([], delay: 1.5)
        viewModel.make(.meme)
        #expect(viewModel.isLookingForMakeSheet)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(IdeasURLProtocol.server.ideaStreamsOver == 0)
        #expect(viewModel.lateIdeaToFillIn(for: .meme)?.id == "i2")
        let bodies = try IdeasURLProtocol.server.asked.map { try JSONSerialization.jsonObject(with: $0) as? NSDictionary }
        #expect(bodies.count == 2)
        #expect(bodies.last == ["room_id": "!a:b", "kind": "meme", "asked": true])
    }
    
    @Test("When its own look finds nothing the sheet still takes what the one beside the replies finds")
    func makeSheetTakesWhatIsFoundBesideTheReplies() async throws {
        IdeasURLProtocol.server.askedDelay = 0
        let viewModel = try await roundWithLookOnItsWay([Self.meme("i1")], delay: 1)
        viewModel.make(.meme)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(IdeasURLProtocol.server.ideaStreamsOver == 1)
        #expect(viewModel.lateIdeaToFillIn(for: .meme)?.id == "i1")
        #expect(IdeasURLProtocol.server.asked.count == 2)
    }
    
    @Test("While the replies are still being made the sheet asks at once, and then Witly doesn't look beside them too", arguments: [true, false])
    func makeSheetWhileTheRepliesAreMade(isFoundBeforeThem: Bool) async throws {
        IdeasURLProtocol.server.answerDelay = isFoundBeforeThem ? 1 : 0.2
        IdeasURLProtocol.server.askedDelay = isFoundBeforeThem ? 0 : 1
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        IdeasURLProtocol.server.askedIdeas = [Self.meme("i2")]
        let viewModel = makeViewModelForMakeSheet()
        viewModel.generate()
        #expect(viewModel.state.phase == .generating)
        viewModel.make(.meme)
        #expect(viewModel.isLookingForMakeSheet)
        try await waitUntil { isFoundBeforeThem ? !viewModel.isLookingForMakeSheet : viewModel.state.phase == .ready }
        #expect(viewModel.state.phase == (isFoundBeforeThem ? .generating : .ready))
        #expect(viewModel.isLookingForMakeSheet == !isFoundBeforeThem)
        
        try await waitUntil { viewModel.state.phase == .ready && !viewModel.isLookingForMakeSheet }
        #expect(viewModel.lateIdeaToFillIn(for: .meme)?.id == "i2")
        try await Task.sleep(for: .milliseconds(200))
        #expect(IdeasURLProtocol.server.asked.count == 1)
        #expect(IdeasURLProtocol.server.rounds == 1, "Only replies cost credits")
        let body = try JSONSerialization.jsonObject(with: #require(IdeasURLProtocol.server.asked.last)) as? NSDictionary
        #expect(body == ["room_id": "!a:b", "kind": "meme", "asked": true])
    }
    
    @Test("When the replies fail meanwhile, the sheet still gets what Witly finds for it")
    func makeSheetWhileRepliesFail() async throws {
        IdeasURLProtocol.server.replies = []
        IdeasURLProtocol.server.askedIdeas = [Self.meme("i1")]
        IdeasURLProtocol.server.askedDelay = 0.6
        let viewModel = makeViewModelForMakeSheet()
        viewModel.generate()
        viewModel.make(.meme)
        try await waitUntil { viewModel.state.phase == .failed }
        #expect(viewModel.isLookingForMakeSheet)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(viewModel.state.phase == .failed)
        #expect(viewModel.lateIdeaToFillIn(for: .meme)?.id == "i1")
        #expect(IdeasURLProtocol.server.asked.count == 1)
    }
    
    @Test("Never where Witly is off, and a chat where it is switched off stops looking")
    func makeSheetWhereWitlyIsOff() async throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = try await roundWithoutIdeas(assistant)
        IdeasURLProtocol.server.ideasDelay = 0.3
        viewModel.make(.meme)
        #expect(viewModel.isLookingForMakeSheet)
        viewModel.turnedOff()
        #expect(!viewModel.isLookingForMakeSheet)
        
        assistant.knows.loader.chatsOff.changed("!a:b", isOff: true)
        viewModel.draftToMake = nil
        viewModel.make(.meme)
        #expect(!viewModel.isLookingForMakeSheet)
    }
    
    @Test("Opened again while Witly looks, also for another kind, the sheet waits for that look and asks for no second one")
    func makeSheetNeverLooksTwiceAtOnce() async throws {
        let viewModel = try await roundWithoutIdeas()
        IdeasURLProtocol.server.askedIdeas = [Self.picture("i1")]
        IdeasURLProtocol.server.askedDelay = 0.5
        viewModel.make(.meme)
        try await waitUntil { IdeasURLProtocol.server.asked.count == 2 }
        viewModel.draftToMake = nil
        viewModel.make(.image)
        #expect(viewModel.isLookingForMakeSheet)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(viewModel.lateIdeaToFillIn(for: .image)?.id == "i1")
        #expect(IdeasURLProtocol.server.asked.count == 2)
        let body = try JSONSerialization.jsonObject(with: #require(IdeasURLProtocol.server.asked.last)) as? NSDictionary
        #expect(body?["kind"] as? String == "meme")
    }
    
    @Test("Not without credits, and that doesn't count as having looked")
    func makeSheetWithoutCredits() async throws {
        let assistant = WitlyAssistant.inert()
        let viewModel = try await roundWithoutIdeas(assistant)
        assistant.credits.requestWasRefused()
        viewModel.make(.meme)
        #expect(!viewModel.isLookingForMakeSheet)
        try await Task.sleep(for: .milliseconds(200))
        #expect(IdeasURLProtocol.server.asked.count == 1)
        #expect(assistant.makeSheetLooks.moment(in: "!a:b") == nil)
    }
    
    @Test("An idea for the sheet that finds both places taken by then isn't lost: it doesn't count as having looked")
    func makeSheetIdeaWithoutAPlace() async throws {
        IdeasURLProtocol.server.askedIdeas = [Self.meme("i3")]
        IdeasURLProtocol.server.askedDelay = 1
        let assistant = WitlyAssistant.inert()
        let viewModel = try await roundWithLookOnItsWay([Self.picture("i1"), Self.picture("i2")], assistant)
        viewModel.make(.meme)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(viewModel.state.ideas.map(\.id) == ["i1", "i2"])
        #expect(IdeasURLProtocol.server.asked.count == 2)
        #expect(assistant.makeSheetLooks.moment(in: "!a:b") == nil)
    }
    
    @Test("What Witly found for the sheet stays with new replies, also when they fail, and one from beside the replies goes with them", arguments: [false, true])
    func askedIdeaStaysWithNewReplies(isFailing: Bool) async throws {
        IdeasURLProtocol.server.ideas = [Self.picture("i1")]
        IdeasURLProtocol.server.askedIdeas = [Self.meme("i2")]
        let viewModel = try await roundForMakeSheet([Self.picture("i1")])
        viewModel.make(.meme)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(viewModel.ideasToMake.map(\.id) == ["i1", "i2"])
        let place = viewModel.ideasToMake.last?.place
        
        IdeasURLProtocol.server.ideas = []
        if isFailing {
            IdeasURLProtocol.server.replies = []
        }
        viewModel.generate()
        #expect(viewModel.state.ideas.map(\.id) == ["i2"])
        try await waitUntil { viewModel.state.phase == (isFailing ? .failed : .ready) }
        #expect(viewModel.state.ideas.map(\.id) == ["i2"])
        #expect(viewModel.state.ideas.first?.place == place, "It keeps its colour")
        
        viewModel.turnedOff()
        #expect(viewModel.state.ideas.isEmpty)
    }
    
    @Test("But not once there is a newer message: the user's own, or anybody's while they reply to one", arguments: [true, false])
    func askedIdeaGoesWithNewRepliesAfterAMessage(isOwn: Bool) async throws {
        let old = message("$1", at: 50)
        let timeline = TimelineControllerMock(.init(timelineItems: [old]))
        let card = WitlyIdeaCard(composer: composer.context)
        card.offersMaking = true
        let viewModel = makeViewModel(timelineController: timeline, ideaCard: card)
        if isOwn {
            viewModel.generate()
        } else {
            viewModel.suggestReply(toEventID: "$1")
        }
        try await waitUntil { viewModel.state.phase == .ready && IdeasURLProtocol.server.ideaStreams == 1 }
        IdeasURLProtocol.server.askedIdeas = [Self.meme("i1")]
        viewModel.make(.meme)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(viewModel.state.ideas.map(\.id) == ["i1"])
        
        update(timeline, [old, message("$2", at: 100, isOutgoing: isOwn)])
        #expect(viewModel.state.ideas.map(\.id) == ["i1"], "It stays with its replies")
        viewModel.generate()
        #expect(viewModel.state.ideas.isEmpty)
        viewModel.stop()
    }
    
    /// The replies are there, and Witly still looks beside them.
    private func roundWithLookOnItsWay(_ ideas: [String], delay: TimeInterval = 0.5,
                                       _ assistant: WitlyAssistant = .inert()) async throws -> WitlyRoomSuggestionsViewModel {
        IdeasURLProtocol.server.ideas = ideas
        IdeasURLProtocol.server.ideasDelay = delay
        let viewModel = makeViewModelForMakeSheet(assistant: assistant)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && IdeasURLProtocol.server.ideaStreams == 1 }
        return viewModel
    }
    
    @Test("A new message ends the look, and nothing late is filled in for what was said before. The sheet says that Witly looks until its time is over")
    func makeSheetLookEndsWithANewMessage() async throws {
        let (viewModel, sendMessage) = try await lookWithATimeline()
        viewModel.makeSheetLookLimit = .milliseconds(900)
        viewModel.make(.meme)
        #expect(viewModel.isLookingForMakeSheet)
        try await waitUntil { IdeasURLProtocol.server.asked.count == 2 }
        sendMessage()
        #expect(viewModel.isLookingForMakeSheet)
        try await Task.sleep(for: .milliseconds(600))
        #expect(viewModel.lateIdeaToFillIn(for: .meme) == nil)
        try await waitUntil { !viewModel.isLookingForMakeSheet }
        #expect(viewModel.lateIdeaToFillIn(for: .meme) == nil)
        #expect(IdeasURLProtocol.server.asked.count == 2, "It doesn't ask again")
        viewModel.stop()
    }
    
    @Test("What Witly finds beside the replies to that new message still goes into the sheet")
    func makeSheetTakesAnIdeaForANewMessage() async throws {
        let (viewModel, sendMessage) = try await lookWithATimeline()
        viewModel.make(.meme)
        try await waitUntil { IdeasURLProtocol.server.asked.count == 2 }
        sendMessage()
        IdeasURLProtocol.server.ideas = [Self.meme("i2")]
        viewModel.generate(isAutomatic: true)
        #expect(viewModel.isLookingForMakeSheet)
        try await waitUntil { viewModel.lateIdeaToFillIn(for: .meme)?.id == "i2" }
        #expect(IdeasURLProtocol.server.asked.count == 3)
        viewModel.stop()
        #expect(!viewModel.isLookingForMakeSheet)
    }
    
    @Test("Once the sheet is closed, a new message ends it at once")
    func closedMakeSheetStopsLookingWithANewMessage() async throws {
        let (viewModel, sendMessage) = try await lookWithATimeline()
        viewModel.make(.meme)
        viewModel.draftToMake = nil
        sendMessage()
        #expect(!viewModel.isLookingForMakeSheet)
        viewModel.stop()
    }
    
    /// The replies are there, Witly still looks beside them, and somebody else can write.
    private func lookWithATimeline() async throws -> (WitlyRoomSuggestionsViewModel, sendMessage: () -> Void) {
        let old = message("$1", at: 50)
        let timeline = TimelineControllerMock(.init(timelineItems: [old]))
        let card = WitlyIdeaCard(composer: composer.context)
        card.offersMaking = true
        let viewModel = makeViewModel(timelineController: timeline, ideaCard: card)
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        IdeasURLProtocol.server.ideasDelay = 0.5
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && IdeasURLProtocol.server.ideaStreams == 1 }
        return (viewModel, { update(timeline, [old, message("$2", at: 100)]) })
    }
    
    @Test("Ideas beside a newer round that came to nothing don't join the older one that is brought back")
    func ideasOfANewerRound() async throws {
        let assistant = WitlyAssistant.inert()
        _ = try await roundThatWasLeft(assistant)
        let viewModel = makeViewModel(assistant: assistant)
        IdeasURLProtocol.server.replies = [#"{"index":0,"id":"r2:0","format":"hologram","text":"Reply"}"#]
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        IdeasURLProtocol.server.ideasDelay = 0.5
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .idle }
        viewModel.showIdeas()
        #expect(viewModel.state.suggestions.count == 1)
        try await Task.sleep(for: .milliseconds(800))
        #expect(viewModel.state.ideas.isEmpty)
    }
    
    /// Witly has looked beside the replies, and found nothing.
    private func roundWithoutIdeas(_ assistant: WitlyAssistant = .inert()) async throws -> WitlyRoomSuggestionsViewModel {
        let viewModel = makeViewModelForMakeSheet(assistant: assistant)
        viewModel.generate()
        try await waitUntil { viewModel.state.phase == .ready && IdeasURLProtocol.server.ideaStreams == 1 }
        try await Task.sleep(for: .milliseconds(200))
        return viewModel
    }
    
    /// The replies are there, and Witly still looks for the one idea that it will have.
    private func leaveDuringLook(_ assistant: WitlyAssistant, clock: Clock? = nil) async throws {
        IdeasURLProtocol.server.ideas = [Self.meme("i1")]
        IdeasURLProtocol.server.ideasDelay = 0.5
        let left = makeViewModelForMakeSheet(clock: clock, assistant: assistant)
        left.generate()
        try await waitUntil { left.state.phase == .ready && IdeasURLProtocol.server.ideaStreams == 1 }
        left.stop()
        #expect(left.state.ideas.isEmpty)
        IdeasURLProtocol.server.ideasDelay = 0
    }
}

/// One reply in every round, and the ideas that `server` says.
private final nonisolated class IdeasURLProtocol: URLProtocol {
    struct Server {
        var ideasStatus = 202
        var ideas: [String] = []
        /// For the Make sheet.
        var askedIdeas: [String] = []
        var isAskedFailing = false
        /// Before the request for replies is answered.
        var answerDelay: TimeInterval = 0
        var replies = [#"{"index":0,"id":"r1:0","format":"text","text":"Reply"}"#]
        /// How long after the replies they come.
        var ideasDelay: TimeInterval = 0
        /// The same for the Make sheet. Nil for the same time.
        var askedDelay: TimeInterval?
        /// The bodies of `POST /ideas`.
        var asked: [Data] = []
        var ideaStreams = 0
        /// Those that were answered.
        var ideaStreamsOver = 0
        /// How often replies were asked for.
        var rounds = 0
    }
    
    private struct Answer {
        let status: Int
        let body: String
        let isIdeaStream: Bool
    }
    
    private static let state = OSAllocatedUnfairLock(initialState: Server())
    
    static var server: Server {
        get { state.withLock { $0 } }
        set { state.withLock { $0 = newValue } }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        let server = Self.server
        switch request.url?.path() ?? "" {
        case let path where path.hasSuffix("/suggestions"):
            Self.state.withLock { $0.rounds += 1 }
            answer(202, #"{"task_id":"t1","stream_key":"replies","request_id":"r1"}"#, after: server.answerDelay)
        case let path where path.hasSuffix("/ideas"):
            let body = Self.body(of: request)
            Self.state.withLock { $0.asked.append(body) }
            let isForSheet = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["asked"] != nil
            answer(server.ideasStatus, server.ideasStatus == 202 ? #"{"request_id":"r2","stream_key":"\#(isForSheet ? "asked-cards" : "idea-cards")"}"# : "")
        case let path where path.hasSuffix("/ai/stream/replies"):
            answer(200, Self.stream(server.replies))
        case let path where path.hasSuffix("/ai/stream/asked-cards"):
            answer(200, server.isAskedFailing ? "event: error\ndata: {\"code\":\"ideas_failed\"}\n\n" : Self.stream(server.askedIdeas),
                   after: server.askedDelay ?? server.ideasDelay)
        case let path where path.hasSuffix("/ai/stream/idea-cards"):
            Self.state.withLock { $0.ideaStreams += 1 }
            answer(200, Self.stream(server.ideas), after: server.ideasDelay, isIdeaStream: true)
        default:
            answer(404, "")
        }
    }
    
    override func stopLoading() { }
    
    /// All requests share one thread, so a late answer must not hold up the others.
    private func answer(_ status: Int, _ body: String, after delay: TimeInterval = 0, isIdeaStream: Bool = false) {
        let answer = Answer(status: status, body: body, isIdeaStream: isIdeaStream)
        if delay > 0 {
            perform(#selector(send), with: answer, afterDelay: delay)
        } else {
            send(answer)
        }
    }
    
    @objc private func send(_ answer: Any) {
        guard let answer = answer as? Answer, let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
        if answer.isIdeaStream {
            Self.state.withLock { $0.ideaStreamsOver += 1 }
        }
    }
    
    private static func stream(_ cards: [String]) -> String {
        cards.map { "event: suggestion\ndata: \($0)\n\n" }.joined() + "event: done\ndata: {\"total\":\(cards.count),\"tokens_used\":0}\n\n"
    }
    
    /// A request's body reaches a `URLProtocol` as a stream.
    private static func body(of request: URLRequest) -> Data {
        guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }
        stream.open()
        defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 1024)
        let count = stream.read(&buffer, maxLength: buffer.count)
        return Data(buffer.prefix(max(0, count)))
    }
}

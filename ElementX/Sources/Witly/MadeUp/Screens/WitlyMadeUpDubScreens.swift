//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// Priya's chat before the first tap on the mascot, whatever the switch says. From there every tap works, with five moods. The subclasses are
/// what each tap leads to, with names that `scripts/cloud-pictures.py` of AGChat can take.
class WitlyMadeUpDubScreen: WitlyMadeUpScreen {
    enum Case {
        case resting
        /// The first reply, with Make and Suggestions.
        case reply
        /// The same, for a message that came in while the chat was open.
        case arrived
        /// The first reply is being made, and never comes.
        case thinking
        case moods
        /// The reply in the second mood.
        case next
        /// New replies in all moods are being made, and never come.
        case again
        case make
        /// The same with the prices and the credits there already, as in the app some time after its start.
        case makeLoaded
        case hint
        /// The user put it away again.
        case away
        /// It says that the reply can be swiped. It comes sooner and stays, for pictures. On `dubReply` it comes and goes as in the app.
        case swipe
        /// The same with Reduce Motion.
        case swipeStill
        /// The credits were used up after the replies were made, and the user has asked for one more.
        case out
        /// The card with popular memes and GIFs, from "GIFs and memes" in the row.
        case gifsCard
        /// The same for a held message, which is the quote above it.
        case gifsReply
    }
    
    override class var name: String {
        "dub"
    }
    
    var shown: Case {
        .resting
    }
    
    var moods: [WitlyMood] {
        WitlyMadeUp.moods
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = WitlyMadeUp.ideaAnswers(WitlyMadeUp.replies.prefix(max(3, moods.count)).map(\.text), moods: moods)
        if shown == .thinking {
            answers["POST /suggestions"]?.isMissing = true
        }
        return super.answers.merging(answers) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpDubView(shown: shown))
    }
}

final class WitlyMadeUpDubReplyScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubReply"
    }
    
    override var shown: Case {
        .reply
    }
}

final class WitlyMadeUpDubArrivedScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubArrived"
    }
    
    override var shown: Case {
        .arrived
    }
}

final class WitlyMadeUpDubThinkingScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubThinking"
    }
    
    override var shown: Case {
        .thinking
    }
}

class WitlyMadeUpDubMoodsScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubMoods"
    }
    
    override var shown: Case {
        .moods
    }
}

final class WitlyMadeUpDubOneMoodScreen: WitlyMadeUpDubMoodsScreen {
    override class var name: String {
        "dubOneMood"
    }
    
    override var moods: [WitlyMood] {
        Array(WitlyMadeUp.moods.prefix(1))
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.ideaAnswers([WitlyMadeUp.replies[0].text], moods: moods)) { $1 }
    }
}

/// As from an older server.
final class WitlyMadeUpDubNoMoodsScreen: WitlyMadeUpDubMoodsScreen {
    override class var name: String {
        "dubNoMoods"
    }
    
    override var moods: [WitlyMood] {
        []
    }
}

final class WitlyMadeUpDubNextScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubNext"
    }
    
    override var shown: Case {
        .next
    }
}

final class WitlyMadeUpDubAgainScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubAgain"
    }
    
    override var shown: Case {
        .again
    }
}

class WitlyMadeUpDubMakeScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubMake"
    }
    
    override var shown: Case {
        .make
    }
    
    /// With the popular memes and GIFs, for the third picture on the Make sheet.
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.popularAnswers) { $1 }
    }
}

/// "GIFs and memes" between Make and Suggestions, as the popular memes and GIFs are on.
class WitlyMadeUpDubGIFsScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubGifs"
    }
    
    override var shown: Case {
        .reply
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.popularAnswers) { $1 }
    }
}

class WitlyMadeUpDubGIFsCardScreen: WitlyMadeUpDubGIFsScreen {
    override class var name: String {
        "dubGifsCard"
    }
    
    override var shown: Case {
        .gifsCard
    }
}

final class WitlyMadeUpDubGIFsReplyScreen: WitlyMadeUpDubGIFsScreen {
    override static var name: String {
        "dubGifsReply"
    }
    
    override var shown: Case {
        .gifsReply
    }
}

/// Send takes no tap for twelve seconds once the picture is there, as a UI test is slower than a person.
final class WitlyMadeUpDubGIFsCardSlowScreen: WitlyMadeUpDubGIFsCardScreen {
    override static var name: String {
        "dubGifsCardSlow"
    }
    
    override var view: AnyView {
        AnyView(super.view.environment(\.witlyPopularRestTime, .seconds(12)))
    }
}

/// No credits and no reply, so the row has only "GIFs and memes".
final class WitlyMadeUpDubGIFsOutScreen: WitlyMadeUpDubGIFsScreen {
    override static var name: String {
        "dubGifsOut"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.noCredits) { $1 }
    }
}

final class WitlyMadeUpDubMakeLoadedScreen: WitlyMadeUpDubMakeScreen {
    override class var name: String {
        "dubMakeLoaded"
    }
    
    override var shown: Case {
        .makeLoaded
    }
}

/// Witly has an idea for a meme and one for a video, which wait for the Make sheet.
class WitlyMadeUpDubMakeIdeasScreen: WitlyMadeUpDubMakeScreen {
    override class var name: String {
        "dubMakeIdeas"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.stickerAnswers(WitlyMadeUp.ideas)) { $1 }
    }
}

/// The same ideas after 25 seconds. A sheet that is open by then has said that there is none.
final class WitlyMadeUpDubMakeLateScreen: WitlyMadeUpDubMakeIdeasScreen {
    override class var name: String {
        "dubMakeLate"
    }
    
    /// The menu of the mascot has "Make something" only once the app knows what can be made.
    override var shown: Case {
        .makeLoaded
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers
        answers["GET /ai/stream/made-up-stickers"]?.delay = 25
        return answers
    }
}

/// Witly has no idea beside the replies, and looks for one when the sheet is opened. It takes 6 seconds, and finds one only for a meme.
final class WitlyMadeUpDubMakeLookScreen: WitlyMadeUpDubMakeIdeasScreen {
    override class var name: String {
        "dubMakeLook"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers.merging(WitlyMadeUp.stickerAnswers(Array(WitlyMadeUp.ideas.prefix(1)))) { $1 }
        var nothing = WitlyMadeUpAnswer("event: done\ndata: {}\n\n")
        answers["GET /ai/stream/made-up-no-stickers"] = nothing
        nothing.delay = 6
        answers["GET /ai/stream/made-up-no-stickers-late"] = nothing
        answers["GET /ai/stream/made-up-stickers"]?.delay = 6
        // Beside the replies, which name no kind.
        var asked = WitlyMadeUpAnswer(#"{"request_id": "stickers", "stream_key": "made-up-no-stickers"}"#)
        asked.jsonByKind = ["meme": #"{"request_id": "stickers", "stream_key": "made-up-stickers"}"#,
                            "image": #"{"request_id": "stickers", "stream_key": "made-up-no-stickers-late"}"#,
                            "video": #"{"request_id": "stickers", "stream_key": "made-up-no-stickers-late"}"#]
        answers["POST /ideas"] = asked
        return answers
    }
}

final class WitlyMadeUpDubHintScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubHint"
    }
    
    override var shown: Case {
        .hint
    }
}

final class WitlyMadeUpDubAwayScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubAway"
    }
    
    override var shown: Case {
        .away
    }
}

final class WitlyMadeUpDubSwipeScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubSwipe"
    }
    
    override var shown: Case {
        .swipe
    }
}

final class WitlyMadeUpDubSwipeStillScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubSwipeStill"
    }
    
    override var shown: Case {
        .swipeStill
    }
}

/// The credits are running low, which it says once the round is there.
final class WitlyMadeUpDubLowScreen: WitlyMadeUpDubMoodsScreen {
    override class var name: String {
        "dubLow"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /ai/credits": #"{"tokens_allocated": 2000000, "tokens_remaining": 12000, "reset_period": "month", "last_reset_at": "2026-12-01T00:00:00Z"}"#]) { $1 }
    }
}

/// The first tap without credits.
final class WitlyMadeUpDubOutScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubOut"
    }
    
    override var shown: Case {
        .reply
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.noCredits) { $1 }
    }
}

/// The replies that are there stay without credits.
final class WitlyMadeUpDubOutRepliesScreen: WitlyMadeUpDubScreen {
    override class var name: String {
        "dubOutReplies"
    }
    
    override var shown: Case {
        .out
    }
}

private extension WitlyMadeUp {
    static let noCredits: [String: WitlyMadeUpAnswer] = [
        "GET /ai/credits": #"{"tokens_allocated": 2000000, "tokens_remaining": 0, "reset_period": "month", "last_reset_at": "2026-12-01T00:00:00Z"}"#,
        "POST /suggestions": .init(#"{"detail": {"code": "credit_exceeded", "message": "Token budget exceeded"}}"#, status: 402)
    ]
}

private struct WitlyMadeUpDubView: View {
    let shown: WitlyMadeUpDubScreen.Case
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], showsIdeaCard: true)
    /// Once, and not a `task` of the view: that ends without a word when the view goes for a moment, and then taps the mascot a second time.
    @State private var starting: Task<Void, Never>?
    
    var body: some View {
        chat.screen
            .onAppear {
                guard starting == nil else { return }
                starting = Task {
                    await chat.waitUntilOpen()
                    await start()
                }
            }
    }
    
    private func start() async {
        let suggestions = chat.suggestions
        guard let card = suggestions.ideaCard else { return }
        card.offersMaking = true
        switch shown {
        case .resting:
            return
        case .arrived:
            suggestions.generate(isAutomatic: true)
            await waitForRound()
            card.roundStarted(isAsked: false, isForNews: true)
            card.ideaArrived()
            return
        case .swipe, .swipeStill:
            suggestions.swipeHint.times.wait = .seconds(1)
            suggestions.swipeHint.times.stay = .seconds(600)
            suggestions.swipeHint.isAlwaysStill = shown == .swipeStill
            suggestions.fieldMascotTapped()
        default:
            suggestions.fieldMascotTapped()
        }
        await waitForRound()
        switch shown {
        case .resting, .reply, .arrived, .thinking, .swipe, .swipeStill:
            break
        case .moods:
            await open(.moods)
        case .next:
            await open(.moods)
            suggestions.stepIdea(by: 1)
        case .again:
            await open(.moods)
            WitlyMadeUpServer.answers.withLock { $0["POST /suggestions"]?.isMissing = true }
            suggestions.generate()
        case .out:
            await open(.moods)
            WitlyMadeUpServer.answers.withLock {
                $0["GET /ai/credits"] = #"{"tokens_allocated": 2000000, "tokens_remaining": 0, "reset_period": "month", "last_reset_at": "2026-12-01T00:00:00Z"}"#
            }
            await suggestions.assistant.credits.refresh()
            // Sooner it would be the second of two quick taps.
            try? await Task.sleep(for: .seconds(1))
            if let mood = suggestions.idea?.mood {
                suggestions.moodTapped(mood)
            }
        case .make:
            await open(.make)
        case .makeLoaded:
            await suggestions.assistant.refresh()
            await open(.make)
        case .hint:
            await open(.hint)
        case .gifsCard:
            await open(.makeAndSuggestions)
            await suggestions.assistant.popular.refresh()
            suggestions.openPopular()
        case .gifsReply:
            await open(.makeAndSuggestions)
            await suggestions.assistant.popular.refresh()
            if let message = WitlyMadeUp.chats[0].timelineItems.compactMap({ $0 as? TextRoomTimelineItem }).last(where: { !$0.isOutgoing }) {
                suggestions.openPopular(replyingTo: message)
            }
        case .away:
            suggestions.fieldMascotTapped()
        }
    }
    
    /// Until the card is up with that row and has stayed so for a moment. On a busy Mac it can still be closed when the round is there, and then
    /// nothing would open the row. The line in the log tells a row that never opened from one that isn't drawn.
    private func open(_ row: WitlyIdeaCard.Row) async {
        let suggestions = chat.suggestions
        guard let card = suggestions.ideaCard else { return }
        var checks = 0
        while checks < 3 {
            checks = card.isUp && card.row == row ? checks + 1 : 0
            if !card.isOpen, suggestions.idea != nil, card.canTakeIdea, card.canGetRoom {
                suggestions.fieldMascotTapped()
            }
            if card.row != row {
                if row == .moods {
                    suggestions.openMoods()
                } else {
                    card.show(row)
                }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        WitlyLog.info("made-up chat: the card is up: \(card.isUp), its row: \(card.row)")
    }
    
    private func waitForRound() async {
        while [.idle, .generating, .streaming].contains(chat.suggestions.state.phase) {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
#endif

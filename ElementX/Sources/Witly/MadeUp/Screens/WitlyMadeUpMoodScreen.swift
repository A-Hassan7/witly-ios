//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// Priya's chat with an idea in each of several moods and the moods in the row under it, whatever the switch says. `WITLY_MOODS` is how many: 0, 1, 3, 5 (without it
/// as well), 8, or up to 30 for a row that is full on an iPhone on its side too. `WITLY_IDEA=long` makes the first idea a long one, `WITLY_IDEA=short`
/// one of a single line, and `WITLY_IDEA=pictures` puts two ideas for pictures beside the card.
/// `WITLY_MOOD=<case>` says what has happened. A tap on the chosen mood gets a new idea every time, or what the case says.
class WitlyMadeUpMoodScreen: WitlyMadeUpScreen {
    enum Case: String {
        /// The first mood is chosen.
        case first
        /// The last one is, to see that the row has scrolled to it. With 8 moods it has a long name.
        case last
        /// Two ideas in the first mood, and one without a mood on the card.
        case extra
        /// A mood that isn't in the catalog is chosen, and the ideas have a shape that the app doesn't know.
        case unknown
        /// The first three moods have names about as long as the server takes, the first of them in one word.
        case longNames
        /// One more idea is there.
        case more
        /// One more idea is being made, and never comes.
        case thinking
        case failed
        case credits
        /// The credits are running low, which it says once the round is there.
        case low
        /// The mood was switched off meanwhile.
        case gone
        /// "Reply ideas", with an idea and without one. In the app a tap on the mascot opens it where the card can't get room.
        case menu
        case menuEmpty
        /// The mascot was held: its menu, the same with the finger over a row, and with a hint.
        case held
        case heldSlide
        case heldHint
    }
    
    fileprivate static let unknownMood = WitlyMood(id: "brand_new", name: "Brand new", emoji: "🪩")
    fileprivate static let hasPictures = ProcessInfo.witlySetting("WITLY_IDEA") == "pictures"
    
    private let count = ProcessInfo.witlySetting("WITLY_MOODS").flatMap(Int.init) ?? 5
    
    override class var name: String {
        "chat-moods"
    }
    
    fileprivate var shown: Case {
        ProcessInfo.witlySetting("WITLY_MOOD").flatMap(Case.init) ?? .first
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers.merging(roundAnswers) { $1 }
        if shown == .low {
            answers["GET /ai/credits"] = .init(#"{"tokens_allocated": 2000000, "tokens_remaining": 12000, "reset_period": "month", "last_reset_at": "2026-12-01T00:00:00Z"}"#)
        }
        return Self.hasPictures ? answers.merging(WitlyMadeUp.stickerAnswers(WitlyMadeUp.ideas)) { $1 } : answers
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpMoodView(shown: shown, roundAnswers: roundAnswers))
    }
    
    private var roundAnswers: [String: WitlyMadeUpAnswer] {
        var moods = Array(WitlyMadeUp.manyMoods.prefix(count))
        var ideas = WitlyMadeUp.replies.map(\.text)
        // Without moods a round has three.
        ideas = Array(ideas.prefix(moods.isEmpty ? 3 : moods.count))
        for number in moods.count..<max(moods.count, min(count, 30)) {
            moods.append(.init(id: "mood-\(number + 1)", name: "Mood \(number + 1)", emoji: "🎲"))
            ideas.append("idea \(number + 1)")
        }
        switch ProcessInfo.witlySetting("WITLY_IDEA") {
        case "long": ideas[0] = WitlyMadeUp.longReply
        case "short": ideas[0] = "deal"
        default: break
        }
        switch shown {
        case .extra:
            moods.append(contentsOf: moods.prefix(1))
            ideas += ["he said that about the cape in may as well", "didn’t he promise to stop after the wedding?"]
        case .unknown:
            moods.append(Self.unknownMood)
            ideas.append("i’ll hold the cape. that’s my part")
        case .longNames:
            let names = ["Overenthusiasticallyandunapologetically", "Straight to the point, but with a wink", "A little nervous and trying to hide it"]
            for (index, name) in names.enumerated() where index < moods.count {
                moods[index] = .init(id: moods[index].id, name: name, emoji: moods[index].emoji)
            }
        default:
            break
        }
        return WitlyMadeUp.ideaAnswers(ideas, moods: moods, shape: shown == .unknown ? "hologram" : "line")
    }
    
    /// To a request for one more idea.
    fileprivate static func answersToOneMore(_ shown: Case, number: Int) -> [String: WitlyMadeUpAnswer] {
        let ideas = ["we clap until the neighbours join in", "the cape stays on. those are the rules", "six minutes is long. i’ll bring snacks", "🙌"]
        var answers = WitlyMadeUp.ideaAnswers([ideas[number % ideas.count]], id: "more-\(number)")
        switch shown {
        case .thinking: answers["POST /suggestions"]?.isMissing = true
        case .failed: answers["POST /suggestions"] = .init("{}", status: 500)
        case .credits: answers["POST /suggestions"] = .init(#"{"detail": {"code": "credit_exceeded", "message": "Token budget exceeded"}}"#, status: 402)
        case .gone: answers["POST /suggestions"] = .init(#"{"detail": {"code": "mood_gone", "message": "This mood isn't available any more"}}"#, status: 409)
        default: break
        }
        return answers
    }
}

/// `WITLY_MOOD=low` with a name of its own, for pictures from a cloud simulator.
final class WitlyMadeUpLowCreditsScreen: WitlyMadeUpMoodScreen {
    override class var name: String {
        "chatCreditsLow"
    }
    
    override fileprivate var shown: Case {
        .low
    }
}

/// The menu of the mascot without an idea and without credits.
final class WitlyMadeUpNoCreditsMenuScreen: WitlyMadeUpMoodScreen {
    override class var name: String {
        "chatMenuNoCredits"
    }
    
    override fileprivate var shown: Case {
        .menuEmpty
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /ai/credits": .init(#"{"tokens_allocated": 2000000, "tokens_remaining": 0, "reset_period": "month", "last_reset_at": "2026-12-01T00:00:00Z"}"#)]) { $1 }
    }
}

private struct WitlyMadeUpMoodView: View {
    let shown: WitlyMadeUpMoodScreen.Case
    let roundAnswers: [String: WitlyMadeUpAnswer]
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], showsIdeaCard: true)
    @State private var oneMoreRequests: AnyCancellable?
    
    var body: some View {
        chat.screen
            .task {
                await chat.waitUntilOpen()
                await start()
            }
    }
    
    private func start() async {
        let suggestions = chat.suggestions
        // The server can't tell the two requests apart by their path, so its answer changes before each.
        var number = 0
        oneMoreRequests = suggestions.$moodInProgress.dropFirst().sink { [shown, roundAnswers] mood in
            let answers = mood == nil ? roundAnswers : WitlyMadeUpMoodScreen.answersToOneMore(shown, number: number)
            WitlyMadeUpServer.answers.withLock { $0.merge(answers) { $1 } }
            if mood != nil {
                number += 1
            }
        }
        if WitlyMadeUpMoodScreen.hasPictures {
            suggestions.ideaCard?.offersMaking = true
            suggestions.ideaCard?.showsStickers = true
        }
        guard shown != .menuEmpty else { return suggestions.openMascotMenu() }
        suggestions.generate()
        while suggestions.state.phase != .ready, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
        }
        suggestions.openMoods()
        switch shown {
        case .first, .low, .longNames, .menuEmpty:
            break
        case .last, .extra:
            for _ in suggestions.state.cards.dropFirst() {
                suggestions.stepIdea(by: 1)
            }
        case .unknown:
            suggestions.moodTapped(WitlyMadeUpMoodScreen.unknownMood)
        case .more, .thinking, .failed, .credits, .gone:
            suggestions.refreshIdea()
        case .menu:
            suggestions.openMascotMenu()
        case .held, .heldSlide, .heldHint:
            suggestions.fieldMascotHeld()
            if shown == .heldSlide {
                suggestions.ideaCard?.menuSlide.show(WitlyMascotCardRow.chat)
            } else if shown == .heldHint {
                suggestions.ideaCard?.menuHint = "Keep it kind"
            }
        }
    }
}
#endif

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// Priya's chat in the whole app, with the idea card and two ideas for pictures beside it, which the app itself doesn't show at the moment. A tap on them opens the Make sheet,
/// and Make starts one. The subclasses show what else can come of that. Needs `WITLY_IDEA_CARD=1` and `WITLY_MAKE=1`, and
/// `WITLY_CREATIONS=1` to see what is being made.
class WitlyMadeUpStickersScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "stickers"
    }
    
    /// The best first.
    var ideas: [WitlyIdea] {
        WitlyMadeUp.ideas
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        WitlyIdeaCard.newCardsShowStickers = true
        return super.start(in: context)
    }
    
    /// What Make gets for the idea in front. Nil for something that is being made from then on.
    var answer: WitlyMadeUpAnswer? {
        nil
    }
    
    override var assistantAction: WitlyAssistantAction? {
        .showIdeas(roomID: WitlyMadeUp.chats[0].id)
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers.merging(WitlyMadeUp.ideaAnswers(WitlyMadeUp.replies.map(\.text))) { $1 }
        answers.merge(WitlyMadeUp.stickerAnswers(ideas)) { $1 }
        if let answer, let front = ideas.first {
            answers["POST /create/ideas/\(front.id)"] = answer
        }
        return answers
    }
}

final class WitlyMadeUpOneStickerScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-one"
    }
    
    override var ideas: [WitlyIdea] {
        [WitlyMadeUp.ideas[1]]
    }
}

/// Make takes five seconds to start one, as with a slow server, and the sheet stays as long. The pill may only move once that has gone.
final class WitlyMadeUpSlowStickersScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-slow"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers
        for idea in ideas {
            answers["POST /create/ideas/\(idea.id)"]?.delay = 5
        }
        return answers
    }
}

/// Ask Witly over that chat, where Make takes as long. Needs `WITLY_ASK=1` too.
final class WitlyMadeUpSlowMakeAskScreen: WitlyMadeUpAppScreen {
    override static var name: String {
        "ask-chat-slow"
    }
    
    override var route: AppRoute? {
        .room(roomID: WitlyMadeUp.chats[0].id, via: [])
    }
    
    override var assistantAction: WitlyAssistantAction? {
        .showConversation(.room(id: WitlyMadeUp.chats[0].id))
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers
        answers["POST /create"]?.delay = 5
        return answers
    }
}

/// The server found no emoji for it.
final class WitlyMadeUpPlainStickerScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-plain"
    }
    
    override var ideas: [WitlyIdea] {
        WitlyMadeUp.ideas.map { idea in
            var idea = idea
            idea.emoji = nil
            return idea
        }
    }
}

/// After Make the sheet closes, the sticker is gone, and a short notice says why.
final class WitlyMadeUpStickerGoneScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-gone"
    }
    
    override var answer: WitlyMadeUpAnswer? {
        .init(#"{"detail": {"code": "idea_gone", "message": "m"}}"#, status: 404)
    }
}

/// A video that costs more by now. The answer stays the same here, so each tap on Make says it again.
final class WitlyMadeUpStickerPriceScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-price"
    }
    
    override var ideas: [WitlyIdea] {
        [WitlyMadeUp.ideas[1]]
    }
    
    override var answer: WitlyMadeUpAnswer? {
        WitlyMadeUp.newVideoPrice
    }
}

/// Witly can't check the idea right now.
final class WitlyMadeUpStickerLaterScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-later"
    }
    
    override var answer: WitlyMadeUpAnswer? {
        WitlyMadeUp.tryAgain
    }
}

/// Two are already being made.
final class WitlyMadeUpStickerBusyScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-busy"
    }
    
    override var answer: WitlyMadeUpAnswer? {
        .init(#"{"detail": {"code": "still_busy", "message": "m"}}"#, status: 429)
    }
}

/// The server says that there aren't enough credits.
final class WitlyMadeUpStickerCreditsScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-credits"
    }
    
    override var answer: WitlyMadeUpAnswer? {
        .init(#"{"detail": {"code": "credit_exceeded", "message": "m"}}"#, status: 402)
    }
}

/// The idea went while it was made, and its words with it.
final class WitlyMadeUpStickerFailedScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-failed"
    }
    
    override var answer: WitlyMadeUpAnswer? {
        .init(WitlyMadeUp.json(WitlyMadeUp.object(.init(id: "creation-gone", kind: .meme, status: .failed, reason: "idea_gone",
                                                        roomID: WitlyMadeUp.chats[0].id, ideaID: WitlyMadeUp.ideas[0].id, createdAt: .now))))
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers
        answers["GET /create/creation-gone"] = answer
        return answers
    }
}

/// Witly also thought of a popular GIF, which must not show. It has the row for popular ones in the menu of the mascot, and the link on the
/// Make sheet.
final class WitlyMadeUpPopularStickerScreen: WitlyMadeUpStickersScreen {
    override class var name: String {
        "stickers-popular"
    }
    
    override var ideas: [WitlyIdea] {
        [WitlyIdea(id: "idea-popular", format: .popularGIF, emoji: "👏", words: "karaoke"), WitlyMadeUp.ideas[0]]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(WitlyMadeUp.popularAnswers) { $1 }
    }
}

// MARK: - The sheet

/// The Make sheet as a tap on a sticker opens it.
class WitlyMadeUpMakeIdeaScreen: WitlyMadeUpMakeScreen {
    override class var name: String {
        "make-idea"
    }
    
    var idea: WitlyIdea {
        WitlyMadeUp.ideas[0]
    }
    
    override var draft: WitlyCreationDraft {
        .init(idea: idea, scope: .room(id: WitlyMadeUp.chats[0].id))
    }
}

/// The video costs more by now, and Make was tapped.
final class WitlyMadeUpMakeIdeaPriceScreen: WitlyMadeUpMakeIdeaScreen {
    override class var name: String {
        "make-idea-price"
    }
    
    override var idea: WitlyIdea {
        WitlyMadeUp.ideas[1]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["POST /create/ideas/\(idea.id)": WitlyMadeUp.newVideoPrice]) { $1 }
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        _ = await form.make()
    }
}

/// Witly can't check the idea right now, and Make was tapped.
final class WitlyMadeUpMakeIdeaLaterScreen: WitlyMadeUpMakeIdeaScreen {
    override class var name: String {
        "make-idea-later"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["POST /create/ideas/\(idea.id)": WitlyMadeUp.tryAgain]) { $1 }
    }
    
    override func prepare(_ form: WitlyMakeForm) async {
        _ = await form.make()
    }
}

// MARK: - Answers

extension WitlyMadeUp {
    fileprivate static let newVideoPrice = WitlyMadeUpAnswer(#"{"detail": {"code": "price_first", "message": "m", "credits": 17500, "seconds": 5}}"#, status: 409)
    fileprivate static let tryAgain = WitlyMadeUpAnswer(#"{"detail": {"code": "try_again", "message": "m"}}"#, status: 503)
    
    /// These ideas beside the replies, and one that is being made from each.
    static func stickerAnswers(_ ideas: [WitlyIdea]) -> [String: WitlyMadeUpAnswer] {
        let events = ideas.enumerated().map { index, idea in
            var card: [String: Any] = ["index": index, "id": idea.id, "format": idea.format.rawValue,
                                       "expires_at": Date.now.addingTimeInterval(24 * 60 * 60).formatted(.iso8601)]
            card["emoji"] = idea.emoji
            card["scene"] = idea.scene
            card[idea.format.popularKind != nil ? "search" : idea.format == .meme ? "lettering" : "short_description"] = idea.words
            return "event: suggestion\ndata: \(json(card))\n\n"
        }
        var answers: [String: WitlyMadeUpAnswer] = [
            "POST /ideas": #"{"request_id": "stickers", "stream_key": "made-up-stickers"}"#,
            "GET /ai/stream/made-up-stickers": .init(events.joined() + "event: done\ndata: {}\n\n")
        ]
        for idea in ideas {
            guard let kind = idea.format.kind else { continue }
            let creation = WitlyCreation(id: "creation-\(idea.id)", kind: kind, status: .running, prompt: idea.prompt,
                                         lettering: idea.format == .meme ? idea.lettering : nil, roomID: chats[0].id, ideaID: idea.id, createdAt: .now)
            answers["POST /create/ideas/\(idea.id)"] = .init(json(object(creation)))
            answers["GET /create/\(creation.id)"] = .init(json(object(creation)))
        }
        return answers
    }
}
#endif

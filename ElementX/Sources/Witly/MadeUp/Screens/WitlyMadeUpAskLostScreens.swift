//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// The tab Ask Witly, where the connection is gone for 15 seconds after each question.
final class WitlyMadeUpAskLostScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askLost"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let path = "GET /ai/stream/made-up"
        var answers = super.answers
        for _ in 0..<4 {
            var lost = WitlyMadeUpAnswer("")
            lost.isOffline = true
            lost.changes[path] = answers[path]
            answers[path] = lost
        }
        return answers
    }
}

/// As after the app was closed right after asking and opened again half a minute later. The connection is still bad, so the answer
/// takes some seconds.
class WitlyMadeUpAskClosedScreen: WitlyMadeUpAskTabScreen {
    override class var name: String {
        "askClosed"
    }
    
    fileprivate static let question = "Who tells Jonah?"
    
    var secondsAgo: TimeInterval {
        30
    }
    
    override var keptQuestions: [WitlyKeptQuestion] {
        [.init(request: .init(streamKey: "made-up", askedAt: .now.addingTimeInterval(-secondsAgo)), question: Self.question,
               conversationID: "ask-closed", roomID: nil)]
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        let stream = "GET /ai/stream/made-up"
        let conversation = "GET /ask/conversations/ask-closed"
        let entry = #"{"type": "question", "text": "\#(Self.question)"}"#
        var answers = super.answers
        answers["GET /ask/conversations"] = .init(WitlyMadeUp.json(["conversations": [
            ["id": "ask-closed", "title": Self.question, "updated_at": Date.now.addingTimeInterval(-secondsAgo).formatted(.iso8601)]
        ]]))
        answers[conversation] = .init(#"{"entries": [\#(entry)]}"#)
        // The answer is saved without a page as well.
        var save = WitlyMadeUpAnswer(#"{"cut_after": null}"#)
        save.changes[conversation] = .init("""
        {"entries": [\(entry), {"type": "answer", "text": "Karaoke is on Friday. Nobody has told Jonah yet, and Priya wants to know who will.", "found": true, "sources": []}]}
        """)
        answers["PUT /ask/conversations/ask-closed"] = save
        for _ in 0..<4 {
            var lost = WitlyMadeUpAnswer("")
            lost.isOffline = true
            lost.changes[stream] = answers[stream]
            answers[stream] = lost
        }
        return answers
    }
}

/// The same after six minutes: the server has no answer any more.
final class WitlyMadeUpAskTooLateScreen: WitlyMadeUpAskClosedScreen {
    override class var name: String {
        "askTooLate"
    }
    
    override var secondsAgo: TimeInterval {
        6 * 60
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        var answers = super.answers
        var silence = WitlyMadeUpAnswer("")
        silence.isSilent = true
        answers["GET /ai/stream/made-up"] = silence
        return answers
    }
}
#endif

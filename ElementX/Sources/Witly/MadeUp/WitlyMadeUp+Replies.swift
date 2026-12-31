//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// Invented moods and reply ideas. The moods are read from an answer as the server sends it.
nonisolated extension WitlyMadeUp {
    /// Five, the normal case. `manyMoods` has the eight that the row has to hold as well.
    static let moods = Array(manyMoods.prefix(5))
    static let manyMoods = catalog?.moods ?? []
    /// Of "How Witly sounds": one with three choices, and Flirting, which is a switch.
    static let styleControls = catalog?.styleControls ?? []
    
    /// The longest that Witly writes.
    static let longReply = "we let him do it on one condition: he wears the cape, we stand in the front row with lighters, "
        + "and nobody, whatever happens in the guitar solo, looks him in the eye until it’s over"
    /// One reply to Priya in each of the `manyMoods`.
    static let replies = zip(manyMoods, [
        "six minutes. someone warn the neighbours",
        "let him have it. we’ll clap the loudest",
        "only if you do the solo with your mouth",
        "we let him do it on one condition: he wears the cape",
        "we’ll be right there in the front row",
        "i’ll ask him before friday",
        "wait, has he done this before?",
        "i’ll do it if you come with me"
    ]).map { WitlySuggestion(id: "reply-\($0.id)", text: $1, tone: nil, mood: $0) }
    
    /// A round with these ideas, for one tap on "Suggest replies".
    /// - Parameters:
    ///   - moods: Of the ideas, by their place. Those after the last have none, as all have from an older server.
    ///   - id: What the ids of the ideas begin with.
    ///   - shape: As the server sends it.
    static func ideaAnswers(_ ideas: [String], moods: [WitlyMood] = [], id: String = "idea", shape: String = "line") -> [String: WitlyMadeUpAnswer] {
        let cards = ideas.enumerated().map { index, text in
            let mood = index < moods.count
                ? #", "mood": {"id": "\#(moods[index].id)", "name": "\#(moods[index].name)", "emoji": "\#(moods[index].emoji)"}"# : ""
            return "event: suggestion\ndata: "
                + #"{"index": \#(index), "id": "\#(id)-\#(index)", "format": "text", "shape": "\#(shape)", "text": "\#(text)"\#(mood)}"# + "\n\n"
        }
        return ["POST /suggestions": #"{"task_id": "ideas", "stream_key": "made-up-ideas", "request_id": "ideas"}"#,
                "GET /ai/stream/made-up-ideas": .init(cards.joined() + "event: done\ndata: {}\n\n")]
    }
    
    static let catalogAnswer = """
    {"prompts": [{"feature": "suggestions/me_wittier", "is_default": true, "style_controls": [
      {"id": "boldness", "name": "Boldness", "description": "How daring vs. cautious the suggestions should be.", "default": "medium",
       "options": [{"id": "low", "label": "Low"}, {"id": "medium", "label": "Medium"}, {"id": "high", "label": "High"}]},
      {"id": "flirt", "name": "Flirting", "description": "Lets Witly flirt when the chat is already going there.", "default": "off",
       "options": [{"id": "off", "label": "Off"}, {"id": "on", "label": "On"}]}
    ], "moods": [
      {"id": "dry", "name": "Dry", "emoji": "😏"},
      {"id": "kind", "name": "Kind", "emoji": "🫶"},
      {"id": "daft", "name": "Daft", "emoji": "💀"},
      {"id": "punchline", "name": "Punchline", "emoji": "🥁"},
      {"id": "encouraging", "name": "Gently encouraging", "emoji": "🌤️"},
      {"id": "straight_to_the_point", "name": "Straight to the point", "emoji": "🤝"},
      {"id": "curious", "name": "Curious", "emoji": "🧐"},
      {"id": "a_little_nervous", "name": "A little nervous", "emoji": "🫣"}
    ]}]}
    """
    
    private static let catalog = decode(WitlyCatalogResponse.self, from: catalogAnswer).replies
}
#endif

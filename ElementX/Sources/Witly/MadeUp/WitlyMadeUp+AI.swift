//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// Invented moods, reply ideas, kinds and creations. The moods and kinds are read from an answer as the server is about to
/// send it, so what the screens get is what the app will read.
nonisolated extension WitlyMadeUp {
    /// Five, the normal case. `manyMoods` has the eight that the row has to hold as well.
    static let moods = Array(manyMoods.prefix(5))
    static let manyMoods = decode(WitlyMoodList.self, from: catalogAnswer).moods
    static let kinds = decode(WitlyMakeKindList.self, from: createAnswer).kinds
    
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
    
    /// What the stickers show.
    static let ideas = [
        WitlyIdea(id: "idea-meme", format: .meme, emoji: "🎤", words: "JUST ONE SONG…"),
        WitlyIdea(id: "idea-video", format: .video, emoji: "🦸", words: "Jonah's red cape flies up in the spotlight")
    ]
    
    /// One that is being made, one that is done, and one that wasn't made. The newest first.
    static let creations = [
        WitlyCreation(id: "creation-running", kind: .video, status: .running, prompt: "The spotlight swings onto Jonah as his red cape flies up.",
                      seconds: 5, createdAt: .now),
        WitlyCreation(id: "creation-done", kind: .image, status: .done, prompt: "Jonah on stage at karaoke, tiny crowd, huge red cape.",
                      aspectRatio: "1:1", credits: 1000, createdAt: .now.addingTimeInterval(-3600),
                      result: .init(fileID: "file-done", mediaType: "image/jpeg", width: 1024, height: 1024, expiresAt: .now.addingTimeInterval(6 * 86400))),
        WitlyCreation(id: "creation-failed", kind: .meme, status: .failed, reason: "timeout", prompt: "Jonah taking the stage.",
                      lettering: "JUST ONE SONG…", createdAt: .now.addingTimeInterval(-7200))
    ]
    
    static let catalogAnswer = """
    {"prompts": [{"feature": "suggestions/me_wittier", "is_default": true, "style_controls": [], "moods": [
      {"id": "dry", "name": "Dry", "emoji": "😏"},
      {"id": "kind", "name": "Kind", "emoji": "🫶"},
      {"id": "daft", "name": "Daft", "emoji": "💀"},
      {"id": "punchline", "name": "Punchline", "emoji": "🥁"},
      {"id": "gently_encouraging", "name": "Gently encouraging", "emoji": "🌤️"},
      {"id": "straight_to_the_point", "name": "Straight to the point", "emoji": "🤝"},
      {"id": "curious", "name": "Curious", "emoji": "🧐"},
      {"id": "a_little_nervous", "name": "A little nervous", "emoji": "🫣"}
    ]}]}
    """
    
    static let createAnswer = """
    {"creations": [], "kinds": ["image", "video", "meme"], "kind_details": [
      {"kind": "meme", "name": "Meme", "icon": "face.smiling", "credits": 1000, "credits_per_second": null,
       "boxes": [{"field": "prompt", "max_chars": 200}, {"field": "lettering", "max_chars": 70}],
       "aspect_ratios": ["1:1", "3:4", "4:3", "4:5", "5:4", "9:16", "16:9"], "default_aspect_ratio": "1:1",
       "shape_from_photo": false, "max_photos": 0, "seconds": null},
      {"kind": "image", "name": "Picture", "icon": "photo", "credits": 1000, "credits_per_second": null,
       "boxes": [{"field": "prompt", "max_chars": 2000}],
       "aspect_ratios": ["1:1", "3:4", "4:3", "4:5", "5:4", "9:16", "16:9"], "default_aspect_ratio": "1:1",
       "shape_from_photo": false, "max_photos": 4, "seconds": null},
      {"kind": "video", "name": "Video", "icon": "video", "credits": null, "credits_per_second": 3000,
       "boxes": [{"field": "prompt", "max_chars": 2000}],
       "aspect_ratios": ["1:1", "9:16", "16:9"], "default_aspect_ratio": "9:16",
       "shape_from_photo": true, "max_photos": 1, "seconds": {"min": 3, "max": 10, "default": 5}}
    ]}
    """
    
    private static func decode<Answer: Decodable>(_ type: Answer.Type, from json: String) -> Answer {
        do {
            return try JSONDecoder().decode(type, from: Data(json.utf8))
        } catch {
            fatalError("The made-up answer doesn't fit \(type): \(error)")
        }
    }
}
#endif

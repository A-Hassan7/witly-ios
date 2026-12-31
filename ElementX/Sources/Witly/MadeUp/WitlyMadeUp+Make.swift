//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// Invented ideas, kinds and creations. The kinds are read from an answer as the server sends it.
nonisolated extension WitlyMadeUp {
    static let kinds = decode(WitlyCreationList.self, from: createAnswer).makeKinds ?? []
    
    /// What the stickers show.
    static let ideas = [
        WitlyIdea(id: "idea-meme", format: .meme, emoji: "🎤", words: "JUST ONE SONG…",
                  scene: "Jonah taking the stage. “Just one song.” Six minutes later…"),
        WitlyIdea(id: "idea-video", format: .video, emoji: "🦸", words: "Jonah's red cape flies up in the spotlight",
                  scene: "The spotlight swings onto Jonah as his red cape flies up.")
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
}
#endif

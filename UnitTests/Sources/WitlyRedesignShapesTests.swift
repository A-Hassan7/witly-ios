//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import SwiftUI
import Testing

/// The shapes that the screens of the redesign share. Every answer here is invented.
struct WitlyRedesignShapesTests {
    // MARK: - Moods
    
    @Test
    func theMoodsComeInTheirOrder() throws {
        let list = try decode(WitlyMoodList.self, """
        {"features": [], "prompts": [
          {"feature": "suggestions/banter", "is_default": true, "moods": [{"id": "other", "name": "Other", "emoji": "🙃"}]},
          {"feature": "suggestions/me_wittier", "is_default": false, "moods": []},
          {"feature": "suggestions/me_wittier", "is_default": true, "style_controls": [], "moods": [
            {"id": "dry", "name": "Dry", "emoji": "😏"},
            {"id": "kind", "name": "Kind", "emoji": "🫶"},
            {"id": "brand_new", "name": "Brand new", "emoji": "🪩", "something_later": true}
          ]}
        ]}
        """)
        #expect(list.moods.map(\.id) == ["dry", "kind", "brand_new"])
        #expect(list.moods.first == .init(id: "dry", name: "Dry", emoji: "😏"))
    }
    
    @Test(arguments: [#"{"prompts": []}"#,
                      #"{"prompts": [{"feature": "suggestions/me_wittier", "is_default": true, "style_controls": []}]}"#])
    func anOlderServerHasNoMoods(answer: String) throws {
        #expect(try decode(WitlyMoodList.self, answer).moods.isEmpty)
    }
    
    // MARK: - Reply ideas
    
    @Test
    func aReplyBringsAMoodTheAppDoesNotKnow() throws {
        let reply = try #require(reply(#"{"index": 0, "id": "r1", "format": "text", "text": "hi", "shape": "line", "mood": {"id": "brand_new", "name": "Brand new", "emoji": "🪩"}}"#))
        #expect(reply.mood == .init(id: "brand_new", name: "Brand new", emoji: "🪩"))
        #expect(reply.shape == .line)
    }
    
    @Test
    func aShapeTheAppDoesNotKnowIsALine() throws {
        #expect(try #require(reply(#"{"index": 0, "text": "hi", "shape": "spiral"}"#)).shape == .line)
    }
    
    @Test(arguments: [#"{"index": 0, "text": "hi", "tone": "casual"}"#, #"{"index": 0, "text": "hi", "tone": "casual", "mood": "dry"}"#])
    func aReplyWithoutAMoodStillShows(event: String) {
        #expect(reply(event) == .init(id: "0", text: "hi", tone: "casual"))
    }
    
    // MARK: - Make
    
    @Test
    func theKindsCarryWhatTheSheetNeeds() throws {
        let kinds = try decode(WitlyMakeKindList.self, """
        {"creations": [], "kinds": ["comic", "video", "meme"], "kind_details": [
          {"kind": "meme", "name": "Meme", "icon": "face.smiling", "credits": 1000, "credits_per_second": null,
           "boxes": [{"field": "prompt", "max_chars": 200}, {"field": "lettering", "max_chars": 70}],
           "aspect_ratios": ["1:1", "9:16"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 0, "seconds": null},
          {"kind": "video", "name": "Video", "icon": "video", "credits": null, "credits_per_second": 3000,
           "boxes": [{"field": "prompt", "max_chars": 2000}],
           "aspect_ratios": ["1:1", "9:16"], "default_aspect_ratio": "9:16", "shape_from_photo": true, "max_photos": 1,
           "seconds": {"min": 3, "max": 10, "default": 5}},
          {"kind": "comic", "name": "Comic", "icon": "not.a.symbol", "credits": 4000, "credits_per_second": null, "boxes": [],
           "aspect_ratios": [], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 2, "seconds": null, "something_later": 1}
        ]}
        """).kinds
        try #require(kinds.map(\.id) == ["meme", "video", "comic"])
        
        #expect(kinds[0].boxes == [.init(id: .prompt, limit: 200), .init(id: .lettering, limit: 70)])
        #expect(!kinds[0].takesPhotos)
        #expect(kinds[0].price(seconds: 7) == 1000)
        
        #expect(kinds[1].takesPhotos && kinds[1].hasShapeOfPhoto)
        #expect(kinds[1].defaultShape == "9:16")
        #expect(kinds[1].price() == 15000)
        #expect(kinds[1].price(seconds: 7) == 21000)
        
        // Not a kind that this build knows, nor a symbol that the phone has.
        #expect(kinds[2].name == "Comic")
        #expect(kinds[2].image == Image(systemName: "photo"))
    }
    
    @Test(arguments: [
        #""credits": 9, "credits_per_second": null, "boxes": [{"field": "melody", "max_chars": 9}], "max_photos": 0"#,
        #""credits": null, "credits_per_second": null, "boxes": [], "max_photos": 0"#,
        #""credits": 9, "credits_per_second": null, "boxes": [], "max_photos": "some""#
    ])
    func aKindTheAppCanNotReadIsLeftOut(fields: String) throws {
        let rest = #""icon": "photo", "aspect_ratios": ["1:1"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "seconds": null"#
        let kinds = try decode(WitlyMakeKindList.self, """
        {"creations": [], "kind_details": [{"kind": "song", "name": "Song", \(fields), \(rest)},
          {"kind": "image", "name": "Picture", "credits": 9, "credits_per_second": null, "boxes": [], "max_photos": 4, \(rest)}]}
        """).kinds
        #expect(kinds.map(\.id) == ["image"])
    }
    
    @Test
    func aBoxCountsAsTheServerDoes() {
        // One character on the screen, and five to the server.
        #expect(WitlyMakeKind.Box(id: .lettering, limit: 70).left(in: "👨‍👩‍👧") == 65)
    }
    
    @Test
    func anOlderServerHasNoKinds() throws {
        #expect(try decode(WitlyMakeKindList.self, #"{"creations": [], "kinds": ["image", "video"]}"#).kinds.isEmpty)
    }
    
    // MARK: - Colours and the bar
    
    @Test(arguments: WitlyAccent.allCases, [UIUserInterfaceStyle.light, .dark])
    func textIsReadableOnEveryColour(accent: WitlyAccent, style: UIUserInterfaceStyle) {
        #expect(contrast(accent.onFill, accent.fill, style) >= 4.5)
        #expect(contrast(accent.text, accent.tint, style) >= 4.5)
        #expect(contrast(accent.text, WitlyTokens.paper, style) >= 4.5)
        #expect(contrast(accent.onBubble, accent.bubble, style) >= 4.5)
        #expect(contrast(WitlyTokens.muted, accent.tint, style) >= 4.5)
    }
    
    @Test
    func theBarIsOff() {
        #expect(!WitlyRedesign.showsBar)
    }
    
    // MARK: - Made-up data
    
    #if DEBUG
    @Test
    func theMadeUpDataFitsTogether() {
        #expect(WitlyMadeUp.moods.count == 5)
        #expect(WitlyMadeUp.replies.map(\.mood) == WitlyMadeUp.manyMoods)
        #expect(WitlyMadeUp.kinds.map(\.name) == ["Meme", "Picture", "Video"])
        #expect(Set(WitlyMadeUp.chats.map(\.id)).count == WitlyMadeUp.chats.count)
        #expect(WitlyMadeUp.chats.allSatisfy { $0.id.hasSuffix(":example.com") && $0.timelineItems.count == $0.messages.count + 1 })
        #expect(WitlyMadeUp.chats.first?.summary.lastMessage.map { String($0.characters) } == "ok but who's telling him 😭")
    }
    #endif
    
    // MARK: - Private
    
    private func decode<Answer: Decodable>(_ type: Answer.Type, _ json: String) throws -> Answer {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }
    
    private func reply(_ json: String) -> WitlySuggestion? {
        guard case .suggestion(let suggestion) = WitlyAIStreamClient.parse(.init(name: "suggestion", data: Data(json.utf8))) else { return nil }
        return suggestion
    }
    
    private func contrast(_ first: Color, _ second: Color, _ style: UIUserInterfaceStyle) -> CGFloat {
        let sides = [first, second].map { luminance($0, style) }.sorted()
        return (sides[1] + 0.05) / (sides[0] + 0.05)
    }
    
    private func luminance(_ color: Color, _ style: UIUserInterfaceStyle) -> CGFloat {
        let traits = UITraitCollection(userInterfaceStyle: style)
        let channels = UIColor(color).resolvedColor(with: traits).cgColor.components ?? []
        let linear = channels.prefix(3).map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
}

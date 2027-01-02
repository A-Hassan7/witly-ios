//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
@testable import ElementX
import Foundation
import SwiftUI
import Testing

/// The shapes that the screens of the redesign share. Every answer here is invented.
struct WitlyRedesignShapesTests {
    // MARK: - Moods
    
    @Test
    func theMoodsComeInTheirOrder() throws {
        let moods = try decode(WitlyCatalogResponse.self, """
        {"features": [], "prompts": [
          {"feature": "suggestions/banter", "is_default": true, "moods": [{"id": "other", "name": "Other", "emoji": "🙃"}]},
          {"feature": "suggestions/me_wittier", "is_default": false, "moods": []},
          {"feature": "suggestions/me_wittier", "is_default": true, "style_controls": [], "moods": [
            {"id": "dry", "name": "Dry", "emoji": "😏"},
            {"id": "no_emoji", "name": "Not one this app can read"},
            {"id": "kind", "name": "Kind", "emoji": "🫶"},
            {"id": "brand_new", "name": "Brand new", "emoji": "🪩", "something_later": true}
          ]}
        ]}
        """).replies?.moods
        #expect(moods?.map(\.id) == ["dry", "kind", "brand_new"])
        #expect(moods?.first == .init(id: "dry", name: "Dry", emoji: "😏"))
    }
    
    @Test(arguments: [#"{"prompts": []}"#,
                      #"{"prompts": [{"feature": "suggestions/me_wittier", "is_default": true, "style_controls": []}]}"#])
    func anOlderServerHasNoMoods(answer: String) throws {
        #expect(try decode(WitlyCatalogResponse.self, answer).replies?.moods.isEmpty ?? true)
    }
    
    // MARK: - How Witly sounds
    
    @Test
    func flirtingIsASwitch() throws {
        let controls = try #require(try decode(WitlyCatalogResponse.self, """
        {"prompts": [{"feature": "suggestions/me_wittier", "is_default": true, "style_controls": [
          {"id": "boldness", "name": "Boldness", "description": "", "default": "medium",
           "options": [{"id": "low", "label": "Low"}, {"id": "medium", "label": "Medium"}, {"id": "high", "label": "High"}]},
          {"id": "flirt", "name": "Flirting", "description": "", "default": "off",
           "options": [{"id": "off", "label": "Off"}, {"id": "on", "label": "On"}]}
        ]}]}
        """).replies?.styleControls)
        #expect(controls.map(\.isSwitch) == [false, true])
        #expect(controls[1].value(saved: "on") == "on")
        #expect(controls[1].value(saved: nil) == "off")
        // It had three choices before.
        #expect(controls[1].value(saved: "medium") == "off")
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
        let kinds = try decode(WitlyCreationList.self, """
        {"creations": [], "kinds": ["comic", "video", "meme"], "kind_details": [
          {"kind": "meme", "name": "Meme", "icon": "face.smiling", "credits": 1000, "credits_per_second": null,
           "boxes": [{"field": "prompt", "max_chars": 200}, {"field": "lettering", "max_chars": 70}],
           "aspect_ratios": ["1:1", "9:16"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 0, "seconds": null},
          {"kind": "video", "name": "Video", "icon": "video", "credits": null, "credits_per_second": 3000,
           "boxes": [{"field": "prompt", "max_chars": 2000}],
           "aspect_ratios": ["1:1", "9:16"], "default_aspect_ratio": "9:16", "shape_from_photo": true, "max_photos": 1,
           "seconds": {"min": 3, "max": 10, "default": 5}},
          {"kind": "comic", "name": "Comic", "icon": "photo", "credits": 4000, "credits_per_second": null, "boxes": [],
           "aspect_ratios": [], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 2, "seconds": null},
          {"kind": "image", "name": "Picture", "icon": "not.a.symbol", "credits": 1000, "credits_per_second": null, "boxes": [],
           "aspect_ratios": [], "default_aspect_ratio": "1:1", "shape_from_photo": false, "max_photos": 4, "seconds": null, "something_later": 1}
        ]}
        """).makeKinds ?? []
        // Not the comic: this build couldn't show what was made.
        try #require(kinds.map(\.id) == [.meme, .video, .image])
        
        #expect(kinds[0].boxes == [.init(id: .prompt, limit: 200), .init(id: .lettering, limit: 70)])
        #expect(!kinds[0].takesPhotos)
        #expect(kinds[0].price(seconds: 7) == 1000)
        
        #expect(kinds[1].takesPhotos && kinds[1].hasShapeOfPhoto)
        #expect(kinds[1].defaultShape == "9:16")
        #expect(kinds[1].price() == 15000)
        #expect(kinds[1].price(seconds: 7) == 21000)
        
        // Not a symbol that the phone has.
        #expect(kinds[2].image == Image(systemName: "photo"))
    }
    
    @Test(arguments: [
        #""credits": 9, "credits_per_second": null, "boxes": [{"field": "melody", "max_chars": 9}], "max_photos": 0"#,
        #""credits": null, "credits_per_second": null, "boxes": [], "max_photos": 0"#,
        #""credits": 9, "credits_per_second": null, "boxes": [], "max_photos": "some""#
    ])
    func aKindTheAppCanNotReadIsLeftOut(fields: String) throws {
        let rest = #""icon": "photo", "aspect_ratios": ["1:1"], "default_aspect_ratio": "1:1", "shape_from_photo": false, "seconds": null"#
        let kinds = try decode(WitlyCreationList.self, """
        {"creations": [], "kind_details": [{"kind": "video", "name": "Video", \(fields), \(rest)},
          {"kind": "image", "name": "Picture", "credits": 9, "credits_per_second": null, "boxes": [], "max_photos": 4, \(rest)}]}
        """).makeKinds
        #expect(kinds?.map(\.id) == [.image])
    }
    
    @Test
    func aBoxCountsAsTheServerDoes() {
        // One character on the screen, and five to the server.
        #expect(WitlyMakeKind.Box(id: .lettering, limit: 70).left(in: "👨‍👩‍👧") == 65)
    }
    
    @Test(arguments: [#"{"creations": [], "kinds": ["image", "video"]}"#, #"{"creations": [], "kinds": ["image", "video"], "kind_details": "later"}"#])
    func withoutReadableKindsTheListStillOpens(answer: String) throws {
        let list = try decode(WitlyCreationList.self, answer)
        #expect(list.makeKinds == nil)
        #expect(list.availableKinds == [.image, .video])
    }
    
    @Test
    func anEmptyListOfKindsIsNotAnOlderServer() throws {
        #expect(try decode(WitlyCreationList.self, #"{"creations": [], "kinds": [], "kind_details": []}"#).makeKinds == [])
    }
    
    @Test
    func anOrderCarriesTheAgreedPriceAndTheLettering() {
        let meme = WitlyCreationOrder(kind: .meme, prompt: "Jonah on stage", lettering: "JUST ONE SONG…", photoIDs: [], agreedCredits: 1000).jsonObject
        #expect(meme["agreed_credits"] as? Int == 1000)
        #expect(meme["lettering"] as? String == "JUST ONE SONG…")
        #expect(meme["prompt"] as? String == "Jonah on stage")
        
        let image = WitlyCreationOrder(kind: .image, prompt: "Moon", lettering: "Not for this one", photoIDs: []).jsonObject
        #expect(image["lettering"] == nil)
        #expect(image["agreed_credits"] == nil)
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
    
    @Test("The outline of a button on the pages about a lost code can be seen", arguments: [UIUserInterfaceStyle.light, .dark])
    func outlineCanBeSeen(style: UIUserInterfaceStyle) {
        #expect(contrast(.compound.borderInteractivePrimary, .compound.bgCanvasDefault, style) >= 3)
        #expect(contrast(WitlyTokens.muted, WitlyTokens.paper, style) >= 3)
    }
    
    /// In every colour the user can choose, on the main button and on the one that deletes.
    @MainActor
    @Test(arguments: WitlyAccent.allCases, [UIUserInterfaceStyle.light, .dark])
    func anInactiveMainButtonIsGreyAndReadable(accent: WitlyAccent, style: UIUserInterfaceStyle) {
        for button in [WitlyMainButtonStyle(), WitlyMainButtonStyle(isDestructive: true)] {
            let inactive = button.colors(isEnabled: false, accent: accent)
            #expect(luminance(inactive.fill, style) == luminance(WitlyTokens.inactive, style))
            // On a sheet too. In light it is as faint as in the design.
            #expect(luminance(inactive.fill, style) != luminance(WitlyTokens.paper, style))
            #expect(luminance(inactive.fill, style) != luminance(WitlyTokens.input, style))
            #expect(contrast(inactive.text, inactive.fill, style) >= 4.5)
            #expect(luminance(button.colors(isEnabled: true, accent: accent).fill, style) != luminance(inactive.fill, style))
        }
    }
    
    /// As wide as on an iPhone SE, as narrow as in an empty inbox, and with the room of a single line. The height is the one of the fill,
    /// so the title may not stick out of it either.
    @MainActor
    @Test(arguments: DynamicTypeSize.allCases, [UntranslatedL10n.screenWitlyOffConfirm, UntranslatedL10n.screenWitlyInboxConnectAnother])
    func aLongTitleOnTheMainButtonIsNeverCut(size: DynamicTypeSize, title: String) {
        for width in [335, 240] as [CGFloat] {
            for isBusy in [false, true] {
                let heights = [2000, 53].map { offered in
                    let page = WitlyOffer(size: .init(width: width, height: offered)) {
                        WitlyMainButton(title: title, isBusy: isBusy) { }
                    }
                    return UIHostingController(rootView: page.dynamicTypeSize(size)).sizeThatFits(in: .init(width: width, height: 2000)).height
                }
                let (roomy, tight) = (heights[0], heights[1])
                #expect(roomy >= 53)
                #expect(tight >= roomy - 0.5, "\(title), \(size), \(width) wide, busy: \(isBusy)")
                if size == .accessibility5 {
                    #expect(roomy > 120, "It has to wrap here, or this proves nothing.")
                }
            }
        }
    }
    
    /// In a button in which the longest word just fits beside nothing, as "everything" on an iPhone 17 with the largest text.
    @MainActor
    @Test(arguments: [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5])
    func aBusyMainButtonBreaksNoWord(size: DynamicTypeSize) {
        func measure(_ view: some View, width: CGFloat) -> CGSize {
            UIHostingController(rootView: view.dynamicTypeSize(size)).sizeThatFits(in: .init(width: width, height: 2000))
        }
        let word = measure(Text("everything").font(WitlyTokens.Fonts.mainButton).fixedSize(), width: 2000).width
        // With the padding of the button.
        let width = word.rounded(.up) + 2 * 18 + 2
        let heights = [false, true].map { isBusy in
            measure(WitlyMainButtonWords(title: "Forget everything", isBusy: isBusy).witlyMainButtonSize().frame(width: width), width: width).height
        }
        // A word that breaks takes a third line.
        #expect(heights[1] <= heights[0] + 0.5)
    }
    
    /// "Send to Priya" moved by more than a point when the wheel came in place of the arrow.
    @MainActor
    @Test(arguments: [DynamicTypeSize.xSmall, .large, .xxxLarge, .accessibility1, .accessibility5])
    func theTitleStandsStillWhenTheWheelTakesThePlaceOfTheIcon(size: DynamicTypeSize) {
        let sizes = [false, true].map { isBusy in
            UIHostingController(rootView: WitlyMainButtonWords(title: "Send to Priya", icon: "arrow.up", isBusy: isBusy)
                .font(WitlyTokens.Fonts.mainButton)
                .dynamicTypeSize(size))
                .sizeThatFits(in: .init(width: 350, height: 2000))
        }
        #expect(abs(sizes[0].width - sizes[1].width) < 0.1)
        #expect(abs(sizes[0].height - sizes[1].height) < 0.1)
    }
    
    /// The words of a busy "Forget everything" stood too high on an iPhone 17: there was room for larger ones than were drawn.
    @MainActor
    @Test(arguments: [DynamicTypeSize.accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5])
    func wholeWordsStayAsLargeInTheRoomThatTheyAskedFor(size: DynamicTypeSize) {
        func ask(_ width: CGFloat) -> WitlyAsksTwice.Answers {
            let answers = WitlyAsksTwice.Answers()
            let view = WitlyAsksTwice(width: width, answers: answers) {
                WitlyWholeWords(text: "Forget everything", alignment: .center).font(WitlyTokens.Fonts.mainButton)
            }
            _ = UIHostingController(rootView: view.dynamicTypeSize(size)).sizeThatFits(in: .init(width: 1000, height: 1000))
            return answers
        }
        // From where the longest word fits only at a usual size to where it fits at the largest.
        for width in stride(from: 120, through: 340, by: 10) as StrideThrough<CGFloat> {
            let answers = ask(width)
            #expect(answers.first.height > 0)
            #expect(abs(answers.second.height - answers.first.height) < 0.5, "\(size), \(width) wide: \(answers.first), then \(answers.second)")
        }
    }
    
    /// Lower, or higher, it would move what is above it. 327 is how wide it is in "Forget everything" on an iPhone SE.
    @MainActor
    @Test(arguments: DynamicTypeSize.allCases, ["Forget everything", UntranslatedL10n.screenWitlyOffConfirm])
    func aMainButtonKeepsItsHeightOnceItIsBusy(size: DynamicTypeSize, title: String) {
        for width in [335, 327, 240] as [CGFloat] {
            let heights = [false, true].map { isBusy in
                let button = WitlyMainButton(title: title, isBusy: isBusy) { }.frame(width: width).dynamicTypeSize(size)
                return UIHostingController(rootView: button).sizeThatFits(in: .init(width: width, height: 2000)).height
            }
            #expect(abs(heights[1] - heights[0]) < 0.5, "\(title), \(size), \(width) wide: \(heights)")
        }
    }
    
    /// The button that stands alone, on a page and on a group of rows. Its fill is faint, as in the design: the label carries it.
    @MainActor
    @Test(arguments: WitlyAccent.allCases, [UIUserInterfaceStyle.light, .dark])
    func aQuietButtonCanBeReadAndHasAFillOfItsOwn(accent: WitlyAccent, style: UIUserInterfaceStyle) {
        for (button, page) in [(WitlyQuietButtonStyle(), WitlyTokens.paper), (WitlyQuietButtonStyle(isOnSoft: true), WitlyTokens.soft)] {
            for isEnabled in [true, false] {
                let colors = button.colors(isEnabled: isEnabled, accent: accent)
                #expect(contrast(colors.text, colors.fill, style) >= 4.5)
                #expect(luminance(colors.fill, style) != luminance(page, style))
            }
        }
    }
    
    /// Two answers of which none may stand out, on the page and in the card of "Was this you?".
    @MainActor
    @Test(arguments: [(390, true), (200, false)] as [(CGFloat, Bool)])
    func equalAnswersStandSideBySideWhereEachFitsInOneLine(width: CGFloat, isSideBySide: Bool) {
        for accent in WitlyAccent.allCases {
            #expect(WitlyQuietButtonStyle(answerHeight: 52).colors(isEnabled: true, accent: accent).text == WitlyTokens.ink)
            let onCard = WitlyQuietButtonStyle(isOnSoft: true, answerHeight: 44).colors(isEnabled: true, accent: accent)
            #expect(onCard.text == WitlyTokens.ink)
            #expect(onCard.fill == WitlyTokens.paper, "Grey can't be seen on the grey card")
        }
        let answers = WitlyEqualAnswers {
            WitlyQuietButton(title: "It was me", isOnSoft: true, answerHeight: 44) { }
            WitlyQuietButton(title: "It wasn’t me", isOnSoft: true, answerHeight: 44) { }
        }
        .dynamicTypeSize(.large)
        let size = UIHostingController(rootView: answers).sizeThatFits(in: .init(width: width, height: 2000))
        #expect(abs(size.width - width) < 0.5)
        #expect(abs(size.height - (isSideBySide ? 44 : 100)) < 0.5)
    }
    
    /// The button that is only text, under a main button or beside one.
    @MainActor
    @Test(arguments: WitlyAccent.allCases, [UIUserInterfaceStyle.light, .dark])
    func aTextButtonCanBeReadAndIsGreyWhileInactive(accent: WitlyAccent, style: UIUserInterfaceStyle) {
        for isDestructive in [false, true] {
            let button = WitlyTextButton(title: "Cancel", isDestructive: isDestructive) { }
            let inactive = button.color(isEnabled: false, accent: accent)
            #expect(inactive == WitlyTokens.muted)
            #expect(button.color(isEnabled: true, accent: accent) != inactive)
            for isEnabled in [true, false] {
                #expect(contrast(button.color(isEnabled: isEnabled, accent: accent), WitlyTokens.paper, style) >= 4.5)
            }
        }
    }
    
    @Test
    func theBarIsOff() {
        #expect(!WitlyRedesign.showsBar)
    }
    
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

/// Offers what is in it this much room, as a page does, and takes the size that it wants.
private nonisolated struct WitlyOffer: Layout {
    let size: CGSize
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(.init(size)) ?? .zero
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(size))
    }
}

/// Asks a view for its size in a width, and once more in the size that it gave, as the layouts of SwiftUI do before they draw.
private nonisolated struct WitlyAsksTwice: Layout {
    /// Only used on the main thread.
    final class Answers: @unchecked Sendable {
        var first = CGSize.zero
        var second = CGSize.zero
    }
    
    let width: CGFloat
    let answers: Answers
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        answers.first = subviews[0].sizeThatFits(.init(width: width, height: nil))
        answers.second = subviews[0].sizeThatFits(.init(answers.first))
        return answers.first
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: .init(bounds.size))
    }
}

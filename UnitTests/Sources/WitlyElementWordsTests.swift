//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// Element's own English texts in Witly's words: `UntranslatedElement.strings` and `.stringsdict`. See PATCHES.md, "Element's words".
///
/// A failure after an update of Element names the key. Look the text up in Element's file again, and change or remove ours.
struct WitlyElementWordsTests {
    private typealias Table = [String: String]
    
    /// Element's British text says "wifi" and the American one "Wi-Fi", which isn't a matter of spelling.
    private static let keptAmerican: Set = ["screen_qr_code_login_connection_note_secure_state_list_item_2"]
    
    private let ours: Table
    private let element: Table
    private let american: Table
    
    init() throws {
        ours = try Self.texts("UntranslatedElement", "en")
        element = try Self.texts("Localizable", "en")
        american = try Self.texts("Localizable", "en-US", hasPlurals: false)
    }
    
    @Test
    func everyKeyIsStillElements() {
        #expect(!ours.isEmpty)
        #expect(ours.keys.filter { element[$0] == nil }.sorted() == [], "Element renamed or dropped these.")
    }
    
    @Test
    func thePlaceholdersAreElements() {
        for (key, text) in ours {
            guard let original = element[key] else { continue }
            #expect(Self.placeholders(text) == Self.placeholders(original), "\(key): \(original)")
        }
    }
    
    /// Element may have changed its text to ours, or its American one. Then ours can go.
    @Test
    func everyTextStillChangesSomething() {
        let idle = ours.filter { key, text in text == element[key] && text == american[key] ?? text }
        #expect(idle.keys.sorted() == [])
    }
    
    // MARK: The rules
    
    @Test
    func aRecoveryKeyIsCalledACode() {
        let shown = element.merging(ours) { $1 }
        #expect(shown.filter { $1.localizedCaseInsensitiveContains("recovery key") }.keys.sorted() == [])
    }
    
    @Test
    func theMessageListHasNoRooms() {
        let shown = element.merging(ours) { $1 }.filter { $0.key.hasPrefix("state_event_") || $0.key == "screen_room_timeline_state_changes" }
        #expect(!shown.isEmpty)
        #expect(shown.filter { $1.localizedCaseInsensitiveContains("room") }.keys.sorted() == [])
    }
    
    @Test
    func anAmericanPhoneShowsTheBritishSpelling() {
        let different = american.filter { key, text in (ours[key] ?? text) == text && element[key] != text }
        #expect(Set(different.keys) == Self.keptAmerican)
    }
    
    // MARK: The lookup
    
    @Test(arguments: ["en", "en-US"])
    func aPhoneInEnglishShowsOurWords(language: String) {
        Bundle.overrideLocalizations = [language]
        defer { Bundle.overrideLocalizations = nil }
        #expect(L10n.screenSignoutRecoveryDisabledSubtitle == "You don’t have a recovery code yet. If you log out now, you’ll lose access to your encrypted messages, even if you sign back in.")
        #expect(L10n.commonNoRoomName == "Chat without a name")
        #expect(L10n.stateEventRoomNameChanged("Ines", "Hiking") == "Ines changed the chat name to: Hiking")
        #expect(L10n.commonFavourite == "Favourite")
        #expect(L10n.actionCancel == "Cancel", "Anything else is Element's.")
    }
    
    @Test
    func thePluralsAreOurs() {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        #expect(L10n.screenRoomTimelineStateChanges(1) == "1 chat change")
        #expect(L10n.screenRoomTimelineStateChanges(3) == "3 chat changes")
        // As `KnockRequestsBannerView` asks for it.
        #expect(L10n.tr("Localizable", "screen_room_multiple_knock_requests_title", "Ines", 2) == "Ines +2 others want to join this chat")
    }
    
    @Test
    func anotherLanguageKeepsItsTranslation() throws {
        let german = try Self.texts("Localizable", "de")
        Bundle.overrideLocalizations = ["de"]
        defer { Bundle.overrideLocalizations = nil }
        #expect(L10n.commonRecoveryKey == german["common_recovery_key"])
        #expect(L10n.commonRecoveryKey != ours["common_recovery_key"])
        #expect(L10n.stateEventRoomCreatedByYou == german["state_event_room_created_by_you"])
    }
    
    // MARK: What iOS asks
    
    /// Approved by the owner, word for word, and in English in every language until they are translated.
    @Test(arguments: [("NSPhotoLibraryUsageDescription", "See your recent photos when you tap + in a chat. Only the ones you pick get sent."),
                      ("NSMicrophoneUsageDescription", "Lets you record voice messages, film videos with sound and join calls."),
                      ("NSCameraUsageDescription", "Lets you take photos and videos, join video calls and scan QR codes."),
                      ("NSLocationWhenInUseUsageDescription", "Lets Ask Witly use your rough area for local answers, if you turn that on.")])
    func thePermissionQuestionsAreOurs(key: String, text: String) {
        #expect(Bundle.app.infoDictionary?[key] as? String == text)
        for language in Bundle.app.localizations {
            guard let url = Bundle.app.url(forResource: "InfoPlist", withExtension: "strings", subdirectory: nil, localization: language),
                  let texts = NSDictionary(contentsOf: url) as? Table else { continue }
            #expect(texts[key] == text, "\(language)")
        }
    }
    
    // MARK: - Private
    
    /// The texts of a table by key. All forms of a plural are one text.
    private static func texts(_ table: String, _ language: String, hasPlurals: Bool = true) throws -> Table {
        func file(_ type: String) throws -> NSDictionary {
            let url = try #require(Bundle.app.url(forResource: table, withExtension: type, subdirectory: nil, localization: language), "\(language) \(table).\(type)")
            return try #require(NSDictionary(contentsOf: url))
        }
        var texts = try #require(try file("strings") as? Table)
        guard hasPlurals else { return texts }
        for (key, entry) in try file("stringsdict") {
            guard let key = key as? String, let forms = (entry as? [String: Any])?.values else { continue }
            texts[key] = forms.compactMap { $0 as? Table }
                .flatMap { form in form.filter { !$0.key.hasPrefix("NSString") }.sorted { $0.key < $1.key }.map(\.value) }
                .joined(separator: "\n")
        }
        return texts
    }
    
    private static func placeholders(_ text: String) -> [String] {
        text.matches(of: #/%(?:\d+\$)?[@d]/#).map { String($0.output) }.sorted()
    }
}

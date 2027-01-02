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
    
    /// Element's plural goes by the first placeholder, which is a name here, and so says "+1 others". `thePluralsAreOurs` checks ours.
    private static let countsSecond: Set = ["screen_room_multiple_knock_requests_title"]
    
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
        for (key, text) in ours where !Self.countsSecond.contains(key) {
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
    
    /// The one that is left shows nowhere: `screen_witly_log_out_no_code` took its place, in every language.
    @Test
    func aRecoveryKeyIsCalledACode() {
        let shown = element.merging(ours) { $1 }
        #expect(shown.filter { $1.localizedCaseInsensitiveContains("recovery key") }.keys.sorted() == ["screen_signout_recovery_disabled_subtitle"])
    }
    
    /// Settings shows it again, so nothing says that it is gone after this. That it can always be shown isn't said either.
    @Test
    func theQuestionAfterANewCodeSaysWhatItIsFor() {
        let text = ours["screen_recovery_key_setup_confirmation_description"]
        #expect(text == "Keep it somewhere safe. You’ll need it to open your old messages on a new phone.")
        #expect(L10n.screenRecoveryKeySetupConfirmationDescription == text)
    }
    
    @Test("The page with a new code says that it replaces the one before")
    func aNewCodeReplacesTheOneBefore() {
        let text = ours["screen_recovery_key_save_description"]
        #expect(text?.hasSuffix(" It replaces any code you had before.") == true)
        #expect(L10n.screenRecoveryKeySaveDescription == text)
    }
    
    /// The card in the list of chats also shows when nobody can tell whether there is a backup. Its text is that of the recovery page.
    @Test
    func theCardAboutACodeDoesNotSayThatChatsAreBackedUp() {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        #expect(L10n.bannerSetUpRecoveryTitle == "Get a recovery code")
        #expect(L10n.bannerSetUpRecoveryContent == "Use it to open old messages on a new phone. Keep it somewhere safe.")
        #expect(L10n.bannerSetUpRecoveryContent == UntranslatedL10n.screenWitlySecurityMessage)
    }
    
    /// The two that are left name a setting of Element's older app, on another phone.
    @Test
    func keyStorageIsCalledABackup() {
        let shown = element.merging(ours) { $1 }
        #expect(shown.filter { $1.localizedCaseInsensitiveContains("key storage") }.keys.sorted() == ["screen_missing_key_backup_step_4", "screen_missing_key_backup_title"])
    }
    
    /// What people take and send is a photo, and what Witly makes is a picture.
    @Test
    func nothingIsCalledAnImage() throws {
        let element = element.merging(ours) { $1 }
        #expect(element.filter { $1.firstMatch(of: #/(?i)\bimages?\b/#) != nil }.keys.sorted() == [])
        for table in ["UntranslatedChat", "UntranslatedInbox", "UntranslatedMake", "UntranslatedYou"] {
            let texts = try Self.texts(table, "en", hasPlurals: false)
            #expect(texts.filter { $1.firstMatch(of: #/(?i)\bimages?\b/#) != nil }.keys.sorted() == [], "\(table)")
        }
        #expect(L10n.commonImage != UntranslatedL10n.screenWitlyCreateKindImage)
    }
    
    /// Nobody in Witly knows of an account provider. The two that are left show nowhere.
    @Test
    func signingInWithAQRCodeNamesNoAccountProvider() {
        let shown = element.merging(ours) { $1 }
        #expect(shown["screen_link_new_device_error_not_supported_subtitle"] == "You can’t sign in with a QR code. On the new device, sign in the usual way.")
        #expect(shown["screen_qr_code_login_initial_state_subtitle"] == "This doesn’t work with every account.")
        #expect(shown["screen_qr_code_login_verify_code_subtitle"] == "You may be asked for this code to confirm it’s you.")
        #expect(shown["screen_qr_code_login_error_sliding_sync_not_supported_subtitle"] == "This account doesn’t work with %1$@.")
        let left = shown.filter { key, text in
            (key.hasPrefix("screen_link_new_device") || key.hasPrefix("screen_qr_code_login")) && text.localizedCaseInsensitiveContains("account provider")
        }
        #expect(left.keys.sorted() == ["screen_link_new_device_error_app_not_supported_subtitle", "screen_link_new_device_wrong_number_subtitle"])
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
        #expect(L10n.commonNoRoomName == "Chat without a name")
        #expect(L10n.stateEventRoomNameChanged("Ines", "Hiking") == "Ines changed the chat name to: Hiking")
        #expect(L10n.commonFavourite == "Favourite")
        for unblock in [L10n.screenDmDetailsUnblockUser, L10n.screenRoomMemberDetailsUnblockUser, L10n.screenBlockedUsersUnblockAlertTitle] {
            #expect(unblock == "Unblock this person")
        }
        #expect(L10n.actionCancel == "Cancel", "Anything else is Element's.")
    }
    
    @Test
    func thePluralsAreOurs() {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        #expect(L10n.screenRoomTimelineStateChanges(1) == "1 chat change")
        #expect(L10n.screenRoomTimelineStateChanges(3) == "3 chat changes")
        // As `KnockRequestsBannerView` asks for it.
        #expect(L10n.tr("Localizable", "screen_room_multiple_knock_requests_title", "Ines", 2) == "Ines and 2 others want to join this chat")
        #expect(L10n.tr("Localizable", "screen_room_multiple_knock_requests_title", "Unknown person", 1) == "Unknown person and 1 other want to join this chat")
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
    
    /// Element's say that nothing is lost, and that who is blocked can't write any more.
    @Test(arguments: ["en", "en-US", "de", "fr"])
    func whatWouldBeUntrueIsOursInEveryLanguage(language: String) {
        Bundle.overrideLocalizations = [language]
        defer { Bundle.overrideLocalizations = nil }
        #expect(UntranslatedL10n.screenWitlyLogOutNoCode == "You don’t have a recovery code yet. If you log out now, you’ll lose access to your encrypted messages, even if you sign back in.")
        #expect(WitlyBlockWords.message(platform: .whatsapp) == "You won’t see their messages in Witly. They can still message and call you on WhatsApp.")
        #expect(WitlyBlockWords.message(platform: .unknown) == "You won’t see their messages in Witly.")
        #expect(WitlyBlockWords.unblockMessage(alsoIn: nil) == "You’ll see new messages from them again.")
        #expect(UntranslatedL10n.screenWitlyDeclineAndBlockMessage == "Are you sure you want to decline the invite to join this chat? You won’t see messages or invitations from this person.")
    }
    
    /// The page before a log-out from the only device, approved word for word.
    @Test
    func thePageOfTheOnlyDeviceIsOurs() {
        Bundle.overrideLocalizations = ["en"]
        defer { Bundle.overrideLocalizations = nil }
        // The buttons without a recovery code.
        #expect(L10n.bannerSetUpRecoverySubmit == "Get a recovery code")
        #expect(UntranslatedL10n.screenWitlyLogoutAnyway == "Log out anyway")
        #expect(L10n.screenSignoutSaveRecoveryKeyTitle == "Do you have your recovery code?")
        #expect(L10n.screenSignoutSaveRecoveryKeySubtitle == "This is your only device. You’ll need the code to open your old messages when you sign in again.")
        #expect(UntranslatedL10n.screenWitlyAccountLogoutTitle == "Log out")
        #expect(L10n.screenSignoutSaveRecoveryKeyActionCheck == "Check my recovery code")
        #expect(L10n.screenSignoutSaveRecoveryKeyActionGenerate == "Get a new code")
        // Without a connection.
        #expect(UntranslatedL10n.screenWitlyLogoutOfflineTitle == "Your backup isn’t finished")
        #expect(UntranslatedL10n.screenWitlyLogoutOfflineMessage ==
            "Witly can’t connect right now, and some of your messages aren’t backed up yet. "
            + "If you log out now, you may not be able to open them again, even with your recovery code. "
            + "Stay signed in, and the backup carries on when Witly is open and connected.")
        #expect(UntranslatedL10n.screenWitlyLogoutOfflineStay == "Stay signed in")
        // With one, while the backup is slow. The question on "Confirm your digital identity" has the same without its last sentence.
        #expect(UntranslatedL10n.screenWitlyLogoutUnfinishedMessage ==
            "Some of your messages aren’t backed up yet. This can take a moment. "
            + "If you log out now, you may not be able to open them again, even with your recovery code.")
        #expect(UntranslatedL10n.screenWitlyLogoutSlowMessage ==
            UntranslatedL10n.screenWitlyLogoutUnfinishedMessage + " Stay signed in, and the backup carries on when Witly is open and connected.")
        // While no backup runs on this phone.
        #expect(UntranslatedL10n.screenWitlyLogoutLostAccountTitle == "You won’t be able to get back in")
        #expect(UntranslatedL10n.screenWitlyLogoutLostAccountMessage ==
            "This is your only device, and you don’t have a recovery code. If you log out now, you can’t open this account again, even if you sign back in. "
            + "Get a code first. It also starts your backup, and you can log out once that’s finished.")
        // The same while the backup runs, and without a connection.
        #expect(UntranslatedL10n.screenWitlyLogoutLostAccountCodeMessage ==
            "This is your only device, and you don’t have a recovery code. If you log out now, you can’t open this account again, even if you sign back in. "
            + "Get a code first, then you can log out.")
        #expect(UntranslatedL10n.screenWitlyLogoutLostAccountOfflineMessage ==
            "This is your only device, and you don’t have a recovery code. If you log out now, you can’t open this account again, even if you sign back in. "
            + "Witly can’t connect right now, so stay signed in and get a code once it can.")
        #expect(UntranslatedL10n.screenWitlyLogoutNoBackupTitle == "Your messages aren’t being backed up")
        #expect(UntranslatedL10n.screenWitlyLogoutNoBackupMessage ==
            "If you log out now, you may not be able to open some of your messages again, even if you have a recovery code. "
            + "Get a new code first. It also starts your backup, and you can log out once that’s finished.")
        // Where no new code can be had, and in the questions without that page.
        #expect(UntranslatedL10n.screenWitlyLogoutNoBackupLostMessage ==
            "If you log out now, you may not be able to open some of your messages again, even if you have a recovery code.")
        #expect(UntranslatedL10n.screenWitlyLogoutNoBackupOfflineMessage ==
            "Witly can’t connect right now. If you log out now, you may not be able to open some of your messages again, even if you have a recovery code. "
            + "Stay signed in, and get a new code once Witly is connected. That also starts your backup.")
        // The button at the top of "Confirm your digital identity", and the one on the page of the reset.
        #expect(L10n.screenIdentityConfirmationSignOut == "Log out")
        // What other pages say when a device is removed stays as it was.
        #expect(L10n.screenSignoutOtherVerifiedDeviceDialogTitle == "Remove this device from your account?")
    }
    
    @Test(arguments: ["en", "en-US"])
    func aPhotoOrFileIsSentInAChat(language: String) {
        Bundle.overrideLocalizations = [language]
        defer { Bundle.overrideLocalizations = nil }
        #expect(L10n.screenMediaDetailsTitle == "File info")
        #expect(L10n.screenMediaDetailsUploadedBy == "Sent by")
        #expect(L10n.screenMediaDetailsUploadedOn == "Sent on")
        #expect(L10n.actionViewInTimeline == "Show in chat")
        // Element's own words for who asks to join a chat: kept out of this one chat, and not blocked.
        #expect(L10n.screenKnockRequestsListDeclineAndBanActionTitle == "Decline and ban")
    }
    
    // MARK: What iOS asks
    
    /// Approved by the owner, word for word, and in English in every language until they are translated. No language has the
    /// two for the microphone and the camera in a file of its own: iOS then takes the one of the app.
    @Test(arguments: [("NSPhotoLibraryUsageDescription", "See your recent photos when you tap + in a chat. Only the ones you pick get sent.", true),
                      ("NSMicrophoneUsageDescription", "Lets you record voice messages and film videos with sound.", false),
                      ("NSCameraUsageDescription", "Lets you take photos and videos to send, and pictures for your profile and groups.", false),
                      ("NSLocationWhenInUseUsageDescription", "Lets Ask Witly use your rough area for local answers, if you turn that on.", true),
                      ("NSFaceIDUsageDescription", "Lets you unlock Witly, open What Witly knows, show your recovery code and start fresh.", true)])
    func thePermissionQuestionsAreOurs(key: String, text: String, isInEachLanguage: Bool) {
        #expect(Bundle.app.infoDictionary?[key] as? String == text)
        for language in Bundle.app.localizations {
            guard let url = Bundle.app.url(forResource: "InfoPlist", withExtension: "strings", subdirectory: nil, localization: language),
                  let texts = NSDictionary(contentsOf: url) as? Table else { continue }
            #expect(texts[key] == (isInEachLanguage ? text : nil), "\(language)")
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

struct WitlySettingSearchTests {
    /// Every row of the settings before the redesign that did something, by its number in `docs/witly/redesign/settings-map.md`
    /// of AGChat, with the words that were on it.
    private static let oldRows: [(row: Int, words: String, setting: WitlySetting)] = [
        (2, "Your picture", .profile),
        (3, "What's your status?", .status),
        (4, "Clear status", .status),
        (5, "Connected apps", .connectedApps),
        (6, "What Witly knows", .knows),
        (7, "Account", .account),
        (9, "Appearance", .look),
        (10, "Notifications", .notifications),
        (11, "Privacy and security", .privacy),
        (12, "Your devices", .devices),
        (13, "Blocked users", .blocked),
        (16, "Report a problem", .report),
        (17, "About Witly", .help),
        (18, "Developer options", .developerOptions),
        (19, "Version", .help),
        (20, "In a meeting", .status),
        (21, "Custom status…", .status),
        (22, "Save status", .status),
        (23, "Picture", .profile),
        (24, "Change photo", .profile),
        (25, "Your name and photo", .profile),
        (26, "Display name", .profile),
        (27, "Save name", .profile),
        (28, "Cancel profile", .profile),
        (29, "Sign-in method", .account),
        (30, "Sign-in details", .account),
        (31, "Chats from these apps", .connectedApps),
        (32, "WhatsApp", .whatsapp),
        (33, "Connect", .connectedApps),
        (34, "Reconnect", .connectedApps),
        (35, "Try again", .connectedApps),
        (36, "Slack", .slack),
        (37, "Phone number", .whatsapp),
        (38, "New WhatsApp messages", .whatsapp),
        (39, "Reconnect to get new messages.", .slack),
        (40, "Remove WhatsApp from Witly", .whatsapp),
        (41, "Your WhatsApp account", .whatsapp),
        (42, "AI credits", .credits),
        (43, "Used for reply ideas", .credits),
        (44, "Log out", .account),
        (45, "Logged out", .account),
        (46, "Delete account", .deleteAccount),
        (47, "This can't be undone", .deleteAccount),
        (48, "Verify identity", .deleteAccount),
        (49, "Confirm deletion", .deleteAccount),
        (50, "Delete account", .deleteAccount),
        (51, "Cancel deletion", .deleteAccount),
        (52, "Light or dark", .look),
        (53, "Colour", .look),
        (54, "System notifications", .notifications),
        (55, "Enable notifications on this device", .notifications),
        (56, "Notify me for", .notifications),
        (57, "Group chats", .allChats),
        (58, "Direct chats", .allChats),
        (60, "Mentions of @room", .notifications),
        (61, "Sound", .sound),
        (62, "Custom sound...", .sound),
        (63, "Configuration mismatch", .notifications),
        (64, "Mentions and replies only", .allChats),
        (65, "Not notified in some chats", .allChats),
        (66, "Custom setting per chat", .allChats),
        (67, "Security", .privacy),
        (68, "Recovery code", .recovery),
        (69, "Screen lock", .lock),
        (70, "Use my general area", .privacy),
        (71, "Location", .privacy),
        (72, "Share analytics", .privacy),
        (73, "Share analytics data", .privacy),
        (74, "Key storage", .recovery),
        (75, "Allow key storage", .recovery),
        (76, "Show Witly recovery code", .recovery),
        (77, "Change recovery key", .recovery),
        (78, "Get recovery key", .recovery),
        (79, "Enter recovery key", .recovery),
        (80, "Choose PIN", .lock),
        (81, "Allow Face ID", .lock),
        (82, "Forgot PIN?", .lock),
        (83, "Change PIN code", .lock),
        (84, "Remove PIN", .lock),
        (85, "Touch ID", .lock),
        (86, "Where you're signed in", .devices),
        (87, "This device", .devices),
        (88, "Other devices", .devices),
        (89, "Sign out", .devices),
        (90, "Sign out all other devices", .devices),
        (91, "Witly's AI", .devices),
        (92, "Unblock user", .blocked),
        (93, "Copy blocked user", .blocked),
        (94, "You have no blocked users", .blocked),
        (95, "Search what Witly knows", .knows),
        (96, "Your own page", .knows),
        (97, "People and groups", .knows),
        (98, "Witly is off", .knows),
        (99, "Describe yourself", .knows),
        (100, "In your words", .knows),
        (101, "In-joke", .knows),
        (102, "Everything Witly knows", .knows),
        (103, "Forget this", .knows),
        (104, "Forget everything from this chat", .knows),
        (105, "Turn Witly off in this chat", .knows),
        (106, "Turn on Witly in this chat", .knows),
        (107, "When replying for you", .rules),
        (108, "Describe the problem", .report),
        (109, "Attach screenshot", .report),
        (110, "Allow logs", .report),
        (111, "View logs", .report),
        (112, "Contact me", .report),
        (113, "Send", .report)
    ]
    
    /// 1 closed the settings, 8 and 15 were headings, and 14, Element's "Link new device", is hidden. 59 was the switch for invitations,
    /// which never notify.
    private static let rowsWithoutSetting: Set = [1, 8, 14, 15, 59]
    
    @Test
    func everyOldRowIsFound() {
        #expect(Set(Self.oldRows.map(\.row)).union(Self.rowsWithoutSetting) == Set(1...113))
        #expect(Self.oldRows.count + Self.rowsWithoutSetting.count == 113)
        for (row, words, setting) in Self.oldRows {
            #expect(WitlySetting.matching(words).contains(setting), "\(row): \(words)")
        }
    }
    
    @Test
    func everySettingIsFoundByItsTitle() {
        for setting in WitlySetting.allCases {
            #expect(WitlySetting.matching(setting.title).contains(setting), "\(setting)")
        }
    }
    
    @Test
    func theDrawingsWordsFindTheirSettings() {
        #expect(WitlySetting.matching("Mute") == [.notifications])
        #expect(WitlySetting.matching("Dark") == [.look])
        #expect(WitlySetting.matching("Backup") == [.recovery])
        #expect(WitlySetting.matching("Log out").contains(.account))
        #expect(WitlySetting.matching("PIN") == [.lock])
        #expect(WitlySetting.matching("Slack") == [.slack])
        #expect(WitlySetting.matching("Flirting") == [.flirting])
    }
    
    @Test
    func otherWaysToAskForIt() {
        let asked: [(words: String, setting: WitlySetting)] = [("add whatsapp", .whatsapp), ("disconnect WhatsApp", .whatsapp), ("password", .account),
                                                               ("take photo", .profile), ("turn off AI", .knows),
                                                               ("Block this person", .blocked), ("Unblock this person", .blocked)]
        for (words, setting) in asked {
            #expect(WitlySetting.matching(words).contains(setting), "\(words)")
        }
    }
    
    @Test("The switch for reading and typing is found by what people call it", arguments: ["read", "seen", "blue ticks", "receipts", "typing"])
    func readMarks(words: String) {
        #expect(WitlySetting.matching(words) == [.reads])
        #expect(WitlySetting.matching(words, hidden: [.reads]).isEmpty)
    }
    
    @Test
    func thePlaceUnderAResult() {
        #expect(WitlySetting.reads.place == "Privacy and lock")
        #expect(WitlySetting.lock.place == "Privacy and lock")
        #expect(WitlySetting.devices.place == "Account")
        #expect(WitlySetting.profile.place == "Account")
        #expect(WitlySetting.slack.place == "Connected apps")
        #expect(WitlySetting.credits.place == "You")
        #expect(WitlySetting.rules.place == "Your rules · Locked")
        #expect(WitlySetting.flirting.place == "Choose a chat")
    }
    
    @Test
    func titlesComeFirst() {
        #expect(WitlySetting.matching("notifications").first == .notifications)
        #expect(WitlySetting.matching("lock").prefix(2) == [.privacy, .lock])
    }
    
    @Test
    func caseAccentsAndMarksDoNotMatter() {
        #expect(WitlySetting.matching("  RÉCOVERY ").contains(.recovery))
        #expect(WitlySetting.matching("you’re signed in") == WitlySetting.matching("You're signed in"))
        #expect(WitlySetting.matching("recov") == [.recovery])
    }
    
    @Test
    func everyWordHasToMatch() {
        #expect(WitlySetting.matching("dark slack").isEmpty)
        #expect(WitlySetting.matching("mute zebra").isEmpty)
        #expect(WitlySetting.matching("Invitations").isEmpty, "There is no setting for them")
        #expect(WitlySetting.matching("").isEmpty)
        #expect(WitlySetting.matching(" … ").isEmpty)
    }
    
    @Test
    func hiddenOnesAreNotFound() {
        #expect(WitlySetting.matching("problem", hidden: [.report]).isEmpty)
        #expect(!WitlySetting.matching("problem").isEmpty)
    }
}

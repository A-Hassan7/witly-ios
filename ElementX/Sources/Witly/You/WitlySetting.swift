//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SFSafeSymbols
import SwiftUI

/// Everything that "Find a setting" finds, in the order it lists them, and where the Board leads to.
///
/// Only names of settings: never a chat, a person or anything Witly knows. "Hidden chats" joins once its page is there.
enum WitlySetting: String, CaseIterable, Identifiable {
    case notifications, sound, allChats
    case rules, flirting, knows
    case connectedApps, slack, whatsapp, instagram
    case look
    case privacy, blocked, lock, recovery, reads
    case credits
    case account, devices, deleteAccount
    case profile, status
    case help, report, developerOptions
    case creations, pastQuestions
    
    var id: Self {
        self
    }
    
    var title: String {
        switch self {
        case .notifications: UntranslatedL10n.screenWitlySettingsNotifications
        case .sound: UntranslatedL10n.screenWitlySettingsSound
        case .allChats: UntranslatedL10n.screenWitlySettingsAllChats
        case .rules: UntranslatedL10n.screenWitlySettingsRulesTitle
        case .flirting: UntranslatedL10n.screenWitlyChatFlirting
        case .knows: UntranslatedL10n.screenWitlyKnowsTitle
        case .connectedApps: UntranslatedL10n.screenWitlyPlatformsTitle
        case .slack: WitlyPlatform.slack.name
        case .whatsapp: WitlyPlatform.whatsapp.name
        case .instagram: WitlyPlatform.instagram.name
        case .look: UntranslatedL10n.screenWitlyLookTitle
        case .privacy: UntranslatedL10n.screenWitlySettingsPrivacy
        case .blocked: UntranslatedL10n.screenWitlySettingsBlockedPeople
        case .lock: UntranslatedL10n.screenWitlySettingsLock
        case .recovery: UntranslatedL10n.screenWitlyPrivacySecurityRecoveryCode
        case .reads: UntranslatedL10n.screenWitlyPrivacyReadsTitle
        case .credits: UntranslatedL10n.screenWitlyCreditsTitle
        case .account: UntranslatedL10n.screenWitlyAccountTitle
        case .devices: UntranslatedL10n.screenWitlyDevicesTitle
        case .deleteAccount: L10n.actionDeleteAccount
        case .profile: UntranslatedL10n.screenWitlyProfileTitle
        case .status: UntranslatedL10n.screenWitlySettingsStatus
        case .help: UntranslatedL10n.screenWitlySettingsHelp
        case .report: L10n.commonReportAProblem
        case .developerOptions: L10n.commonDeveloperOptions
        case .creations: UntranslatedL10n.screenWitlyCreationsTitle
        case .pastQuestions: UntranslatedL10n.screenWitlySettingsPastQuestions
        }
    }
    
    /// Under the title in the search: the page it is on, or what to do there.
    var place: String {
        switch self {
        case .notifications: UntranslatedL10n.screenWitlySettingsFindNotificationsNote
        case .rules: UntranslatedL10n.screenWitlySettingsFindRulesNote
        case .flirting: UntranslatedL10n.screenWitlyChatFlirtingChoose
        case .sound, .allChats: Self.notifications.title
        case .slack, .whatsapp, .instagram: Self.connectedApps.title
        case .blocked, .lock, .recovery, .reads: Self.privacy.title
        case .profile, .devices, .deleteAccount: Self.account.title
        case .status: Self.profile.title
        case .report, .developerOptions: Self.help.title
        case .creations, .pastQuestions: Self.credits.title
        case .knows, .connectedApps, .look, .privacy, .credits, .account, .help: UntranslatedL10n.screenWitlySettingsYou
        }
    }
    
    var icon: WitlyBoardIcon {
        switch self {
        case .notifications: .compound(\.notifications)
        case .sound: .compound(\.audio)
        case .allChats, .status: .compound(\.chat)
        case .rules, .profile: .compound(\.edit)
        case .flirting: .asset(Asset.witlyTune)
        case .knows, .lock: .compound(\.lock)
        case .connectedApps: .compound(\.extensions)
        case .slack: .app(.slack)
        case .whatsapp: .app(.whatsapp)
        case .instagram: .app(.instagram)
        case .look: .system(.paintpalette)
        case .privacy: .system(.checkmarkShield)
        case .blocked: .compound(\.block)
        case .recovery: .compound(\.key)
        case .reads: .compound(\.visibilityOn)
        case .credits: .system(.boltCircle)
        case .account: .compound(\.user)
        case .devices: .compound(\.mobile)
        case .deleteAccount: .compound(\.delete)
        case .help: .compound(\.help)
        case .report: .compound(\.chatProblem)
        case .developerOptions: .compound(\.code)
        case .creations: .compound(\.image)
        case .pastQuestions: .compound(\.history)
        }
    }
    
    // MARK: - Search
    
    /// Those that have every word of the query, those with all of them in the title first. Nothing for an empty query.
    static func matching(_ query: String, hidden: Set<WitlySetting> = []) -> [WitlySetting] {
        let words = words(of: query)
        let asked = words.filter { !fillers.contains($0) }
        let wanted = asked.isEmpty ? words : asked
        guard !wanted.isEmpty else { return [] }
        
        func has(_ text: String) -> Bool {
            let known = Self.words(of: text)
            return wanted.allSatisfy { word in known.contains { $0.hasPrefix(word) } }
        }
        let found = allCases.filter { !hidden.contains($0) && has("\($0.title) \($0.otherWords)") }
        let named = found.filter { has($0.title) }
        return named + found.filter { !named.contains($0) }
    }
    
    /// Words that say nothing about which setting is meant.
    private static let fillers: Set = ["a", "an", "and", "the", "my", "your", "of", "or", "to", "for", "in", "on", "off", "with", "from", "at", "by",
                                       "i", "me", "you", "you're", "it", "is", "are", "be", "this", "that", "these", "what's", "where", "when",
                                       "can", "can't", "have", "no", "some", "new", "use", "witly", "witly's",
                                       "change", "turn", "set", "show", "allow", "enable", "get"]
    
    /// Always the same: a phone set to Turkish would turn the I of Instagram into another letter.
    private static let searchLocale = Locale(identifier: "en_US_POSIX")
    
    private static func words(of text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: searchLocale)
            .replacing("’", with: "'")
            .split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: .init(charactersIn: ".,:;!?…·“”\"()")) }
            .filter { !$0.isEmpty }
    }
    
    /// What people may call it, or what is on its page: also the names that it had before. Never shown.
    private var otherWords: String {
        switch self {
        case .notifications: "chats mute muted silence quiet alerts enable notify device system mentions everyone @room group direct custom configuration mismatch show message text preview hide"
        case .sound: "notifications silent bell tone ringtone custom import"
        case .allChats: "only notified setting per group groups direct one-to-one mentions replies notifications notify messages @room everyone custom rule"
        case .rules: "rules style reply replies replying tone ideas always never instructions"
        case .flirting: "flirt style reply ideas"
        case .knows: "witly is off this chat own page in-jokes forget memory remember rules reply replying learned describe yourself words people groups guess everything search generate off ai"
        case .connectedApps: "messages apps link add connect remove reconnect disconnect disconnected try again setup bridge chats inbox"
        case .slack: "messages account connected app workspace stopped connect reconnect disconnect add link remove setup"
        case .whatsapp: "messages account connected app phone number linked stopped connect reconnect disconnect add link remove setup"
        case .instagram: "messages account connected app username stopped connect reconnect disconnect add link remove setup"
        case .look: "dark light mode same system colour color theme appearance violet blue coral mint midnight mascot bloom kit dub mochi"
        case .privacy: "security analytics general area location share sharing data usage ask"
        case .blocked: "copy users person contacts unblock block"
        case .lock: "choose confirm remove forgot screen face touch id pin passcode security code"
        case .recovery: "security key encryption encrypted backup back up key storage restore old chats save show get enter"
        case .reads: "read seen blue ticks receipts typing"
        case .credits: "balance renewal left remaining used tokens reply ideas ask"
        case .account: "logged sign-in sign in google apple email phone details method log out logout password"
        case .devices: "ai access all devices signed sign out logout sessions other this phone tablet ipad iphone"
        case .deleteAccount: "deletion undone verify identity confirm close remove cancel erase"
        case .profile: "cancel display name picture photo avatar save take choose camera"
        case .status: "save cancel emoji clear custom meeting away focus"
        case .help: "about support version legal copyright licence" + (WitlyDevOnly.showsPolicies ? " privacy policy terms acceptable use testing" : "")
        case .report: "attach view bug issue screenshot logs contact feedback send describe"
        case .developerOptions: "labs advanced debug"
        case .creations: "images pictures videos memes photos made"
        case .pastQuestions: "history ask conversations delete"
        }
    }
}

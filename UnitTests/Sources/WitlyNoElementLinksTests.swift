//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Testing

/// Element's website doesn't describe Witly, so no "Learn more" leads there. One row still does, on purpose: Copyright on the page
/// About opens element.io/copyright until a lawyer has answered the question about the licence. See PATCHES.md, seam #116.
struct WitlyNoElementLinksTests {
    // MARK: - Sentences that ended with "Learn more"
    
    @Test("In every language the sentence stays, and ends as a sentence", arguments: [
        ("crypto_identity_change_pin_violation_new", 3), ("crypto_identity_change_verification_violation_new", 3),
        ("screen_security_and_privacy_room_history_section_footer", 1), ("screen_chat_backup_key_backup_description", 1)
    ])
    func everyLanguage(key: String, placeholders: Int) throws {
        var languages = 0
        for language in Bundle.app.localizations {
            guard let url = Bundle.app.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language),
                  let format = NSDictionary(contentsOf: url)?[key] as? String else { continue }
            languages += 1
            func text(_ link: String) -> String {
                String(format: format, arguments: placeholders == 1 ? [link] : ["Priya", "@priya:example.com", link])
            }
            let sentence = WitlyWithoutLink.sentence(text)
            let last = try #require(sentence.last)
            #expect(last.isPunctuation, "\(language): \(sentence)")
            #expect(sentence.dropLast().last?.isPunctuation == false, "\(language): \(sentence)")
            #expect(sentence.dropLast().last?.isWhitespace == false, "\(language): \(sentence)")
            #expect(text("{link}").hasPrefix(sentence), "\(language): \(sentence)")
            #expect(!sentence.contains("{link}"), "\(language)")
        }
        #expect(languages > 20)
    }
    
    @Test
    func anythingElseInTheSentenceStays() {
        #expect(WitlyWithoutLink.sentence { "Changed. \($0)" } == "Changed.")
        #expect(WitlyWithoutLink.sentence { "Changed. \($0)." } == "Changed.")
        #expect(WitlyWithoutLink.sentence { "Changed \($0)." } == "Changed.")
        #expect(WitlyWithoutLink.sentence { "Changed \($0) today." } == "Changed today.")
        #expect(WitlyWithoutLink.sentence { "{link} changed. \($0)" } == "{link} changed.")
        #expect(WitlyWithoutLink.sentence { _ in "Changed." } == "Changed.")
    }
    
    @Test
    func theSettingForNewMembers() {
        let strings = SecurityAndPrivacyScreenStrings(historySharingDetailsURL: "https://example.com")
        #expect(String(strings.historySectionFooterString.characters) == "Changes won't affect past messages, only new ones.")
        #expect(strings.historySectionFooterString.runs.allSatisfy { $0.link == nil })
    }
    
    // MARK: - Element's terms
    
    @Test("Neither the question about analytics nor its page leads to them")
    func terms() {
        let appHooks = AppHooks()
        WitlyAppHooks.install(into: appHooks)
        let before = AppSettings.volatile()
        let appSettings = appHooks.appSettingsHook.configure(AppSettings.volatile())
        #expect(before.analyticsTermsURL != nil)
        #expect(appSettings.analyticsTermsURL == nil)
        
        let question = AnalyticsPromptScreenStrings(termsURL: appSettings.analyticsTermsURL).optInContent
        let page = AnalyticsSettingsScreenStrings(termsURL: appSettings.analyticsTermsURL).sectionFooter
        for text in [question, page] {
            #expect(String(text.characters) == L10n.screenAnalyticsPromptHelpUsImprove)
        }
    }
    
    @Test("A build with a push gateway of its own names it to the homeserver")
    func pushGateway() {
        let gateway: URL = "https://push.dev.agchat.uk"
        let appSettings = WitlyAppSettingsHook(pushGateway: gateway).configure(AppSettings.volatile())
        #expect(appSettings.pushGatewayNotifyEndpoint == "https://push.dev.agchat.uk/_matrix/push/v1/notify")
    }
    
    @Test("Everything else is as before")
    func otherSettings() {
        let before = AppSettings.volatile()
        let after = WitlyAppSettingsHook(pushGateway: nil).configure(AppSettings.volatile())
        #expect(after.accountProviders == before.accountProviders)
        #expect(after.allowOtherAccountProviders == before.allowOtherAccountProviders)
        #expect(after.hideBrandChrome == before.hideBrandChrome)
        #expect(after.pushGatewayBaseURL == before.pushGatewayBaseURL)
        #expect(after.oAuthRedirectURL == before.oAuthRedirectURL)
        #expect(after.oAuthClientURIPath == before.oAuthClientURIPath)
        #expect(after.websiteURL == before.websiteURL)
        #expect(after.logoURL == before.logoURL)
        #expect(after.copyrightURL == before.copyrightURL)
        #expect(after.acceptableUseURL == before.acceptableUseURL)
        #expect(after.privacyURL == before.privacyURL)
        #expect(after.encryptionURL == before.encryptionURL)
        #expect(after.deviceVerificationURL == before.deviceVerificationURL)
        #expect(after.chatBackupDetailsURL == before.chatBackupDetailsURL)
        #expect(after.identityPinningViolationDetailsURL == before.identityPinningViolationDetailsURL)
        #expect(after.historySharingDetailsURL == before.historySharingDetailsURL)
        #expect(after.elementWebHosts == before.elementWebHosts)
        #expect(after.accountProvisioningHost == before.accountProvisioningHost)
        #expect(after.defaultPermalinkType == before.defaultPermalinkType)
        #expect(after.bugReportApplicationID == before.bugReportApplicationID)
        #expect(after.bundledMapTilerConfiguration.baseURL == before.bundledMapTilerConfiguration.baseURL)
    }
    
    // MARK: - Privacy policy and terms
    
    @Test("The tests run in the normal app, which has none to show yet, and doesn't find any")
    func policies() {
        #expect(!WitlyDevOnly.showsPolicies)
        #expect(!WitlySetting.matching("terms", hidden: []).contains(.help))
        #expect(WitlySetting.matching("version", hidden: []).contains(.help))
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Witly's push gateway, and Element's addresses that Witly has none of its own for yet. Everything else stays as it is.
nonisolated struct WitlyAppSettingsHook: AppSettingsHookProtocol {
    var pushGateway = WitlyConfig.pushGateway
    
    @MainActor
    func configure(_ appSettings: AppSettings) -> AppSettings {
        appSettings.override(accountProviders: appSettings.accountProviders,
                             allowOtherAccountProviders: appSettings.allowOtherAccountProviders,
                             hideBrandChrome: appSettings.hideBrandChrome,
                             pushGatewayBaseURL: pushGateway ?? appSettings.pushGatewayBaseURL,
                             oAuthRedirectURL: appSettings.oAuthRedirectURL,
                             oAuthClientURIPath: appSettings.oAuthClientURIPath,
                             websiteURL: appSettings.websiteURL,
                             logoURL: appSettings.logoURL,
                             copyrightURL: appSettings.copyrightURL,
                             acceptableUseURL: appSettings.acceptableUseURL,
                             privacyURL: appSettings.privacyURL,
                             encryptionURL: appSettings.encryptionURL,
                             deviceVerificationURL: appSettings.deviceVerificationURL,
                             chatBackupDetailsURL: appSettings.chatBackupDetailsURL,
                             identityPinningViolationDetailsURL: appSettings.identityPinningViolationDetailsURL,
                             historySharingDetailsURL: appSettings.historySharingDetailsURL,
                             elementWebHosts: appSettings.elementWebHosts,
                             accountProvisioningHost: appSettings.accountProvisioningHost,
                             defaultPermalinkType: appSettings.defaultPermalinkType,
                             bugReportApplicationID: appSettings.bugReportApplicationID,
                             // Without it "You can read all our terms here" is left out, on the question about analytics and on its page.
                             analyticsTermsURL: nil,
                             bundledMapTilerConfiguration: appSettings.bundledMapTilerConfiguration)
        return appSettings
    }
}

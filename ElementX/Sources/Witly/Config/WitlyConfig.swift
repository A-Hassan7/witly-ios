//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Backend + Supabase configuration for the Witly layer, mirroring the web fork's `config.json`.
///
/// Values are read from `Info.plist` (`WitlyAPIBase`, `WitlySupabaseURL`, `WitlySupabaseKey`),
/// which xcodegen populates from a `Witly.xcconfig` so dev/prod can differ without code changes.
/// The Supabase URL + publishable key are intentionally public (Row Level Security controls access,
/// exactly as the web fork ships them), so the dev fallbacks below are safe defaults for Simulator
/// builds where the plist keys aren't set yet.
nonisolated enum WitlyConfig {
    /// AGChat control-plane base URL (no trailing slash).
    static var apiBase: String {
        plistString("WitlyAPIBase") ?? devAPIBase
    }
    
    /// Supabase project URL (no trailing slash).
    static var supabaseURL: String {
        (plistString("WitlySupabaseURL") ?? devSupabaseURL).trimmingTrailingSlash
    }
    
    /// Supabase publishable/anon key. Public by design.
    static var supabaseKey: String {
        plistString("WitlySupabaseKey") ?? devSupabaseKey
    }
    
    // MARK: - Sign-up provider capabilities
    
    //
    // Absent by default. Add the Info.plist key as a Boolean for a configured build.
    // Apple and Microsoft use web OAuth; passkey has no implementation yet (its row is always dimmed).
    
    /// Whether Apple's web OAuth provider is configured in Supabase.
    static var isAppleSignInEnabled: Bool {
        plistBool("WitlyAppleSignInEnabled")
    }
    
    /// Whether Microsoft (Supabase "azure" provider) sign-in is fully configured.
    static var isMicrosoftSignInEnabled: Bool {
        plistBool("WitlyMicrosoftSignInEnabled")
    }
    
    // MARK: - Account deletion capability
    
    /// Whether the account-deletion backend (`/account/deletion-challenge`, `DELETE /account`) is
    /// deployed. Absent by default: the in-app delete flow stays unavailable until a build opts in
    /// with the `WitlyAccountDeletionEnabled` Boolean Info.plist key.
    static var isAccountDeletionEnabled: Bool {
        plistBool("WitlyAccountDeletionEnabled")
    }
    
    // MARK: - Slack pilot
    
    /// Whether Settings may start Slack email sign-in. Witly builds set the `WitlySlackLoginEnabled`
    /// Info.plist Boolean to true; false or absent turns it off. Slack is not in the onboarding picker.
    static var isSlackLoginEnabled: Bool {
        plistBool("WitlySlackLoginEnabled")
    }
    
    // MARK: - Dev fallbacks (Simulator-first; overridden by Info.plist in prod)
    
    // The backend API base for local dev. Points at the deployed control plane; override via
    // `WitlyAPIBase` in Info.plist / Witly.xcconfig for other environments.
    private static let devAPIBase = "https://api.agchat.uk"
    private static let devSupabaseURL = "https://supabase.agchat.uk"
    private static let devSupabaseKey = "sb_publishable_5q4-qUsxEe6M1289ZkkBsQ_shfB4uEv"
    
    private static func plistString(_ key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.isEmpty
        else {
            return nil
        }
        return value
    }
    
    /// Absent/unparseable defaults to `false` — a capability must be explicitly turned on.
    private static func plistBool(_ key: String) -> Bool {
        (Bundle.main.object(forInfoDictionaryKey: key) as? NSNumber)?.boolValue ?? false
    }
}

private extension String {
    nonisolated var trimmingTrailingSlash: String {
        hasSuffix("/") ? String(dropLast()) : self
    }
}

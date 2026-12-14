// swiftlint:disable all
// Generated using SwiftGen — https://github.com/SwiftGen/SwiftGen

import Foundation

// swiftlint:disable superfluous_disable_command file_length implicit_return

// MARK: - Strings

// swiftlint:disable explicit_type_interface function_parameter_count identifier_name line_length
// swiftlint:disable nesting type_body_length type_name vertical_whitespace_opening_braces
internal nonisolated enum UntranslatedL10n {
  /// Search
  internal static var screenHomeTabSearch: String { return UntranslatedL10n.tr("Untranslated", "screen_home_tab_search") }
  /// Groups
  internal static var screenRoomlistFilterGroups: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_filter_groups") }
  /// Platforms
  internal static var screenRoomlistFilterPlatforms: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_filter_platforms") }
  /// Witly
  internal static var screenRoomlistMainTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_main_title") }
  /// Finding your chats…
  internal static var screenRoomlistPlatformsIndexing: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_platforms_indexing") }
  /// Some chats couldn’t be checked yet, so they may be missing.
  internal static var screenRoomlistPlatformsPartial: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_platforms_partial") }
  /// Search chats
  internal static var screenRoomlistSearchPrompt: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_search_prompt") }
  /// Search for chats and messages
  internal static var screenSearchEmptyStateMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_search_empty_state_message") }
  /// Start searching...
  internal static var screenSearchEmptyStateTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_search_empty_state_title") }
  /// There are no results for “%1$@.” Try a new search term.
  internal static func screenSearchNoResultsMessage(_ p1: Any) -> String {
    return UntranslatedL10n.tr("Untranslated", "screen_search_no_results_message", String(describing: p1))
  }
  /// Chats
  internal static var screenSearchTabChats: String { return UntranslatedL10n.tr("Untranslated", "screen_search_tab_chats") }
  /// Messages
  internal static var screenSearchTabMessages: String { return UntranslatedL10n.tr("Untranslated", "screen_search_tab_messages") }
  /// You have no AI credits left.
  internal static var screenWitlyAccountCreditsExhausted: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_exhausted") }
  /// %1$@ of %2$@ credits remaining
  internal static func screenWitlyAccountCreditsRemaining(_ p1: Any, _ p2: Any) -> String {
    return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_remaining", String(describing: p1), String(describing: p2))
  }
  /// AI credits
  internal static var screenWitlyAccountCreditsSectionTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_section_title") }
  /// Your credit balance isn't available right now.
  internal static var screenWitlyAccountCreditsUnavailable: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_unavailable") }
  /// Code
  internal static var screenWitlyAccountDeletionCode: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_code") }
  /// Type DELETE in capital letters to permanently delete your Witly account.
  internal static var screenWitlyAccountDeletionConfirmMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_confirm_message") }
  /// Type DELETE to confirm
  internal static var screenWitlyAccountDeletionConfirmTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_confirm_title") }
  /// Delete my account permanently
  internal static var screenWitlyAccountDeletionDeleteButton: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_delete_button") }
  /// Deleting your account…
  internal static var screenWitlyAccountDeletionDeleting: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_deleting") }
  /// This confirmation expired or is no longer valid. Nothing was deleted. Start again to continue.
  internal static var screenWitlyAccountDeletionErrorChallengeExpired: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_challenge_expired") }
  /// That sign-in belongs to a different account. Use the sign-in method for this account. Nothing was changed.
  internal static var screenWitlyAccountDeletionErrorDifferentAccount: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_different_account") }
  /// We need a fresh sign-in to continue. Confirm it's you again.
  internal static var screenWitlyAccountDeletionErrorFreshAuthRequired: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_fresh_auth_required") }
  /// That sign-in couldn't be used to confirm this deletion. Confirm it's you again.
  internal static var screenWitlyAccountDeletionErrorInvalidSessionClaims: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_invalid_session_claims") }
  /// We couldn't reach Witly. Nothing was changed. Try again.
  internal static var screenWitlyAccountDeletionErrorNetwork: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_network") }
  /// Your session has expired. Sign in again to continue. Nothing was changed.
  internal static var screenWitlyAccountDeletionErrorNotSignedIn: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_not_signed_in") }
  /// That didn't work. Check your details and try again.
  internal static var screenWitlyAccountDeletionErrorReauthFailed: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_reauth_failed") }
  /// We can't confirm your identity in the app for this account, so it can't be deleted here. Nothing was changed.
  internal static var screenWitlyAccountDeletionErrorReauthUnavailable: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_reauth_unavailable") }
  /// Witly couldn't delete your account. Nothing was changed.
  internal static var screenWitlyAccountDeletionErrorRejected: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_rejected") }
  /// Account deletion isn't available in this version yet. Nothing was changed.
  internal static var screenWitlyAccountDeletionErrorUnavailable: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_unavailable") }
  /// This permanently deletes your Witly account and the setup connected to it, including the platforms you linked in Witly. It does not delete your WhatsApp, Instagram or other accounts on those platforms. Some operational records may remain. This can't be undone.
  internal static var screenWitlyAccountDeletionExplainBody: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_explain_body") }
  /// Delete your Witly account?
  internal static var screenWitlyAccountDeletionExplainTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_explain_title") }
  /// Continue with Apple
  internal static var screenWitlyAccountDeletionMethodApple: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_method_apple") }
  /// Email me a code
  internal static var screenWitlyAccountDeletionMethodEmailCode: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_method_email_code") }
  /// Continue with Google
  internal static var screenWitlyAccountDeletionMethodGoogle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_method_google") }
  /// Continue with Microsoft
  internal static var screenWitlyAccountDeletionMethodMicrosoft: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_method_microsoft") }
  /// Use my password
  internal static var screenWitlyAccountDeletionMethodPassword: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_method_password") }
  /// Text me a code
  internal static var screenWitlyAccountDeletionMethodPhoneCode: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_method_phone_code") }
  /// We didn't get a confirmation, so your account may or may not have been deleted. We won't try again automatically. Close this screen, then check later by opening Witly; if you can still sign in, try again.
  internal static var screenWitlyAccountDeletionOutcomeUnknownMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_outcome_unknown_message") }
  /// We couldn't confirm the deletion
  internal static var screenWitlyAccountDeletionOutcomeUnknownTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_outcome_unknown_title") }
  /// Password
  internal static var screenWitlyAccountDeletionPassword: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_password") }
  /// Sign in again with the method you used for this account. This sign-in is only used to confirm the deletion and doesn't change who you're signed in as.
  internal static var screenWitlyAccountDeletionReauthMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_reauth_message") }
  /// Confirm it's you
  internal static var screenWitlyAccountDeletionReauthTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_reauth_title") }
  /// Send code
  internal static var screenWitlyAccountDeletionSendCode: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_send_code") }
  /// Verify
  internal static var screenWitlyAccountDeletionVerify: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_verify") }
  /// Email
  internal static var screenWitlyAccountIdentityEmail: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_email") }
  /// Phone
  internal static var screenWitlyAccountIdentityPhone: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_phone") }
  /// Signed up with
  internal static var screenWitlyAccountIdentityProvider: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_provider") }
  /// Sign-up details
  internal static var screenWitlyAccountIdentitySectionTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_section_title") }
  /// Your sign-up details aren't available right now.
  internal static var screenWitlyAccountIdentityUnavailable: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_unavailable") }
  /// Apple
  internal static var screenWitlyAccountProviderApple: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_provider_apple") }
  /// Email
  internal static var screenWitlyAccountProviderEmail: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_provider_email") }
  /// Google
  internal static var screenWitlyAccountProviderGoogle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_provider_google") }
  /// Phone
  internal static var screenWitlyAccountProviderPhone: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_provider_phone") }
  /// Sign-up details and AI credits.
  internal static var screenWitlyAccountSubtitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_subtitle") }
  /// Account management
  internal static var screenWitlyAccountTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_title") }
  /// This chat is a continuation of another chat
  internal static var screenWitlyChatContinuationMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_continuation_message") }
  /// Public chat
  internal static var screenWitlyChatInfoBadgePublic: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_badge_public") }
  /// Leave chat
  internal static var screenWitlyChatInfoLeaveAction: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_leave_action") }
  /// Are you sure that you want to leave this chat? You're the only person here. If you leave, no one will be able to join in the future, including you.
  internal static var screenWitlyChatInfoLeaveEmptySubtitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_leave_empty_subtitle") }
  /// You're the only owner of this chat. You need to transfer ownership to someone else before you leave the chat.
  internal static var screenWitlyChatInfoLeaveOwnerSubtitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_leave_owner_subtitle") }
  /// Are you sure that you want to leave this chat? This chat is not public and you won't be able to rejoin without an invite.
  internal static var screenWitlyChatInfoLeavePrivateSubtitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_leave_private_subtitle") }
  /// Are you sure that you want to leave the chat?
  internal static var screenWitlyChatInfoLeaveSubtitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_leave_subtitle") }
  /// Leaving chat
  internal static var screenWitlyChatInfoLeavingIndicator: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_leaving_indicator") }
  /// They will be able to join this chat again if invited.
  internal static var screenWitlyChatInfoMemberRemoveDescription: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_member_remove_description") }
  /// Failed muting this chat, please try again.
  internal static var screenWitlyChatInfoMuteError: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_mute_error") }
  /// Report chat
  internal static var screenWitlyChatInfoReportAction: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_report_action") }
  /// Chat info
  internal static var screenWitlyChatInfoTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_title") }
  /// What is this chat about?
  internal static var screenWitlyChatInfoTopicPlaceholder: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_topic_placeholder") }
  /// Failed unmuting this chat, please try again.
  internal static var screenWitlyChatInfoUnmuteError: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_unmute_error") }
  /// Unable to update chat
  internal static var screenWitlyChatInfoUpdateErrorTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_info_update_error_title") }
  /// This user ID can't be found, so the invite might not be received.
  internal static var screenWitlyChatInviteUnknownProfile: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_invite_unknown_profile") }
  /// You do not have permission to post to this chat
  internal static var screenWitlyChatNoPermissionToPost: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_no_permission_to_post") }
  /// Jump to new chat
  internal static var screenWitlyChatReplacedAction: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_replaced_action") }
  /// This chat has been replaced and is no longer active
  internal static var screenWitlyChatReplacedMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_replaced_message") }
  /// Your diagnostics weren't sent. Check your connection and try again, or skip it. Nothing else was shared.
  internal static var screenWitlyDiagnosticsNotSentMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_diagnostics_not_sent_message") }
  /// Diagnostics not sent
  internal static var screenWitlyDiagnosticsNotSentTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_diagnostics_not_sent_title") }
  /// We can send one report to help us fix this. It contains only the step that failed, an error category, the app build, how long the attempt took and the time. It never includes your email, phone number, password, codes, messages or account details. Nothing is sent unless you choose to share.
  internal static var screenWitlyDiagnosticsOfferMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_diagnostics_offer_message") }
  /// Share diagnostics?
  internal static var screenWitlyDiagnosticsOfferTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_diagnostics_offer_title") }
  /// Thanks, the report was sent.
  internal static var screenWitlyDiagnosticsSentMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_diagnostics_sent_message") }
  /// Diagnostics sent
  internal static var screenWitlyDiagnosticsSentTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_diagnostics_sent_title") }
  /// Share diagnostics
  internal static var screenWitlyDiagnosticsShare: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_diagnostics_share") }
  /// We couldn't confirm the sign-out with Witly's servers.
  internal static var screenWitlyLogoutUnconfirmedMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_logout_unconfirmed_message") }
  /// Signed out on this device
  internal static var screenWitlyLogoutUnconfirmedTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_logout_unconfirmed_title") }
  /// Connected platforms
  internal static var screenWitlyPlatformsTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_title") }
  /// Mode
  internal static var screenWitlyPreferencesAppearanceMode: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_mode") }
  /// Theme
  internal static var screenWitlyPreferencesAppearanceTheme: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_theme") }
  /// Midnight
  internal static var screenWitlyPreferencesAppearanceThemeMidnight: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_theme_midnight") }
  /// Violet
  internal static var screenWitlyPreferencesAppearanceThemeViolet: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_theme_violet") }
  /// Preferences
  internal static var screenWitlyPreferencesTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_title") }
  /// Data sharing
  internal static var screenWitlyPrivacySecurityDataSharingSectionTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_privacy_security_data_sharing_section_title") }
  /// Recovery code
  internal static var screenWitlyPrivacySecurityRecoveryCode: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_privacy_security_recovery_code") }
  /// Manage your encrypted chat recovery options.
  internal static var screenWitlyPrivacySecurityRecoveryCodeSubtitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_privacy_security_recovery_code_subtitle") }
  /// Protect access to Witly on this device.
  internal static var screenWitlyPrivacySecurityScreenLockSubtitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_privacy_security_screen_lock_subtitle") }
  /// Security
  internal static var screenWitlyPrivacySecuritySecuritySectionTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_privacy_security_security_section_title") }
  /// Share analytics
  internal static var screenWitlyPrivacySecurityShareAnalytics: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_privacy_security_share_analytics") }
  /// Control whether you share optional analytics.
  internal static var screenWitlyPrivacySecurityShareAnalyticsSubtitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_privacy_security_share_analytics_subtitle") }
  /// Privacy & Security
  internal static var screenWitlyPrivacySecurityTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_privacy_security_title") }
  /// Once enabled, encryption for a chat cannot be disabled. Message history will only be visible to chat members since they were invited or since they joined the chat.
  /// No one besides the chat members will be able to read messages. This may stop bots and connected platforms from working correctly.
  /// We do not recommend enabling encryption for chats that anyone can find and join.
  internal static var screenWitlySecurityEncryptionAlertDescription: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_security_encryption_alert_description") }
  /// %1$@ (%2$@) shared this message since you were not in the chat when it was sent.
  internal static func screenWitlySecurityKeyForwardedKnownProfile(_ p1: Any, _ p2: Any) -> String {
    return UntranslatedL10n.tr("Untranslated", "screen_witly_security_key_forwarded_known_profile", String(describing: p1), String(describing: p2))
  }
  /// %1$@ shared this message since you were not in the chat when it was sent.
  internal static func screenWitlySecurityKeyForwardedUnknownProfile(_ p1: Any) -> String {
    return UntranslatedL10n.tr("Untranslated", "screen_witly_security_key_forwarded_unknown_profile", String(describing: p1))
  }
  /// Security and recovery
  internal static var screenWitlySecurityTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_security_title") }
  /// Clear all data currently stored on this device?
  /// Sign in again to access your account data and messages.
  internal static var softLogoutClearDataDialogContent: String { return UntranslatedL10n.tr("Untranslated", "soft_logout_clear_data_dialog_content") }
  /// Clear data
  internal static var softLogoutClearDataDialogTitle: String { return UntranslatedL10n.tr("Untranslated", "soft_logout_clear_data_dialog_title") }
  /// Warning: Your personal data (including encryption keys) is still stored on this device.
  /// 
  /// Clear it if you’re finished using this device, or want to sign in to another account.
  internal static var softLogoutClearDataNotice: String { return UntranslatedL10n.tr("Untranslated", "soft_logout_clear_data_notice") }
  /// Clear all data
  internal static var softLogoutClearDataSubmit: String { return UntranslatedL10n.tr("Untranslated", "soft_logout_clear_data_submit") }
  /// Clear personal data
  internal static var softLogoutClearDataTitle: String { return UntranslatedL10n.tr("Untranslated", "soft_logout_clear_data_title") }
  /// Sign in to recover encryption keys stored exclusively on this device. You need them to read all of your secure messages on any device.
  internal static var softLogoutSigninE2eWarningNotice: String { return UntranslatedL10n.tr("Untranslated", "soft_logout_signin_e2e_warning_notice") }
  /// Your homeserver (%1$s) admin has signed you out of your account %2$s (%3$s).
  internal static func softLogoutSigninNotice(_ p1: UnsafePointer<CChar>, _ p2: UnsafePointer<CChar>, _ p3: UnsafePointer<CChar>) -> String {
    return UntranslatedL10n.tr("Untranslated", "soft_logout_signin_notice", p1, p2, p3)
  }
  /// Sign in
  internal static var softLogoutSigninTitle: String { return UntranslatedL10n.tr("Untranslated", "soft_logout_signin_title") }
  /// Untranslated
  internal static var untranslated: String { return UntranslatedL10n.tr("Untranslated", "untranslated") }
  /// Plural format key: "%#@VARIABLE@"
  internal static func untranslatedPlural(_ p1: Int) -> String {
    return UntranslatedL10n.tr("Untranslated", "untranslated_plural", p1)
  }
}
// swiftlint:enable explicit_type_interface function_parameter_count identifier_name line_length
// swiftlint:enable nesting type_body_length type_name vertical_whitespace_opening_braces

// MARK: - Implementation Details

nonisolated extension UntranslatedL10n {
  static func tr(_ table: String, _ key: String, _ args: CVarArg...) -> String {
    // No need to check languages, we always default to en for untranslated strings
    guard let bundle = Bundle.lprojBundle(for: "en") else { return key }
    let format = NSLocalizedString(key, tableName: table, bundle: bundle, comment: "")
    return String(format: format, locale: Locale(identifier: "en"), arguments: args)
  }
}

// swiftlint:enable all

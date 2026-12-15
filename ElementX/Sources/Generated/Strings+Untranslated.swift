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
  /// You've used all of your AI credits for this allowance.
  internal static var screenWitlyAccountCreditsExhausted: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_exhausted") }
  /// No AI credits are allocated to your account.
  internal static var screenWitlyAccountCreditsNoAllocation: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_no_allocation") }
  /// %1$d%% remaining
  internal static func screenWitlyAccountCreditsPercentRemaining(_ p1: Int) -> String {
    return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_percent_remaining", p1)
  }
  /// %1$@ / %2$@ credits remaining
  internal static func screenWitlyAccountCreditsRemaining(_ p1: Any, _ p2: Any) -> String {
    return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_remaining", String(describing: p1), String(describing: p2))
  }
  /// AI credits
  internal static var screenWitlyAccountCreditsSectionTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_section_title") }
  /// Your credit balance isn't available right now.
  internal static var screenWitlyAccountCreditsUnavailable: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_credits_unavailable") }
  /// Code
  internal static var screenWitlyAccountDeletionCode: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_code") }
  /// 2. Confirm deletion
  internal static var screenWitlyAccountDeletionConfirmHeader: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_confirm_header") }
  /// Type DELETE to confirm that you understand this action cannot be undone.
  internal static var screenWitlyAccountDeletionConfirmMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_confirm_message") }
  /// Type DELETE
  internal static var screenWitlyAccountDeletionConfirmPlaceholder: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_confirm_placeholder") }
  /// Delete account
  internal static var screenWitlyAccountDeletionDeleteButton: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_delete_button") }
  /// Deleting your account…
  internal static var screenWitlyAccountDeletionDeleting: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_deleting") }
  /// This confirmation expired or is no longer valid. Nothing was deleted. Start again to continue.
  internal static var screenWitlyAccountDeletionErrorChallengeExpired: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_challenge_expired") }
  /// Account deletion checks are temporarily unavailable. Nothing was changed. Try again later.
  internal static var screenWitlyAccountDeletionErrorChallengeUnavailable: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_error_challenge_unavailable") }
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
  /// We received your request and are still finishing it. You're still signed in. We won't try again automatically; check back later.
  internal static var screenWitlyAccountDeletionPendingMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_pending_message") }
  /// Deletion in progress
  internal static var screenWitlyAccountDeletionPendingTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_pending_title") }
  /// Send code
  internal static var screenWitlyAccountDeletionSendCode: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_send_code") }
  /// Verify
  internal static var screenWitlyAccountDeletionVerify: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_verify") }
  /// Verify identity
  internal static var screenWitlyAccountDeletionVerifyButton: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_verify_button") }
  /// 1. Verify it's you
  internal static var screenWitlyAccountDeletionVerifyHeader: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_verify_header") }
  /// Confirm your identity using your sign-in method before proceeding.
  internal static var screenWitlyAccountDeletionVerifyMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_verify_message") }
  /// You'll lose access to your Witly account, chats and settings. Your connected platforms will be removed.
  internal static var screenWitlyAccountDeletionWarningBody: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_warning_body") }
  /// Your WhatsApp and Instagram accounts are not deleted. Some operational records may be retained.
  internal static var screenWitlyAccountDeletionWarningNote: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_warning_note") }
  /// This action is permanent
  internal static var screenWitlyAccountDeletionWarningTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_deletion_warning_title") }
  /// Email
  internal static var screenWitlyAccountIdentityEmail: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_email") }
  /// Phone
  internal static var screenWitlyAccountIdentityPhone: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_phone") }
  /// Signed up with
  internal static var screenWitlyAccountIdentityProvider: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_provider") }
  /// Sign-up details
  internal static var screenWitlyAccountIdentitySectionTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_section_title") }
  /// Your sign-in details aren't available right now.
  internal static var screenWitlyAccountIdentityUnavailable: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_identity_unavailable") }
  /// Log out
  internal static var screenWitlyAccountLogoutTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_logout_title") }
  /// Apple
  internal static var screenWitlyAccountProviderApple: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_provider_apple") }
  /// Email
  internal static var screenWitlyAccountProviderEmail: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_provider_email") }
  /// Google
  internal static var screenWitlyAccountProviderGoogle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_provider_google") }
  /// Phone
  internal static var screenWitlyAccountProviderPhone: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_provider_phone") }
  /// Account
  internal static var screenWitlyAccountSectionTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_account_section_title") }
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
  /// This chat has been replaced
  internal static var screenWitlyChatReplacedA11y: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_replaced_a11y") }
  /// Jump to new chat
  internal static var screenWitlyChatReplacedAction: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_replaced_action") }
  /// This chat has been replaced
  internal static var screenWitlyChatReplacedListDescription: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_replaced_list_description") }
  /// This chat has been replaced and is no longer active
  internal static var screenWitlyChatReplacedMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_replaced_message") }
  /// Your report was submitted successfully, but we couldn't leave the chat. Please try again.
  internal static var screenWitlyChatReportLeaveFailedMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_report_leave_failed_message") }
  /// Unable to leave chat
  internal static var screenWitlyChatReportLeaveFailedTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_report_leave_failed_title") }
  /// Chat reported
  internal static var screenWitlyChatReported: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_reported") }
  /// Chat reported and left
  internal static var screenWitlyChatReportedAndLeft: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_reported_and_left") }
  /// Unsupported call. Ask the caller to try again using the latest version of the app.
  internal static var screenWitlyChatUnsupportedCall: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_chat_unsupported_call") }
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
  /// You'll need to sign in again to use Witly on this device. Your Witly account and connected platforms remain active.
  internal static var screenWitlyLogoutConfirmMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_logout_confirm_message") }
  /// Log out of Witly?
  internal static var screenWitlyLogoutConfirmTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_logout_confirm_title") }
  /// We couldn't confirm the sign-out with Witly's servers.
  internal static var screenWitlyLogoutUnconfirmedMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_logout_unconfirmed_message") }
  /// Signed out on this device
  internal static var screenWitlyLogoutUnconfirmedTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_logout_unconfirmed_title") }
  /// Checking sync status…
  internal static var screenWitlyPlatformsDescriptionChecking: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_checking") }
  /// Connect to sync your %1$@ chats.
  internal static func screenWitlyPlatformsDescriptionConnect(_ p1: Any) -> String {
    return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_connect", String(describing: p1))
  }
  /// Connecting %1$@ isn't available in this version yet.
  internal static func screenWitlyPlatformsDescriptionConnectUnavailable(_ p1: Any) -> String {
    return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_connect_unavailable", String(describing: p1))
  }
  /// Chats are synced to this inbox.
  internal static var screenWitlyPlatformsDescriptionConnected: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_connected") }
  /// Syncing to this inbox. Older messages may still be importing.
  internal static var screenWitlyPlatformsDescriptionConnectedImporting: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_connected_importing") }
  /// Syncing is paused while the connection recovers.
  internal static var screenWitlyPlatformsDescriptionInterrupted: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_interrupted") }
  /// Setup didn't finish. Check again to retry.
  internal static var screenWitlyPlatformsDescriptionNeedsAttention: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_needs_attention") }
  /// Reconnect to resume syncing your %1$@ chats.
  internal static func screenWitlyPlatformsDescriptionReconnect(_ p1: Any) -> String {
    return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_reconnect", String(describing: p1))
  }
  /// Removal didn't finish. Try again.
  internal static var screenWitlyPlatformsDescriptionRemovalFailed: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_removal_failed") }
  /// Removal is in progress. Check again soon.
  internal static var screenWitlyPlatformsDescriptionRemovalQueued: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_removal_queued") }
  /// Removing this platform from your inbox…
  internal static var screenWitlyPlatformsDescriptionRemoving: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_removing") }
  /// Setting up. Check again soon.
  internal static var screenWitlyPlatformsDescriptionSettingUp: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_setting_up") }
  /// We can't confirm the sync status right now.
  internal static var screenWitlyPlatformsDescriptionUnknown: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_description_unknown") }
  /// Removing one platform will not affect the others.
  internal static var screenWitlyPlatformsFooter: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_footer") }
  /// Manage the apps connected to your Witly inbox.
  internal static var screenWitlyPlatformsIntro: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_intro") }
  /// Your platforms
  internal static var screenWitlyPlatformsSectionTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_section_title") }
  /// Connected · Importing history
  internal static var screenWitlyPlatformsSubtitleConnectedImporting: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_subtitle_connected_importing") }
  /// Connected platforms
  internal static var screenWitlyPlatformsTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_platforms_title") }
  /// Mode
  internal static var screenWitlyPreferencesAppearanceMode: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_mode") }
  /// System follows your device’s light or dark appearance.
  internal static var screenWitlyPreferencesAppearanceModeFooter: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_mode_footer") }
  /// Are you free later?
  internal static var screenWitlyPreferencesAppearancePreviewIncoming: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_preview_incoming") }
  /// Yes, see you then.
  internal static var screenWitlyPreferencesAppearancePreviewOutgoing: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_preview_outgoing") }
  /// Theme
  internal static var screenWitlyPreferencesAppearanceTheme: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_theme") }
  /// Changes colours and chat styling. Independent of display mode.
  internal static var screenWitlyPreferencesAppearanceThemeFooter: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_theme_footer") }
  /// Midnight
  internal static var screenWitlyPreferencesAppearanceThemeMidnight: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_theme_midnight") }
  /// Teal accents
  internal static var screenWitlyPreferencesAppearanceThemeMidnightAccents: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_theme_midnight_accents") }
  /// Violet
  internal static var screenWitlyPreferencesAppearanceThemeViolet: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_theme_violet") }
  /// Purple accents
  internal static var screenWitlyPreferencesAppearanceThemeVioletAccents: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_preferences_appearance_theme_violet_accents") }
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
  /// Change photo
  internal static var screenWitlyProfileChangePhoto: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_profile_change_photo") }
  /// Your name and photo are how you appear in Witly.
  internal static var screenWitlyProfileHelper: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_profile_helper") }
  /// These details identify your Witly account and can't be edited here.
  internal static var screenWitlyProfileIdentityHelper: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_profile_identity_helper") }
  /// Sign-in method
  internal static var screenWitlyProfileIdentityMethod: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_profile_identity_method") }
  /// Sign-in details · Read only
  internal static var screenWitlyProfileIdentityTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_profile_identity_title") }
  /// Profile
  internal static var screenWitlyProfileTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_profile_title") }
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
  /// Signing in with a provider or a browser check can't be finished in the app. Your existing chats and connections aren't affected.
  internal static var screenWitlySlackBrowserRequiredMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_browser_required_message") }
  /// Slack needs a sign-in step Witly can't do yet
  internal static var screenWitlySlackBrowserRequiredTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_browser_required_title") }
  /// Start Slack check
  internal static var screenWitlySlackCaptchaButton: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_captcha_button") }
  /// Couldn't complete the Slack check. Try again.
  internal static var screenWitlySlackCaptchaFailed: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_captcha_failed") }
  /// Before Slack emails you a code, it asks for a human check provided by Slack and Google reCAPTCHA. Only its pass result is sent on to request your code. Nothing is sent until you finish the check.
  internal static var screenWitlySlackCaptchaMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_captcha_message") }
  /// Slack check
  internal static var screenWitlySlackCaptchaSheetTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_captcha_sheet_title") }
  /// Slack needs a quick check
  internal static var screenWitlySlackCaptchaTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_captcha_title") }
  /// Enter the code Slack emailed you. It has six letters or numbers.
  internal static var screenWitlySlackCodeMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_code_message") }
  /// Email code
  internal static var screenWitlySlackCodePlaceholder: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_code_placeholder") }
  /// Check your email
  internal static var screenWitlySlackCodeTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_code_title") }
  /// Enter the email address you use for Slack. Slack will email you a code.
  internal static var screenWitlySlackEmailMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_email_message") }
  /// Email address
  internal static var screenWitlySlackEmailPlaceholder: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_email_placeholder") }
  /// Email me a code
  internal static var screenWitlySlackEmailSubmit: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_email_submit") }
  /// Sign in to Slack
  internal static var screenWitlySlackEmailTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_email_title") }
  /// Slack didn't accept that check or it expired. Start a new check when you're ready. Nothing is retried automatically.
  internal static var screenWitlySlackErrorCaptchaRejected: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_captcha_rejected") }
  /// Enter the six-character code from the email.
  internal static var screenWitlySlackErrorCodeInvalid: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_code_invalid") }
  /// That code didn't work or has expired.
  internal static var screenWitlySlackErrorCodeRejected: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_code_rejected") }
  /// This device isn't ready for Slack sign-in yet. Try again in a moment.
  internal static var screenWitlySlackErrorDeviceNotReady: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_device_not_ready") }
  /// Enter a valid email address.
  internal static var screenWitlySlackErrorEmailInvalid: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_email_invalid") }
  /// Slack didn't accept that email address. Check it and try again.
  internal static var screenWitlySlackErrorEmailRejected: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_email_rejected") }
  /// We couldn't confirm that request. An email may already be on its way. Check your inbox, or try again.
  internal static var screenWitlySlackErrorEmailUnconfirmed: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_email_unconfirmed") }
  /// Finishing secure setup on this device. Try again in a moment.
  internal static var screenWitlySlackErrorEncryptionNotReady: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_encryption_not_ready") }
  /// This sign-in expired. Start over to get a new code.
  internal static var screenWitlySlackErrorExpired: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_expired") }
  /// This sign-in was interrupted. Start over to continue.
  internal static var screenWitlySlackErrorInterrupted: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_interrupted") }
  /// Enter the 6-digit code.
  internal static var screenWitlySlackErrorMfaInvalid: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_mfa_invalid") }
  /// That code didn't work. Check it and try again.
  internal static var screenWitlySlackErrorMfaRejected: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_mfa_rejected") }
  /// Slack hasn't confirmed the connection yet. Check Connected platforms again soon.
  internal static var screenWitlySlackErrorNotConfirmed: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_not_confirmed") }
  /// Slack is limiting attempts right now. Wait a few minutes, then try again.
  internal static var screenWitlySlackErrorRateLimited: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_rate_limited") }
  /// Couldn't set up the Slack connection. Please try again.
  internal static var screenWitlySlackErrorSetup: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_setup") }
  /// Too many incorrect codes. Start over to get a new code.
  internal static var screenWitlySlackErrorTooManyAttempts: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_too_many_attempts") }
  /// Couldn't reach Slack. Try again. This won't send another code.
  internal static var screenWitlySlackErrorUnavailable: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_unavailable") }
  /// Wait a moment before trying again.
  internal static var screenWitlySlackErrorWait: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_wait") }
  /// Couldn't choose that workspace. Try again.
  internal static var screenWitlySlackErrorWorkspaceRejected: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_error_workspace_rejected") }
  /// Enter the 6-digit code from your authenticator app.
  internal static var screenWitlySlackMfaMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_mfa_message") }
  /// 6-digit code
  internal static var screenWitlySlackMfaPlaceholder: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_mfa_placeholder") }
  /// Two-step verification
  internal static var screenWitlySlackMfaTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_mfa_title") }
  /// Start over
  internal static var screenWitlySlackStartOver: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_start_over") }
  /// We'll email a new code.
  internal static var screenWitlySlackStartOverConfirmMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_start_over_confirm_message") }
  /// Start over?
  internal static var screenWitlySlackStartOverConfirmTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_start_over_confirm_title") }
  /// Email sign-in for Slack isn't available right now. Please try again later.
  internal static var screenWitlySlackUnavailableMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_unavailable_message") }
  /// Slack sign-in isn't available
  internal static var screenWitlySlackUnavailableTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_unavailable_title") }
  /// Pick the Slack workspace to connect.
  internal static var screenWitlySlackWorkspaceMessage: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_workspace_message") }
  /// Choose a workspace
  internal static var screenWitlySlackWorkspaceTitle: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_slack_workspace_title") }
  /// Witly replies aren't available in this chat.
  internal static var screenWitlySuggestionsUnavailable: String { return UntranslatedL10n.tr("Untranslated", "screen_witly_suggestions_unavailable") }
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

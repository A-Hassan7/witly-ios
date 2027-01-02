// swiftlint:disable all
// Generated using SwiftGen — https://github.com/SwiftGen/SwiftGen

import Foundation

// swiftlint:disable superfluous_disable_command file_length implicit_return

// MARK: - Strings

// swiftlint:disable explicit_type_interface function_parameter_count identifier_name line_length
// swiftlint:disable nesting type_body_length type_name vertical_whitespace_opening_braces
internal nonisolated enum UntranslatedL10n {
    /// Groups
    internal static var screenRoomlistFilterGroups: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_filter_groups") }
    /// Apps
    internal static var screenRoomlistFilterPlatforms: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_filter_platforms") }
    /// Finding your chats…
    internal static var screenRoomlistPlatformsIndexing: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_platforms_indexing") }
    /// Some chats couldn’t be checked yet, so they may be missing.
    internal static var screenRoomlistPlatformsPartial: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_platforms_partial") }
    /// Search chats
    internal static var screenRoomlistSearchPrompt: String { return UntranslatedL10n.tr("Untranslated", "screen_roomlist_search_prompt") }
    /// Untranslated
    internal static var untranslated: String { return UntranslatedL10n.tr("Untranslated", "untranslated") }
    /// Plural format key: "%#@VARIABLE@"
    internal static func untranslatedPlural(_ p1: Int) -> String {
      return UntranslatedL10n.tr("Untranslated", "untranslated_plural", p1)
    }
    /// Witly
    internal static var screenWitlyAskAnswerFrom: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_answer_from") }
    /// Not now
    internal static var screenWitlyAskAreaNotNow: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_area_not_now") }
    /// Want results near you?
    internal static var screenWitlyAskAreaQuestion: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_area_question") }
    /// Location is off for Witly in iPhone Settings.
    internal static var screenWitlyAskAreaRefused: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_area_refused") }
    /// Ask Witly sends roughly where you are, to about a kilometre, with your questions so it can search the web near you. Witly doesn’t save it.
    internal static var screenWitlyAskAreaSettingDescription: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_area_setting_description") }
    /// Ask Witly
    internal static var screenWitlyAskAreaSettingSection: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_area_setting_section") }
    /// Use my general area
    internal static var screenWitlyAskAreaSettingTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_area_setting_title") }
    /// Use my general area
    internal static var screenWitlyAskAreaUse: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_area_use") }
    /// Back to answer
    internal static var screenWitlyAskBackToAnswer: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_back_to_answer") }
    /// Back to %1$@
    internal static func screenWitlyAskBackToChat(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_back_to_chat", String(describing: p1))
    }
    /// Try again in a few seconds. This didn’t use any credits.
    internal static var screenWitlyAskBusyMessage: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_busy_message") }
    /// Witly is busy right now
    internal static var screenWitlyAskBusyTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_busy_title") }
    /// Copied
    internal static var screenWitlyAskCopied: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_copied") }
    /// Draft replaced
    internal static var screenWitlyAskDraftReplaced: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_draft_replaced") }
    /// Edit idea
    internal static var screenWitlyAskEditIdea: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_edit_idea") }
    /// This conversation ends here, because you turned Witly off in a chat.
    internal static var screenWitlyAskEnded: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_ended") }
    /// What could I get %1$@ for their birthday?
    internal static func screenWitlyAskExampleBirthday(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_example_birthday", String(describing: p1))
    }
    /// Catch me up on this chat
    internal static var screenWitlyAskExampleCatchUp: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_example_catch_up") }
    /// Help me say no politely
    internal static var screenWitlyAskExampleDecline: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_example_decline") }
    /// Suggest something for us all to do
    internal static var screenWitlyAskExampleGroupPlan: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_example_group_plan") }
    /// Sam wants to go hiking, what should I pack?
    internal static var screenWitlyAskExampleHiking: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_example_hiking") }
    /// What plans do I have this weekend?
    internal static var screenWitlyAskExampleWeekend: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_example_weekend") }
    /// Something went wrong while looking. Trying again uses more AI credits.
    internal static var screenWitlyAskFailedMessage: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_failed_message") }
    /// Witly couldn’t answer this
    internal static var screenWitlyAskFailedTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_failed_title") }
    /// Not available
    internal static var screenWitlyAskFieldUnavailable: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_field_unavailable") }
    /// From Witly’s help
    internal static var screenWitlyAskFromHelp: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_from_help") }
    /// What’s up?
    internal static var screenWitlyAskHello: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_hello") }
    /// You can still ask how Witly works.
    internal static var screenWitlyAskHelpHint: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_help_hint") }
    /// That’s today’s %1$@ free help questions
    internal static func screenWitlyAskHelpLimitTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_help_limit_title", String(describing: p1))
    }
    /// You’ll get %1$@ more at %2$@.
    internal static func screenWitlyAskHelpLimitToday(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_help_limit_today", String(describing: p1), String(describing: p2))
    }
    /// You’ll get %1$@ more tomorrow.
    internal static func screenWitlyAskHelpLimitTomorrow(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_help_limit_tomorrow", String(describing: p1))
    }
    /// You’ll get %1$@ more tomorrow at %2$@.
    internal static func screenWitlyAskHelpLimitTomorrowAt(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_help_limit_tomorrow_at", String(describing: p1), String(describing: p2))
    }
    /// Delete all
    internal static var screenWitlyAskHistoryDeleteAll: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_history_delete_all") }
    /// Delete all past questions and answers?
    internal static var screenWitlyAskHistoryDeleteAllTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_history_delete_all_title") }
    /// What you ask Witly is kept here until you delete it.
    internal static var screenWitlyAskHistoryEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_history_empty_message") }
    /// No past questions yet
    internal static var screenWitlyAskHistoryEmptyTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_history_empty_title") }
    /// Check your connection, then try again.
    internal static var screenWitlyAskHistoryFailedMessage: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_history_failed_message") }
    /// That didn’t work
    internal static var screenWitlyAskHistoryFailedTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_history_failed_title") }
    /// History
    internal static var screenWitlyAskHistoryTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_history_title") }
    /// Picture or video
    internal static var screenWitlyAskHistoryUntitled: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_history_untitled") }
    /// Witly can read messages sent since you set it up.
    internal static var screenWitlyAskIntroductionFootnote: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_introduction_footnote") }
    /// Answers from your chats link to the messages. Only you can see them.
    internal static var screenWitlyAskIntroductionMessage: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_introduction_message") }
    /// Ask anything, your chats included
    internal static var screenWitlyAskIntroductionTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_introduction_title") }
    /// Ask anything, this chat included
    internal static var screenWitlyAskIntroductionTitleChat: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_introduction_title_chat") }
    /// Make and photos
    internal static var screenWitlyAskMakeAndPhotos: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_make_and_photos") }
    /// Message Witly
    internal static var screenWitlyAskMessageWitly: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_message_witly") }
    /// New question
    internal static var screenWitlyAskNewQuestion: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_new_question") }
    /// Reply ideas and Ask Witly share the same balance.
    internal static var screenWitlyAskNoCreditsMessage: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_no_credits_message") }
    /// More on %1$@. Reply ideas and Ask Witly share the same balance.
    internal static func screenWitlyAskNoCreditsMessageDate(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_no_credits_message_date", String(describing: p1))
    }
    /// Out of AI credits
    internal static var screenWitlyAskNoCreditsTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_no_credits_title") }
    /// Not all of this is from your chats. Check anything important.
    internal static var screenWitlyAskNotAllFromChats: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_not_all_from_chats") }
    /// Not from your chats. Check anything important.
    internal static var screenWitlyAskNotFromChats: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_not_from_chats") }
    /// No signal
    internal static var screenWitlyAskOffline: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_offline") }
    /// Delete question
    internal static var screenWitlyAskPastDelete: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_past_delete") }
    /// Delete all questions and answers
    internal static var screenWitlyAskPastDeleteAll: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_past_delete_all") }
    /// Delete all questions and answers?
    internal static var screenWitlyAskPastDeleteAllTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_past_delete_all_title") }
    /// This also removes the answers.
    internal static var screenWitlyAskPastDeleteMessage: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_past_delete_message") }
    /// Delete this question?
    internal static var screenWitlyAskPastDeleteTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_past_delete_title") }
    /// What you ask is kept here until you delete it.
    internal static var screenWitlyAskPastEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_past_empty_message") }
    /// No past questions
    internal static var screenWitlyAskPastEmptyTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_past_empty_title") }
    /// Only this chat
    internal static var screenWitlyAskPastThisChat: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_past_this_chat") }
    /// Past questions
    internal static var screenWitlyAskPastTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_past_title") }
    /// Ask anything
    internal static var screenWitlyAskPlaceholder: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_placeholder") }
    /// Ask anything
    internal static var screenWitlyAskPlaceholderChat: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_placeholder_chat") }
    /// Ask a follow-up
    internal static var screenWitlyAskPlaceholderFollowUp: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_placeholder_follow_up") }
    /// Recent questions
    internal static var screenWitlyAskRecentQuestions: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_recent_questions") }
    /// Hide references
    internal static var screenWitlyAskReferencesHide: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_references_hide") }
    /// Plural format key: "%#@COUNT@"
    internal static func screenWitlyAskReferencesMessages(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_references_messages", p1)
    }
    /// Show references
    internal static var screenWitlyAskReferencesShow: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_references_show") }
    /// Plural format key: "%#@COUNT@"
    internal static func screenWitlyAskReferencesWebsites(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_references_websites", p1)
    }
    /// Searched for: %1$@
    internal static func screenWitlyAskSearchedFor(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_searched_for", String(describing: p1))
    }
    /// Ask
    internal static var screenWitlyAskSend: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_send") }
    /// Send question
    internal static var screenWitlyAskSendQuestion: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_send_question") }
    /// This can take a couple of minutes. You can close this and come back.
    internal static var screenWitlyAskSlow: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_slow") }
    /// Source %1$d
    internal static func screenWitlyAskSourceA11y(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_source_a11y", p1)
    }
    /// %1$@ in %2$@
    internal static func screenWitlyAskSourceName(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_source_name", String(describing: p1), String(describing: p2))
    }
    /// Open the chat to see this message
    internal static var screenWitlyAskSourceUnavailable: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_source_unavailable") }
    /// Sources
    internal static var screenWitlyAskSources: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_sources") }
    /// Messages
    internal static var screenWitlyAskSourcesMessages: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_sources_messages") }
    /// Websites
    internal static var screenWitlyAskSourcesWebsites: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_sources_websites") }
    /// Read messages
    internal static var screenWitlyAskStepRead: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_step_read") }
    /// Reading messages
    internal static var screenWitlyAskStepReading: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_step_reading") }
    /// Searched your chats
    internal static var screenWitlyAskStepSearched: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_step_searched") }
    /// Searched the web
    internal static var screenWitlyAskStepSearchedWeb: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_step_searched_web") }
    /// Searching your chats
    internal static var screenWitlyAskStepSearching: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_step_searching") }
    /// Searching the web…
    internal static var screenWitlyAskStepSearchingWeb: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_step_searching_web") }
    /// Thinking
    internal static var screenWitlyAskStepThinking: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_step_thinking") }
    /// Thinking…
    internal static var screenWitlyAskThinking: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_thinking") }
    /// Ask Witly
    internal static var screenWitlyAskTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_title") }
    /// It may still be setting up. Try again in a moment. Suggestions still work in every chat.
    internal static var screenWitlyAskUnavailableMessage: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_unavailable_message") }
    /// Ask Witly isn’t ready yet
    internal static var screenWitlyAskUnavailableTitle: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_unavailable_title") }
    /// Why this answer?
    internal static var screenWitlyAskWhyThisAnswer: String { return UntranslatedL10n.tr("UntranslatedAsk", "screen_witly_ask_why_this_answer") }
    /// Tell me about
    internal static var screenWitlyChatAlertsHeading: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_alerts_heading") }
    /// Doesn’t work in this chat. You won’t get alerts.
    internal static var screenWitlyChatAlertsMentionsUseless: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_alerts_mentions_useless") }
    /// Changes only affect alerts in Witly.
    internal static var screenWitlyChatAlertsMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_alerts_message") }
    /// Mute in Witly
    internal static var screenWitlyChatAlertsMute: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_alerts_mute") }
    /// Muted in Witly
    internal static var screenWitlyChatAlertsMutedNotice: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_alerts_muted_notice") }
    /// All notification settings
    internal static var screenWitlyChatAlertsSettings: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_alerts_settings") }
    /// Use the usual rule
    internal static var screenWitlyChatAlertsUsual: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_alerts_usual") }
    /// Use the usual rule · %1$@
    internal static func screenWitlyChatAlertsUsualMode(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_alerts_usual_mode", String(describing: p1))
    }
    /// Ask about this chat
    internal static var screenWitlyChatAskAbout: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_ask_about") }
    /// Back online
    internal static var screenWitlyChatBackOnline: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_back_online") }
    /// This call can’t be opened in Witly.
    internal static var screenWitlyChatCallNotSupported: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_call_not_supported") }
    /// This chat is a continuation of another chat
    internal static var screenWitlyChatContinuationMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_continuation_message") }
    /// Crop
    internal static var screenWitlyChatCrop: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_crop") }
    /// They can’t ask to join again.
    internal static var screenWitlyChatDeclineBanMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_decline_ban_message") }
    /// Decline and ban %1$@?
    internal static func screenWitlyChatDeclineBanTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_decline_ban_title", String(describing: p1))
    }
    /// Decline and ban this person?
    internal static var screenWitlyChatDeclineBanTitleNoName: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_decline_ban_title_no_name") }
    /// They can ask to join again.
    internal static var screenWitlyChatDeclineMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_decline_message") }
    /// Decline %1$@?
    internal static func screenWitlyChatDeclineTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_decline_title", String(describing: p1))
    }
    /// Decline this request?
    internal static var screenWitlyChatDeclineTitleNoName: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_decline_title_no_name") }
    /// Flirting
    internal static var screenWitlyChatFlirting: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_flirting") }
    /// Choose a chat
    internal static var screenWitlyChatFlirtingChoose: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_flirting_choose") }
    /// Connect WhatsApp, Instagram or Slack to get started.
    internal static var screenWitlyChatFlirtingConnectMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_flirting_connect_message") }
    /// Bring your chats here
    internal static var screenWitlyChatFlirtingConnectTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_flirting_connect_title") }
    /// Flirting is off by default. You can turn it on for one chat at a time.
    internal static var screenWitlyChatFlirtingFooter: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_flirting_footer") }
    /// They’ll appear here as they arrive.
    internal static var screenWitlyChatFlirtingNoChatsMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_flirting_no_chats_message") }
    /// On
    internal static var screenWitlyChatFlirtingOn: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_flirting_on") }
    /// Public chat
    internal static var screenWitlyChatInfoBadgePublic: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_badge_public") }
    /// Group
    internal static var screenWitlyChatInfoGroup: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_group") }
    /// Group details
    internal static var screenWitlyChatInfoGroupDetails: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_group_details") }
    /// Leave chat
    internal static var screenWitlyChatInfoLeaveAction: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_leave_action") }
    /// Are you sure that you want to leave this chat? You're the only person here. If you leave, no one will be able to join in the future, including you.
    internal static var screenWitlyChatInfoLeaveEmptySubtitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_leave_empty_subtitle") }
    /// You're the only owner of this chat. You need to transfer ownership to someone else before you leave the chat.
    internal static var screenWitlyChatInfoLeaveOwnerSubtitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_leave_owner_subtitle") }
    /// Are you sure that you want to leave this chat? This chat is not public and you won't be able to rejoin without an invite.
    internal static var screenWitlyChatInfoLeavePrivateSubtitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_leave_private_subtitle") }
    /// Are you sure that you want to leave the chat?
    internal static var screenWitlyChatInfoLeaveSubtitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_leave_subtitle") }
    /// Leaving chat
    internal static var screenWitlyChatInfoLeavingIndicator: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_leaving_indicator") }
    /// See everything
    internal static var screenWitlyChatInfoMediaAll: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_media_all") }
    /// They will be able to join this chat again if invited.
    internal static var screenWitlyChatInfoMemberRemoveDescription: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_member_remove_description") }
    /// Failed muting this chat, please try again.
    internal static var screenWitlyChatInfoMuteError: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_mute_error") }
    /// Mute and favourite only change Witly.
    internal static var screenWitlyChatInfoOnlyWitly: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_only_witly") }
    /// Plural format key: "%#@COUNT@"
    internal static func screenWitlyChatInfoPeople(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_people", p1)
    }
    /// Pinned messages
    internal static var screenWitlyChatInfoPins: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_pins") }
    /// %1$d · Only you
    internal static func screenWitlyChatInfoPinsCount(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_pins_count", p1)
    }
    /// Remove from Chats
    internal static var screenWitlyChatInfoRemoveAction: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_remove_action") }
    /// It stays on %1$@. It comes back here when something new happens in it.
    internal static func screenWitlyChatInfoRemoveChatMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_remove_chat_message", String(describing: p1))
    }
    /// Remove this chat?
    internal static var screenWitlyChatInfoRemoveChatTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_remove_chat_title") }
    /// You’ll still be in the group on %1$@. It comes back here when something new happens in it.
    internal static func screenWitlyChatInfoRemoveMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_remove_message", String(describing: p1))
    }
    /// Remove this group from Chats?
    internal static var screenWitlyChatInfoRemoveTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_remove_title") }
    /// Removing chat
    internal static var screenWitlyChatInfoRemovingChatIndicator: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_removing_chat_indicator") }
    /// Removing group
    internal static var screenWitlyChatInfoRemovingIndicator: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_removing_indicator") }
    /// Report chat
    internal static var screenWitlyChatInfoReportAction: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_report_action") }
    /// Goes to your private server. It might not get read.
    internal static var screenWitlyChatInfoReportNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_report_note") }
    /// Roles and permissions
    internal static var screenWitlyChatInfoRoles: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_roles") }
    /// Security and privacy
    internal static var screenWitlyChatInfoSecurity: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_security") }
    /// Chat info
    internal static var screenWitlyChatInfoTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_title") }
    /// What is this chat about?
    internal static var screenWitlyChatInfoTopicPlaceholder: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_topic_placeholder") }
    /// Unfavourite
    internal static var screenWitlyChatInfoUnfavourite: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_unfavourite") }
    /// Failed unmuting this chat, please try again.
    internal static var screenWitlyChatInfoUnmuteError: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_unmute_error") }
    /// Unable to update chat
    internal static var screenWitlyChatInfoUpdateErrorTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_info_update_error_title") }
    /// This user ID can't be found, so the invite might not be received.
    internal static var screenWitlyChatInviteUnknownProfile: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_invite_unknown_profile") }
    /// Files
    internal static var screenWitlyChatMediaFiles: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_media_files") }
    /// No files yet
    internal static var screenWitlyChatMediaFilesEmpty: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_media_files_empty") }
    /// Hold a photo for details.
    internal static var screenWitlyChatMediaFoot: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_media_foot") }
    /// Photos and videos
    internal static var screenWitlyChatMediaPhotos: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_media_photos") }
    /// No photos or videos yet
    internal static var screenWitlyChatMediaPhotosEmpty: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_media_photos_empty") }
    /// Photos and files
    internal static var screenWitlyChatMenuMedia: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_menu_media") }
    /// Chat options
    internal static var screenWitlyChatMenuTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_menu_title") }
    /// You do not have permission to post to this chat
    internal static var screenWitlyChatNoPermissionToPost: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_no_permission_to_post") }
    /// Not sent
    internal static var screenWitlyChatNotSent: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_not_sent") }
    /// Open %1$@
    internal static func screenWitlyChatOpenApp(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_open_app", String(describing: p1))
    }
    /// Opens %1$@, not this chat.
    internal static func screenWitlyChatOpenAppNote(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_open_app_note", String(describing: p1))
    }
    /// New ideas use AI credits. Switching moods is free.
    internal static var screenWitlyChatPageCredits: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_page_credits") }
    /// Show reply ideas
    internal static var screenWitlyChatPageIdeas: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_page_ideas") }
    /// Locked
    internal static var screenWitlyChatPageLocked: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_page_locked") }
    /// Applies to new ideas.
    internal static var screenWitlyChatPageNewIdeas: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_page_new_ideas") }
    /// %1$@ is no longer in the channel
    internal static func screenWitlyChatPersonGoneChannel(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_person_gone_channel", String(describing: p1))
    }
    /// %1$@ is no longer in the group
    internal static func screenWitlyChatPersonGoneGroup(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_person_gone_group", String(describing: p1))
    }
    /// %1$@ is now in the channel
    internal static func screenWitlyChatPersonHereChannel(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_person_here_channel", String(describing: p1))
    }
    /// %1$@ is now in the group
    internal static func screenWitlyChatPersonHereGroup(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_person_here_group", String(describing: p1))
    }
    /// Allow photo access in iPhone Settings, then try again.
    internal static var screenWitlyChatPhotosOffMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_photos_off_message") }
    /// Photos are off
    internal static var screenWitlyChatPhotosOffTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_photos_off_title") }
    /// Photos
    internal static var screenWitlyChatPhotosTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_photos_title") }
    /// No pins yet
    internal static var screenWitlyChatPinsEmpty: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_pins_empty") }
    /// Hold a message and choose Pin. Only you can see it.
    internal static var screenWitlyChatPinsEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_pins_empty_message") }
    /// Only you can see these
    internal static var screenWitlyChatPinsMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_pins_message") }
    /// Add attachment
    internal static var screenWitlyChatPlusAction: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_plus_action") }
    /// Camera
    internal static var screenWitlyChatPlusCamera: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_plus_camera") }
    /// File
    internal static var screenWitlyChatPlusFile: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_plus_file") }
    /// Text formatting
    internal static var screenWitlyChatPlusFormatting: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_plus_formatting") }
    /// Location
    internal static var screenWitlyChatPlusLocation: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_plus_location") }
    /// Poll
    internal static var screenWitlyChatPlusPoll: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_plus_poll") }
    /// Send to %1$@
    internal static func screenWitlyChatPlusTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_plus_title", String(describing: p1))
    }
    /// This chat has been replaced
    internal static var screenWitlyChatReplacedA11y: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_replaced_a11y") }
    /// Jump to new chat
    internal static var screenWitlyChatReplacedAction: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_replaced_action") }
    /// This chat has been replaced
    internal static var screenWitlyChatReplacedListDescription: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_replaced_list_description") }
    /// This chat has been replaced and is no longer active
    internal static var screenWitlyChatReplacedMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_replaced_message") }
    /// The report goes to your own private server. It won’t reach Witly support or %1$@. It might not get read.
    internal static func screenWitlyChatReportFoot(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_report_foot", String(describing: p1))
    }
    /// The report goes to your own private server. It won’t reach Witly support. It might not get read.
    internal static var screenWitlyChatReportFootNoApp: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_report_foot_no_app") }
    /// Your report was submitted successfully, but we couldn't leave the chat. Please try again.
    internal static var screenWitlyChatReportLeaveFailedMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_report_leave_failed_message") }
    /// Unable to leave chat
    internal static var screenWitlyChatReportLeaveFailedTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_report_leave_failed_title") }
    /// Report
    internal static var screenWitlyChatReportMessageTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_report_message_title") }
    /// Reported, but the chat couldn’t be removed.
    internal static var screenWitlyChatReportRemoveFailedTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_report_remove_failed_title") }
    /// It comes back when something new happens in it.
    internal static var screenWitlyChatReportRemoveNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_report_remove_note") }
    /// Send report
    internal static var screenWitlyChatReportSend: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_report_send") }
    /// Report
    internal static var screenWitlyChatReportTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_report_title") }
    /// Chat reported
    internal static var screenWitlyChatReported: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_reported") }
    /// Chat reported and left
    internal static var screenWitlyChatReportedAndLeft: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_reported_and_left") }
    /// Reported and removed from Chats
    internal static var screenWitlyChatReportedAndRemoved: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_reported_and_removed") }
    /// Witly’s AI reads this chat to write your ideas and answers. Turn Witly off here and it stops.
    internal static var screenWitlyChatSecurityAi: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_security_ai") }
    /// Share private link
    internal static var screenWitlyChatSecurityLink: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_security_link") }
    /// Only opens for you.
    internal static var screenWitlyChatSecurityLinkNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_security_link_note") }
    /// You and the people in it. Witly connects to %1$@ for you, so messages pass through Witly’s servers on the way here.
    internal static func screenWitlyChatSecurityServers(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_security_servers", String(describing: p1))
    }
    /// You and the people in it. Messages pass through Witly’s servers on the way here.
    internal static var screenWitlyChatSecurityServersNoApp: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_security_servers_no_app") }
    /// Who can read this chat?
    internal static var screenWitlyChatSecurityTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_security_title") }
    /// Unsupported call. Ask the caller to try again using the latest version of the app.
    internal static var screenWitlyChatUnsupportedCall: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_unsupported_call") }
    /// Discard recording
    internal static var screenWitlyChatVoiceDiscard: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_voice_discard") }
    /// Pause playback
    internal static var screenWitlyChatVoicePause: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_voice_pause") }
    /// Listen before sending
    internal static var screenWitlyChatVoicePlay: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_voice_play") }
    /// Send voice message
    internal static var screenWitlyChatVoiceSend: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_voice_send") }
    /// Stop and review recording
    internal static var screenWitlyChatVoiceStop: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_voice_stop") }
    /// This message will be sent once you send or remove the earlier one that wasn't sent.
    internal static var screenWitlyChatWaitingMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_waiting_message") }
    /// You’re no longer in the channel
    internal static var screenWitlyChatYouGoneChannel: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_you_gone_channel") }
    /// You’re no longer in the group
    internal static var screenWitlyChatYouGoneGroup: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_you_gone_group") }
    /// You’re now in the channel
    internal static var screenWitlyChatYouHereChannel: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_you_here_channel") }
    /// You’re now in the group
    internal static var screenWitlyChatYouHereGroup: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_chat_you_here_group") }
    /// Add description
    internal static var screenWitlyDetailsAddDescription: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_details_add_description") }
    /// Add topic
    internal static var screenWitlyDetailsAddTopic: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_details_add_topic") }
    /// Change picture
    internal static var screenWitlyDetailsChangePicture: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_details_change_picture") }
    /// Changes may also appear in %1$@.
    internal static func screenWitlyDetailsFoot(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_details_foot", String(describing: p1))
    }
    /// All
    internal static var screenWitlyDubAll: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_all") }
    /// New ideas in all moods
    internal static var screenWitlyDubAllMoods: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_all_moods") }
    /// Back to Make and Suggestions
    internal static var screenWitlyDubBack: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_back") }
    /// Back to moods
    internal static var screenWitlyDubBackToMoods: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_back_to_moods") }
    /// Hint
    internal static var screenWitlyDubHint: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_hint") }
    /// Give Witly a hint
    internal static var screenWitlyDubHintField: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_hint_field") }
    /// Get ideas with this hint
    internal static var screenWitlyDubHintSend: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_hint_send") }
    /// More
    internal static var screenWitlyDubMore: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_more") }
    /// More suggestions
    internal static var screenWitlyDubMoreSuggestions: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_more_suggestions") }
    /// Next reply
    internal static var screenWitlyDubNext: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_next") }
    /// GIFs and memes
    internal static var screenWitlyDubPopular: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_popular") }
    /// Previous reply
    internal static var screenWitlyDubPrevious: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_previous") }
    /// Put %1$@ away
    internal static func screenWitlyDubPutAway(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_put_away", String(describing: p1))
    }
    /// %1$@, show reply ideas
    internal static func screenWitlyDubShow(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_show", String(describing: p1))
    }
    /// Swipe
    internal static var screenWitlyDubSwipe: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_swipe") }
    /// Swipe left or right for another reply
    internal static var screenWitlyDubSwipeHint: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_swipe_hint") }
    /// Use reply, %1$@
    internal static func screenWitlyDubUse(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_dub_use", String(describing: p1))
    }
    /// AI credits are running low
    internal static var screenWitlyIdeasCreditsLow: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_credits_low") }
    /// Couldn’t get suggestions.
    internal static var screenWitlyIdeasFailed: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_failed") }
    /// Get an idea
    internal static var screenWitlyIdeasGet: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_get") }
    /// Only Witly sees your hint. Asking for a new idea uses AI credits.
    internal static var screenWitlyIdeasHintNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_hint_note") }
    /// Picture idea
    internal static var screenWitlyIdeasImageLabel: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_image_label") }
    /// Reply ideas
    internal static var screenWitlyIdeasMascot: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_mascot") }
    /// Meme
    internal static var screenWitlyIdeasMeme: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_meme") }
    /// Meme idea
    internal static var screenWitlyIdeasMemeLabel: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_meme_label") }
    /// This mood isn’t available any more.
    internal static var screenWitlyIdeasMoodGone: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_mood_gone") }
    /// %1$@, one more in this mood
    internal static func screenWitlyIdeasMoodMore(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_mood_more", String(describing: p1))
    }
    /// Mood
    internal static var screenWitlyIdeasMoods: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_moods") }
    /// Got nothing. This one’s all you.
    internal static var screenWitlyIdeasNothing: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_nothing") }
    /// Witly has 1 idea
    internal static var screenWitlyIdeasOne: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_one") }
    /// Popular GIF idea
    internal static var screenWitlyIdeasPopularGifLabel: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_popular_gif_label") }
    /// Popular meme idea
    internal static var screenWitlyIdeasPopularMemeLabel: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_popular_meme_label") }
    /// Put away
    internal static var screenWitlyIdeasPutAway: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_put_away") }
    /// idea ready
    internal static var screenWitlyIdeasReady: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_ready") }
    /// Refresh this idea
    internal static var screenWitlyIdeasRefresh: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_refresh") }
    /// Draft replaced
    internal static var screenWitlyIdeasReplaced: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_replaced") }
    /// Witly has 2 ideas
    internal static var screenWitlyIdeasTwo: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_two") }
    /// Uses AI credits
    internal static var screenWitlyIdeasUsesCredits: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_uses_credits") }
    /// Video idea
    internal static var screenWitlyIdeasVideoLabel: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_ideas_video_label") }
    /// Requests to join this Witly group appear here.
    internal static var screenWitlyJoinRequestsEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_join_requests_empty_message") }
    /// No requests
    internal static var screenWitlyJoinRequestsEmptyTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_join_requests_empty_title") }
    /// Delete for everyone
    internal static var screenWitlyMessageDelete: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_delete") }
    /// This cannot be undone.
    internal static var screenWitlyMessageDeleteMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_delete_message") }
    /// Workspace rules apply.
    internal static var screenWitlyMessageDeleteMessageSlack: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_delete_message_slack") }
    /// Delete for everyone?
    internal static var screenWitlyMessageDeleteTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_delete_title") }
    /// %1$d edits left
    internal static func screenWitlyMessageEditCountMany(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_edit_count_many", p1)
    }
    /// 1 edit left
    internal static var screenWitlyMessageEditCountOne: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_edit_count_one") }
    /// Edit · %1$d min left
    internal static func screenWitlyMessageEditMinutes(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_edit_minutes", p1)
    }
    /// Edits are available for %1$d minutes.
    internal static func screenWitlyMessageEditRule(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_edit_rule", p1)
    }
    /// Five edits at most.
    internal static var screenWitlyMessageEditRuleFive: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_edit_rule_five") }
    /// Editing and deleting depend on your Slack workspace.
    internal static var screenWitlyMessageEditRuleSlack: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_edit_rule_slack") }
    /// Choose chats
    internal static var screenWitlyMessageForwardChoose: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_forward_choose") }
    /// Send · %1$d
    internal static func screenWitlyMessageForwardSend(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_forward_send", p1)
    }
    /// Copy private link
    internal static var screenWitlyMessageLink: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_link") }
    /// Only opens for you.
    internal static var screenWitlyMessageLinkNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_link_note") }
    /// %1$d min left
    internal static func screenWitlyMessageMinutes(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_minutes", p1)
    }
    /// Photo
    internal static var screenWitlyMessagePhoto: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_photo") }
    /// Only you can see this in Witly.
    internal static var screenWitlyMessagePinNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_pin_note") }
    /// More reactions
    internal static var screenWitlyMessageReactMore: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_react_more") }
    /// Report message
    internal static var screenWitlyMessageReport: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_report") }
    /// You’ll only see read receipts that %1$@ passes on.
    internal static func screenWitlyMessageSeenFoot(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_seen_foot", String(describing: p1))
    }
    /// Read
    internal static var screenWitlyMessageSeenRead: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_seen_read") }
    /// Suggest
    internal static var screenWitlyMessageSuggest: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_message_suggest") }
    /// Album
    internal static var screenWitlyNoticeAlbum: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_album") }
    /// Attachment
    internal static var screenWitlyNoticeAttachment: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_attachment") }
    /// WhatsApp call
    internal static var screenWitlyNoticeCall: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_call") }
    /// A message didn’t come through
    internal static var screenWitlyNoticeError: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_error") }
    /// Attachment didn’t load
    internal static var screenWitlyNoticeFailedAttachment: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_failed_attachment") }
    /// Audio didn’t load
    internal static var screenWitlyNoticeFailedAudio: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_failed_audio") }
    /// File didn’t load
    internal static var screenWitlyNoticeFailedFile: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_failed_file") }
    /// Photo didn’t load
    internal static var screenWitlyNoticeFailedPhoto: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_failed_photo") }
    /// Sticker didn’t load
    internal static var screenWitlyNoticeFailedSticker: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_failed_sticker") }
    /// Video didn’t load
    internal static var screenWitlyNoticeFailedVideo: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_failed_video") }
    /// Voice message didn’t load
    internal static var screenWitlyNoticeFailedVoice: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_failed_voice") }
    /// A new member can see earlier messages
    internal static var screenWitlyNoticeHistoryShared: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_history_shared") }
    /// Huddle started
    internal static var screenWitlyNoticeHuddle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_huddle") }
    /// Huddle ended
    internal static var screenWitlyNoticeHuddleEnded: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_huddle_ended") }
    /// Join it in Slack.
    internal static var screenWitlyNoticeHuddleNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_huddle_note") }
    /// Instagram call
    internal static var screenWitlyNoticeInstagramCall: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_instagram_call") }
    /// %1$@ kept a message
    internal static func screenWitlyNoticeKept(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_kept", String(describing: p1))
    }
    /// A message was kept
    internal static var screenWitlyNoticeKeptUnnamed: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_kept_unnamed") }
    /// Live location
    internal static var screenWitlyNoticeLiveLocation: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_live_location") }
    /// This message is locked
    internal static var screenWitlyNoticeLocked: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_locked") }
    /// Locked message
    internal static var screenWitlyNoticeLockedShort: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_locked_short") }
    /// New message
    internal static var screenWitlyNoticeNewMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_new_message") }
    /// Your message didn’t reach %1$@
    internal static func screenWitlyNoticeNotReached(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_not_reached", String(describing: p1))
    }
    /// Your message might not have reached %1$@
    internal static func screenWitlyNoticeNotReachedMaybe(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_not_reached_maybe", String(describing: p1))
    }
    /// Message not sent
    internal static var screenWitlyNoticeNotSent: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_not_sent") }
    /// Message might not have sent
    internal static var screenWitlyNoticeNotSentMaybe: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_not_sent_maybe") }
    /// Something new in %1$@
    internal static func screenWitlyNoticeOther(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_other", String(describing: p1))
    }
    /// One-time code
    internal static var screenWitlyNoticePasscode: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_passcode") }
    /// To keep it safe, it only shows in WhatsApp on your phone.
    internal static var screenWitlyNoticePasscodeNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_passcode_note") }
    /// %1$@ pinned a message in %2$@
    internal static func screenWitlyNoticePinned(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_pinned", String(describing: p1), String(describing: p2))
    }
    /// A message was pinned in %1$@
    internal static func screenWitlyNoticePinnedUnnamed(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_pinned_unnamed", String(describing: p1))
    }
    /// It’s no longer on your phone.
    internal static var screenWitlyNoticeReasonGone: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_reason_gone") }
    /// It’s too big to show here. See it in %1$@.
    internal static func screenWitlyNoticeReasonLarge(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_reason_large", String(describing: p1))
    }
    /// It may load once WhatsApp is open on your phone.
    internal static var screenWitlyNoticeReasonPhone: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_reason_phone") }
    /// This one only shows on your phone
    internal static var screenWitlyNoticeRestricted: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_restricted") }
    /// A WhatsApp security code changed
    internal static var screenWitlyNoticeSecurityCode: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_security_code") }
    /// %1$@’s WhatsApp security code changed
    internal static func screenWitlyNoticeSecurityCodeOf(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_security_code_of", String(describing: p1))
    }
    /// See it in %1$@.
    internal static func screenWitlyNoticeSeeIt(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_see_it", String(describing: p1))
    }
    /// %1$@ mentioned this chat in a status
    internal static func screenWitlyNoticeStatusMention(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_status_mention", String(describing: p1))
    }
    /// This chat was mentioned in a status
    internal static var screenWitlyNoticeStatusMentionUnnamed: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_status_mention_unnamed") }
    /// Disappearing messages changed
    internal static var screenWitlyNoticeTimerChanged: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_timer_changed") }
    /// Disappearing messages are off
    internal static var screenWitlyNoticeTimerOff: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_timer_off") }
    /// %1$@ turned off disappearing messages
    internal static func screenWitlyNoticeTimerOffBy(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_timer_off_by", String(describing: p1))
    }
    /// Disappearing messages are on
    internal static var screenWitlyNoticeTimerOn: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_timer_on") }
    /// Disappearing messages set to %1$@
    internal static func screenWitlyNoticeTimerSet(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_timer_set", String(describing: p1))
    }
    /// %1$@ set disappearing messages to %2$@
    internal static func screenWitlyNoticeTimerSetBy(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_timer_set_by", String(describing: p1), String(describing: p2))
    }
    /// %1$@ stopped keeping a message
    internal static func screenWitlyNoticeUnkept(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_unkept", String(describing: p1))
    }
    /// A message is no longer kept
    internal static var screenWitlyNoticeUnkeptUnnamed: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_unkept_unnamed") }
    /// %1$@ unpinned a message in %2$@
    internal static func screenWitlyNoticeUnpinned(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_unpinned", String(describing: p1), String(describing: p2))
    }
    /// A message was unpinned in %1$@
    internal static func screenWitlyNoticeUnpinnedUnnamed(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_unpinned_unnamed", String(describing: p1))
    }
    /// Can’t show this message here
    internal static var screenWitlyNoticeUnsupported: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_unsupported") }
    /// View once message
    internal static var screenWitlyNoticeViewOnce: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_view_once") }
    /// Open it in %1$@ on your phone.
    internal static func screenWitlyNoticeViewOnceNote(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_view_once_note", String(describing: p1))
    }
    /// Waiting for this message
    internal static var screenWitlyNoticeWaiting: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_waiting") }
    /// This can take a while.
    internal static var screenWitlyNoticeWaitingNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_waiting_note") }
    /// Waiting for a message
    internal static var screenWitlyNoticeWaitingShort: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_notice_waiting_short") }
    /// Group admin
    internal static var screenWitlyPeopleGroupAdmin: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_people_group_admin") }
    /// Nobody found.
    internal static var screenWitlyPeopleNobodyFound: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_people_nobody_found") }
    /// Search people
    internal static var screenWitlyPeopleSearch: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_people_search") }
    /// Ban in Witly
    internal static var screenWitlyPersonBan: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_person_ban") }
    /// Doesn’t change %1$@.
    internal static func screenWitlyPersonBanNote(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_person_ban_note", String(describing: p1))
    }
    /// You have no private chat with %1$@.
    internal static func screenWitlyPersonNoPrivateChat(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_person_no_private_chat", String(describing: p1))
    }
    /// Witly in your chat with %1$@
    internal static func screenWitlyPersonPrivateChat(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_person_private_chat", String(describing: p1))
    }
    /// Remove from group
    internal static var screenWitlyPersonRemove: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_person_remove") }
    /// Witly in this group
    internal static var screenWitlyPersonWitlyInGroup: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_person_witly_in_group") }
    /// Edit group details
    internal static var screenWitlyRolesEditDetails: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_roles_edit_details") }
    /// These permissions apply in Witly only. Manage %1$@ permissions in %1$@.
    internal static func screenWitlyRolesOnlyWitly(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_roles_only_witly", String(describing: p1))
    }
    /// These permissions apply in Witly only.
    internal static var screenWitlyRolesOnlyWitlyNoApp: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_roles_only_witly_no_app") }
    /// Give Witly a hint
    internal static var screenWitlyShortcutsHint: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_shortcuts_hint") }
    /// Get ideas with this hint
    internal static var screenWitlyShortcutsSendHint: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_shortcuts_send_hint") }
    /// Show shortcuts
    internal static var screenWitlyShortcutsShow: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_shortcuts_show") }
    /// Suggest replies
    internal static var screenWitlySuggestionsAction: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_action") }
    /// Back to suggestions for this chat
    internal static var screenWitlySuggestionsClearRequest: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_clear_request") }
    /// Get replies that fit this chat, or say below what you want to get across.
    internal static var screenWitlySuggestionsEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_empty_message") }
    /// No suggestions yet
    internal static var screenWitlySuggestionsEmptyTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_empty_title") }
    /// Couldn't get suggestions.
    internal static var screenWitlySuggestionsFailed: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_failed") }
    /// Check your connection, then try again.
    internal static var screenWitlySuggestionsFailedMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_failed_message") }
    /// Couldn't get suggestions
    internal static var screenWitlySuggestionsFailedTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_failed_title") }
    /// Puts it in the message field, where you can change it before you send it
    internal static var screenWitlySuggestionsInsertHint: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_insert_hint") }
    /// You're out of AI credits until %1$@.
    internal static func screenWitlySuggestionsOutOfCredits(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_out_of_credits", String(describing: p1))
    }
    /// What do you want to say?
    internal static var screenWitlySuggestionsPlaceholder: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_placeholder") }
    /// Make new ones
    internal static var screenWitlySuggestionsRegenerate: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_regenerate") }
    /// Your draft was replaced.
    internal static var screenWitlySuggestionsReplaced: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_replaced") }
    /// Suggest a reply
    internal static var screenWitlySuggestionsReplyAction: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_reply_action") }
    /// Get replies to this message, or say below what you want to get across.
    internal static var screenWitlySuggestionsReplyEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_reply_empty_message") }
    /// Replying to
    internal static var screenWitlySuggestionsReplyingTo: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_replying_to") }
    /// Suggestions for
    internal static var screenWitlySuggestionsRequest: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_request") }
    /// Suggestions
    internal static var screenWitlySuggestionsTitle: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_title") }
    /// Undo
    internal static var screenWitlySuggestionsUndo: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_suggestions_undo") }
    /// Check %1$@ first, or it may send twice.
    internal static func screenWitlyUndeliveredCheck(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_check", String(describing: p1))
    }
    /// Connect %1$@ again, then try again.
    internal static func screenWitlyUndeliveredConnect(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_connect", String(describing: p1))
    }
    /// Not deleted in %1$@
    internal static func screenWitlyUndeliveredDeletion(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_deletion", String(describing: p1))
    }
    /// Others may still see it.
    internal static var screenWitlyUndeliveredDeletionNote: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_deletion_note") }
    /// The connection dropped, so we can’t tell if it was sent.
    internal static var screenWitlyUndeliveredDropped: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_dropped") }
    /// Check %1$@ before you send it again.
    internal static func screenWitlyUndeliveredDroppedCheck(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_dropped_check", String(describing: p1))
    }
    /// Edit not sent
    internal static var screenWitlyUndeliveredEdit: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_edit") }
    /// The connection dropped, so we can’t tell if it was changed.
    internal static var screenWitlyUndeliveredEditDropped: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_edit_dropped") }
    /// Edit might not have sent
    internal static var screenWitlyUndeliveredEditMaybe: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_edit_maybe") }
    /// %1$@ may still show the old text.
    internal static func screenWitlyUndeliveredEditMaybeNote(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_edit_maybe_note", String(describing: p1))
    }
    /// %1$@ didn’t allow this edit.
    internal static func screenWitlyUndeliveredEditNotAllowed(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_edit_not_allowed", String(describing: p1))
    }
    /// %1$@ still shows the old text.
    internal static func screenWitlyUndeliveredEditNote(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_edit_note", String(describing: p1))
    }
    /// It’s too big for %1$@.
    internal static func screenWitlyUndeliveredLarge(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_large", String(describing: p1))
    }
    /// Might not have sent
    internal static var screenWitlyUndeliveredMaybe: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_maybe") }
    /// %1$@ didn’t allow it.
    internal static func screenWitlyUndeliveredNotAllowed(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_not_allowed", String(describing: p1))
    }
    /// Reaction not sent
    internal static var screenWitlyUndeliveredReaction: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_reaction") }
    /// Reaction not removed
    internal static var screenWitlyUndeliveredReactionRemoval: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_reaction_removal") }
    /// Reaction might not be removed
    internal static var screenWitlyUndeliveredReactionRemovalMaybe: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_reaction_removal_maybe") }
    /// %1$@ can’t take this kind of message.
    internal static func screenWitlyUndeliveredUnsupported(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_unsupported", String(describing: p1))
    }
    /// Something went wrong.
    internal static var screenWitlyUndeliveredWrong: String { return UntranslatedL10n.tr("UntranslatedChat", "screen_witly_undelivered_wrong") }
    /// Minimise message text field
    internal static var a11yCollapseMessageTextField: String { return UntranslatedL10n.tr("UntranslatedElement", "a11y_collapse_message_text_field") }
    /// Gallery, photo %1$d
    internal static func a11yGalleryImage(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "a11y_gallery_image", p1)
    }
    /// Create group
    internal static var actionCreateRoom: String { return UntranslatedL10n.tr("UntranslatedElement", "action_create_room") }
    /// Minimise
    internal static var actionMinimize: String { return UntranslatedL10n.tr("UntranslatedElement", "action_minimize") }
    /// Report chat
    internal static var actionReportRoom: String { return UntranslatedL10n.tr("UntranslatedElement", "action_report_room") }
    /// Show in chat
    internal static var actionViewInTimeline: String { return UntranslatedL10n.tr("UntranslatedElement", "action_view_in_timeline") }
    /// Use it to open old messages on a new phone. Keep it somewhere safe.
    internal static var bannerSetUpRecoveryContent: String { return UntranslatedL10n.tr("UntranslatedElement", "banner_set_up_recovery_content") }
    /// Get a recovery code
    internal static var bannerSetUpRecoverySubmit: String { return UntranslatedL10n.tr("UntranslatedElement", "banner_set_up_recovery_submit") }
    /// Get a recovery code
    internal static var bannerSetUpRecoveryTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "banner_set_up_recovery_title") }
    /// a photo
    internal static var commonAnImage: String { return UntranslatedL10n.tr("UntranslatedElement", "common_an_image") }
    /// Creating chat…
    internal static var commonCreatingRoom: String { return UntranslatedL10n.tr("UntranslatedElement", "common_creating_room") }
    /// Left chat
    internal static var commonCurrentUserLeftRoom: String { return UntranslatedL10n.tr("UntranslatedElement", "common_current_user_left_room") }
    /// Favourite
    internal static var commonFavourite: String { return UntranslatedL10n.tr("UntranslatedElement", "common_favourite") }
    /// Favourited
    internal static var commonFavourited: String { return UntranslatedL10n.tr("UntranslatedElement", "common_favourited") }
    /// Photo
    internal static var commonImage: String { return UntranslatedL10n.tr("UntranslatedElement", "common_image") }
    /// Leaving chat
    internal static var commonLeavingRoom: String { return UntranslatedL10n.tr("UntranslatedElement", "common_leaving_room") }
    /// Chat without a name
    internal static var commonNoRoomName: String { return UntranslatedL10n.tr("UntranslatedElement", "common_no_room_name") }
    /// Recovery code
    internal static var commonRecoveryKey: String { return UntranslatedL10n.tr("UntranslatedElement", "common_recovery_key") }
    /// Enter it to keep your backup and old messages.
    internal static var confirmRecoveryKeyBannerMessage: String { return UntranslatedL10n.tr("UntranslatedElement", "confirm_recovery_key_banner_message") }
    /// Enter your recovery code
    internal static var confirmRecoveryKeyBannerPrimaryButtonTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "confirm_recovery_key_banner_primary_button_title") }
    /// Forgot your recovery code?
    internal static var confirmRecoveryKeyBannerSecondaryButtonTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "confirm_recovery_key_banner_secondary_button_title") }
    /// Your backup needs your recovery code
    internal static var confirmRecoveryKeyBannerTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "confirm_recovery_key_banner_title") }
    /// %1$@’s encryption was reset. %2$@
    internal static func cryptoIdentityChangePinViolation(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "crypto_identity_change_pin_violation", String(describing: p1), String(describing: p2))
    }
    /// %1$@’s %2$@ encryption was reset. %3$@
    internal static func cryptoIdentityChangePinViolationNew(_ p1: Any, _ p2: Any, _ p3: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "crypto_identity_change_pin_violation_new", String(describing: p1), String(describing: p2), String(describing: p3))
    }
    /// %1$@’s encryption was reset.
    internal static func cryptoIdentityChangeProfilePinViolation(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "crypto_identity_change_profile_pin_violation", String(describing: p1))
    }
    /// %1$@’s %2$@ encryption was reset. %3$@
    internal static func cryptoIdentityChangeVerificationViolationNew(_ p1: Any, _ p2: Any, _ p3: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "crypto_identity_change_verification_violation_new", String(describing: p1), String(describing: p2), String(describing: p3))
    }
    /// The chat no longer exists or the invite is no longer valid.
    internal static var errorInvalidInvite: String { return UntranslatedL10n.tr("UntranslatedElement", "error_invalid_invite") }
    /// You're the only owner of this chat. You need to transfer ownership to someone else before you leave the chat.
    internal static var leaveRoomAlertSelectNewOwnerSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "leave_room_alert_select_new_owner_subtitle") }
    /// Invited you to join the chat
    internal static var notificationRoomInviteBody: String { return UntranslatedL10n.tr("UntranslatedElement", "notification_room_invite_body") }
    /// Hide avatars in chat invite requests
    internal static var screenAdvancedSettingsHideInviteAvatarsToggleTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_advanced_settings_hide_invite_avatars_toggle_title") }
    /// Optimise media quality
    internal static var screenAdvancedSettingsMediaCompressionTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_advanced_settings_media_compression_title") }
    /// Automatically optimise photos for faster uploads and smaller file sizes.
    internal static var screenAdvancedSettingsOptimiseImageUploadQualityDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_advanced_settings_optimise_image_upload_quality_description") }
    /// Optimise photo upload quality
    internal static var screenAdvancedSettingsOptimiseImageUploadQualityTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_advanced_settings_optimise_image_upload_quality_title") }
    /// Show in private chats
    internal static var screenAdvancedSettingsShowMediaTimelinePrivateRooms: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_advanced_settings_show_media_timeline_private_rooms") }
    /// Unblock this person
    internal static var screenBlockedUsersUnblockAlertTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_blocked_users_unblock_alert_title") }
    /// Delete encrypted backup
    internal static var screenChatBackupKeyBackupActionDisable: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_key_backup_action_disable") }
    /// Encrypted backup
    internal static var screenChatBackupKeyBackupTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_key_backup_title") }
    /// Encrypted backup must be turned on to back up your chats.
    internal static var screenChatBackupKeyStorageDisabledError: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_key_storage_disabled_error") }
    /// Allow encrypted backup
    internal static var screenChatBackupKeyStorageToggleTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_key_storage_toggle_title") }
    /// Change recovery code
    internal static var screenChatBackupRecoveryActionChange: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_recovery_action_change") }
    /// Your chats are automatically backed up with end-to-end encryption. To restore this backup and retain your digital identity when you lose access to all your devices, you will need your recovery code.
    internal static var screenChatBackupRecoveryActionChangeDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_recovery_action_change_description") }
    /// Enter recovery code
    internal static var screenChatBackupRecoveryActionConfirm: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_recovery_action_confirm") }
    /// Your encrypted backup is currently out of sync.
    internal static var screenChatBackupRecoveryActionConfirmDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_recovery_action_confirm_description") }
    /// Create recovery code
    internal static var screenChatBackupRecoveryActionSetup: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_recovery_action_setup") }
    /// Your chats are automatically backed up with end-to-end encryption. To restore this backup and retain your digital identity when you lose access to all your devices, you will need your recovery code.
    internal static var screenChatBackupRecoveryActionSetupDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_chat_backup_recovery_action_setup_description") }
    /// Follow the instructions to create a new recovery code
    internal static var screenCreateNewRecoveryKeyListItem4: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_create_new_recovery_key_list_item_4") }
    /// Save your new recovery code in a password manager or encrypted note
    internal static var screenCreateNewRecoveryKeyListItem5: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_create_new_recovery_key_list_item_5") }
    /// New group
    internal static var screenCreateRoomActionCreateRoom: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_create_room_action_create_room") }
    /// New group
    internal static var screenCreateRoomNewRoomTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_create_room_new_room_title") }
    /// The recovery code you entered doesn't match
    internal static var screenCustomRecoveryKeyConfirmErrorMismatch: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_custom_recovery_key_confirm_error_mismatch") }
    /// Enter your recovery code again.
    internal static var screenCustomRecoveryKeyConfirmSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_custom_recovery_key_confirm_subtitle") }
    /// Confirm your recovery code
    internal static var screenCustomRecoveryKeyConfirmTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_custom_recovery_key_confirm_title") }
    /// Choose a recovery code that you can memorize.
    internal static var screenCustomRecoveryKeyInputSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_custom_recovery_key_input_subtitle") }
    /// Enter a recovery code
    internal static var screenCustomRecoveryKeyInputTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_custom_recovery_key_input_title") }
    /// Loading recovery code requirements
    internal static var screenCustomRecoveryKeyLoadingA11y: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_custom_recovery_key_loading_a11y") }
    /// To change your recovery code, go to Settings → Privacy and security → Recovery code
    internal static var screenCustomRecoveryKeySuccessNotice: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_custom_recovery_key_success_notice") }
    /// You can use your recovery code to confirm new devices or restore your encrypted chats if you lose access to all your devices.
    internal static var screenCustomRecoveryKeySuccessSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_custom_recovery_key_success_subtitle") }
    /// Remove you from all your chats.
    internal static var screenDeactivateAccountListItem2: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_deactivate_account_list_item_2") }
    /// You won’t see messages or invitations from this person.
    internal static var screenDeclineAndBlockBlockUserOptionDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_decline_and_block_block_user_option_description") }
    /// Block this person
    internal static var screenDeclineAndBlockBlockUserOptionTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_decline_and_block_block_user_option_title") }
    /// Block this person
    internal static var screenDmDetailsBlockUser: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_dm_details_block_user") }
    /// Unblock this person
    internal static var screenDmDetailsUnblockUser: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_dm_details_unblock_user") }
    /// Only reset your digital identity if you don't have access to another verified device and you don't have your recovery code.
    internal static var screenEncryptionResetFooter: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_encryption_reset_footer") }
    /// You don’t have access to any other verified devices or a recovery code, so you’ll need to reset your digital identity to continue using the app.
    internal static var screenEncryptionResetNoOptionsSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_encryption_reset_no_options_subtitle") }
    /// If you don’t have access to any other verified devices and you don’t have your recovery code, then you’ll need to reset your digital identity to continue using the app.
    internal static var screenEncryptionResetSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_encryption_reset_subtitle") }
    /// Log out
    internal static var screenIdentityConfirmationSignOut: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_identity_confirmation_sign_out") }
    /// Enter recovery code
    internal static var screenIdentityConfirmationUseRecoveryKey: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_identity_confirmation_use_recovery_key") }
    /// Flip photo horizontally
    internal static var screenImageEditionA11yFlipImageHorizontally: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_image_edition_a11y_flip_image_horizontally") }
    /// Flip photo vertically
    internal static var screenImageEditionA11yFlipImageVertically: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_image_edition_a11y_flip_image_vertically") }
    /// Rotate the photo to the left
    internal static var screenImageEditionA11yRotateToTheLeft: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_image_edition_a11y_rotate_to_the_left") }
    /// You currently don’t have any chats with these contacts. Confirm inviting them to this chat before continuing.
    internal static var screenInviteUsersConfirmDialogSubtitleMultipleUsers: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_invite_users_confirm_dialog_subtitle_multiple_users") }
    /// You currently don’t have any chats with this contact. Confirm inviting them to this chat before continuing.
    internal static var screenInviteUsersConfirmDialogSubtitleOneUser: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_invite_users_confirm_dialog_subtitle_one_user") }
    /// Invite new contacts to this chat?
    internal static var screenInviteUsersConfirmDialogTitleMutipleUsers: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_invite_users_confirm_dialog_title_mutiple_users") }
    /// Invite new contact to this chat?
    internal static var screenInviteUsersConfirmDialogTitleOneUser: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_invite_users_confirm_dialog_title_one_user") }
    /// Are you sure that you want to cancel your request to join this chat?
    internal static var screenJoinRoomCancelKnockAlertDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_join_room_cancel_knock_alert_description") }
    /// You will receive an invite to join the chat if your request is accepted.
    internal static var screenJoinRoomKnockSentDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_join_room_knock_sent_description") }
    /// We could not display the chat preview. This may be due to network or server issues.
    internal static var screenJoinRoomLoadingAlertMessage: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_join_room_loading_alert_message") }
    /// Are you sure you want to delete your encrypted backup?
    internal static var screenKeyBackupDisableConfirmationTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_key_backup_disable_confirmation_title") }
    /// Deleting your encrypted backup will remove your digital identity and message keys from the server and turn off the following security features:
    internal static var screenKeyBackupDisableDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_key_backup_disable_description") }
    /// Are you sure you want to turn off your encrypted backup and delete it?
    internal static var screenKeyBackupDisableTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_key_backup_disable_title") }
    /// When somebody will ask to join the chat, you’ll be able to see their request here.
    internal static var screenKnockRequestsListEmptyStateDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_knock_requests_list_empty_state_description") }
    /// Send multiple photos or videos in one go. Stable on mobile, but not yet supported by web.
    internal static var screenLabsEnableGalleryDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_labs_enable_gallery_description") }
    /// Users can request access to a chat that is not open for anyone to join. Stable on mobile, web implementation exists but is experimental.
    internal static var screenLabsEnableKnockingDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_labs_enable_knocking_description") }
    /// Try out our latest ideas in development. These features are not finalised; they may be unstable, may change.
    internal static var screenLabsHeaderDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_labs_header_description") }
    /// You can’t sign in with a QR code. On the new device, sign in the usual way.
    internal static var screenLinkNewDeviceErrorNotSupportedSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_link_new_device_error_not_supported_subtitle") }
    /// Matrix is an open network for secure, decentralised communication.
    internal static var screenLoginSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_login_subtitle") }
    /// This file will be removed from the chat, and nobody in it can open it any more.
    internal static var screenMediaBrowserDeleteConfirmationSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_media_browser_delete_confirmation_subtitle") }
    /// Documents, audio files, and voice messages uploaded to this chat will be shown here.
    internal static var screenMediaBrowserFilesEmptyStateSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_media_browser_files_empty_state_subtitle") }
    /// Photos and videos from this chat will be shown here.
    internal static var screenMediaBrowserMediaEmptyStateSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_media_browser_media_empty_state_subtitle") }
    /// Sent by
    internal static var screenMediaDetailsUploadedBy: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_media_details_uploaded_by") }
    /// Sent on
    internal static var screenMediaDetailsUploadedOn: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_media_details_uploaded_on") }
    /// Draw on photo
    internal static var screenMediaUploadPreviewA11yMarkupOpen: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_media_upload_preview_a11y_markup_open") }
    /// Optimise photo quality
    internal static var screenMediaUploadPreviewOptimizeImageQualityTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_media_upload_preview_optimize_image_quality_title") }
    /// Some encrypted chats can’t send alerts just for mentions and replies.
    internal static var screenNotificationSettingsMentionsOnlyDisclaimer: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_notification_settings_mentions_only_disclaimer") }
    /// Mentions of everyone
    internal static var screenNotificationSettingsRoomMentionLabel: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_notification_settings_room_mention_label") }
    /// Show all activity in the chat list
    internal static var screenNotificationSettingsShowAllActivityTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_notification_settings_show_all_activity_title") }
    /// If you encounter the same problem, try a different Wi-Fi network or use your mobile data instead of Wi-Fi
    internal static var screenQrCodeLoginConnectionNoteSecureStateListItem2: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_qr_code_login_connection_note_secure_state_list_item_2") }
    /// This account doesn’t work with %1$@.
    internal static func screenQrCodeLoginErrorSlidingSyncNotSupportedSubtitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "screen_qr_code_login_error_sliding_sync_not_supported_subtitle", String(describing: p1))
    }
    /// This doesn’t work with every account.
    internal static var screenQrCodeLoginInitialStateSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_qr_code_login_initial_state_subtitle") }
    /// You may be asked for this code to confirm it’s you.
    internal static var screenQrCodeLoginVerifyCodeSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_qr_code_login_verify_code_subtitle") }
    /// Get a new recovery code if you've lost your existing one. After changing your recovery code, your old one will no longer work.
    internal static var screenRecoveryKeyChangeDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_change_description") }
    /// Generate a new recovery code
    internal static var screenRecoveryKeyChangeGenerateKey: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_change_generate_key") }
    /// Recovery code changed
    internal static var screenRecoveryKeyChangeSuccess: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_change_success") }
    /// Change recovery code?
    internal static var screenRecoveryKeyChangeTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_change_title") }
    /// Enter recovery code
    internal static var screenRecoveryKeyCheckKeyTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_check_key_title") }
    /// Enter the recovery code you’ve saved to make sure that it’s correct and active.
    internal static var screenRecoveryKeyCheckSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_check_subtitle") }
    /// Your recovery code is active
    internal static var screenRecoveryKeyCheckSuccessTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_check_success_title") }
    /// Check your recovery code
    internal static var screenRecoveryKeyCheckTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_check_title") }
    /// Please try again to confirm access to your encrypted backup.
    internal static var screenRecoveryKeyConfirmErrorContent: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_confirm_error_content") }
    /// Incorrect recovery code
    internal static var screenRecoveryKeyConfirmErrorTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_confirm_error_title") }
    /// Lost your recovery code?
    internal static var screenRecoveryKeyConfirmLostRecoveryKey: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_confirm_lost_recovery_key") }
    /// Recovery code confirmed
    internal static var screenRecoveryKeyConfirmSuccess: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_confirm_success") }
    /// Enter your recovery code
    internal static var screenRecoveryKeyConfirmTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_confirm_title") }
    /// Copied recovery code
    internal static var screenRecoveryKeyCopiedToClipboard: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_copied_to_clipboard") }
    /// Save recovery code
    internal static var screenRecoveryKeySaveAction: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_save_action") }
    /// Write down this recovery code somewhere safe, like a password manager, encrypted note, or a physical safe. It replaces any code you had before.
    internal static var screenRecoveryKeySaveDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_save_description") }
    /// Tap to copy recovery code
    internal static var screenRecoveryKeySaveKeyDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_save_key_description") }
    /// Save your recovery code somewhere safe
    internal static var screenRecoveryKeySaveTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_save_title") }
    /// Keep it somewhere safe. You’ll need it to open your old messages on a new phone.
    internal static var screenRecoveryKeySetupConfirmationDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_setup_confirmation_description") }
    /// Have you saved your recovery code?
    internal static var screenRecoveryKeySetupConfirmationTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_setup_confirmation_title") }
    /// Your encrypted backup is protected by a recovery code. If you need a new recovery code after setup, you can recreate it by selecting ‘Change recovery code’.
    internal static var screenRecoveryKeySetupDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_setup_description") }
    /// Generate your recovery code
    internal static var screenRecoveryKeySetupGenerateKey: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_setup_generate_key") }
    /// Create recovery code
    internal static var screenRecoveryKeySetupTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_setup_title") }
    /// Your new recovery code is now active
    internal static var screenRecoveryKeySuccessTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_recovery_key_success_title") }
    /// Block this person
    internal static var screenReportContentBlockUser: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_report_content_block_user") }
    /// Hides all their messages, old and new.
    internal static var screenReportContentBlockUserHint: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_report_content_block_user_hint") }
    /// You can’t undo this. If you’re the last admin, nobody in the chat can make you one again.
    internal static var screenRoomChangeRoleConfirmDemoteSelfDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_room_change_role_confirm_demote_self_description") }
    /// Block this person
    internal static var screenRoomMemberDetailsBlockUser: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_room_member_details_block_user") }
    /// Unblock this person
    internal static var screenRoomMemberDetailsUnblockUser: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_room_member_details_unblock_user") }
    /// Plural format key: "%1$@ and %2$#@COUNT@"
    internal static func screenRoomMultipleKnockRequestsTitle(_ p1: Any, _ p2: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "screen_room_multiple_knock_requests_title", String(describing: p1), p2)
    }
    /// Doesn’t work in this chat. You won’t get alerts.
    internal static var screenRoomNotificationSettingsMentionsOnlyDisclaimer: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_room_notification_settings_mentions_only_disclaimer") }
    /// In this chat, notify me for
    internal static var screenRoomNotificationSettingsRoomCustomSettingsTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_room_notification_settings_room_custom_settings_title") }
    /// The chat list associated with this account cannot be loaded.
    internal static var screenRoomSelectErrorCannotLoadRooms: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_room_select_error_cannot_load_rooms") }
    /// %1$@ wants to join this chat
    internal static func screenRoomSingleKnockRequestTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "screen_room_single_knock_request_title", String(describing: p1))
    }
    /// Plural format key: "%#@COUNT@"
    internal static func screenRoomTimelineStateChanges(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "screen_room_timeline_state_changes", p1)
    }
    /// Favourites
    internal static var screenRoomlistFilterFavourites: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_roomlist_filter_favourites") }
    /// You can add a chat to your favourites in the chat settings.
    /// For now, you can deselect filters in order to see your other chats
    internal static var screenRoomlistFilterFavouritesEmptyStateSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_roomlist_filter_favourites_empty_state_subtitle") }
    /// You don’t have favourite chats yet
    internal static var screenRoomlistFilterFavouritesEmptyStateTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_roomlist_filter_favourites_empty_state_title") }
    /// You’re not in any chat yet
    internal static var screenRoomlistFilterRoomsEmptyStateTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_roomlist_filter_rooms_empty_state_title") }
    /// Anyone in authorised spaces can join, but everyone else must request access.
    internal static var screenSecurityAndPrivacyAskToJoinMultipleSpacesMembersOptionDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_security_and_privacy_ask_to_join_multiple_spaces_members_option_description") }
    /// Anyone in authorised spaces can join.
    internal static var screenSecurityAndPrivacyRoomAccessSpaceMembersOptionMultipleParentsDescription: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_security_and_privacy_room_access_space_members_option_multiple_parents_description") }
    /// None of your accounts have joined this chat yet, choose which one to use.
    internal static var screenSelectAccountPermalinkRoomSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_select_account_permalink_room_subtitle") }
    /// Matrix is an open network for secure, decentralised communication.
    internal static var screenServerConfirmationMessageLoginMatrixDotOrg: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_server_confirmation_message_login_matrix_dot_org") }
    /// Enter recovery code
    internal static var screenSessionVerificationEnterRecoveryKey: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_session_verification_enter_recovery_key") }
    /// After you stop sharing, people in this chat can still see where you were while you shared.
    internal static var screenShareLocationLiveLocationDisclaimerTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_share_location_live_location_disclaimer_title") }
    /// You can’t share your live location in this chat.
    internal static var screenShareLocationLiveLocationMissingPermissions: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_share_location_live_location_missing_permissions") }
    /// This is your only device. If you remove it you’ll need a recovery code in order to confirm your digital identity and restore your encrypted chats the next time you sign in.
    internal static var screenSignoutKeyBackupDisabledSubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_signout_key_backup_disabled_subtitle") }
    /// Make sure you always have access to another verified device or your recovery code to avoid losing your encrypted chat history.
    internal static var screenSignoutOtherVerifiedDeviceDialogContent: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_signout_other_verified_device_dialog_content") }
    /// Check my recovery code
    internal static var screenSignoutSaveRecoveryKeyActionCheck: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_signout_save_recovery_key_action_check") }
    /// Get a new code
    internal static var screenSignoutSaveRecoveryKeyActionGenerate: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_signout_save_recovery_key_action_generate") }
    /// This is your only device. You’ll need the code to open your old messages when you sign in again.
    internal static var screenSignoutSaveRecoveryKeySubtitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_signout_save_recovery_key_subtitle") }
    /// Do you have your recovery code?
    internal static var screenSignoutSaveRecoveryKeyTitle: String { return UntranslatedL10n.tr("UntranslatedElement", "screen_signout_save_recovery_key_title") }
    /// %1$@ changed the chat picture
    internal static func stateEventRoomAvatarChanged(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_avatar_changed", String(describing: p1))
    }
    /// You changed the chat picture
    internal static var stateEventRoomAvatarChangedByYou: String { return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_avatar_changed_by_you") }
    /// %1$@ removed the chat picture
    internal static func stateEventRoomAvatarRemoved(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_avatar_removed", String(describing: p1))
    }
    /// You removed the chat picture
    internal static var stateEventRoomAvatarRemovedByYou: String { return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_avatar_removed_by_you") }
    /// %1$@ created the chat
    internal static func stateEventRoomCreated(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_created", String(describing: p1))
    }
    /// You created the chat
    internal static var stateEventRoomCreatedByYou: String { return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_created_by_you") }
    /// %1$@ joined the chat
    internal static func stateEventRoomJoin(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_join", String(describing: p1))
    }
    /// You joined the chat
    internal static var stateEventRoomJoinByYou: String { return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_join_by_you") }
    /// %1$@ left the chat
    internal static func stateEventRoomLeave(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_leave", String(describing: p1))
    }
    /// You left the chat
    internal static var stateEventRoomLeaveByYou: String { return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_leave_by_you") }
    /// %1$@ changed the chat name to: %2$@
    internal static func stateEventRoomNameChanged(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_name_changed", String(describing: p1), String(describing: p2))
    }
    /// You changed the chat name to: %1$@
    internal static func stateEventRoomNameChangedByYou(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_name_changed_by_you", String(describing: p1))
    }
    /// %1$@ removed the chat name
    internal static func stateEventRoomNameRemoved(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_name_removed", String(describing: p1))
    }
    /// You removed the chat name
    internal static var stateEventRoomNameRemovedByYou: String { return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_name_removed_by_you") }
    /// %1$@ sent an invitation to %2$@ to join the chat
    internal static func stateEventRoomThirdPartyInvite(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_third_party_invite", String(describing: p1), String(describing: p2))
    }
    /// You sent an invitation to %1$@ to join the chat
    internal static func stateEventRoomThirdPartyInviteByYou(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_third_party_invite_by_you", String(describing: p1))
    }
    /// %1$@ revoked the invitation for %2$@ to join the chat
    internal static func stateEventRoomThirdPartyRevokedInvite(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_third_party_revoked_invite", String(describing: p1), String(describing: p2))
    }
    /// You revoked the invitation for %1$@ to join the chat
    internal static func stateEventRoomThirdPartyRevokedInviteByYou(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_third_party_revoked_invite_by_you", String(describing: p1))
    }
    /// %1$@ removed the chat topic
    internal static func stateEventRoomTopicRemoved(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_topic_removed", String(describing: p1))
    }
    /// You removed the chat topic
    internal static var stateEventRoomTopicRemovedByYou: String { return UntranslatedL10n.tr("UntranslatedElement", "state_event_room_topic_removed_by_you") }
    /// Also blocks them on %1$@.
    internal static func screenWitlyBlockAlso(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_block_also", String(describing: p1))
    }
    /// They won’t be able to message or call you on %1$@.
    internal static func screenWitlyBlockDoneApp(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_block_done_app", String(describing: p1))
    }
    /// Blocked in Witly and %1$@
    internal static func screenWitlyBlockDoneBoth(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_block_done_both", String(describing: p1))
    }
    /// You won’t see their messages in Witly.
    internal static var screenWitlyBlockMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_block_message") }
    /// You won’t see their messages in Witly. They can still message and call you on %1$@.
    internal static func screenWitlyBlockMessageApp(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_block_message_app", String(describing: p1))
    }
    /// Only in Witly. This won’t change anything in %1$@.
    internal static func screenWitlyBlockOnlyWitlyApp(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_block_only_witly_app", String(describing: p1))
    }
    /// You won’t see their messages in Witly. They may still be able to message and call you on %1$@.
    internal static func screenWitlyBlockOnlyWitlyMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_block_only_witly_message", String(describing: p1))
    }
    /// Blocked only in Witly
    internal static var screenWitlyBlockOnlyWitlyTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_block_only_witly_title") }
    /// Are you sure you want to decline the invite to join this chat? You won’t see messages or invitations from this person.
    internal static var screenWitlyDeclineAndBlockMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_decline_and_block_message") }
    /// That didn’t work. Try again.
    internal static var screenWitlyInboxActionFailed: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_action_failed") }
    /// Go outside 🌤️
    internal static var screenWitlyInboxAllReadMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_all_read_message") }
    /// All read
    internal static var screenWitlyInboxAllReadTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_all_read_title") }
    /// Filter by app or add an app
    internal static var screenWitlyInboxAppsAccessibilityLabel: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_apps_accessibility_label") }
    /// Add an app
    internal static var screenWitlyInboxAppsAdd: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_apps_add") }
    /// All apps
    internal static var screenWitlyInboxAppsAll: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_apps_all") }
    /// Show chats from
    internal static var screenWitlyInboxAppsTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_apps_title") }
    /// They'll appear here as they arrive. This takes a few minutes.
    internal static var screenWitlyInboxBringingInMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_bringing_in_message") }
    /// Chat actions
    internal static var screenWitlyInboxChatActions: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_chat_actions") }
    /// Connect another app
    internal static var screenWitlyInboxConnectAnother: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_connect_another") }
    /// Connect an app
    internal static var screenWitlyInboxConnectApp: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_connect_app") }
    /// Connect your first app
    internal static var screenWitlyInboxConnectFirst: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_connect_first") }
    /// Your chats will appear here.
    internal static var screenWitlyInboxConnectFirstMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_connect_first_message") }
    /// %1$@ is connected. Your chats will appear here.
    internal static func screenWitlyInboxConnectedMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_connected_message", String(describing: p1))
    }
    /// Your apps are connected. Your chats will appear here.
    internal static var screenWitlyInboxConnectedSeveralMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_connected_several_message") }
    /// %1$@ is disconnected
    internal static func screenWitlyInboxDisconnected(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_disconnected", String(describing: p1))
    }
    /// Draft:
    internal static var screenWitlyInboxDraft: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_draft") }
    /// They’ll appear as they arrive. This takes a few minutes.
    internal static var screenWitlyInboxEmptyBringingInMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_bringing_in_message") }
    /// Bringing in your chats
    internal static var screenWitlyInboxEmptyBringingInTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_bringing_in_title") }
    /// Connect WhatsApp, Instagram or Slack to get started.
    internal static var screenWitlyInboxEmptyFirstMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_first_message") }
    /// Bring your chats here
    internal static var screenWitlyInboxEmptyFirstTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_first_title") }
    /// They’ll appear here as they arrive.
    internal static var screenWitlyInboxEmptyNoneMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_none_message") }
    /// No chats yet
    internal static var screenWitlyInboxEmptyNoneTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_none_title") }
    /// New messages will arrive once it’s back.
    internal static var screenWitlyInboxEmptyReconnectingMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_reconnecting_message") }
    /// %1$@ is reconnecting…
    internal static func screenWitlyInboxEmptyReconnectingTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_reconnecting_title", String(describing: p1))
    }
    /// Try setting up %1$@ again.
    internal static func screenWitlyInboxEmptySetupMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_setup_message", String(describing: p1))
    }
    /// %1$@ couldn’t be set up.
    internal static func screenWitlyInboxEmptySetupStuckMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_setup_stuck_message", String(describing: p1))
    }
    /// Setup didn’t finish
    internal static var screenWitlyInboxEmptySetupTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_setup_title") }
    /// We can’t tell if new messages are coming in right now.
    internal static var screenWitlyInboxEmptyUnknownMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_unknown_message") }
    /// Couldn’t check your apps
    internal static var screenWitlyInboxEmptyUnknownTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_empty_unknown_title") }
    /// Favourite
    internal static var screenWitlyInboxFavourite: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_favourite") }
    /// All
    internal static var screenWitlyInboxFilterAll: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_filter_all") }
    /// Search chat names
    internal static var screenWitlyInboxFindPrompt: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_find_prompt") }
    /// Find a chat
    internal static var screenWitlyInboxFindTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_find_title") }
    /// To start a new chat, send the first message in the other app.
    internal static var screenWitlyInboxFootnote: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_footnote") }
    /// If you lose this phone, it opens your old messages on a new one.
    internal static var screenWitlyInboxKeepCodeMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_keep_code_message") }
    /// Keep your recovery code safe
    internal static var screenWitlyInboxKeepCodeTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_keep_code_title") }
    /// Muted in Witly
    internal static var screenWitlyInboxMuted: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_muted") }
    /// No chats yet
    internal static var screenWitlyInboxNoChats: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_no_chats") }
    /// Hold a chat, then tap Favourite.
    internal static var screenWitlyInboxNoFavouritesMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_no_favourites_message") }
    /// No favourites yet
    internal static var screenWitlyInboxNoFavouritesTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_no_favourites_title") }
    /// Ask Witly instead
    internal static var screenWitlyInboxNoHitsAsk: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_no_hits_ask") }
    /// No “%1$@”
    internal static func screenWitlyInboxNoHitsTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_no_hits_title", String(describing: p1))
    }
    /// Try another filter.
    internal static var screenWitlyInboxNoMatchMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_no_match_message") }
    /// No chats here
    internal static var screenWitlyInboxNoMatchTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_no_match_title") }
    /// No signal
    internal static var screenWitlyInboxNoSignal: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_no_signal") }
    /// This one’s on us. Some new messages may be missing.
    internal static var screenWitlyInboxNotWorkingMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_not_working_message") }
    /// %1$d apps aren’t working right now
    internal static func screenWitlyInboxNotWorkingSeveralTitle(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_not_working_several_title", p1)
    }
    /// %1$@ isn’t working right now
    internal static func screenWitlyInboxNotWorkingTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_not_working_title", String(describing: p1))
    }
    /// New messages are only in chats that don’t notify you.
    internal static var screenWitlyInboxOnlyQuietMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_only_quiet_message") }
    /// Plural format key: "%#@COUNT@"
    internal static func screenWitlyInboxOnlyRequestsMessage(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_only_requests_message", p1)
    }
    /// No unread chats
    internal static var screenWitlyInboxOnlyRequestsTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_only_requests_title") }
    /// Open Connected apps
    internal static var screenWitlyInboxOpenConnectedApps: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_open_connected_apps") }
    /// Reconnect
    internal static var screenWitlyInboxReconnect: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_reconnect") }
    /// %1$@ is reconnecting…
    internal static func screenWitlyInboxReconnecting(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_reconnecting", String(describing: p1))
    }
    /// %1$@ setup didn't finish
    internal static func screenWitlyInboxSetupUnfinished(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_setup_unfinished", String(describing: p1))
    }
    /// Open Connected apps to see what to do next.
    internal static var screenWitlyInboxSetupUnfinishedMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_setup_unfinished_message") }
    /// Show all chats
    internal static var screenWitlyInboxShowAll: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_show_all") }
    /// New messages aren’t arriving.
    internal static var screenWitlyInboxStoppedMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_stopped_message") }
    /// %1$d apps stopped
    internal static func screenWitlyInboxStoppedSeveralTitle(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_stopped_several_title", p1)
    }
    /// %1$@, %2$@ and %3$@
    internal static func screenWitlyInboxStoppedThreeApps(_ p1: Any, _ p2: Any, _ p3: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_stopped_three_apps", String(describing: p1), String(describing: p2), String(describing: p3))
    }
    /// %1$@ and %2$@
    internal static func screenWitlyInboxStoppedTwoApps(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_stopped_two_apps", String(describing: p1), String(describing: p2))
    }
    /// Read
    internal static var screenWitlyInboxSwipeRead: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_swipe_read") }
    /// Unfavourite
    internal static var screenWitlyInboxUnfavourite: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_unfavourite") }
    /// We can't check your apps right now.
    internal static var screenWitlyInboxUnknownMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_unknown_message") }
    /// The one you saved before no longer works. Save the new one, so you can still open your old messages on a new phone.
    internal static var screenWitlyInboxUnseenCodeMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_unseen_code_message") }
    /// You have a new recovery code
    internal static var screenWitlyInboxUnseenCodeTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_unseen_code_title") }
    /// Waiting for WhatsApp. Opening it on your phone may help.
    internal static var screenWitlyInboxWaitingForPhone: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_inbox_waiting_for_phone") }
    /// Answer
    internal static var screenWitlyRequestsAnswer: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_answer") }
    /// A reply accepts the request on %1$@.
    internal static func screenWitlyRequestsAnswerMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_answer_message", String(describing: p1))
    }
    /// Answer this request?
    internal static var screenWitlyRequestsAnswerTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_answer_title") }
    /// Chat with %1$@?
    internal static func screenWitlyRequestsChatTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_chat_title", String(describing: p1))
    }
    /// Decline and block in Witly
    internal static var screenWitlyRequestsDeclineAndBlock: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_decline_and_block") }
    /// Declined and blocked in Witly
    internal static var screenWitlyRequestsDeclinedAndBlocked: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_declined_and_blocked") }
    /// New requests appear here.
    internal static var screenWitlyRequestsEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_empty_message") }
    /// No requests
    internal static var screenWitlyRequestsEmptyTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_empty_title") }
    /// Replying accepts the request on %1$@.
    internal static func screenWitlyRequestsFootnote(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_footnote", String(describing: p1))
    }
    /// Some requests may be missing.
    internal static var screenWitlyRequestsIncomplete: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_incomplete") }
    /// Invitation
    internal static var screenWitlyRequestsInvitation: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_invitation") }
    /// Invitations
    internal static var screenWitlyRequestsInvitations: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_invitations") }
    /// %1$@ invited you
    internal static func screenWitlyRequestsInvitedYou(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_invited_you", String(describing: p1))
    }
    /// Invited you to chat
    internal static var screenWitlyRequestsInvitedYouToChat: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_invited_you_to_chat") }
    /// Invitation from %1$@.
    internal static func screenWitlyRequestsJoinMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_join_message", String(describing: p1))
    }
    /// Join %1$@?
    internal static func screenWitlyRequestsJoinTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_join_title", String(describing: p1))
    }
    /// Declined, but not blocked.
    internal static var screenWitlyRequestsNotBlocked: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_not_blocked") }
    /// Report invitation
    internal static var screenWitlyRequestsReport: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_report") }
    /// Report and decline
    internal static var screenWitlyRequestsReportAndDecline: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_report_and_decline") }
    /// Reported and declined
    internal static var screenWitlyRequestsReported: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_reported") }
    /// Reported, declined and blocked in Witly
    internal static var screenWitlyRequestsReportedAndBlocked: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_reported_and_blocked") }
    /// Reported and declined, but not blocked.
    internal static var screenWitlyRequestsReportedNotBlocked: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_reported_not_blocked") }
    /// Reported, but the invitation couldn’t be declined.
    internal static var screenWitlyRequestsReportedNotDeclined: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_reported_not_declined") }
    /// Review
    internal static var screenWitlyRequestsReview: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_review") }
    /// Requests
    internal static var screenWitlyRequestsTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_title") }
    /// Unblocked. The invitation stays declined.
    internal static var screenWitlyRequestsUnblocked: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_unblocked") }
    /// Undo block
    internal static var screenWitlyRequestsUndoBlock: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_undo_block") }
    /// Couldn’t check for requests
    internal static var screenWitlyRequestsUnknownTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_unknown_title") }
    /// Plural format key: "%#@COUNT@"
    internal static func screenWitlyRequestsWaiting(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_waiting", p1)
    }
    /// %1$@, from %2$@
    internal static func screenWitlyRequestsWaitingFrom(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_requests_waiting_from", String(describing: p1), String(describing: p2))
    }
    /// This takes a few minutes. You can carry on while it finishes.
    internal static var screenWitlySyncingConnectedMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_syncing_connected_message") }
    /// This takes a few minutes
    internal static var screenWitlySyncingDuration: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_syncing_duration") }
    /// Older chats are still arriving.
    internal static var screenWitlySyncingOlderChats: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_syncing_older_chats") }
    /// Also unblocks them on %1$@.
    internal static func screenWitlyUnblockAlso(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_unblock_also", String(describing: p1))
    }
    /// You’ll see new messages from them again.
    internal static var screenWitlyUnblockMessage: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_unblock_message") }
    /// They may still be blocked on %1$@. You can try again in Blocked people.
    internal static func screenWitlyUnblockOnlyWitlyMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_unblock_only_witly_message", String(describing: p1))
    }
    /// Unblocked only in Witly
    internal static var screenWitlyUnblockOnlyWitlyTitle: String { return UntranslatedL10n.tr("UntranslatedInbox", "screen_witly_unblock_only_witly_title") }
    /// You added something on another device. It’s in the text now. Check it, then save.
    internal static var screenWitlyKnowsAddedElsewhere: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_added_elsewhere") }
    /// Also here
    internal static var screenWitlyKnowsAlsoHere: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_also_here") }
    /// Describe this group
    internal static var screenWitlyKnowsDescribeGroup: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_describe_group") }
    /// Describe %1$@
    internal static func screenWitlyKnowsDescribePerson(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_describe_person", String(describing: p1))
    }
    /// Describe yourself
    internal static var screenWitlyKnowsDescribeYourself: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_describe_yourself") }
    /// Witly couldn’t write a draft.
    internal static var screenWitlyKnowsDraftFailed: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_draft_failed") }
    /// Witly doesn’t know enough about %1$@ to write this yet. A few words from you are a good start.
    internal static func screenWitlyKnowsDraftNotEnough(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_draft_not_enough", String(describing: p1))
    }
    /// Written by Witly. Check it, then change anything you like.
    internal static var screenWitlyKnowsDraftNote: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_draft_note") }
    /// Witly has nothing to add to what you wrote yet.
    internal static var screenWitlyKnowsDraftNothingToAdd: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_draft_nothing_to_add") }
    /// Witly can’t write this for you yet. A few words from you are a good start.
    internal static var screenWitlyKnowsDraftUnavailable: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_draft_unavailable") }
    /// Describe yourself and Witly takes it from there. It also picks things up as you use reply ideas and Ask Witly.
    internal static var screenWitlyKnowsEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_empty_message") }
    /// People show up here as you chat.
    internal static var screenWitlyKnowsEmptyPeople: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_empty_people") }
    /// Witly doesn’t know you yet.
    internal static var screenWitlyKnowsEmptyTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_empty_title") }
    /// Everything Witly knows
    internal static var screenWitlyKnowsEverything: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_everything") }
    /// Couldn’t load this.
    internal static var screenWitlyKnowsFailedTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_failed_title") }
    /// %1$d lines about you
    internal static func screenWitlyKnowsForgetAboutYou(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_about_you", p1)
    }
    /// Forget
    internal static var screenWitlyKnowsForgetAction: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_action") }
    /// %1$d saved Ask Witly answers
    internal static func screenWitlyKnowsForgetAnswers(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_answers", p1)
    }
    /// Forget everything from this chat
    internal static var screenWitlyKnowsForgetChat: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_chat") }
    /// Witly won’t learn these again from the same messages. Other messages in this chat, old or new, can still teach it things.
    internal static var screenWitlyKnowsForgetChatNotAgain: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_chat_not_again") }
    /// Forget everything from your chat with %1$@?
    internal static func screenWitlyKnowsForgetChatTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_chat_title", String(describing: p1))
    }
    /// Couldn’t check what goes with it
    internal static var screenWitlyKnowsForgetCheckFailed: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_check_failed") }
    /// Checking what goes with it…
    internal static var screenWitlyKnowsForgetChecking: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_checking") }
    /// Forget everything
    internal static var screenWitlyKnowsForgetEverything: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_everything") }
    /// Couldn’t forget this
    internal static var screenWitlyKnowsForgetFailed: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_failed") }
    /// What it noted about %1$d GIFs
    internal static func screenWitlyKnowsForgetGifs(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_gifs", p1)
    }
    /// These go with it
    internal static var screenWitlyKnowsForgetGoWithIt: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_go_with_it") }
    /// Keep
    internal static var screenWitlyKnowsForgetKeep: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_keep") }
    /// Witly may or may not have forgotten it. Try again to make sure.
    internal static var screenWitlyKnowsForgetMaybe: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_maybe") }
    /// Your messages stay in the chat.
    internal static var screenWitlyKnowsForgetMessagesStay: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_messages_stay") }
    /// Witly forgets this and won’t learn it again from these messages.
    internal static var screenWitlyKnowsForgetNotAgain: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_not_again") }
    /// Nothing has changed.
    internal static var screenWitlyKnowsForgetNothingChanged: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_nothing_changed") }
    /// Nothing else here now
    internal static var screenWitlyKnowsForgetNothingElse: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_nothing_else") }
    /// Nothing has been forgotten.
    internal static var screenWitlyKnowsForgetNothingForgotten: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_nothing_forgotten") }
    /// You’re offline
    internal static var screenWitlyKnowsForgetOffline: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_offline") }
    /// Some older Ask Witly answers may still mention it.
    internal static var screenWitlyKnowsForgetOldAnswers: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_old_answers") }
    /// 1 line about you
    internal static var screenWitlyKnowsForgetOneAboutYou: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_one_about_you") }
    /// 1 saved Ask Witly answer
    internal static var screenWitlyKnowsForgetOneAnswer: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_one_answer") }
    /// What it noted about 1 GIF
    internal static var screenWitlyKnowsForgetOneGif: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_one_gif") }
    /// What it noted about 1 photo
    internal static var screenWitlyKnowsForgetOnePhoto: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_one_photo") }
    /// What it noted about 1 sticker
    internal static var screenWitlyKnowsForgetOneSticker: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_one_sticker") }
    /// 1 thing Witly learned here
    internal static var screenWitlyKnowsForgetOneThing: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_one_thing") }
    /// What it noted about 1 video
    internal static var screenWitlyKnowsForgetOneVideo: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_one_video") }
    /// What it noted about 1 voice note
    internal static var screenWitlyKnowsForgetOneVoiceNote: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_one_voice_note") }
    /// Only this chat changes. Your messages stay.
    internal static var screenWitlyKnowsForgetOnlyThisChat: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_only_this_chat") }
    /// What it noted about %1$d photos
    internal static func screenWitlyKnowsForgetPhotos(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_photos", p1)
    }
    /// Witly still sees recent messages there when it suggests replies.
    internal static var screenWitlyKnowsForgetRecent: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_recent") }
    /// These are written again without it
    internal static var screenWitlyKnowsForgetRewritten: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_rewritten") }
    /// Show all %1$d
    internal static func screenWitlyKnowsForgetShowAll(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_show_all", p1)
    }
    /// What it noted about %1$d stickers
    internal static func screenWitlyKnowsForgetStickers(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_stickers", p1)
    }
    /// Witly can still learn from other messages in this chat.
    internal static var screenWitlyKnowsForgetStillLearns: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_still_learns") }
    /// %1$d things Witly learned here
    internal static func screenWitlyKnowsForgetThings(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_things", p1)
    }
    /// Forget this
    internal static var screenWitlyKnowsForgetThis: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_this") }
    /// This goes
    internal static var screenWitlyKnowsForgetThisGoes: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_this_goes") }
    /// Forget this?
    internal static var screenWitlyKnowsForgetTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_title") }
    /// Couldn’t confirm this
    internal static var screenWitlyKnowsForgetUnconfirmed: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_unconfirmed") }
    /// Forget everything from this chat?
    internal static var screenWitlyKnowsForgetUnnamedTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_unnamed_title") }
    /// What it noted about %1$d videos
    internal static func screenWitlyKnowsForgetVideos(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_videos", p1)
    }
    /// What it noted about %1$d voice notes
    internal static func screenWitlyKnowsForgetVoiceNotes(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_voice_notes", p1)
    }
    /// What you wrote in “In your words” stays.
    internal static var screenWitlyKnowsForgetWordsStay: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forget_words_stay") }
    /// Forgotten.
    internal static var screenWitlyKnowsForgotten: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_forgotten") }
    /// Generate
    internal static var screenWitlyKnowsGenerate: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_generate") }
    /// Witly uses what it already knows about %1$@.
    internal static func screenWitlyKnowsGenerateFooter(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_generate_footer", String(describing: p1))
    }
    /// Writing…
    internal static var screenWitlyKnowsGenerating: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_generating") }
    /// Witly got this from
    internal static var screenWitlyKnowsGotThisFrom: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_got_this_from") }
    /// Group of %1$d
    internal static func screenWitlyKnowsGroupOf(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_group_of", p1)
    }
    /// Group · %1$d people
    internal static func screenWitlyKnowsGroupPeople(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_group_people", p1)
    }
    /// guess
    internal static var screenWitlyKnowsGuess: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_guess") }
    /// Tap a line to see where it came from.
    internal static var screenWitlyKnowsLinesFooter: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_lines_footer") }
    /// Couldn’t check it’s you. Try again.
    internal static var screenWitlyKnowsLockFailed: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_lock_failed") }
    /// What Witly knows is for your eyes only.
    internal static var screenWitlyKnowsLockMessage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_lock_message") }
    /// See what Witly knows
    internal static var screenWitlyKnowsLockReason: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_lock_reason") }
    /// Is that you?
    internal static var screenWitlyKnowsLockTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_lock_title") }
    /// More shows up here as you chat.
    internal static var screenWitlyKnowsMoreToCome: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_more_to_come") }
    /// New
    internal static var screenWitlyKnowsNew: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_new") }
    /// Nothing found for “%1$@”
    internal static func screenWitlyKnowsNothingFound(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_nothing_found", String(describing: p1))
    }
    /// This needs a connection.
    internal static var screenWitlyKnowsOfflineMessage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_offline_message") }
    /// You’re offline.
    internal static var screenWitlyKnowsOfflineTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_offline_title") }
    /// 1 thing
    internal static var screenWitlyKnowsOneThing: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_one_thing") }
    /// Open on its page
    internal static var screenWitlyKnowsOpenChatPage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_open_chat_page") }
    /// Open on the group’s page
    internal static var screenWitlyKnowsOpenGroupPage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_open_group_page") }
    /// Open on %1$@’s page
    internal static func screenWitlyKnowsOpenPage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_open_page", String(describing: p1))
    }
    /// Open on your page
    internal static var screenWitlyKnowsOpenYourPage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_open_your_page") }
    /// Describe yourself or let Witly pick things up as you chat.
    internal static var screenWitlyKnowsPageEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_empty_message") }
    /// Witly doesn’t know you yet
    internal static var screenWitlyKnowsPageEmptyTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_empty_title") }
    /// Up to 2,000 characters. Your words take priority.
    internal static var screenWitlyKnowsPageFooterChat: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_footer_chat") }
    /// Up to 2,000 characters. Witly is off in this chat.
    internal static var screenWitlyKnowsPageFooterOff: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_footer_off") }
    /// Up to 2,000 characters. Used by Ask Witly only.
    internal static var screenWitlyKnowsPageFooterYou: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_footer_you") }
    /// Generate a draft
    internal static var screenWitlyKnowsPageGenerate: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_generate") }
    /// Uses AI credits
    internal static var screenWitlyKnowsPageGenerateCredits: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_generate_credits") }
    /// Guess
    internal static var screenWitlyKnowsPageGuess: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_guess") }
    /// Tap a line to see why Witly remembers it.
    internal static var screenWitlyKnowsPageLinesFooter: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_lines_footer") }
    /// Nobody found
    internal static var screenWitlyKnowsPageNobodyFound: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_nobody_found") }
    /// Write in your own words
    internal static var screenWitlyKnowsPagePlaceholder: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_placeholder") }
    /// What should Witly always do or never do?
    internal static var screenWitlyKnowsPagePlaceholderRules: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_placeholder_rules") }
    /// Your rules
    internal static var screenWitlyKnowsPageRules: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_rules") }
    /// Saved
    internal static var screenWitlyKnowsPageSaved: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_saved") }
    /// Search by name
    internal static var screenWitlyKnowsPageSearch: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_search") }
    /// See all
    internal static var screenWitlyKnowsPageSeeAll: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_see_all") }
    /// What’s happened
    internal static var screenWitlyKnowsPageTopicHappened: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_topic_happened") }
    /// What’s going on
    internal static var screenWitlyKnowsPageTopicNow: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_topic_now") }
    /// Who’s in it
    internal static var screenWitlyKnowsPageTopicPeople: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_page_topic_people") }
    /// People and groups
    internal static var screenWitlyKnowsPeopleAndGroups: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_people_and_groups") }
    /// What is this group about?
    internal static var screenWitlyKnowsPlaceholderGroup: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_placeholder_group") }
    /// Who is %1$@ to you?
    internal static func screenWitlyKnowsPlaceholderPerson(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_placeholder_person", String(describing: p1))
    }
    /// What should Witly always do, or never?
    internal static var screenWitlyKnowsPlaceholderRules: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_placeholder_rules") }
    /// What should Witly know about you?
    internal static var screenWitlyKnowsPlaceholderYou: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_placeholder_you") }
    /// Removed.
    internal static var screenWitlyKnowsRemoved: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_removed") }
    /// When replying for you
    internal static var screenWitlyKnowsRulesYou: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_rules_you") }
    /// These apply in every chat.
    internal static var screenWitlyKnowsRulesYouFooter: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_rules_you_footer") }
    /// Couldn’t save. Try again.
    internal static var screenWitlyKnowsSaveFailed: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_save_failed") }
    /// Saved.
    internal static var screenWitlyKnowsSaved: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_saved") }
    /// See all %1$d
    internal static func screenWitlyKnowsSeeAll(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_see_all", p1)
    }
    /// Set a PIN
    internal static var screenWitlyKnowsSetPinAction: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_set_pin_action") }
    /// What Witly knows is private. Set a Witly PIN to open it.
    internal static var screenWitlyKnowsSetPinMessage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_set_pin_message") }
    /// Set a PIN first
    internal static var screenWitlyKnowsSetPinTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_set_pin_title") }
    /// Start blank
    internal static var screenWitlyKnowsStartBlank: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_start_blank") }
    /// You talk most with
    internal static var screenWitlyKnowsTalkMost: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_talk_most") }
    /// %1$d things
    internal static func screenWitlyKnowsThings(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_things", p1)
    }
    /// this chat
    internal static var screenWitlyKnowsThisChat: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_this_chat") }
    /// this group
    internal static var screenWitlyKnowsThisGroup: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_this_group") }
    /// What Witly knows
    internal static var screenWitlyKnowsTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_title") }
    /// About you
    internal static var screenWitlyKnowsTopicAboutYou: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_about_you") }
    /// This group
    internal static var screenWitlyKnowsTopicGroup: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_group") }
    /// What’s happened
    internal static var screenWitlyKnowsTopicHappened: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_happened") }
    /// In-joke
    internal static var screenWitlyKnowsTopicJoke: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_joke") }
    /// In-jokes
    internal static var screenWitlyKnowsTopicJokes: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_jokes") }
    /// What’s going on
    internal static var screenWitlyKnowsTopicNow: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_now") }
    /// Other things
    internal static var screenWitlyKnowsTopicOther: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_other") }
    /// Who’s in it
    internal static var screenWitlyKnowsTopicPeople: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_people") }
    /// How you talk
    internal static var screenWitlyKnowsTopicTalk: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_talk") }
    /// Tone
    internal static var screenWitlyKnowsTopicTone: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_tone") }
    /// You in this group
    internal static var screenWitlyKnowsTopicYouInGroup: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_you_in_group") }
    /// You two
    internal static var screenWitlyKnowsTopicYouTwo: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_you_two") }
    /// You with %1$@
    internal static func screenWitlyKnowsTopicYouWith(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_you_with", String(describing: p1))
    }
    /// Your people
    internal static var screenWitlyKnowsTopicYourPeople: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_topic_your_people") }
    /// another chat
    internal static var screenWitlyKnowsTraceAnotherChat: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_another_chat") }
    /// This chat
    internal static var screenWitlyKnowsTraceChat: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_chat") }
    /// The latest messages
    internal static var screenWitlyKnowsTraceChatLatest: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_chat_latest") }
    /// Messages in it
    internal static var screenWitlyKnowsTraceChatMessages: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_chat_messages") }
    /// From your chat with %1$@
    internal static func screenWitlyKnowsTraceFromChat(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_from_chat", String(describing: p1))
    }
    /// %1$@ it knows about %2$@
    internal static func screenWitlyKnowsTraceKnown(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_known", String(describing: p1), String(describing: p2))
    }
    /// Witly only used %1$@.
    internal static func screenWitlyKnowsTraceOnly(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_only", String(describing: p1))
    }
    /// your chat with %1$@
    internal static func screenWitlyKnowsTraceOtherChat(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_other_chat", String(describing: p1))
    }
    /// %1$d other chats
    internal static func screenWitlyKnowsTraceOtherChats(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_other_chats", p1)
    }
    /// Other chats
    internal static var screenWitlyKnowsTraceOtherChatsTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_other_chats_title") }
    /// Witly used %1$@.
    internal static func screenWitlyKnowsTraceUsed(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_used", String(describing: p1))
    }
    /// your rules
    internal static var screenWitlyKnowsTraceYourRules: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_your_rules") }
    /// your words
    internal static var screenWitlyKnowsTraceYourWords: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_your_words") }
    /// Your words
    internal static var screenWitlyKnowsTraceYourWordsTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_trace_your_words_title") }
    /// Why?
    internal static var screenWitlyKnowsWhy: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why") }
    /// About %1$@
    internal static func screenWitlyKnowsWhyAbout(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_about", String(describing: p1))
    }
    /// This shows what’s available now. It may have changed since the ideas were made.
    internal static var screenWitlyKnowsWhyFoot: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_foot") }
    /// From this chat
    internal static var screenWitlyKnowsWhyFromChat: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_from_chat") }
    /// What shaped the ideas?
    internal static var screenWitlyKnowsWhyHeading: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_heading") }
    /// This message is no longer available.
    internal static var screenWitlyKnowsWhyMessageGone: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_message_gone") }
    /// Show %1$d more
    internal static func screenWitlyKnowsWhyMore(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_more", p1)
    }
    /// No saved source for this note.
    internal static var screenWitlyKnowsWhyNoSource: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_no_source") }
    /// Why these replies?
    internal static var screenWitlyKnowsWhyTheseReplies: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_these_replies") }
    /// Witly used recent messages and your instructions.
    internal static var screenWitlyKnowsWhyUsed: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_used") }
    /// Witly used recent messages.
    internal static var screenWitlyKnowsWhyUsedMessages: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_used_messages") }
    /// You wrote this.
    internal static var screenWitlyKnowsWhyWrote: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_why_wrote") }
    /// you
    internal static var screenWitlyKnowsYou: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_you") }
    /// Your own page
    internal static var screenWitlyKnowsYourOwnPage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_your_own_page") }
    /// In your words
    internal static var screenWitlyKnowsYourWords: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_knows_your_words") }
    /// You can turn it on again. Witly then reads this chat afresh, except what you told it to forget.
    internal static var screenWitlyOffAgain: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_again") }
    /// %1$d saved Ask Witly answers based on this chat are deleted too.
    internal static func screenWitlyOffAnswers(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_answers", p1)
    }
    /// 1 saved Ask Witly answer based on this chat is deleted too.
    internal static var screenWitlyOffAnswersOne: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_answers_one") }
    /// Turn off and delete
    internal static var screenWitlyOffConfirm: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_confirm") }
    /// Turn off
    internal static var screenWitlyOffConfirmNothing: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_confirm_nothing") }
    /// Ask Witly conversations that used this chat, or may have, end for good.
    internal static var screenWitlyOffConversations: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_conversations") }
    /// Couldn’t turn Witly off
    internal static var screenWitlyOffFailed: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_failed") }
    /// Keep Witly on
    internal static var screenWitlyOffKeep: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_keep") }
    /// The %1$d things Witly learned here are deleted, with everything made from them.
    internal static func screenWitlyOffLearned(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_learned", p1)
    }
    /// The 1 thing Witly learned here is deleted, with everything made from it.
    internal static var screenWitlyOffLearnedOne: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_learned_one") }
    /// Witly is off
    internal static var screenWitlyOffListHeading: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_list_heading") }
    /// Witly doesn’t read this chat
    internal static var screenWitlyOffListRow: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_list_row") }
    /// Witly may or may not be off in this chat. Try again to make sure.
    internal static var screenWitlyOffMaybeOff: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_maybe_off") }
    /// Witly may or may not be on in this chat. Try again to make sure.
    internal static var screenWitlyOffMaybeOn: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_maybe_on") }
    /// Witly is off in this chat. Turn it on in chat info.
    internal static var screenWitlyOffNote: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_note") }
    /// No signal
    internal static var screenWitlyOffOffline: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_offline") }
    /// It doesn’t read this chat or remember anything from it.
    internal static var screenWitlyOffPageForgets: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_page_forgets") }
    /// Witly doesn’t read this chat
    internal static var screenWitlyOffPageListRow: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_page_list_row") }
    /// It doesn’t read this chat, and it knows nothing from it.
    internal static var screenWitlyOffPageMessage: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_page_message") }
    /// Witly is off in this chat
    internal static var screenWitlyOffPageTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_page_title") }
    /// Turn Witly off in this chat
    internal static var screenWitlyOffRow: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_row") }
    /// It’s still off in this chat.
    internal static var screenWitlyOffStillOff: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_still_off") }
    /// It’s still on in this chat.
    internal static var screenWitlyOffStillOn: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_still_on") }
    /// Witly stops reading this chat. No suggested replies, and Ask Witly won’t use it.
    internal static var screenWitlyOffStops: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_stops") }
    /// Off. Witly doesn’t read this chat
    internal static var screenWitlyOffSwitchOff: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_switch_off") }
    /// Reads this chat, suggests replies and remembers what matters
    internal static var screenWitlyOffSwitchOn: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_switch_on") }
    /// Witly in this chat
    internal static var screenWitlyOffSwitchTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_switch_title") }
    /// Turn Witly off in this chat?
    internal static var screenWitlyOffTitle: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_title") }
    /// Turn on
    internal static var screenWitlyOffTurnOn: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_turn_on") }
    /// Couldn’t turn Witly on
    internal static var screenWitlyOffTurnOnFailed: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_turn_on_failed") }
    /// What you wrote in “In your words” stays, but isn’t used.
    internal static var screenWitlyOffWordsStay: String { return UntranslatedL10n.tr("UntranslatedKnows", "screen_witly_off_words_stay") }
    /// Add photo
    internal static var screenWitlyCreateAddPhoto: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_add_photo") }
    /// Send this one when either of them is done.
    internal static var screenWitlyCreateBusyMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_busy_message") }
    /// Two are already being made
    internal static var screenWitlyCreateBusyTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_busy_title") }
    /// Describe it, and add photos if you like
    internal static var screenWitlyCreateCardMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_card_message") }
    /// Make a picture or video
    internal static var screenWitlyCreateCardTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_card_title") }
    /// Change
    internal static var screenWitlyCreateChange: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_change") }
    /// Change photo
    internal static var screenWitlyCreateChangePhoto: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_change_photo") }
    /// By making this you agree to
    internal static var screenWitlyCreateConsent: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_consent") }
    /// how this is used
    internal static var screenWitlyCreateConsentLink: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_consent_link") }
    /// %1$@ credits
    internal static func screenWitlyCreateCredits(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_credits", String(describing: p1))
    }
    /// You can make more tomorrow. You can still ask Witly questions.
    internal static var screenWitlyCreateDailyLimitMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_daily_limit_message") }
    /// Description
    internal static var screenWitlyCreateDescription: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_description") }
    /// What should it look like?
    internal static var screenWitlyCreateDescriptionPlaceholder: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_description_placeholder") }
    /// You deleted it, or its 7 days are over.
    internal static var screenWitlyCreateExpiredMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_expired_message") }
    /// No longer here
    internal static var screenWitlyCreateExpiredTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_expired_title") }
    /// Something went wrong and nothing was made. Your photo and words are still here.
    internal static var screenWitlyCreateFailedMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_failed_message") }
    /// That didn't work
    internal static var screenWitlyCreateFailedTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_failed_title") }
    /// Shows it on the full screen
    internal static var screenWitlyCreateFullScreen: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_full_screen") }
    /// Make it move
    internal static var screenWitlyCreateIdeaMove: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_idea_move") }
    /// Bring this photo to life with small, natural movements
    internal static var screenWitlyCreateIdeaMovePrompt: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_idea_move_prompt") }
    /// Old painting
    internal static var screenWitlyCreateIdeaPainting: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_idea_painting") }
    /// Turn this into an old oil painting in a gold frame
    internal static var screenWitlyCreateIdeaPaintingPrompt: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_idea_painting_prompt") }
    /// What should Witly make?
    internal static var screenWitlyCreateIdeaPlaceholder: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_idea_placeholder") }
    /// In space
    internal static var screenWitlyCreateIdeaSpace: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_idea_space") }
    /// Put everyone in space suits, floating with the Earth behind them
    internal static var screenWitlyCreateIdeaSpacePrompt: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_idea_space_prompt") }
    /// What to make
    internal static var screenWitlyCreateKind: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_kind") }
    /// Picture
    internal static var screenWitlyCreateKindImage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_kind_image") }
    /// Video
    internal static var screenWitlyCreateKindVideo: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_kind_video") }
    /// Length
    internal static var screenWitlyCreateLength: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_length") }
    /// %1$d seconds
    internal static func screenWitlyCreateLengthSeconds(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_length_seconds", p1)
    }
    /// That's all for today
    internal static var screenWitlyCreateLimitTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_limit_title") }
    /// Made in %1$@
    internal static func screenWitlyCreateMadeIn(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_made_in", String(describing: p1))
    }
    /// Made with AI
    internal static var screenWitlyCreateMadeWithAi: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_made_with_ai") }
    /// Make picture
    internal static var screenWitlyCreateMakeImage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_make_image") }
    /// Make something
    internal static var screenWitlyCreateMakeSomething: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_make_something") }
    /// Make video
    internal static var screenWitlyCreateMakeVideo: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_make_video") }
    /// Making your picture
    internal static var screenWitlyCreateMakingImage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_making_image") }
    /// Usually under a minute. You can close this and come back.
    internal static var screenWitlyCreateMakingImageHint: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_making_image_hint") }
    /// Making your video
    internal static var screenWitlyCreateMakingVideo: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_making_video") }
    /// Usually about 3 minutes. You can close this and come back.
    internal static var screenWitlyCreateMakingVideoHint: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_making_video_hint") }
    /// This one couldn't be made. A different photo or description may work.
    internal static var screenWitlyCreateModelErrorMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_model_error_message") }
    /// No signal. Try again.
    internal static var screenWitlyCreateNoSignal: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_no_signal") }
    /// This costs more credits than you have left. A picture or a shorter video costs less.
    internal static var screenWitlyCreateOutOfCreditsMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_out_of_credits_message") }
    /// This costs more credits than you have left.
    internal static var screenWitlyCreateOutOfCreditsMessageImage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_out_of_credits_message_image") }
    /// Not enough AI credits
    internal static var screenWitlyCreateOutOfCreditsTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_out_of_credits_title") }
    /// Photos are kept for 24 hours. Add it again.
    internal static var screenWitlyCreatePhotoGone: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_gone") }
    /// This photo can’t be used
    internal static var screenWitlyCreatePhotoProblemTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_problem_title") }
    /// That photo is over 20 MB. Choose a smaller one.
    internal static var screenWitlyCreatePhotoTooLarge: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_too_large") }
    /// That photo is too long and thin. Crop it and try again.
    internal static var screenWitlyCreatePhotoTooNarrow: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_too_narrow") }
    /// That photo is too small. Choose a bigger one.
    internal static var screenWitlyCreatePhotoTooSmall: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_too_small") }
    /// That file can't be read. Choose another.
    internal static var screenWitlyCreatePhotoUnreadable: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_unreadable") }
    /// People who are happy with it. For a child, that means their parent or guardian agrees.
    internal static var screenWitlyCreatePhotoUsePeopleMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_use_people_message") }
    /// Who can be in them
    internal static var screenWitlyCreatePhotoUsePeopleTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_use_people_title") }
    /// Photos for 24 hours, and descriptions and what you make for 7 days. You can delete them sooner.
    internal static var screenWitlyCreatePhotoUseTimeMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_use_time_message") }
    /// How long Witly keeps them
    internal static var screenWitlyCreatePhotoUseTimeTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_use_time_title") }
    /// How this is used
    internal static var screenWitlyCreatePhotoUseTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_use_title") }
    /// Google checks photos and descriptions and makes pictures. Kuaishou makes videos. Everything reaches them through Replicate.
    internal static var screenWitlyCreatePhotoUseWhoMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_use_who_message") }
    /// Who sees them
    internal static var screenWitlyCreatePhotoUseWhoTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photo_use_who_title") }
    /// Optional, up to 4 photos
    internal static var screenWitlyCreatePhotosHintImage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photos_hint_image") }
    /// Optional, 1 photo. Videos have sound and take about 3 minutes.
    internal static var screenWitlyCreatePhotosHintVideo: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_photos_hint_video") }
    /// Tap to see it
    internal static var screenWitlyCreateReadyAction: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_ready_action") }
    /// Your picture is ready
    internal static var screenWitlyCreateReadyImage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_ready_image") }
    /// Your video is ready
    internal static var screenWitlyCreateReadyVideo: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_ready_video") }
    /// The company behind it
    internal static var screenWitlyCreateRefusedByModelMaker: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_by_model_maker") }
    /// Its filter flagged this as sensitive. It can be too careful, so other words may work.
    internal static var screenWitlyCreateRefusedByModelMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_by_model_message") }
    /// %1$@ said: "%2$@"
    internal static func screenWitlyCreateRefusedByModelSaid(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_by_model_said", String(describing: p1), String(describing: p2))
    }
    /// %1$@ wouldn't make this
    internal static func screenWitlyCreateRefusedByModelTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_by_model_title", String(describing: p1))
    }
    /// You could try
    internal static var screenWitlyCreateRefusedByModelTry: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_by_model_try") }
    /// Use this description
    internal static var screenWitlyCreateRefusedByModelUse: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_by_model_use") }
    /// This could fool people in a way that hurts someone. Try something more playful.
    internal static var screenWitlyCreateRefusedDeceptive: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_deceptive") }
    /// This could humiliate or upset someone. Try something kinder.
    internal static var screenWitlyCreateRefusedHarmful: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_harmful") }
    /// Try another photo or description.
    internal static var screenWitlyCreateRefusedOther: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_other") }
    /// Witly doesn't make sexual or revealing pictures of people.
    internal static var screenWitlyCreateRefusedSexual: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_sexual") }
    /// Witly can't make this one
    internal static var screenWitlyCreateRefusedTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_title") }
    /// Witly is stricter with pictures of anyone under 18. Try something else, or another photo.
    internal static var screenWitlyCreateRefusedUnderAge: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_refused_under_age") }
    /// Remove photo
    internal static var screenWitlyCreateRemovePhoto: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_remove_photo") }
    /// Witly can't add to your photos. You can allow it in Settings.
    internal static var screenWitlyCreateSaveNotAllowed: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_save_not_allowed") }
    /// Saved
    internal static var screenWitlyCreateSaved: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_saved") }
    /// Send to %1$@
    internal static func screenWitlyCreateSendTo(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_send_to", String(describing: p1))
    }
    /// Send to another chat
    internal static var screenWitlyCreateSendToAnotherChat: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_send_to_another_chat") }
    /// Shape
    internal static var screenWitlyCreateShape: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_shape") }
    /// Same as photo
    internal static var screenWitlyCreateShapeSame: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_shape_same") }
    /// Square
    internal static var screenWitlyCreateShapeSquare: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_shape_square") }
    /// Everyone in the photo agrees to this.
    internal static var screenWitlyCreateSheetAgreePhoto: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_agree_photo") }
    /// Confirm that everyone in the photo agrees.
    internal static var screenWitlyCreateSheetAgreePhotoMissing: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_agree_photo_missing") }
    /// Everyone in the photos agrees to this.
    internal static var screenWitlyCreateSheetAgreePhotos: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_agree_photos") }
    /// Confirm that everyone in the photos agrees.
    internal static var screenWitlyCreateSheetAgreePhotosMissing: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_agree_photos_missing") }
    /// It finished before you could stop it. It’s in Your creations.
    internal static var screenWitlyCreateSheetAlreadyMadeMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_already_made_message") }
    /// It finished before you could stop it, and it used AI credits. It’s in Your creations.
    internal static var screenWitlyCreateSheetAlreadyMadeMessageCharged: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_already_made_message_charged") }
    /// Already made
    internal static var screenWitlyCreateSheetAlreadyMadeTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_already_made_title") }
    /// You have
    internal static var screenWitlyCreateSheetBillHave: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_bill_have") }
    /// This uses at least a quarter of your credits.
    internal static var screenWitlyCreateSheetBillLargeShare: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_bill_large_share") }
    /// Left after
    internal static var screenWitlyCreateSheetBillLeft: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_bill_left") }
    /// You spend credits only when you tap Make.
    /// You choose whether to send it.
    internal static var screenWitlyCreateSheetBillNote: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_bill_note") }
    /// One %1$@
    internal static func screenWitlyCreateSheetBillOne(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_bill_one", String(describing: p1))
    }
    /// %1$@ seconds × %2$@
    internal static func screenWitlyCreateSheetBillSeconds(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_bill_seconds", String(describing: p1), String(describing: p2))
    }
    /// Short by
    internal static var screenWitlyCreateSheetBillShort: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_bill_short") }
    /// You need more credits to make this.
    internal static var screenWitlyCreateSheetBillTooFew: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_bill_too_few") }
    /// Wait a few seconds and try again. No credits were used.
    internal static var screenWitlyCreateSheetBusyMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_busy_message") }
    /// Witly is busy
    internal static var screenWitlyCreateSheetBusyTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_busy_title") }
    /// Change shape
    internal static var screenWitlyCreateSheetChangeShape: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_change_shape") }
    /// Shape and length
    internal static var screenWitlyCreateSheetChangeShapeAndLength: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_change_shape_and_length") }
    /// Choose a photo
    internal static var screenWitlyCreateSheetChoosePhoto: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_choose_photo") }
    /// Describe the %1$@
    internal static func screenWitlyCreateSheetDescribe(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_describe", String(describing: p1))
    }
    /// Describe the %1$@, or wait for an idea…
    internal static func screenWitlyCreateSheetDescribeOrWait(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_describe_or_wait", String(describing: p1))
    }
    /// Describe the %1$@…
    internal static func screenWitlyCreateSheetDescribePlaceholder(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_describe_placeholder", String(describing: p1))
    }
    /// Describe the %1$@.
    internal static func screenWitlyCreateSheetDescriptionMissing(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_description_missing", String(describing: p1))
    }
    /// Shorten the description to continue.
    internal static var screenWitlyCreateSheetDescriptionTooLong: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_description_too_long") }
    /// Your photo and description are still here. Try again or change them.
    internal static var screenWitlyCreateSheetFailedMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_failed_message") }
    /// Nothing was made
    internal static var screenWitlyCreateSheetFailedTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_failed_title") }
    /// From a photo
    internal static var screenWitlyCreateSheetFromPhoto: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_from_photo") }
    /// Not today
    internal static var screenWitlyCreateSheetIdeaCat: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_idea_cat") }
    /// Absolutely not
    internal static var screenWitlyCreateSheetIdeaCatLettering: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_idea_cat_lettering") }
    /// A grumpy cat that refuses to leave the sofa.
    internal static var screenWitlyCreateSheetIdeaCatScene: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_idea_cat_scene") }
    /// Idea filled in
    internal static var screenWitlyCreateSheetIdeaFilledIn: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_idea_filled_in") }
    /// That idea is gone.
    internal static var screenWitlyCreateSheetIdeaGone: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_idea_gone") }
    /// On my way
    internal static var screenWitlyCreateSheetIdeaSnail: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_idea_snail") }
    /// Five minutes away
    internal static var screenWitlyCreateSheetIdeaSnailLettering: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_idea_snail_lettering") }
    /// A snail racing down an empty motorway.
    internal static var screenWitlyCreateSheetIdeaSnailScene: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_idea_snail_scene") }
    /// Large share
    internal static var screenWitlyCreateSheetLargeShare: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_large_share") }
    /// Words on the meme
    internal static var screenWitlyCreateSheetLettering: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_lettering") }
    /// Add the words for the meme.
    internal static var screenWitlyCreateSheetLetteringMissing: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_lettering_missing") }
    /// Shorten the words on the meme.
    internal static var screenWitlyCreateSheetLetteringTooLong: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_lettering_too_long") }
    /// Looking…
    internal static var screenWitlyCreateSheetLooking: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_looking") }
    /// Looking for an idea
    internal static var screenWitlyCreateSheetLookingSpoken: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_looking_spoken") }
    /// Make
    internal static var screenWitlyCreateSheetMake: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_make") }
    /// Your meme didn’t load. This starts from your words.
    internal static var screenWitlyCreateSheetMemeMissing: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_meme_missing") }
    /// Your meme didn’t load.
    internal static var screenWitlyCreateSheetMemeMissingNoWords: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_meme_missing_no_words") }
    /// Your request may have gone through. Trying again won’t make it twice.
    internal static var screenWitlyCreateSheetNoAnswerMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_no_answer_message") }
    /// Reply ideas and Ask Witly share the same balance.
    internal static var screenWitlyCreateSheetNoCreditsMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_no_credits_message") }
    /// Out of AI credits
    internal static var screenWitlyCreateSheetNoCreditsTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_no_credits_title") }
    /// No signal
    internal static var screenWitlyCreateSheetNoSignal: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_no_signal") }
    /// It may still be made and use AI credits. Look in Your creations.
    internal static var screenWitlyCreateSheetNotCancelledMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_not_cancelled_message") }
    /// Couldn’t stop it
    internal static var screenWitlyCreateSheetNotCancelledTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_not_cancelled_title") }
    /// No idea this time. What’s yours?
    internal static var screenWitlyCreateSheetNothingFound: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_nothing_found") }
    /// %1$@ options
    internal static func screenWitlyCreateSheetOptions(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_options", String(describing: p1))
    }
    /// %1$d photos
    internal static func screenWitlyCreateSheetPhotoCount(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_photo_count", p1)
    }
    /// Your photo didn’t load. Add it again to use it.
    internal static var screenWitlyCreateSheetPhotoMissing: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_photo_missing") }
    /// Your own photo didn’t load. This starts from the finished picture.
    internal static var screenWitlyCreateSheetPhotoReplaced: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_photo_replaced") }
    /// Photo shape
    internal static var screenWitlyCreateSheetPhotoShape: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_photo_shape") }
    /// Your photo and words go to the provider.
    internal static var screenWitlyCreateSheetPhotoShared: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_photo_shared") }
    /// Some photos didn’t load. Add them again to use them.
    internal static var screenWitlyCreateSheetPhotosMissing: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_photos_missing") }
    /// Your own photos didn’t load. This starts from the finished picture.
    internal static var screenWitlyCreateSheetPhotosReplaced: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_photos_replaced") }
    /// Your picture didn’t load. This starts from your words.
    internal static var screenWitlyCreateSheetPictureMissing: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_picture_missing") }
    /// Your picture didn’t load.
    internal static var screenWitlyCreateSheetPictureMissingNoWords: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_picture_missing_no_words") }
    /// Popular memes and GIFs
    internal static var screenWitlyCreateSheetPopular: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_popular") }
    /// Popular
    internal static var screenWitlyCreateSheetPopularShort: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_popular_short") }
    /// The price changed to %1$@ credits. Nothing was used.
    internal static func screenWitlyCreateSheetPriceChanged(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_price_changed", String(describing: p1))
    }
    /// Show credit details
    internal static var screenWitlyCreateSheetPriceHint: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_price_hint") }
    /// Add a scene and the words for the meme.
    internal static var screenWitlyCreateSheetSceneAndLetteringMissing: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_scene_and_lettering_missing") }
    /// Describe the scene for the meme.
    internal static var screenWitlyCreateSheetSceneMissing: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_scene_missing") }
    /// Add a scene, or keep the photo as it is…
    internal static var screenWitlyCreateSheetSceneOrKeepPhoto: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_scene_or_keep_photo") }
    /// %1$d sec
    internal static func screenWitlyCreateSheetSeconds(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_seconds", p1)
    }
    /// The video follows your photo’s shape.
    internal static var screenWitlyCreateSheetShapeOfPhoto: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_shape_of_photo") }
    /// Tall
    internal static var screenWitlyCreateSheetShapeTall: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_shape_tall") }
    /// Wide
    internal static var screenWitlyCreateSheetShapeWide: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_shape_wide") }
    /// Short by %1$@
    internal static func screenWitlyCreateSheetShort(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_short", String(describing: p1))
    }
    /// %1$@ · %2$@ credits
    internal static func screenWitlyCreateSheetSum(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_sum", String(describing: p1), String(describing: p2))
    }
    /// %1$@ seconds × %2$@ credits
    internal static func screenWitlyCreateSheetSumSeconds(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_sum_seconds", String(describing: p1), String(describing: p2))
    }
    /// Make a %1$@
    internal static func screenWitlyCreateSheetTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_title", String(describing: p1))
    }
    /// Pictures and videos can’t be made at the moment. Try again later.
    internal static var screenWitlyCreateSheetUnavailableMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_unavailable_message") }
    /// Who gets my photos?
    internal static var screenWitlyCreateSheetWho: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_who") }
    /// Your words go to the provider.
    internal static var screenWitlyCreateSheetWordsShared: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_sheet_words_shared") }
    /// This took too long, so Witly stopped. Try again.
    internal static var screenWitlyCreateTimeoutMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_timeout_message") }
    /// Create
    internal static var screenWitlyCreateTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_title") }
    /// Witly can't make any more today. Try again tomorrow.
    internal static var screenWitlyCreateTotalLimitMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_total_limit_message") }
    /// Pictures and videos can't be made at the moment. Try again later.
    internal static var screenWitlyCreateUnavailableMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_unavailable_message") }
    /// Not available right now
    internal static var screenWitlyCreateUnavailableTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_create_unavailable_title") }
    /// Tap to edit your description.
    internal static var screenWitlyCreationsCardEdit: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_card_edit") }
    /// You can keep chatting.
    internal static var screenWitlyCreationsCardKeepChatting: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_card_keep_chatting") }
    /// Making your %1$@…
    internal static func screenWitlyCreationsCardMaking(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_card_making", String(describing: p1))
    }
    /// Tap to preview
    internal static var screenWitlyCreationsCardPreview: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_card_preview") }
    /// %1$@ ready
    internal static func screenWitlyCreationsCardReady(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_card_ready", String(describing: p1))
    }
    /// %1$d ready · %2$d making
    internal static func screenWitlyCreationsCardSeveralBoth(_ p1: Int, _ p2: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_card_several_both", p1, p2)
    }
    /// Making %1$d
    internal static func screenWitlyCreationsCardSeveralMaking(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_card_several_making", p1)
    }
    /// %1$d ready
    internal static func screenWitlyCreationsCardSeveralReady(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_card_several_ready", p1)
    }
    /// Saved or sent copies stay where they are.
    internal static var screenWitlyCreationsDeleteMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_delete_message") }
    /// Delete this for good?
    internal static var screenWitlyCreationsDeleteTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_delete_title") }
    /// Edit description
    internal static var screenWitlyCreationsEdit: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_edit") }
    /// Make one
    internal static var screenWitlyCreationsEmptyAction: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_empty_action") }
    /// Pictures and videos you make stay here for 7 days.
    internal static var screenWitlyCreationsEmptyMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_empty_message") }
    /// Nothing here yet
    internal static var screenWitlyCreationsEmptyTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_empty_title") }
    /// Couldn't load your creations
    internal static var screenWitlyCreationsFailedTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_failed_title") }
    /// Made for this chat only.
    internal static var screenWitlyCreationsForThisChat: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_for_this_chat") }
    /// Goes today
    internal static var screenWitlyCreationsGoesToday: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_goes_today") }
    /// Goes tomorrow
    internal static var screenWitlyCreationsGoesTomorrow: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_goes_tomorrow") }
    /// Gone %1$@
    internal static func screenWitlyCreationsGone(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_gone", String(describing: p1))
    }
    /// Gone in %1$d days
    internal static func screenWitlyCreationsGoneDays(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_gone_days", p1)
    }
    /// Gone today
    internal static var screenWitlyCreationsGoneToday: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_gone_today") }
    /// Gone tomorrow
    internal static var screenWitlyCreationsGoneTomorrow: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_gone_tomorrow") }
    /// Just made
    internal static var screenWitlyCreationsJustMade: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_just_made") }
    /// Meme
    internal static var screenWitlyCreationsKindMeme: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_kind_meme") }
    /// Picture
    internal static var screenWitlyCreationsKindPicture: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_kind_picture") }
    /// %1$@ left
    internal static func screenWitlyCreationsLeft(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_left", String(describing: p1))
    }
    /// %1$@ credits left now
    internal static func screenWitlyCreationsLeftNow(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_left_now", String(describing: p1))
    }
    /// Make another
    internal static var screenWitlyCreationsMakeAnother: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_make_another") }
    /// Make
    internal static var screenWitlyCreationsMakePageTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_make_page_title") }
    /// Make a video
    internal static var screenWitlyCreationsMakeVideo: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_make_video") }
    /// Making picture
    internal static var screenWitlyCreationsMakingImage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_making_image") }
    /// Usually under a minute. You can come back later.
    internal static var screenWitlyCreationsMakingPictureHint: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_making_picture_hint") }
    /// Making video
    internal static var screenWitlyCreationsMakingVideo: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_making_video") }
    /// Usually about 3 minutes. You can come back later.
    internal static var screenWitlyCreationsMakingVideoHint: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_making_video_hint") }
    /// Kept for 7 days. Save the ones you like.
    internal static var screenWitlyCreationsMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_message") }
    /// Uses more credits
    internal static var screenWitlyCreationsMoreCredits: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_more_credits") }
    /// Your pictures and videos stay here for 7 days.
    internal static var screenWitlyCreationsNoneMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_none_message") }
    /// No creations yet
    internal static var screenWitlyCreationsNoneTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_none_title") }
    /// Your creation
    internal static var screenWitlyCreationsOneTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_one_title") }
    /// How was it?
    internal static var screenWitlyCreationsRating: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_rating") }
    /// Good
    internal static var screenWitlyCreationsRatingGood: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_rating_good") }
    /// Not funny
    internal static var screenWitlyCreationsRatingNotFunny: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_rating_not_funny") }
    /// Send to a chat
    internal static var screenWitlyCreationsSendToAChat: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_send_to_a_chat") }
    /// Still making your %1$@
    internal static func screenWitlyCreationsStillMaking(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_still_making", String(describing: p1))
    }
    /// Stop making
    internal static var screenWitlyCreationsStop: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_stop") }
    /// Keep going
    internal static var screenWitlyCreationsStopKeep: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_stop_keep") }
    /// This attempt still counts towards the daily limit.
    internal static var screenWitlyCreationsStopMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_stop_message") }
    /// Stop making this %1$@?
    internal static func screenWitlyCreationsStopTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_stop_title", String(describing: p1))
    }
    /// Failed
    internal static var screenWitlyCreationsTabFailed: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_tab_failed") }
    /// Making
    internal static var screenWitlyCreationsTabMaking: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_tab_making") }
    /// Ready
    internal static var screenWitlyCreationsTabReady: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_tab_ready") }
    /// This week
    internal static var screenWitlyCreationsThisWeek: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_this_week") }
    /// Your creations
    internal static var screenWitlyCreationsTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_title") }
    /// Used %1$@ credits
    internal static func screenWitlyCreationsUsed(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_creations_used", String(describing: p1))
    }
    /// Nothing was made, try again in Make
    internal static var screenWitlyMakingFailedLabel: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_making_failed_label") }
    /// %1$@, open in Make
    internal static func screenWitlyMakingOpen(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_making_open", String(describing: p1))
    }
    /// %1$@, open Your creations
    internal static func screenWitlyMakingOpenAll(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_making_open_all", String(describing: p1))
    }
    /// Show in full
    internal static var screenWitlyMakingShowInFull: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_making_show_in_full") }
    /// Making your %1$@
    internal static func screenWitlyMakingTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_making_title", String(describing: p1))
    }
    /// Clear search
    internal static var screenWitlyPopularClear: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_clear") }
    /// Collapse
    internal static var screenWitlyPopularCollapse: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_collapse") }
    /// Expand
    internal static var screenWitlyPopularExpand: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_expand") }
    /// That didn’t work
    internal static var screenWitlyPopularFailed: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_failed") }
    /// GIF
    internal static var screenWitlyPopularGif: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_gif") }
    /// GIFs
    internal static var screenWitlyPopularGifs: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_gifs") }
    /// Try KLIPY again later.
    internal static var screenWitlyPopularLimitMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_limit_message") }
    /// Limit reached
    internal static var screenWitlyPopularLimitTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_limit_title") }
    /// Loading more…
    internal static var screenWitlyPopularLoadingMore: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_loading_more") }
    /// Memes
    internal static var screenWitlyPopularMemes: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_memes") }
    /// Try different words or clear the search.
    internal static var screenWitlyPopularNoneMessage: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_none_message") }
    /// Nothing found
    internal static var screenWitlyPopularNoneTitle: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_none_title") }
    /// Preview %1$@
    internal static func screenWitlyPopularPreview(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_preview", String(describing: p1))
    }
    /// Haha
    internal static var screenWitlyPopularQuickHaha: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_quick_haha") }
    /// Hi
    internal static var screenWitlyPopularQuickHi: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_quick_hi") }
    /// Love
    internal static var screenWitlyPopularQuickLove: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_quick_love") }
    /// No
    internal static var screenWitlyPopularQuickNo: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_quick_no") }
    /// Sad
    internal static var screenWitlyPopularQuickSad: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_quick_sad") }
    /// Thanks
    internal static var screenWitlyPopularQuickThanks: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_quick_thanks") }
    /// Wow
    internal static var screenWitlyPopularQuickWow: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_quick_wow") }
    /// Yes
    internal static var screenWitlyPopularQuickYes: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_quick_yes") }
    /// Report to KLIPY
    internal static var screenWitlyPopularReport: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_report") }
    /// Report this GIF?
    internal static var screenWitlyPopularReportGif: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_report_gif") }
    /// Report this meme?
    internal static var screenWitlyPopularReportMeme: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_report_meme") }
    /// Reported to KLIPY
    internal static var screenWitlyPopularReported: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_reported") }
    /// Search KLIPY
    internal static var screenWitlyPopularSearch: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_search") }
    /// Searching…
    internal static var screenWitlyPopularSearching: String { return UntranslatedL10n.tr("UntranslatedMake", "screen_witly_popular_searching") }
    /// Just a sec…
    internal static var screenWitlyConnectBusy: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_busy") }
    /// Pairing code copied
    internal static var screenWitlyConnectCodeCopiedAnnouncement: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_code_copied_announcement") }
    /// Copy WhatsApp pairing code
    internal static var screenWitlyConnectCodeCopyLabel: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_code_copy_label") }
    /// No alert? In WhatsApp, go to Linked devices, Link device, then “Link with phone number instead”.
    internal static var screenWitlyConnectCodeNoAlert: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_code_no_alert") }
    /// Tap the alert
    internal static var screenWitlyConnectCodeStepAlert: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_code_step_alert") }
    /// Enter this code
    internal static var screenWitlyConnectCodeStepEnter: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_code_step_enter") }
    /// Check your phone for a WhatsApp alert
    internal static var screenWitlyConnectCodeTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_code_title") }
    /// Waiting for your phone…
    internal static var screenWitlyConnectCodeWaiting: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_code_waiting") }
    /// Take me to my chats
    internal static var screenWitlyConnectConnectedFinish: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_connected_finish") }
    /// %1$@ is connected!
    internal static func screenWitlyConnectConnectedTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_connected_title", String(describing: p1))
    }
    /// Copied
    internal static var screenWitlyConnectCopied: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_copied") }
    /// Copy code
    internal static var screenWitlyConnectCopyCode: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_copy_code") }
    /// Country code
    internal static var screenWitlyConnectCountryCode: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_country_code") }
    /// Witly couldn’t finish the login. Check your internet connection and try again in a moment.
    internal static var screenWitlyConnectErrorUnfinished: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_error_unfinished") }
    /// That didn’t work
    internal static var screenWitlyConnectFailedTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_failed_title") }
    /// Open Instagram on your phone and approve this login attempt.
    internal static var screenWitlyConnectInstagramApproveMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_approve_message") }
    /// Approve the login on Instagram
    internal static var screenWitlyConnectInstagramApproveTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_approve_title") }
    /// Waiting for you…
    internal static var screenWitlyConnectInstagramApproveWaiting: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_approve_waiting") }
    /// Open the check again
    internal static var screenWitlyConnectInstagramCheckAgain: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_check_again") }
    /// Finish the check on Instagram
    internal static var screenWitlyConnectInstagramCheckTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_check_title") }
    /// Use your Instagram username and password. Your password goes to Instagram through Witly’s server and isn’t saved. Our server stays signed in until you remove Instagram from Witly.
    internal static var screenWitlyConnectInstagramMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_message") }
    /// Password
    internal static var screenWitlyConnectInstagramPassword: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_password") }
    /// Log in to Instagram
    internal static var screenWitlyConnectInstagramTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_title") }
    /// Username or email
    internal static var screenWitlyConnectInstagramUsername: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_username") }
    /// Instagram needs one more thing to finish logging you in.
    internal static var screenWitlyConnectInstagramVerifyMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_verify_message") }
    /// Verify it’s you
    internal static var screenWitlyConnectInstagramVerifyTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_instagram_verify_title") }
    /// Enter the number linked to your WhatsApp account. You’ll get a code to confirm it’s you.
    internal static var screenWitlyConnectNumberMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_number_message") }
    /// Send me a code
    internal static var screenWitlyConnectNumberSend: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_number_send") }
    /// What’s your WhatsApp number?
    internal static var screenWitlyConnectNumberTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_number_title") }
    /// Phone number
    internal static var screenWitlyConnectPhoneNumber: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_phone_number") }
    /// Connect
    internal static var screenWitlyConnectPickerButton: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_picker_button") }
    /// Connect %1$@
    internal static func screenWitlyConnectPickerButtonLabel(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_picker_button_label", String(describing: p1))
    }
    /// Log in with your account
    internal static var screenWitlyConnectPickerInstagram: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_picker_instagram") }
    /// Your chats will appear in Witly. You can add more later.
    internal static var screenWitlyConnectPickerMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_picker_message") }
    /// Skip for now
    internal static var screenWitlyConnectPickerSkip: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_picker_skip") }
    /// Sign in to your workspace
    internal static var screenWitlyConnectPickerSlack: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_picker_slack") }
    /// Link with a code
    internal static var screenWitlyConnectPickerWhatsapp: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_picker_whatsapp") }
    /// Here’s what you’ll do next.
    internal static var screenWitlyConnectReadyMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_ready_message") }
    /// %1$@ is ready
    internal static func screenWitlyConnectReadyTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_ready_title", String(describing: p1))
    }
    /// Tap the alert from WhatsApp
    internal static var screenWitlyConnectStepAlert: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_step_alert") }
    /// Enter the code we give you
    internal static var screenWitlyConnectStepCode: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_step_code") }
    /// Type in your WhatsApp number
    internal static var screenWitlyConnectStepNumber: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_step_number") }
    /// We’re preparing your connection. Here’s what you’ll do next.
    internal static var screenWitlyConnectStepsMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_steps_message") }
    /// How connecting WhatsApp works
    internal static var screenWitlyConnectStepsTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_connect_steps_title") }
    /// Your diagnostics weren't sent. Check your connection and try again, or skip it. Nothing else was shared.
    internal static var screenWitlyDiagnosticsNotSentMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_diagnostics_not_sent_message") }
    /// Diagnostics not sent
    internal static var screenWitlyDiagnosticsNotSentTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_diagnostics_not_sent_title") }
    /// We can send one report to help us fix this. It contains only the step that failed, an error category, the app build, how long the attempt took and the time. It never includes your email, phone number, password, codes, messages or account details. Nothing is sent unless you choose to share.
    internal static var screenWitlyDiagnosticsOfferMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_diagnostics_offer_message") }
    /// Share diagnostics?
    internal static var screenWitlyDiagnosticsOfferTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_diagnostics_offer_title") }
    /// Thanks, the report was sent.
    internal static var screenWitlyDiagnosticsSentMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_diagnostics_sent_message") }
    /// Diagnostics sent
    internal static var screenWitlyDiagnosticsSentTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_diagnostics_sent_title") }
    /// Share diagnostics
    internal static var screenWitlyDiagnosticsShare: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_diagnostics_share") }
    /// Ask again
    internal static var screenWitlyEmojiCheckAskAgain: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_ask_again") }
    /// The device wasn’t confirmed. Try again, and if they’re different again, don’t confirm it.
    internal static var screenWitlyEmojiCheckDifferentMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_different_message") }
    /// The emoji didn’t match
    internal static var screenWitlyEmojiCheckDifferentTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_different_title") }
    /// The device wasn’t confirmed. Keep Witly open on both devices, then try again.
    internal static var screenWitlyEmojiCheckFailedMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_failed_message") }
    /// Nothing was confirmed. Try again when you’re both in Witly.
    internal static var screenWitlyEmojiCheckFailedPersonMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_failed_person_message") }
    /// That didn’t work
    internal static var screenWitlyEmojiCheckFailedTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_failed_title") }
    /// Nothing there? Unlock your other device and open Witly. If it still doesn’t show, ask again.
    internal static var screenWitlyEmojiCheckNoAnswerDeviceMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_no_answer_device_message") }
    /// Nothing there for %1$@? Ask them to open Witly. If it still doesn’t show, ask again.
    internal static func screenWitlyEmojiCheckNoAnswerPersonMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_no_answer_person_message", String(describing: p1))
    }
    /// Nothing there for them? Ask them to open Witly. If it still doesn’t show, ask again.
    internal static var screenWitlyEmojiCheckNoAnswerPersonUnknownMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_no_answer_person_unknown_message") }
    /// Open Witly there and accept the request.
    internal static var screenWitlyEmojiCheckWaitingDeviceMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_waiting_device_message") }
    /// Check your other device
    internal static var screenWitlyEmojiCheckWaitingDeviceTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_waiting_device_title") }
    /// Ask them to open Witly and accept the request.
    internal static var screenWitlyEmojiCheckWaitingPersonMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_waiting_person_message") }
    /// Waiting for %1$@…
    internal static func screenWitlyEmojiCheckWaitingPersonTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_emoji_check_waiting_person_title", String(describing: p1))
    }
    /// Instagram didn’t let this login through. Please log in again.
    internal static var screenWitlyInstagramErrorNotApproved: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_instagram_error_not_approved") }
    /// Log in
    internal static var screenWitlyInstagramLogIn: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_instagram_log_in") }
    /// Skip for now
    internal static var screenWitlyInstagramSkip: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_instagram_skip") }
    /// This only takes a moment.
    internal static var screenWitlyPreparingMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_preparing_message") }
    /// Getting %1$@ ready…
    internal static func screenWitlyPreparingTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_preparing_title", String(describing: p1))
    }
    /// This can take a few minutes. After that, you can create a new one.
    internal static var screenWitlySetupDeletingMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_deleting_message") }
    /// This account is being deleted
    internal static var screenWitlySetupDeletingTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_deleting_title") }
    /// Your account is safe. Try again in a moment.
    internal static var screenWitlySetupFailedMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_failed_message") }
    /// Setup didn’t finish
    internal static var screenWitlySetupFailedTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_failed_title") }
    /// You can log in again at any time.
    internal static var screenWitlySetupLogOutMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_log_out_message") }
    /// Log out?
    internal static var screenWitlySetupLogOutTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_log_out_title") }
    /// Witly can’t connect right now. Nothing is lost, and setup carries on by itself once it can.
    internal static var screenWitlySetupPausedMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_paused_message") }
    /// Setup is paused
    internal static var screenWitlySetupPausedTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_paused_title") }
    /// This is taking longer than usual.
    internal static var screenWitlySetupSlow: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_slow") }
    /// Setting up your Witly…
    internal static var screenWitlySetupTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_setup_title") }
    /// Your Witly sign-in has ended. Your chats are still on this iPad, and nothing has changed. Sign in so Witly can check your account.
    internal static var screenWitlySignInAgainMessageIpad: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_again_message_ipad") }
    /// Your Witly sign-in has ended. Your chats are still on this iPhone, and nothing has changed. Sign in so Witly can check your account.
    internal static var screenWitlySignInAgainMessageIphone: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_again_message_iphone") }
    /// The chats on this iPad belong to another Witly account. Sign in the way you did for that one. Nothing has changed.
    internal static var screenWitlySignInAgainOtherMessageIpad: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_again_other_message_ipad") }
    /// The chats on this iPhone belong to another Witly account. Sign in the way you did for that one. Nothing has changed.
    internal static var screenWitlySignInAgainOtherMessageIphone: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_again_other_message_iphone") }
    /// That’s a different account
    internal static var screenWitlySignInAgainOtherTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_again_other_title") }
    /// Sign in again
    internal static var screenWitlySignInAgainTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_again_title") }
    /// Enter code
    internal static var screenWitlySignInCodeHint: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_code_hint") }
    /// Use a code instead
    internal static var screenWitlySignInCodeInstead: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_code_instead") }
    /// We sent a code to %1$@
    internal static func screenWitlySignInCodeMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_code_message", String(describing: p1))
    }
    /// Enter your code
    internal static var screenWitlySignInCodeTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_code_title") }
    /// Email
    internal static var screenWitlySignInEmailField: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_email_field") }
    /// Email & password
    internal static var screenWitlySignInEmailTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_email_title") }
    /// Witly can’t connect right now. Check your internet connection and try again.
    internal static var screenWitlySignInNoConnection: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_no_connection") }
    /// Mobile number
    internal static var screenWitlySignInPhoneChoice: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_phone_choice") }
    /// Phone
    internal static var screenWitlySignInPhoneField: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_phone_field") }
    /// +1 555 555 5555
    internal static var screenWitlySignInPhoneHint: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_phone_hint") }
    /// Your phone number
    internal static var screenWitlySignInPhoneTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_phone_title") }
    /// Resend code
    internal static var screenWitlySignInResendCode: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_resend_code") }
    /// %1$@ isn’t available yet
    internal static func screenWitlySignInUnavailableTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_in_unavailable_title", String(describing: p1))
    }
    /// We couldn’t create an account with this email. If you’ve used Witly before, sign in instead.
    internal static var screenWitlySignUpEmailRefused: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_email_refused") }
    /// We sent a confirmation link to %1$@. Follow it to finish creating your account, then come back here and sign in.
    internal static func screenWitlySignUpEmailSentMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_email_sent_message", String(describing: p1))
    }
    /// Check your email
    internal static var screenWitlySignUpEmailSentTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_email_sent_title") }
    /// No email? Check your spam folder. If you’ve used Witly before, sign in instead.
    internal static var screenWitlySignUpNoEmail: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_no_email") }
    /// At least 8 characters
    internal static var screenWitlySignUpPasswordHint: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_password_hint") }
    /// Password
    internal static var screenWitlySignUpPasswordTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_password_title") }
    /// That password is too long. Use 72 characters or fewer.
    internal static var screenWitlySignUpPasswordTooLong: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_password_too_long") }
    /// That password is too long. Accents and emoji count extra, so try a shorter one.
    internal static var screenWitlySignUpPasswordTooManyBytes: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_password_too_many_bytes") }
    /// That password is too easy to guess. Try a longer one that you don’t use anywhere else.
    internal static var screenWitlySignUpPasswordWeak: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_password_weak") }
    /// Sign in
    internal static var screenWitlySignUpSignInInstead: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_sign_in_instead") }
    /// We can’t send another email right now. One may already be on its way, so check your inbox and your spam folder. If nothing’s there, try again in an hour.
    internal static var screenWitlySignUpTooManyEmails: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_sign_up_too_many_emails") }
    /// Signing in with a provider or a browser check can't be finished in the app. Your existing chats and connections aren't affected.
    internal static var screenWitlySlackBrowserRequiredMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_browser_required_message") }
    /// Slack needs a sign-in step Witly can't do yet
    internal static var screenWitlySlackBrowserRequiredTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_browser_required_title") }
    /// Start Slack check
    internal static var screenWitlySlackCaptchaButton: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_captcha_button") }
    /// Couldn't complete the Slack check. Try again.
    internal static var screenWitlySlackCaptchaFailed: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_captcha_failed") }
    /// Before Slack emails you a code, it asks for a human check provided by Slack and Google reCAPTCHA. Only its pass result is sent on to request your code. Nothing is sent until you finish the check.
    internal static var screenWitlySlackCaptchaMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_captcha_message") }
    /// Slack check
    internal static var screenWitlySlackCaptchaSheetTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_captcha_sheet_title") }
    /// Slack needs a quick check
    internal static var screenWitlySlackCaptchaTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_captcha_title") }
    /// Enter the code Slack emailed you. It has six letters or numbers.
    internal static var screenWitlySlackCodeMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_code_message") }
    /// Email code
    internal static var screenWitlySlackCodePlaceholder: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_code_placeholder") }
    /// Check your email
    internal static var screenWitlySlackCodeTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_code_title") }
    /// Enter the email address you use for Slack. Slack will email you a code.
    internal static var screenWitlySlackEmailMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_email_message") }
    /// Email address
    internal static var screenWitlySlackEmailPlaceholder: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_email_placeholder") }
    /// Email me a code
    internal static var screenWitlySlackEmailSubmit: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_email_submit") }
    /// Sign in to Slack
    internal static var screenWitlySlackEmailTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_email_title") }
    /// Slack didn't accept that check or it expired. Start a new check when you're ready. Nothing is retried automatically.
    internal static var screenWitlySlackErrorCaptchaRejected: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_captcha_rejected") }
    /// Enter the six-character code from the email.
    internal static var screenWitlySlackErrorCodeInvalid: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_code_invalid") }
    /// That code didn't work or has expired.
    internal static var screenWitlySlackErrorCodeRejected: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_code_rejected") }
    /// This device isn't ready for Slack sign-in yet. Try again in a moment.
    internal static var screenWitlySlackErrorDeviceNotReady: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_device_not_ready") }
    /// Enter a valid email address.
    internal static var screenWitlySlackErrorEmailInvalid: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_email_invalid") }
    /// Slack didn't accept that email address. Check it and try again.
    internal static var screenWitlySlackErrorEmailRejected: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_email_rejected") }
    /// We couldn't confirm that request. An email may already be on its way. Check your inbox, or try again.
    internal static var screenWitlySlackErrorEmailUnconfirmed: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_email_unconfirmed") }
    /// Finishing secure setup on this device. Try again in a moment.
    internal static var screenWitlySlackErrorEncryptionNotReady: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_encryption_not_ready") }
    /// This sign-in expired. Start over to get a new code.
    internal static var screenWitlySlackErrorExpired: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_expired") }
    /// This sign-in was interrupted. Start over to continue.
    internal static var screenWitlySlackErrorInterrupted: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_interrupted") }
    /// Enter the 6-digit code.
    internal static var screenWitlySlackErrorMfaInvalid: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_mfa_invalid") }
    /// That code didn't work. Check it and try again.
    internal static var screenWitlySlackErrorMfaRejected: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_mfa_rejected") }
    /// Slack hasn't confirmed the connection yet. Check Connected apps again soon.
    internal static var screenWitlySlackErrorNotConfirmed: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_not_confirmed") }
    /// Slack is limiting attempts right now. Wait a few minutes, then try again.
    internal static var screenWitlySlackErrorRateLimited: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_rate_limited") }
    /// Couldn't set up the Slack connection. Please try again.
    internal static var screenWitlySlackErrorSetup: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_setup") }
    /// Too many incorrect codes. Start over to get a new code.
    internal static var screenWitlySlackErrorTooManyAttempts: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_too_many_attempts") }
    /// Couldn't reach Slack. Try again. This won't send another code.
    internal static var screenWitlySlackErrorUnavailable: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_unavailable") }
    /// Wait a moment before trying again.
    internal static var screenWitlySlackErrorWait: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_wait") }
    /// Couldn't choose that workspace. Try again.
    internal static var screenWitlySlackErrorWorkspaceRejected: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_error_workspace_rejected") }
    /// Enter the 6-digit code from your authenticator app.
    internal static var screenWitlySlackMfaMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_mfa_message") }
    /// 6-digit code
    internal static var screenWitlySlackMfaPlaceholder: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_mfa_placeholder") }
    /// Two-step verification
    internal static var screenWitlySlackMfaTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_mfa_title") }
    /// Start over
    internal static var screenWitlySlackStartOver: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_start_over") }
    /// We’ll email a new code.
    internal static var screenWitlySlackStartOverConfirmMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_start_over_confirm_message") }
    /// Start over?
    internal static var screenWitlySlackStartOverConfirmTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_start_over_confirm_title") }
    /// Email sign-in for Slack isn't available right now. Please try again later.
    internal static var screenWitlySlackUnavailableMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_unavailable_message") }
    /// Slack sign-in isn't available
    internal static var screenWitlySlackUnavailableTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_unavailable_title") }
    /// Pick the Slack workspace to connect.
    internal static var screenWitlySlackWorkspaceMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_workspace_message") }
    /// Choose a workspace
    internal static var screenWitlySlackWorkspaceTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_slack_workspace_title") }
    /// Witly
    internal static var screenWitlyWelcomeBarTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_welcome_bar_title") }
    /// Get started
    internal static var screenWitlyWelcomeGetStarted: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_welcome_get_started") }
    /// All your chats in one place. Lines when you’re stuck.
    internal static var screenWitlyWelcomeMessage: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_welcome_message") }
    /// Already have an account? Sign in
    internal static var screenWitlyWelcomeSignIn: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_welcome_sign_in") }
    /// Say it with a wink.
    internal static var screenWitlyWelcomeTitle: String { return UntranslatedL10n.tr("UntranslatedOnboarding", "screen_witly_welcome_title") }
    /// You’ve used all your AI credits for now.
    internal static var screenWitlyAccountCreditsExhausted: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_credits_exhausted") }
    /// Used for reply ideas, Ask Witly, and making pictures and videos.
    internal static var screenWitlyAccountCreditsFooter: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_credits_footer") }
    /// You don’t have any AI credits yet.
    internal static var screenWitlyAccountCreditsNoAllocation: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_credits_no_allocation") }
    /// %1$d%% left
    internal static func screenWitlyAccountCreditsPercentRemaining(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_credits_percent_remaining", p1)
    }
    /// %1$@ of %2$@ left
    internal static func screenWitlyAccountCreditsRemaining(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_credits_remaining", String(describing: p1), String(describing: p2))
    }
    /// AI credits
    internal static var screenWitlyAccountCreditsSectionTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_credits_section_title") }
    /// Your credit balance isn’t available right now.
    internal static var screenWitlyAccountCreditsUnavailable: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_credits_unavailable") }
    /// Code
    internal static var screenWitlyAccountDeletionCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_code") }
    /// Confirm deletion
    internal static var screenWitlyAccountDeletionConfirmHeader: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_confirm_header") }
    /// Type DELETE to confirm that you understand this action cannot be undone.
    internal static var screenWitlyAccountDeletionConfirmMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_confirm_message") }
    /// Type DELETE
    internal static var screenWitlyAccountDeletionConfirmPlaceholder: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_confirm_placeholder") }
    /// Delete account
    internal static var screenWitlyAccountDeletionDeleteButton: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_delete_button") }
    /// Go to the start page
    internal static var screenWitlyAccountDeletionDeletedButton: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_deleted_button") }
    /// Your account is deleted
    internal static var screenWitlyAccountDeletionDeletedTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_deleted_title") }
    /// Deleting your account…
    internal static var screenWitlyAccountDeletionDeleting: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_deleting") }
    /// This can take a minute.
    internal static var screenWitlyAccountDeletionDeletingMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_deleting_message") }
    /// This confirmation expired or is no longer valid. Nothing was deleted. Start again to continue.
    internal static var screenWitlyAccountDeletionErrorChallengeExpired: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_challenge_expired") }
    /// Account deletion checks are temporarily unavailable. Nothing was changed. Try again later.
    internal static var screenWitlyAccountDeletionErrorChallengeUnavailable: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_challenge_unavailable") }
    /// That sign-in belongs to a different account. Use the sign-in method for this account. Nothing was changed.
    internal static var screenWitlyAccountDeletionErrorDifferentAccount: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_different_account") }
    /// We need a fresh sign-in to continue. Confirm it’s you again.
    internal static var screenWitlyAccountDeletionErrorFreshAuthRequired: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_fresh_auth_required") }
    /// That sign-in couldn’t be used to confirm this deletion. Confirm it’s you again.
    internal static var screenWitlyAccountDeletionErrorInvalidSessionClaims: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_invalid_session_claims") }
    /// We couldn’t reach Witly. Nothing was changed. Try again.
    internal static var screenWitlyAccountDeletionErrorNetwork: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_network") }
    /// Your session has expired. Sign in again to continue. Nothing was changed.
    internal static var screenWitlyAccountDeletionErrorNotSignedIn: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_not_signed_in") }
    /// That didn’t work. Check your details and try again.
    internal static var screenWitlyAccountDeletionErrorReauthFailed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_reauth_failed") }
    /// We can’t confirm your identity in the app for this account, so it can’t be deleted here. Nothing was changed.
    internal static var screenWitlyAccountDeletionErrorReauthUnavailable: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_reauth_unavailable") }
    /// Witly couldn’t delete your account. Nothing was changed.
    internal static var screenWitlyAccountDeletionErrorRejected: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_rejected") }
    /// Account deletion isn’t available in this version yet. Nothing was changed.
    internal static var screenWitlyAccountDeletionErrorUnavailable: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_error_unavailable") }
    /// Continue with Apple
    internal static var screenWitlyAccountDeletionMethodApple: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_method_apple") }
    /// Email me a code
    internal static var screenWitlyAccountDeletionMethodEmailCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_method_email_code") }
    /// Continue with Google
    internal static var screenWitlyAccountDeletionMethodGoogle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_method_google") }
    /// Continue with Microsoft
    internal static var screenWitlyAccountDeletionMethodMicrosoft: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_method_microsoft") }
    /// Use my password
    internal static var screenWitlyAccountDeletionMethodPassword: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_method_password") }
    /// Text me a code
    internal static var screenWitlyAccountDeletionMethodPhoneCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_method_phone_code") }
    /// We didn’t get a confirmation, so your account may or may not have been deleted. We won’t try again automatically. Close this screen, then check later by opening Witly; if you can still sign in, try again.
    internal static var screenWitlyAccountDeletionOutcomeUnknownMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_outcome_unknown_message") }
    /// We couldn’t confirm the deletion
    internal static var screenWitlyAccountDeletionOutcomeUnknownTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_outcome_unknown_title") }
    /// Password
    internal static var screenWitlyAccountDeletionPassword: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_password") }
    /// This is taking longer than usual. We’re still working on it, so you don’t need to ask again. Check back later.
    internal static var screenWitlyAccountDeletionPendingMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_pending_message") }
    /// Deletion in progress
    internal static var screenWitlyAccountDeletionPendingTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_pending_title") }
    /// Send code
    internal static var screenWitlyAccountDeletionSendCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_send_code") }
    /// Step 1 of 2
    internal static var screenWitlyAccountDeletionStepOne: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_step_one") }
    /// Step 2 of 2
    internal static var screenWitlyAccountDeletionStepTwo: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_step_two") }
    /// Verify
    internal static var screenWitlyAccountDeletionVerify: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_verify") }
    /// Sign in
    internal static var screenWitlyAccountDeletionVerifyButton: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_verify_button") }
    /// Check it’s you
    internal static var screenWitlyAccountDeletionVerifyHeader: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_verify_header") }
    /// Sign in again to carry on. Nothing is deleted yet.
    internal static var screenWitlyAccountDeletionVerifyMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_verify_message") }
    /// Your WhatsApp, Instagram and Slack accounts stay as they are.
    internal static var screenWitlyAccountDeletionWarningAccounts: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_warning_accounts") }
    /// Your connected apps are removed from Witly.
    internal static var screenWitlyAccountDeletionWarningApps: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_warning_apps") }
    /// Your Witly chats and settings go.
    internal static var screenWitlyAccountDeletionWarningChats: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_warning_chats") }
    /// Pictures and videos you made are deleted too, except any you saved or sent.
    internal static var screenWitlyAccountDeletionWarningCreations: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_warning_creations") }
    /// Your AI credits go.
    internal static var screenWitlyAccountDeletionWarningCredits: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_warning_credits") }
    /// What Witly knows about you goes, and so do your questions to Ask Witly.
    internal static var screenWitlyAccountDeletionWarningKnows: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_warning_knows") }
    /// Some operational records may be retained.
    internal static var screenWitlyAccountDeletionWarningNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_warning_note") }
    /// This can’t be undone
    internal static var screenWitlyAccountDeletionWarningTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_deletion_warning_title") }
    /// Email
    internal static var screenWitlyAccountIdentityEmail: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_identity_email") }
    /// Phone
    internal static var screenWitlyAccountIdentityPhone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_identity_phone") }
    /// Signed up with
    internal static var screenWitlyAccountIdentityProvider: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_identity_provider") }
    /// Sign-up details
    internal static var screenWitlyAccountIdentitySectionTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_identity_section_title") }
    /// Your sign-in details aren’t available right now.
    internal static var screenWitlyAccountIdentityUnavailable: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_identity_unavailable") }
    /// Your apps stay connected. We’ll check your recovery code before you go.
    internal static var screenWitlyAccountLogOutFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_log_out_foot") }
    /// Your apps stay connected while you’re logged out.
    internal static var screenWitlyAccountLogoutFooter: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_logout_footer") }
    /// Log out
    internal static var screenWitlyAccountLogoutTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_logout_title") }
    /// Apple
    internal static var screenWitlyAccountProviderApple: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_provider_apple") }
    /// Email
    internal static var screenWitlyAccountProviderEmail: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_provider_email") }
    /// Google
    internal static var screenWitlyAccountProviderGoogle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_provider_google") }
    /// Phone
    internal static var screenWitlyAccountProviderPhone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_provider_phone") }
    /// These details can’t be changed in Witly.
    internal static var screenWitlyAccountSignInFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_sign_in_foot") }
    /// Sign-in details
    internal static var screenWitlyAccountSignInTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_sign_in_title") }
    /// Account
    internal static var screenWitlyAccountTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_account_title") }
    /// Your code is right, but it doesn’t open your message backup. If you’re signed in to Witly on another phone, try entering it there.
    internal static var screenWitlyCodeBackupClosed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_code_backup_closed") }
    /// A new one was made on another device, so the one saved here no longer works. Enter the new one.
    internal static var screenWitlyCodeChangedSaved: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_code_changed_saved") }
    /// Your recovery code has changed
    internal static var screenWitlyCodeChangedTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_code_changed_title") }
    /// A new one was made on another device, so your old one no longer works. Enter the new one.
    internal static var screenWitlyCodeChangedTyped: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_code_changed_typed") }
    /// Witly can’t connect right now, so we couldn’t check your code. Try again in a moment.
    internal static var screenWitlyCodeNotChecked: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_code_not_checked") }
    /// That didn’t work, but your code may be right. Try again in a moment.
    internal static var screenWitlyCodeUnclear: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_code_unclear") }
    /// See credits
    internal static var screenWitlyCreditsAction: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_action") }
    /// Available again on %1$@
    internal static func screenWitlyCreditsField(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_field", String(describing: p1))
    }
    /// In Ask Witly
    internal static var screenWitlyCreditsInAsk: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_in_ask") }
    /// left
    internal static var screenWitlyCreditsLeft: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_left") }
    /// More credits on %1$@.
    internal static func screenWitlyCreditsMoreOn(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_more_on", String(describing: p1))
    }
    /// You’ll get more AI credits on %1$@.
    internal static func screenWitlyCreditsNearlyUsedUpMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_nearly_used_up_message", String(describing: p1))
    }
    /// About one question left
    internal static var screenWitlyCreditsNearlyUsedUpTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_nearly_used_up_title") }
    /// AI credits
    internal static var screenWitlyCreditsTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_title") }
    /// You’ll get more on %1$@. Suggestions and Ask Witly both use them.
    internal static func screenWitlyCreditsUsedUpMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_used_up_message", String(describing: p1))
    }
    /// You’re out of AI credits
    internal static var screenWitlyCreditsUsedUpTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_used_up_title") }
    /// What uses credits
    internal static var screenWitlyCreditsUses: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_uses") }
    /// Pictures and videos
    internal static var screenWitlyCreditsUsesCreations: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_uses_creations") }
    /// Drafts in What Witly knows
    internal static var screenWitlyCreditsUsesDrafts: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_uses_drafts") }
    /// Reply ideas
    internal static var screenWitlyCreditsUsesReplies: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_credits_uses_replies") }
    /// %1$@ at %2$@
    internal static func screenWitlyDevicesActiveAt(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_active_at", String(describing: p1), String(describing: p2))
    }
    /// Active now
    internal static var screenWitlyDevicesActiveNow: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_active_now") }
    /// Last active %1$@
    internal static func screenWitlyDevicesActiveOn(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_active_on", String(describing: p1))
    }
    /// Last active today
    internal static var screenWitlyDevicesActiveToday: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_active_today") }
    /// Last active yesterday
    internal static var screenWitlyDevicesActiveYesterday: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_active_yesterday") }
    /// Witly’s AI can also read your chats to suggest replies and answer questions. Turn it off for a chat in What Witly knows.
    internal static var screenWitlyDevicesAiFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_ai_foot") }
    /// Witly’s AI also has secure access to your chats, so it can suggest replies and answer questions.
    internal static var screenWitlyDevicesAiFooter: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_ai_footer") }
    /// That device is no longer signed in.
    internal static var screenWitlyDevicesAlreadyGone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_already_gone") }
    /// Witly can’t check right now which devices are confirmed.
    internal static var screenWitlyDevicesCannotCheckConfirmed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_cannot_check_confirmed") }
    /// Checking which devices are confirmed…
    internal static var screenWitlyDevicesCheckingConfirmed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_checking_confirmed") }
    /// It will need to sign in again to use Witly.
    internal static var screenWitlyDevicesConfirmMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_confirm_message") }
    /// This device stays signed in. The others will need to sign in again.
    internal static var screenWitlyDevicesConfirmOthersMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_confirm_others_message") }
    /// Sign out all other devices?
    internal static var screenWitlyDevicesConfirmOthersTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_confirm_others_title") }
    /// Sign out %1$@?
    internal static func screenWitlyDevicesConfirmTitle(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_confirm_title", String(describing: p1))
    }
    /// Where you’re signed in to Witly.
    internal static var screenWitlyDevicesIntro: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_intro") }
    /// Couldn’t load your devices.
    internal static var screenWitlyDevicesLoadFailed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_load_failed") }
    /// Not confirmed
    internal static var screenWitlyDevicesNotConfirmed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_not_confirmed") }
    /// It’s signed in to your account, but nobody has confirmed that it’s yours. If it is, open Witly on it and confirm it there, with this iPad at hand. If it isn’t, sign it out now: it can see new messages and send as you.
    internal static var screenWitlyDevicesNotConfirmedIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_not_confirmed_ipad") }
    /// It’s signed in to your account, but nobody has confirmed that it’s yours. If it is, open Witly on it and confirm it there, with this iPhone at hand. If it isn’t, sign it out now: it can see new messages and send as you.
    internal static var screenWitlyDevicesNotConfirmedIphone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_not_confirmed_iphone") }
    /// You’re offline. Connect to the internet and try again.
    internal static var screenWitlyDevicesOffline: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_offline") }
    /// You’re only signed in here.
    internal static var screenWitlyDevicesOnlyHere: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_only_here") }
    /// You’re only signed in on this device.
    internal static var screenWitlyDevicesOnlyThis: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_only_this") }
    /// Other devices
    internal static var screenWitlyDevicesOtherDevices: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_other_devices") }
    /// Couldn’t update this list.
    internal static var screenWitlyDevicesRefreshFailed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_refresh_failed") }
    /// Sign in, and Witly will sign out %1$@ for you. Your chats stay on this iPad. Until then, %1$@ is still signed in.
    internal static func screenWitlyDevicesSignInAgainMessageIpad(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_sign_in_again_message_ipad", String(describing: p1))
    }
    /// Sign in, and Witly will sign out %1$@ for you. Your chats stay on this iPhone. Until then, %1$@ is still signed in.
    internal static func screenWitlyDevicesSignInAgainMessageIphone(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_sign_in_again_message_iphone", String(describing: p1))
    }
    /// Sign in, and Witly will sign out your other devices for you. Your chats stay on this iPad. Until then, those devices are still signed in.
    internal static var screenWitlyDevicesSignInAgainOthersIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_sign_in_again_others_ipad") }
    /// Sign in, and Witly will sign out your other devices for you. Your chats stay on this iPhone. Until then, those devices are still signed in.
    internal static var screenWitlyDevicesSignInAgainOthersIphone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_sign_in_again_others_iphone") }
    /// Sign in again first
    internal static var screenWitlyDevicesSignInAgainTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_sign_in_again_title") }
    /// Sign out
    internal static var screenWitlyDevicesSignOut: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_sign_out") }
    /// Couldn’t sign out. Please try again.
    internal static var screenWitlyDevicesSignOutFailed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_sign_out_failed") }
    /// Sign out all other devices
    internal static var screenWitlyDevicesSignOutOthers: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_sign_out_others") }
    /// Signed in
    internal static var screenWitlyDevicesSignedIn: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_signed_in") }
    /// that device
    internal static var screenWitlyDevicesThatDevice: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_that_device") }
    /// This device
    internal static var screenWitlyDevicesThisDevice: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_this_device") }
    /// This iPad isn’t confirmed yet, so Witly can’t tell whether your other devices are. If you don’t know one of them, sign it out now.
    internal static var screenWitlyDevicesThisNotConfirmedIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_this_not_confirmed_ipad") }
    /// This iPhone isn’t confirmed yet, so Witly can’t tell whether your other devices are. If you don’t know one of them, sign it out now.
    internal static var screenWitlyDevicesThisNotConfirmedIphone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_this_not_confirmed_iphone") }
    /// Witly couldn’t tell which device you’re using, so nothing was signed out. Try again.
    internal static var screenWitlyDevicesThisUnknown: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_this_unknown") }
    /// Your devices
    internal static var screenWitlyDevicesTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_title") }
    /// We couldn’t confirm the sign-out, so it may not have worked.
    internal static var screenWitlyDevicesUnconfirmed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_unconfirmed") }
    /// Unnamed device
    internal static var screenWitlyDevicesUnnamed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_unnamed") }
    /// If you don’t recognise a device here, sign it out.
    internal static var screenWitlyDevicesUnrecognised: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_devices_unrecognised") }
    /// This account has no recovery code and no other device to confirm this phone with, so your old messages can’t be opened. You can keep the account and start fresh without them.
    internal static var screenWitlyLockedAccountMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_locked_account_message") }
    /// Witly can’t connect right now. Try again in a moment.
    internal static var screenWitlyLockedAccountNoAnswer: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_locked_account_no_answer") }
    /// Your messages are locked
    internal static var screenWitlyLockedAccountTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_locked_account_title") }
    /// We checked again, and nothing has changed.
    internal static var screenWitlyLockedAccountUnchanged: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_locked_account_unchanged") }
    /// You don’t have a recovery code yet. If you log out now, you’ll lose access to your encrypted messages, even if you sign back in.
    internal static var screenWitlyLogOutNoCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_log_out_no_code") }
    /// Log out anyway
    internal static var screenWitlyLogoutAnyway: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_anyway") }
    /// You’ll need it to open your old messages when you sign in again.
    internal static var screenWitlyLogoutCodeReadyMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_code_ready_message") }
    /// Your recovery code is ready
    internal static var screenWitlyLogoutCodeReadyTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_code_ready_title") }
    /// We can’t tell yet which recovery code works: your old one, or a new one you haven’t seen. If it’s the new one, you may not be able to open your old messages on another phone.
    internal static var screenWitlyLogoutCodeUnclear: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_code_unclear") }
    /// We can’t tell yet if your new recovery code is ready, and you haven’t seen it. Without it, you may not be able to open your old messages on another phone.
    internal static var screenWitlyLogoutCodeUnclearFirst: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_code_unclear_first") }
    /// Your old recovery code no longer works, and you haven’t seen the new one yet. Without it, you may not be able to open your old messages on another phone.
    internal static var screenWitlyLogoutCodeUnseen: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_code_unseen") }
    /// You haven’t seen your new recovery code yet. Without it, you may not be able to open your old messages on another phone.
    internal static var screenWitlyLogoutCodeUnseenFirst: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_code_unseen_first") }
    /// You’ll need to sign in again to use Witly on this device. Your Witly account and connected apps remain active.
    internal static var screenWitlyLogoutConfirmMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_confirm_message") }
    /// Log out of Witly?
    internal static var screenWitlyLogoutConfirmTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_confirm_title") }
    /// This is your only device, and you don’t have a recovery code. If you log out now, you can’t open this account again, even if you sign back in. Get a code first, then you can log out.
    internal static var screenWitlyLogoutLostAccountCodeMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_lost_account_code_message") }
    /// This is your only device, and you don’t have a recovery code. If you log out now, you can’t open this account again, even if you sign back in. Get a code first. It also starts your backup, and you can log out once that’s finished.
    internal static var screenWitlyLogoutLostAccountMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_lost_account_message") }
    /// This is your only device, and you don’t have a recovery code. If you log out now, you can’t open this account again, even if you sign back in. Witly can’t connect right now, so stay signed in and get a code once it can.
    internal static var screenWitlyLogoutLostAccountOfflineMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_lost_account_offline_message") }
    /// You won’t be able to get back in
    internal static var screenWitlyLogoutLostAccountTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_lost_account_title") }
    /// You may have unsent messages. If you log out now, they’ll be lost.
    internal static var screenWitlyLogoutMaybeUnsent: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_maybe_unsent") }
    /// If you log out now, you may not be able to open some of your messages again, even if you have a recovery code.
    internal static var screenWitlyLogoutNoBackupLostMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_no_backup_lost_message") }
    /// If you log out now, you may not be able to open some of your messages again, even if you have a recovery code. Get a new code first. It also starts your backup, and you can log out once that’s finished.
    internal static var screenWitlyLogoutNoBackupMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_no_backup_message") }
    /// Witly can’t connect right now. If you log out now, you may not be able to open some of your messages again, even if you have a recovery code. Stay signed in, and get a new code once Witly is connected. That also starts your backup.
    internal static var screenWitlyLogoutNoBackupOfflineMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_no_backup_offline_message") }
    /// Your messages aren’t being backed up
    internal static var screenWitlyLogoutNoBackupTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_no_backup_title") }
    /// Witly can’t connect right now, and some of your messages aren’t backed up yet. If you log out now, you may not be able to open them again, even with your recovery code. Stay signed in, and the backup carries on when Witly is open and connected.
    internal static var screenWitlyLogoutOfflineMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_offline_message") }
    /// Stay signed in
    internal static var screenWitlyLogoutOfflineStay: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_offline_stay") }
    /// Your backup isn’t finished
    internal static var screenWitlyLogoutOfflineTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_offline_title") }
    /// If you log out, sign in again on this phone first.
    internal static var screenWitlyLogoutSignInHere: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_sign_in_here") }
    /// Some of your messages aren’t backed up yet. This can take a moment. If you log out now, you may not be able to open them again, even with your recovery code. Stay signed in, and the backup carries on when Witly is open and connected.
    internal static var screenWitlyLogoutSlowMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_slow_message") }
    /// We couldn’t confirm the sign-out with Witly’s servers.
    internal static var screenWitlyLogoutUnconfirmedMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_unconfirmed_message") }
    /// Signed out on this device
    internal static var screenWitlyLogoutUnconfirmedTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_unconfirmed_title") }
    /// Some of your messages aren’t backed up yet. This can take a moment. If you log out now, you may not be able to open them again, even with your recovery code.
    internal static var screenWitlyLogoutUnfinishedMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_unfinished_message") }
    /// Plural format key: "%#@COUNT@"
    internal static func screenWitlyLogoutUnsent(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_logout_unsent", p1)
    }
    /// Colour
    internal static var screenWitlyLookColour: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_colour") }
    /// Blue
    internal static var screenWitlyLookColourBlue: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_colour_blue") }
    /// Coral
    internal static var screenWitlyLookColourCoral: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_colour_coral") }
    /// Mint
    internal static var screenWitlyLookColourMint: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_colour_mint") }
    /// Violet
    internal static var screenWitlyLookColourViolet: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_colour_violet") }
    /// Mascot
    internal static var screenWitlyLookMascot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_mascot") }
    /// On this iPad
    internal static var screenWitlyLookOnThisIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_on_this_ipad") }
    /// On this iPhone
    internal static var screenWitlyLookOnThisIphone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_on_this_iphone") }
    /// Same as iPad
    internal static var screenWitlyLookSameAsIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_same_as_ipad") }
    /// Same as iPhone
    internal static var screenWitlyLookSameAsIphone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_same_as_iphone") }
    /// i’m in 🎤
    internal static var screenWitlyLookSample: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_sample") }
    /// Look
    internal static var screenWitlyLookTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_look_title") }
    /// Enter recovery code
    internal static var screenWitlyLostCodeEnter: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_lost_code_enter") }
    /// Your recovery code opens everything again, so look for it first: in your password manager, your photos, your notes or on paper. If it’s really gone, you can keep this account and start fresh without your old messages.
    internal static var screenWitlyLostCodeMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_lost_code_message") }
    /// Your recovery code or a device that’s still signed in to Witly opens everything again, so look for them first. The code may be in your password manager, your photos, your notes or on paper. If both are really gone, you can keep this account and start fresh without your old messages.
    internal static var screenWitlyLostCodeMessageNeither: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_lost_code_message_neither") }
    /// A phone or iPad that’s still signed in to Witly can open everything again, so look for an old one first. If there’s really none, you can keep this account and start fresh without your old messages.
    internal static var screenWitlyLostCodeMessageNoDevice: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_lost_code_message_no_device") }
    /// I don’t have either
    internal static var screenWitlyLostCodeNeither: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_lost_code_neither") }
    /// I can’t find my code
    internal static var screenWitlyLostCodeNoCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_lost_code_no_code") }
    /// I don’t have another device
    internal static var screenWitlyLostCodeNoDevice: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_lost_code_no_device") }
    /// Change your recovery code?
    internal static var screenWitlyNewCodeQuestionChangeTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_new_code_question_change_title") }
    /// If you have a recovery code, it stops working straight away. Save the new one before you carry on.
    internal static var screenWitlyNewCodeQuestionMaybeMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_new_code_question_maybe_message") }
    /// The recovery code you have now stops working straight away. Save the new one before you carry on.
    internal static var screenWitlyNewCodeQuestionMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_new_code_question_message") }
    /// Get a new code?
    internal static var screenWitlyNewCodeQuestionTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_new_code_question_title") }
    /// Witly can’t connect right now, so we can’t tell yet whether your new code is ready. Try again in a moment.
    internal static var screenWitlyNewCodeUnclearFirstMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_new_code_unclear_first_message") }
    /// Witly can’t connect right now, so we can’t tell yet whether your new code has replaced the old one. Keep the one you have, and try again in a moment.
    internal static var screenWitlyNewCodeUnclearMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_new_code_unclear_message") }
    /// We’re still checking your new code
    internal static var screenWitlyNewCodeUnclearTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_new_code_unclear_title") }
    /// Witly can’t connect right now. Nothing has changed.
    internal static var screenWitlyNoNewCodeFirstMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_no_new_code_first_message") }
    /// Witly lost the connection before your new code was ready. Try again in a moment.
    internal static var screenWitlyNoNewCodeLostFirstMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_no_new_code_lost_first_message") }
    /// Witly lost the connection before your new code was ready. Keep the code you have, and try again in a moment.
    internal static var screenWitlyNoNewCodeLostMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_no_new_code_lost_message") }
    /// Witly can’t connect right now. Nothing has changed, and a code you saved before still works.
    internal static var screenWitlyNoNewCodeMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_no_new_code_message") }
    /// No new code yet
    internal static var screenWitlyNoNewCodeTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_no_new_code_title") }
    /// Check again
    internal static var screenWitlyPlatformsCheckAgain: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_check_again") }
    /// Checked just now
    internal static var screenWitlyPlatformsChecked: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_checked") }
    /// Connect
    internal static var screenWitlyPlatformsConnect: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_connect") }
    /// Connect %1$@ to see chats in your inbox.
    internal static func screenWitlyPlatformsConnectMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_connect_message", String(describing: p1))
    }
    /// Checking…
    internal static var screenWitlyPlatformsDescriptionChecking: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_description_checking") }
    /// Connecting %1$@ isn’t available in this version yet.
    internal static func screenWitlyPlatformsDescriptionConnectUnavailable(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_description_connect_unavailable", String(describing: p1))
    }
    /// Bringing in your chats…
    internal static var screenWitlyPlatformsDescriptionConnectedImporting: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_description_connected_importing") }
    /// New messages will arrive once it’s back.
    internal static var screenWitlyPlatformsDescriptionInterrupted: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_description_interrupted") }
    /// Reconnect to get new messages.
    internal static var screenWitlyPlatformsDescriptionReconnect: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_description_reconnect") }
    /// We can’t check this right now.
    internal static var screenWitlyPlatformsDescriptionUnknown: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_description_unknown") }
    /// %1$@ couldn’t be set up.
    internal static func screenWitlyPlatformsFailed(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_failed", String(describing: p1))
    }
    /// Chats from these apps appear in your inbox.
    internal static var screenWitlyPlatformsIntro: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_intro") }
    /// Not connected
    internal static var screenWitlyPlatformsNotConnected: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_not_connected") }
    /// Remove from Witly
    internal static var screenWitlyPlatformsRemove: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_remove") }
    /// Remove %1$@
    internal static func screenWitlyPlatformsRemoveConfirm(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_remove_confirm", String(describing: p1))
    }
    /// Deletes its chats from Witly. Your %1$@ account and your chats there stay as they are.
    internal static func screenWitlyPlatformsRemoveFoot(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_remove_foot", String(describing: p1))
    }
    /// All your %1$@ chats and their messages are deleted from Witly, on all your devices. Your %1$@ account, your chats there and your other apps stay as they are. If you connect %1$@ again, its chats come back as new ones, and older messages may be missing.
    internal static func screenWitlyPlatformsRemoveMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_remove_message", String(describing: p1))
    }
    /// Remove %1$@?
    internal static func screenWitlyPlatformsRemoveQuestion(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_remove_question", String(describing: p1))
    }
    /// Stopped
    internal static var screenWitlyPlatformsStopped: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_stopped") }
    /// New messages aren’t arriving. Reconnect to resume.
    internal static var screenWitlyPlatformsStoppedMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_stopped_message") }
    /// Connected apps
    internal static var screenWitlyPlatformsTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_title") }
    /// Setup didn’t finish
    internal static var screenWitlyPlatformsUnfinished: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_unfinished") }
    /// Try setting up %1$@ again.
    internal static func screenWitlyPlatformsUnfinishedMessage(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_unfinished_message", String(describing: p1))
    }
    /// Up to date
    internal static var screenWitlyPlatformsUpToDate: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_up_to_date") }
    /// New messages arrive in your inbox.
    internal static var screenWitlyPlatformsUpToDateMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_platforms_up_to_date_message") }
    /// Light or dark
    internal static var screenWitlyPreferencesAppearanceMode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_preferences_appearance_mode") }
    /// System matches your iPhone.
    internal static var screenWitlyPreferencesAppearanceModeFooter: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_preferences_appearance_mode_footer") }
    /// Free later?
    internal static var screenWitlyPreferencesAppearancePreviewIncoming: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_preferences_appearance_preview_incoming") }
    /// Yes, see you then
    internal static var screenWitlyPreferencesAppearancePreviewOutgoing: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_preferences_appearance_preview_outgoing") }
    /// Colour
    internal static var screenWitlyPreferencesAppearanceTheme: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_preferences_appearance_theme") }
    /// Midnight
    internal static var screenWitlyPreferencesAppearanceThemeMidnight: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_preferences_appearance_theme_midnight") }
    /// Teal accents
    internal static var screenWitlyPreferencesAppearanceThemeMidnightAccents: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_preferences_appearance_theme_midnight_accents") }
    /// Violet
    internal static var screenWitlyPreferencesAppearanceThemeViolet: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_preferences_appearance_theme_violet") }
    /// Purple accents
    internal static var screenWitlyPreferencesAppearanceThemeVioletAccents: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_preferences_appearance_theme_violet_accents") }
    /// Anonymous usage helps us find faults.
    internal static var screenWitlyPrivacyAnalyticsNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_analytics_note") }
    /// With your questions, share where you are to about a kilometre for local results. Witly doesn’t save it.
    internal static var screenWitlyPrivacyAreaFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_area_foot") }
    /// Data sharing
    internal static var screenWitlyPrivacySecurityDataSharingSectionTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_security_data_sharing_section_title") }
    /// Recovery code
    internal static var screenWitlyPrivacySecurityRecoveryCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_security_recovery_code") }
    /// Manage your encrypted chat recovery options.
    internal static var screenWitlyPrivacySecurityRecoveryCodeSubtitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_security_recovery_code_subtitle") }
    /// Protect access to Witly on this device.
    internal static var screenWitlyPrivacySecurityScreenLockSubtitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_security_screen_lock_subtitle") }
    /// Security
    internal static var screenWitlyPrivacySecuritySecuritySectionTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_security_security_section_title") }
    /// Share analytics
    internal static var screenWitlyPrivacySecurityShareAnalytics: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_security_share_analytics") }
    /// Control whether you share optional analytics.
    internal static var screenWitlyPrivacySecurityShareAnalyticsSubtitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_security_share_analytics_subtitle") }
    /// Privacy and security
    internal static var screenWitlyPrivacySecurityTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_privacy_security_title") }
    /// Change photo
    internal static var screenWitlyProfileChangePhoto: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_profile_change_photo") }
    /// Your name and photo appear in Witly. Your other apps keep their own profiles.
    internal static var screenWitlyProfileFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_profile_foot") }
    /// Your name and photo are how you appear in Witly.
    internal static var screenWitlyProfileHelper: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_profile_helper") }
    /// These details identify your Witly account and can’t be edited here.
    internal static var screenWitlyProfileIdentityHelper: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_profile_identity_helper") }
    /// Sign-in method
    internal static var screenWitlyProfileIdentityMethod: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_profile_identity_method") }
    /// Sign-in details · Read only
    internal static var screenWitlyProfileIdentityTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_profile_identity_title") }
    /// Profile
    internal static var screenWitlyProfileTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_profile_title") }
    /// The recovery code saved on this phone didn’t work. Check your connection and try again, or choose another way.
    internal static var screenWitlySavedCodeFailed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_saved_code_failed") }
    /// Try the saved code again
    internal static var screenWitlySavedCodeRetry: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_saved_code_retry") }
    /// It opens your old messages on this phone.
    internal static var screenWitlySavedCodeSubtitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_saved_code_subtitle") }
    /// Enter your recovery code
    internal static var screenWitlySavedCodeTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_saved_code_title") }
    /// Encrypted backup
    internal static var screenWitlySecurityBackup: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_backup") }
    /// With a backup and your recovery code, you can open your old messages on a new phone.
    internal static var screenWitlySecurityBackupFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_backup_foot") }
    /// Back up my chats
    internal static var screenWitlySecurityBackupToggle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_backup_toggle") }
    /// Witly can’t connect at the moment. We’ll check again as soon as it can.
    internal static var screenWitlySecurityBackupUncheckedMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_backup_unchecked_message") }
    /// We can’t check your backup right now
    internal static var screenWitlySecurityBackupUncheckedTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_backup_unchecked_title") }
    /// I’ve saved it
    internal static var screenWitlySecurityCodeKept: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_code_kept") }
    /// Write it down and keep it somewhere safe. Anyone who has it can open your encrypted chats.
    internal static var screenWitlySecurityCodeMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_code_message") }
    /// Code not on this phone
    internal static var screenWitlySecurityCodeNotHere: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_code_not_here") }
    /// Use the one you saved to open old messages on a new phone. If you can’t find it, get a new one. The old one then stops working.
    internal static var screenWitlySecurityCodeNotHereMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_code_not_here_message") }
    /// Code saved
    internal static var screenWitlySecurityCodeSaved: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_code_saved") }
    /// Once enabled, encryption for a chat cannot be disabled. Message history will only be visible to chat members since they were invited or since they joined the chat.
    /// No one besides the chat members will be able to read messages. This may stop bots and connected apps from working correctly.
    /// We do not recommend enabling encryption for chats that anyone can find and join.
    internal static var screenWitlySecurityEncryptionAlertDescription: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_encryption_alert_description") }
    /// Get my code
    internal static var screenWitlySecurityGetCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_get_code") }
    /// I already have a code
    internal static var screenWitlySecurityHaveCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_have_code") }
    /// Hide code
    internal static var screenWitlySecurityHideCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_hide_code") }
    /// Hides after 30 seconds.
    internal static var screenWitlySecurityHideCodeFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_hide_code_foot") }
    /// Hide recovery code
    internal static var screenWitlySecurityHideRecoveryCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_hide_recovery_code") }
    /// Keep your code safe
    internal static var screenWitlySecurityKeepCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_keep_code") }
    /// If you lose this phone, your recovery code opens your old messages on a new one. Write it down or put it in a password manager, so it isn’t only on this phone.
    internal static var screenWitlySecurityKeepCodeMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_keep_code_message") }
    /// %1$@ (%2$@) shared this message since you were not in the chat when it was sent.
    internal static func screenWitlySecurityKeyForwardedKnownProfile(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_key_forwarded_known_profile", String(describing: p1), String(describing: p2))
    }
    /// %1$@ shared this message since you were not in the chat when it was sent.
    internal static func screenWitlySecurityKeyForwardedUnknownProfile(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_key_forwarded_unknown_profile", String(describing: p1))
    }
    /// Get a new recovery code to start your backup again.
    internal static var screenWitlySecurityLostBackupCard: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_lost_backup_card") }
    /// Use your recovery code to start your backup again.
    internal static var screenWitlySecurityLostBackupCodeCard: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_lost_backup_code_card") }
    /// Enter the recovery code you saved to start your backup again. If you can’t find it, get a new one. The old one then stops working.
    internal static var screenWitlySecurityLostBackupMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_lost_backup_message") }
    /// Get a recovery code to start your backup again.
    internal static var screenWitlySecurityLostBackupNoCodeMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_lost_backup_no_code_message") }
    /// Start backup again
    internal static var screenWitlySecurityLostBackupStart: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_lost_backup_start") }
    /// Use it to open old messages on a new phone. Keep it somewhere safe.
    internal static var screenWitlySecurityMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_message") }
    /// Get a new code
    internal static var screenWitlySecurityNewCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_new_code") }
    /// To change your recovery code, go to You → Privacy and lock → Recovery code
    internal static var screenWitlySecurityNewCodePlace: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_new_code_place") }
    /// We’re not sure your recovery code saved properly. Get a new one, so losing your phone doesn’t mean losing your chats.
    internal static var screenWitlySecurityNotConfirmedChange: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_not_confirmed_change") }
    /// We’re not sure your recovery code saved properly. Enter it to check, so losing your phone doesn’t mean losing your chats.
    internal static var screenWitlySecurityNotConfirmedEnter: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_not_confirmed_enter") }
    /// Save your recovery code
    internal static var screenWitlySecuritySaveCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_save_code") }
    /// Show my code
    internal static var screenWitlySecurityShowCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_show_code") }
    /// Security and recovery
    internal static var screenWitlySecurityTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_title") }
    /// Save your new code
    internal static var screenWitlySecurityUnseenCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_unseen_code") }
    /// Your new recovery code is ready, and the old one no longer works. Write the new one down or put it in a password manager, so it isn’t only on this phone.
    internal static var screenWitlySecurityUnseenCodeMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_unseen_code_message") }
    /// Can’t find it? On your other phone, go to You → Privacy and lock → Recovery code. You can see it there or get a new one.
    internal static var screenWitlySecurityUnusedBackupFindCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_unused_backup_find_code") }
    /// Can’t find it? It may be in your password manager, your photos, your notes or on paper.
    internal static var screenWitlySecurityUnusedBackupFindCodeAlone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_unused_backup_find_code_alone") }
    /// It opens your old messages on this phone and turns on the backup here.
    internal static var screenWitlySecurityUnusedBackupMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_unused_backup_message") }
    /// Enter your recovery code
    internal static var screenWitlySecurityUnusedBackupTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_security_unused_backup_title") }
    /// About Witly
    internal static var screenWitlySettingsAbout: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_about") }
    /// Applies on all your devices. Chats with their own rule keep it.
    internal static var screenWitlySettingsAlertsAllChatsFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_all_chats_foot") }
    /// On all your devices
    internal static var screenWitlySettingsAlertsAllDevices: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_all_devices") }
    /// Your iPad is blocking Witly alerts.
    internal static var screenWitlySettingsAlertsBlockedIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_blocked_ipad") }
    /// Your iPhone is blocking Witly alerts.
    internal static var screenWitlySettingsAlertsBlockedIphone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_blocked_iphone") }
    /// If you continue, your chats go back to notifying you about all messages, on every device. Chats with their own setting won’t change.
    internal static var screenWitlySettingsAlertsDifferentMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_different_message") }
    /// Your notifications don’t match
    internal static var screenWitlySettingsAlertsDifferentTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_different_title") }
    /// Some encrypted chats can’t send alerts just for mentions and replies.
    internal static var screenWitlySettingsAlertsEncryptedFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_encrypted_foot") }
    /// Mentions of everyone
    internal static var screenWitlySettingsAlertsEveryone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_everyone") }
    /// When someone tags the whole group
    internal static var screenWitlySettingsAlertsEveryoneNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_everyone_note") }
    /// Mentions and replies
    internal static var screenWitlySettingsAlertsMentions: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_mentions") }
    /// To mute a chat, open it, tap the name, then Notifications.
    internal static var screenWitlySettingsAlertsMuteHint: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_mute_hint") }
    /// Muted
    internal static var screenWitlySettingsAlertsMuted: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_muted") }
    /// All Witly alerts are muted on this iPad.
    internal static var screenWitlySettingsAlertsOffIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_off_ipad") }
    /// All Witly alerts are muted on this iPhone.
    internal static var screenWitlySettingsAlertsOffIphone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_off_iphone") }
    /// Open iPad Settings
    internal static var screenWitlySettingsAlertsOpenIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_open_ipad") }
    /// Open iPhone Settings
    internal static var screenWitlySettingsAlertsOpenIphone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_open_iphone") }
    /// Chats with their own rule
    internal static var screenWitlySettingsAlertsOwnRule: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_own_rule") }
    /// Tell me about
    internal static var screenWitlySettingsAlertsTellMe: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_tell_me") }
    /// Show message text
    internal static var screenWitlySettingsAlertsText: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_text") }
    /// When it’s off, alerts only say who wrote.
    internal static var screenWitlySettingsAlertsTextNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_alerts_text_note") }
    /// All chats
    internal static var screenWitlySettingsAllChats: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_all_chats") }
    /// Setup needed
    internal static var screenWitlySettingsAppSetupNeeded: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_app_setup_needed") }
    /// %1$@ stopped
    internal static func screenWitlySettingsAppStopped(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_app_stopped", String(describing: p1))
    }
    /// %1$d connected
    internal static func screenWitlySettingsAppsConnected(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_apps_connected", p1)
    }
    /// None yet
    internal static var screenWitlySettingsAppsNone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_apps_none") }
    /// Reconnecting
    internal static var screenWitlySettingsAppsReconnecting: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_apps_reconnecting") }
    /// Blocked
    internal static var screenWitlySettingsBlocked: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked") }
    /// Also on %1$@
    internal static func screenWitlySettingsBlockedAlso(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_also", String(describing: p1))
    }
    /// Blocked from Witly
    internal static var screenWitlySettingsBlockedFromWitly: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_from_witly") }
    /// Blocked in %1$@
    internal static func screenWitlySettingsBlockedInApp(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_in_app", String(describing: p1))
    }
    /// Changes you make in Instagram don’t show here.
    internal static var screenWitlySettingsBlockedInstagram: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_instagram") }
    /// Nobody blocked
    internal static var screenWitlySettingsBlockedNobody: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_nobody") }
    /// To block someone, open a chat and tap their name.
    internal static var screenWitlySettingsBlockedNobodyMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_nobody_message") }
    /// Blocked people
    internal static var screenWitlySettingsBlockedPeople: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_people") }
    /// Blocked from Witly on %1$@
    internal static func screenWitlySettingsBlockedSince(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_since", String(describing: p1))
    }
    /// Couldn’t check %1$@
    internal static func screenWitlySettingsBlockedUnchecked(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_unchecked", String(describing: p1))
    }
    /// Couldn’t check %1$@ and %2$@
    internal static func screenWitlySettingsBlockedUncheckedBoth(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_unchecked_both", String(describing: p1), String(describing: p2))
    }
    /// Couldn’t check %1$@ and %2$@.
    internal static func screenWitlySettingsBlockedUncheckedBothFoot(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_unchecked_both_foot", String(describing: p1), String(describing: p2))
    }
    /// Couldn’t check %1$@.
    internal static func screenWitlySettingsBlockedUncheckedFoot(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_unchecked_foot", String(describing: p1))
    }
    /// People blocked there may be missing here.
    internal static var screenWitlySettingsBlockedUncheckedNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_unchecked_note") }
    /// Unknown person
    internal static var screenWitlySettingsBlockedUnknown: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_blocked_unknown") }
    /// Code needed
    internal static var screenWitlySettingsCodeNeeded: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_code_needed") }
    /// Code not confirmed
    internal static var screenWitlySettingsCodeNotConfirmed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_code_not_confirmed") }
    /// Not saved
    internal static var screenWitlySettingsCodeNotSaved: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_code_not_saved") }
    /// Not saved yet
    internal static var screenWitlySettingsCodeNotSavedYet: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_code_not_saved_yet") }
    /// Saved
    internal static var screenWitlySettingsCodeSaved: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_code_saved") }
    /// %1$d devices
    internal static func screenWitlySettingsDeviceCount(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_device_count", p1)
    }
    /// Find a setting
    internal static var screenWitlySettingsFind: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find") }
    /// Clear search
    internal static var screenWitlySettingsFindClear: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_clear") }
    /// Quick links
    internal static var screenWitlySettingsFindLinks: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_links") }
    /// No matching setting
    internal static var screenWitlySettingsFindNone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_none") }
    /// Try a shorter word.
    internal static var screenWitlySettingsFindNoneMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_none_message") }
    /// Mute this phone or change chat alerts
    internal static var screenWitlySettingsFindNotificationsNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_notifications_note") }
    /// Settings
    internal static var screenWitlySettingsFindResults: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_results") }
    /// Your rules · Locked
    internal static var screenWitlySettingsFindRulesNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_rules_note") }
    /// Try a word
    internal static var screenWitlySettingsFindTry: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_try") }
    /// Backup
    internal static var screenWitlySettingsFindWordBackup: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_word_backup") }
    /// Dark
    internal static var screenWitlySettingsFindWordDark: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_word_dark") }
    /// Flirting
    internal static var screenWitlySettingsFindWordFlirting: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_word_flirting") }
    /// Log out
    internal static var screenWitlySettingsFindWordLogOut: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_word_log_out") }
    /// Mute
    internal static var screenWitlySettingsFindWordMute: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_word_mute") }
    /// Slack
    internal static var screenWitlySettingsFindWordSlack: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_find_word_slack") }
    /// Help and about
    internal static var screenWitlySettingsHelp: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_help") }
    /// Lock Witly
    internal static var screenWitlySettingsLock: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_lock") }
    /// Change PIN
    internal static var screenWitlySettingsLockChange: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_lock_change") }
    /// You’ll be asked each time you return. Three wrong PINs log you out.
    internal static var screenWitlySettingsLockMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_lock_message") }
    /// Lock off
    internal static var screenWitlySettingsLockOff: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_lock_off") }
    /// Lock on
    internal static var screenWitlySettingsLockOn: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_lock_on") }
    /// Witly is locked
    internal static var screenWitlySettingsLockTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_lock_title") }
    /// Locked
    internal static var screenWitlySettingsLocked: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_locked") }
    /// %1$d muted
    internal static func screenWitlySettingsMutedCount(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_muted_count", p1)
    }
    /// %1$@ and %2$@
    internal static func screenWitlySettingsNeedsBoth(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_both", String(describing: p1), String(describing: p2))
    }
    /// Check recovery code
    internal static var screenWitlySettingsNeedsCheckCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_check_code") }
    /// We’re not sure it saved properly.
    internal static var screenWitlySettingsNeedsCheckCodeNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_check_code_note") }
    /// Save recovery code
    internal static var screenWitlySettingsNeedsCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_code") }
    /// Open old chats on a new phone.
    internal static var screenWitlySettingsNeedsCodeNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_code_note") }
    /// %1$d things need you
    internal static func screenWitlySettingsNeedsCount(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_count", p1)
    }
    /// Enter recovery code
    internal static var screenWitlySettingsNeedsEnterCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_enter_code") }
    /// Open your old chats on this phone.
    internal static var screenWitlySettingsNeedsEnterCodeNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_enter_code_note") }
    /// %1$@, %2$@ and %3$d more
    internal static func screenWitlySettingsNeedsMore(_ p1: Any, _ p2: Any, _ p3: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_more", String(describing: p1), String(describing: p2), p3)
    }
    /// Get a new recovery code
    internal static var screenWitlySettingsNeedsNewCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_new_code") }
    /// Your messages aren’t being backed up.
    internal static var screenWitlySettingsNeedsNewCodeNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_new_code_note") }
    /// Reconnect %1$@
    internal static func screenWitlySettingsNeedsReconnect(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_reconnect", String(describing: p1))
    }
    /// New %1$@ messages aren’t arriving.
    internal static func screenWitlySettingsNeedsReconnectNote(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_reconnect_note", String(describing: p1))
    }
    /// Finish %1$@ setup
    internal static func screenWitlySettingsNeedsSetup(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_setup", String(describing: p1))
    }
    /// Setup didn’t finish.
    internal static var screenWitlySettingsNeedsSetupNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_setup_note") }
    /// Start your backup again
    internal static var screenWitlySettingsNeedsStartBackup: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_start_backup") }
    /// Save your new recovery code
    internal static var screenWitlySettingsNeedsUnseenCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_unseen_code") }
    /// Your old one no longer works.
    internal static var screenWitlySettingsNeedsUnseenCodeNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_unseen_code_note") }
    /// %1$d need you
    internal static func screenWitlySettingsNeedsYouMany(_ p1: Int) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_you_many", p1)
    }
    /// 1 needs you
    internal static var screenWitlySettingsNeedsYouOne: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_you_one") }
    /// Your recovery code
    internal static var screenWitlySettingsNeedsYourCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_needs_your_code") }
    /// New code needed
    internal static var screenWitlySettingsNewCodeNeeded: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_new_code_needed") }
    /// None
    internal static var screenWitlySettingsNone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_none") }
    /// Notifications
    internal static var screenWitlySettingsNotifications: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_notifications") }
    /// Off
    internal static var screenWitlySettingsOff: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_off") }
    /// On
    internal static var screenWitlySettingsOn: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_on") }
    /// 1 device
    internal static var screenWitlySettingsOneDevice: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_one_device") }
    /// Past questions
    internal static var screenWitlySettingsPastQuestions: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_past_questions") }
    /// PIN
    internal static var screenWitlySettingsPin: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_pin") }
    /// Privacy and lock
    internal static var screenWitlySettingsPrivacy: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_privacy") }
    /// Profile and status
    internal static var screenWitlySettingsProfileSubtitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_profile_subtitle") }
    /// Not confirmed
    internal static var screenWitlySettingsRecoveryNotConfirmed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_recovery_not_confirmed") }
    /// Not on this phone
    internal static var screenWitlySettingsRecoveryNotHere: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_recovery_not_here") }
    /// You can contact me
    internal static var screenWitlySettingsReportContact: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_report_contact") }
    /// Only about this report.
    internal static var screenWitlySettingsReportContactNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_report_contact_note") }
    /// Your draft will be lost.
    internal static var screenWitlySettingsReportDiscardMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_report_discard_message") }
    /// Discard this report?
    internal static var screenWitlySettingsReportDiscardTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_report_discard_title") }
    /// At least 5 characters. Tell us what you expected and what happened instead.
    internal static var screenWitlySettingsReportFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_report_foot") }
    /// What happened?
    internal static var screenWitlySettingsReportHint: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_report_hint") }
    /// Include app logs
    internal static var screenWitlySettingsReportLogs: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_report_logs") }
    /// Logs include your Witly ID and device ID.
    internal static var screenWitlySettingsReportLogsFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_report_logs_foot") }
    /// Remove screenshot
    internal static var screenWitlySettingsReportRemoveScreenshot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_report_remove_screenshot") }
    /// Unlock first if you want to save them.
    internal static var screenWitlySettingsRulesDiscardMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_rules_discard_message") }
    /// Discard changes?
    internal static var screenWitlySettingsRulesDiscardTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_rules_discard_title") }
    /// Up to 2,000 characters. Applies in every chat.
    internal static var screenWitlySettingsRulesFooter: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_rules_footer") }
    /// What should Witly always do or never do?
    internal static var screenWitlySettingsRulesPlaceholder: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_rules_placeholder") }
    /// When replying for you
    internal static var screenWitlySettingsRulesSubtitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_rules_subtitle") }
    /// Your rules
    internal static var screenWitlySettingsRulesTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_rules_title") }
    /// Saved
    internal static var screenWitlySettingsSaved: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_saved") }
    /// App
    internal static var screenWitlySettingsSectionApp: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_section_app") }
    /// Help
    internal static var screenWitlySettingsSectionHelp: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_section_help") }
    /// Sound
    internal static var screenWitlySettingsSound: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_sound") }
    /// Delete %1$@
    internal static func screenWitlySettingsSoundDelete(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_sound_delete", String(describing: p1))
    }
    /// Fade
    internal static var screenWitlySettingsSoundFade: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_sound_fade") }
    /// On this iPad.
    internal static var screenWitlySettingsSoundFootIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_sound_foot_ipad") }
    /// On this iPhone.
    internal static var screenWitlySettingsSoundFootIphone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_sound_foot_iphone") }
    /// Use your own sound
    internal static var screenWitlySettingsSoundOwn: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_sound_own") }
    /// Witly
    internal static var screenWitlySettingsSoundWitly: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_sound_witly") }
    /// Sounds
    internal static var screenWitlySettingsSounds: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_sounds") }
    /// Status
    internal static var screenWitlySettingsStatus: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_status") }
    /// Clear status
    internal static var screenWitlySettingsStatusClear: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_status_clear") }
    /// Only you can see your status. It stays in Witly.
    internal static var screenWitlySettingsStatusFoot: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_status_foot") }
    /// 😄 Your status
    internal static var screenWitlySettingsStatusOwnHint: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_status_own_hint") }
    /// Up to 30 characters.
    internal static var screenWitlySettingsStatusOwnMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_status_own_message") }
    /// Custom status
    internal static var screenWitlySettingsStatusOwnTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_status_own_title") }
    /// Use this
    internal static var screenWitlySettingsStatusOwnUse: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_status_own_use") }
    /// Write your own
    internal static var screenWitlySettingsStatusWrite: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_status_write") }
    /// Terms
    internal static var screenWitlySettingsTerms: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_terms") }
    /// What Witly knows is behind a lock.
    internal static var screenWitlySettingsTestingLock: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_testing_lock") }
    /// Witly’s AI reads chats to suggest replies. You can turn it off in each chat.
    internal static var screenWitlySettingsTestingReads: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_testing_reads") }
    /// Testing version
    internal static var screenWitlySettingsTestingTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_testing_title") }
    /// This is a test version of Witly. The full privacy policy and terms will be available before launch.
    internal static var screenWitlySettingsTestingVersion: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_testing_version") }
    /// Only in Witly
    internal static var screenWitlySettingsUnblockNote: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_unblock_note") }
    /// Version
    internal static var screenWitlySettingsVersion: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_version") }
    /// You
    internal static var screenWitlySettingsYou: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_settings_you") }
    /// You were signed out from another device.
    internal static var screenWitlySignedOutElsewhere: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_signed_out_elsewhere") }
    /// Starting fresh also turns on the backup of your messages. You can turn it off again in Privacy and lock.
    internal static var screenWitlyStartFreshBackupOn: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_backup_on") }
    /// There’s nothing left to finish here.
    internal static var screenWitlyStartFreshBeingDeletedMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_being_deleted_message") }
    /// This account is being deleted
    internal static var screenWitlyStartFreshBeingDeletedTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_being_deleted_title") }
    /// Log out and sign in again to carry on.
    internal static var screenWitlyStartFreshCannotFinishMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_cannot_finish_message") }
    /// This can’t be finished on this phone
    internal static var screenWitlyStartFreshCannotFinishTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_cannot_finish_title") }
    /// Sign in again to carry on. Nothing has changed yet.
    internal static var screenWitlyStartFreshCheckMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_check_message") }
    /// Start fresh now?
    internal static var screenWitlyStartFreshConfirmHeader: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_confirm_header") }
    /// After this, your older messages can’t be brought back, not even if you find your old recovery code.
    internal static var screenWitlyStartFreshConfirmMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_confirm_message") }
    /// This is your new recovery code. You’ll need it to open your messages on a new phone. Write it down or put it in a password manager, so it isn’t only on this phone.
    internal static var screenWitlyStartFreshDoneMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_done_message") }
    /// Your new recovery code is ready. You’ll need it to open your messages on a new phone. Write it down or put it in a password manager, so it isn’t only on this phone.
    internal static var screenWitlyStartFreshDoneMessageHidden: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_done_message_hidden") }
    /// You’ve started fresh
    internal static var screenWitlyStartFreshDoneTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_done_title") }
    /// This account was started fresh on another device. Nothing was changed on this phone.
    internal static var screenWitlyStartFreshElsewhereMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_elsewhere_message") }
    /// Already started fresh
    internal static var screenWitlyStartFreshElsewhereTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_elsewhere_title") }
    /// Nothing has changed.
    internal static var screenWitlyStartFreshFailedMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_failed_message") }
    /// That didn’t work
    internal static var screenWitlyStartFreshFailedTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_failed_title") }
    /// Your old recovery code stops working.
    internal static var screenWitlyStartFreshGoesCode: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_goes_code") }
    /// Your other devices have to be confirmed again.
    internal static var screenWitlyStartFreshGoesDevices: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_goes_devices") }
    /// What goes
    internal static var screenWitlyStartFreshGoesHeader: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_goes_header") }
    /// Your older messages in Witly stay locked for good.
    internal static var screenWitlyStartFreshGoesMessages: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_goes_messages") }
    /// Later
    internal static var screenWitlyStartFreshLater: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_later") }
    /// That didn’t work. Nothing has changed. Try again.
    internal static var screenWitlyStartFreshNotConfirmed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_not_confirmed") }
    /// That didn’t work. Try again.
    internal static var screenWitlyStartFreshNotConfirmedFinishing: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_not_confirmed_finishing") }
    /// Witly can’t finish this right now. Try again in a few minutes.
    internal static var screenWitlyStartFreshNotNow: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_not_now") }
    /// Witly can’t do this for your account yet. That’s on us, and nothing has changed. Try again another day.
    internal static var screenWitlyStartFreshNotYet: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_not_yet") }
    /// Nothing has changed yet.
    internal static var screenWitlyStartFreshNothingChangedYet: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_nothing_changed_yet") }
    /// Set a passcode first
    internal static var screenWitlyStartFreshPasscodeHeader: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_passcode_header") }
    /// This iPhone has no passcode, and Witly needs it to make sure it’s really you. Open the Settings app, set one there, then come back.
    internal static var screenWitlyStartFreshPasscodeMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_passcode_message") }
    /// This iPad has no passcode, and Witly needs it to make sure it’s really you. Open the Settings app, set one there, then come back.
    internal static var screenWitlyStartFreshPasscodeMessageIpad: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_passcode_message_ipad") }
    /// Confirm that you want to start fresh.
    internal static var screenWitlyStartFreshReason: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_reason") }
    /// This can take a minute. Keep Witly open.
    internal static var screenWitlyStartFreshRunningMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_running_message") }
    /// Starting fresh…
    internal static var screenWitlyStartFreshRunningTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_running_title") }
    /// Your account, your AI credits and your connected apps.
    internal static var screenWitlyStartFreshStaysAccount: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_stays_account") }
    /// Everything in %1$@ itself.
    internal static func screenWitlyStartFreshStaysApp(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_stays_app", String(describing: p1))
    }
    /// Everything in %1$@ themselves.
    internal static func screenWitlyStartFreshStaysApps(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_stays_apps", String(describing: p1))
    }
    /// What stays
    internal static var screenWitlyStartFreshStaysHeader: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_stays_header") }
    /// What Witly knows, and your questions to Ask Witly.
    internal static var screenWitlyStartFreshStaysKnown: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_stays_known") }
    /// Start fresh
    internal static var screenWitlyStartFreshTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_title") }
    /// Sign in again, and Witly does the rest. Your account, your AI credits and your connected apps stay.
    internal static var screenWitlyStartFreshUnfinishedMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_unfinished_message") }
    /// Starting fresh isn’t finished
    internal static var screenWitlyStartFreshUnfinishedTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_unfinished_title") }
    /// Witly can’t connect right now. It carries on by itself once it can. Keep Witly open.
    internal static var screenWitlyStartFreshWaitingMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_waiting_message") }
    /// Waiting for a connection
    internal static var screenWitlyStartFreshWaitingTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_waiting_title") }
    /// Your old messages can be opened on this phone after all. Nothing was changed.
    internal static var screenWitlyStartFreshWayBackMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_way_back_message") }
    /// No need to start fresh
    internal static var screenWitlyStartFreshWayBackTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_way_back_title") }
    /// Your account stays. Your old messages don’t.
    internal static var screenWitlyStartFreshWhatChangesHeader: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_start_fresh_what_changes_header") }
    /// First change the password of every account you sign in to Witly with.
    internal static var screenWitlyTakeBackFirstAll: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_first_all") }
    /// First change the password of your Apple account.
    internal static var screenWitlyTakeBackFirstApple: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_first_apple") }
    /// First change the password of your Google account.
    internal static var screenWitlyTakeBackFirstGoogle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_first_google") }
    /// First change your Witly password, and the one for your email if somebody may know it.
    internal static var screenWitlyTakeBackFirstPassword: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_first_password") }
    /// First make sure that nobody else can see the codes sent to your phone number.
    internal static var screenWitlyTakeBackFirstPhone: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_first_phone") }
    /// %1$@ and all your other devices are signed out.
    internal static func screenWitlyTakeBackGoesAll(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_goes_all", String(describing: p1))
    }
    /// A device without a name and all your other devices are signed out.
    internal static var screenWitlyTakeBackGoesAllUnnamed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_goes_all_unnamed") }
    /// %1$@ is signed out.
    internal static func screenWitlyTakeBackGoesOne(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_goes_one", String(describing: p1))
    }
    /// A device without a name is signed out.
    internal static var screenWitlyTakeBackGoesOneUnnamed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_goes_one_unnamed") }
    /// Signing that device out isn’t enough.
    internal static var screenWitlyTakeBackMessage: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_message") }
    /// %1$@ is signed out, but starting fresh didn’t begin. Your account isn’t safe yet, so please try again.
    internal static func screenWitlyTakeBackNotBegun(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_not_begun", String(describing: p1))
    }
    /// A device without a name is signed out, but starting fresh didn’t begin. Your account isn’t safe yet, so please try again.
    internal static var screenWitlyTakeBackNotBegunUnnamed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_not_begun_unnamed") }
    /// Witly can’t do this for your account yet. That’s on us, and nothing has changed. If you don’t recognise a device in Your devices, sign it out there.
    internal static var screenWitlyTakeBackNotYet: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_not_yet") }
    /// That signs the other device out too.
    internal static var screenWitlyTakeBackSignsOut: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_signs_out") }
    /// Then start fresh once more on this phone.
    internal static var screenWitlyTakeBackThen: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_then") }
    /// Take your account back
    internal static var screenWitlyTakeBackTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_title") }
    /// We couldn’t confirm that your other devices are signed out, so they may still be in your account. You haven’t started fresh yet.
    internal static var screenWitlyTakeBackUnconfirmed: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_take_back_unconfirmed") }
    /// Have a look
    internal static var screenWitlyWasThisYouLook: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_was_this_you_look") }
    /// Somebody started fresh with your account on %1$@, %2$@. If it was you, confirm this phone. If it wasn’t, take your account back.
    internal static func screenWitlyWasThisYouMessage(_ p1: Any, _ p2: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_was_this_you_message", String(describing: p1), String(describing: p2))
    }
    /// Somebody started fresh with your account.
    internal static var screenWitlyWasThisYouMessageShort: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_was_this_you_message_short") }
    /// Somebody started fresh with your account on a device without a name, %1$@. If it was you, confirm this phone. If it wasn’t, take your account back.
    internal static func screenWitlyWasThisYouMessageUnnamed(_ p1: Any) -> String {
      return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_was_this_you_message_unnamed", String(describing: p1))
    }
    /// It wasn’t me
    internal static var screenWitlyWasThisYouNo: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_was_this_you_no") }
    /// Was this you?
    internal static var screenWitlyWasThisYouTitle: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_was_this_you_title") }
    /// It was me
    internal static var screenWitlyWasThisYouYes: String { return UntranslatedL10n.tr("UntranslatedYou", "screen_witly_was_this_you_yes") }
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

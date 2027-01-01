//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// Our own inbox on the invented chats. It is shown here also with `WITLY_INBOX` off.
class WitlyMadeUpInboxScreen: WitlyMadeUpScreen {
    override class var name: String {
        "inbox"
    }
    
    var chats: [WitlyMadeUp.Chat] {
        WitlyMadeUp.chats
    }
    
    var selection: WitlyInboxSelection {
        .init()
    }
    
    var opensAppsMenu: Bool {
        false
    }
    
    var hasAllChats: Bool {
        true
    }
    
    /// Requests and invitations.
    var waiting: [RoomSummary] {
        []
    }
    
    /// The same after some seconds, if that is something else.
    var waitingLater: [RoomSummary]? {
        nil
    }
    
    /// Whether the list of chats has them too, as it does as soon as it has any chat.
    var listsWaiting: Bool {
        true
    }
    
    /// Whether the row of filters is scrolled to its end.
    var showsEndOfFilters: Bool {
        false
    }
    
    /// As wide as on a smaller iPhone.
    var width: CGFloat? {
        nil
    }
    
    /// How the apps are doing. Everything is connected unless a screen says otherwise.
    var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .connected, .instagram: .connected, .slack: .connected]
    }
    
    var isOffline: Bool {
        false
    }
    
    /// Whether the import from WhatsApp waits for the phone.
    var phoneWait: WitlyPhoneWait {
        WitlyMadeUp.phoneWait(.none)
    }
    
    /// Whether Witly can take reports.
    var canReport: Bool {
        true
    }
    
    /// What a finger has opened.
    var opened: WitlyInboxOpened? {
        nil
    }
    
    /// What is typed into the field at the top.
    var search: String {
        ""
    }
    
    /// How far the list is scrolled.
    var scrolledBy: CGFloat {
        0
    }
    
    /// Answers what is done to a chat.
    var actionsProxy: ClientProxyMock {
        WitlyMadeUp.clientProxy
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer(bridges))]) { $1 }
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpInboxView(chats: chats, waiting: waiting, waitingLater: waitingLater, listsWaiting: listsWaiting, selection: selection,
                                     opensAppsMenu: opensAppsMenu, showsEndOfFilters: showsEndOfFilters, hasAllChats: hasAllChats,
                                     search: search, isOffline: isOffline, canReport: canReport, opened: opened, actionsProxy: actionsProxy,
                                     emptyInbox: .init(service: AGChatAPIClient(session: WitlySession())), phoneWait: phoneWait)
                .background { WitlyMadeUpScroll(offset: scrolledBy) }
                .frame(width: width))
    }
}

final class WitlyMadeUpInboxAppsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_apps"
    }
    
    override var opensAppsMenu: Bool {
        true
    }
}

/// "Show chats from" with twelve apps.
final class WitlyMadeUpInboxManyAppsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "inbox_many_apps"
    }
    
    override var view: AnyView {
        AnyView(WitlyTokens.paper.ignoresSafeArea().sheet(isPresented: .constant(true)) {
            WitlyInboxAppsSheet(app: .constant(nil), apps: WitlyMadeUpInboxView.manyApps) { }
        })
    }
}

/// One app and one filter.
final class WitlyMadeUpInboxGroupsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_groups"
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.rooms], app: .whatsapp)
    }
}

/// Drafts in a chat with new messages, in a muted one and in one that was read. The last is longer than its two lines.
final class WitlyMadeUpInboxDraftsScreen: WitlyMadeUpInboxScreen {
    override static var name: String {
        "inbox_drafts"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        let drafts = ["Priya": "i’ll tell him if you", "Flat 4 (no drama)": "it was me, sorry",
                      "Mum": "actually, can we make it nine? The meeting is running late and I still have to pick up the cake on the way home"]
        return super.chats.map { chat in
            var chat = chat
            chat.draft = drafts[chat.name]
            return chat
        }
    }
}

final class WitlyMadeUpInboxFavouritesScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_favourites"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { !$0.isFavourite }
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.favourites])
    }
}

class WitlyMadeUpInboxAllReadScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_all_read"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { $0.unread == 0 }
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.unreads])
    }
}

/// Unread on, and new messages only in a muted chat.
class WitlyMadeUpInboxOnlyMutedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_only_muted"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { $0.unread == 0 || $0.isMuted }
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.unreads])
    }
}

/// Two requests and an invitation, which are not among the chats.
final class WitlyMadeUpInboxRequestsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_requests"
    }
    
    override var waiting: [RoomSummary] {
        WitlyMadeUp.waiting
    }
}

/// The row of filters at its end, where Requests is. Nothing waits.
final class WitlyMadeUpInboxRequestsPillScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_requests_pill"
    }
    
    override var showsEndOfFilters: Bool {
        true
    }
}

final class WitlyMadeUpInboxOneRequestScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_requests_one"
    }
    
    override var waiting: [RoomSummary] {
        Array(WitlyMadeUp.waiting.prefix(1))
    }
}

class WitlyMadeUpInboxTwoRequestsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_requests_two"
    }
    
    override var waiting: [RoomSummary] {
        Array(WitlyMadeUp.waiting.prefix(2))
    }
}

/// With a longer title on a narrow iPhone.
final class WitlyMadeUpInboxTwoRequestsAppScreen: WitlyMadeUpInboxTwoRequestsScreen {
    override class var name: String {
        "inbox_requests_app"
    }
    
    override var selection: WitlyInboxSelection {
        .init(app: .whatsapp)
    }
    
    override var width: CGFloat? {
        375
    }
}

final class WitlyMadeUpInboxTwoRequestsOfflineScreen: WitlyMadeUpInboxTwoRequestsScreen {
    override class var name: String {
        "inbox_requests_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

/// A phone number and nobody known.
final class WitlyMadeUpInboxRequestsWithoutNamesScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_requests_no_names"
    }
    
    override var waiting: [RoomSummary] {
        WitlyMadeUp.waitingWithoutNames
    }
}

/// Two requests come after some seconds, in a list that is long enough to scroll.
final class WitlyMadeUpInboxRequestsComeScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_requests_come"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        WitlyMadeUp.manyChats(100)
    }
    
    override var waitingLater: [RoomSummary]? {
        Array(WitlyMadeUp.waiting.prefix(2))
    }
}

/// The two go after some seconds.
final class WitlyMadeUpInboxRequestsGoScreen: WitlyMadeUpInboxTwoRequestsScreen {
    override class var name: String {
        "inbox_requests_go"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        WitlyMadeUp.manyChats(100)
    }
    
    override var waitingLater: [RoomSummary]? {
        []
    }
}

/// Unread on, every chat read, and three that wait.
final class WitlyMadeUpInboxOnlyRequestsScreen: WitlyMadeUpInboxAllReadScreen {
    override class var name: String {
        "inbox_only_requests"
    }
    
    override var waiting: [RoomSummary] {
        WitlyMadeUp.waiting
    }
}

/// The same with new messages in a muted chat.
final class WitlyMadeUpInboxOnlyRequestsAndMutedScreen: WitlyMadeUpInboxOnlyMutedScreen {
    override class var name: String {
        "inbox_only_requests_muted"
    }
    
    override var waiting: [RoomSummary] {
        WitlyMadeUp.waiting
    }
}

/// Unread on right after the start, before all chats are there.
final class WitlyMadeUpInboxUnreadLoadingScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_unread_loading"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { $0.unread == 0 }
    }
    
    override var selection: WitlyInboxSelection {
        .init(filters: [.unreads])
    }
    
    override var hasAllChats: Bool {
        false
    }
}

final class WitlyMadeUpInboxManyChatsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_many_chats"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        WitlyMadeUp.manyChats(1000)
    }
}

// MARK: - Scrolled

/// Far enough for the slim bar.
class WitlyMadeUpInboxScrolledScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_scrolled"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        WitlyMadeUp.manyChats(100)
    }
    
    override var scrolledBy: CGFloat {
        400
    }
}

/// On the way to the slim bar.
final class WitlyMadeUpInboxScrolledHalfwayScreen: WitlyMadeUpInboxScrolledScreen {
    override class var name: String {
        "inbox_scrolled_halfway"
    }
    
    override var scrolledBy: CGFloat {
        29
    }
}

/// Two requests and an invitation wait.
class WitlyMadeUpInboxScrolledRequestsScreen: WitlyMadeUpInboxScrolledScreen {
    override class var name: String {
        "inbox_scrolled_requests"
    }
    
    override var waiting: [RoomSummary] {
        WitlyMadeUp.waiting
    }
}

final class WitlyMadeUpInboxScrolledOfflineScreen: WitlyMadeUpInboxScrolledRequestsScreen {
    override class var name: String {
        "inbox_scrolled_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

/// With a longer title on the narrowest iPhone.
final class WitlyMadeUpInboxScrolledAppScreen: WitlyMadeUpInboxScrolledRequestsScreen {
    override class var name: String {
        "inbox_scrolled_app"
    }
    
    override var selection: WitlyInboxSelection {
        .init(app: .instagram)
    }
    
    override var width: CGFloat? {
        320
    }
}

// MARK: - How the apps are doing

/// No app is connected yet: the first that a new user sees.
class WitlyMadeUpInboxFirstScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_first"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        []
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [:]
    }
}

/// No app is connected, but there is a chat.
final class WitlyMadeUpInboxNoAppsScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_no_apps"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        Array(WitlyMadeUp.chats.prefix(1))
    }
}

final class WitlyMadeUpInboxStoppedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_stopped"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped, .instagram: .connected, .slack: .connected]
    }
}

/// The account of WhatsApp is gone completely, and its chats are still there.
final class WitlyMadeUpInboxSignedOutScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_signed_out"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .signedOut]
    }
}

final class WitlyMadeUpInboxTwoStoppedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_stopped_two"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped, .instagram: .connected, .slack: .stopped]
    }
}

final class WitlyMadeUpInboxAllStoppedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_stopped_three"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped, .instagram: .stopped, .slack: .stopped]
    }
}

final class WitlyMadeUpInboxNotWorkingScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_not_working"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .notWorking, .instagram: .connected, .slack: .connected]
    }
}

/// Two that don't work, and one that stopped.
final class WitlyMadeUpInboxTwoNotWorkingScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_not_working_two"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .notWorking, .instagram: .stopped, .slack: .notWorking]
    }
}

/// Long enough to scroll.
final class WitlyMadeUpInboxOfflineManyChatsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_offline_many_chats"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        WitlyMadeUp.manyChats(100)
    }
    
    override var isOffline: Bool {
        true
    }
}

final class WitlyMadeUpInboxOfflineScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

final class WitlyMadeUpInboxEmptyStoppedScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_stopped"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped]
    }
}

/// The same page while two requests wait. It has no row of filters.
final class WitlyMadeUpInboxEmptyRequestsScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_requests"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped]
    }
    
    override var waiting: [RoomSummary] {
        Array(WitlyMadeUp.waiting.prefix(2))
    }
    
    override var listsWaiting: Bool {
        false
    }
}

/// Two requests and no other chat, as the app's own list of chats has it: they count as chats there.
final class WitlyMadeUpInboxRequestsAloneScreen: WitlyMadeUpInboxTwoRequestsScreen {
    override class var name: String {
        "inbox_requests_alone"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        []
    }
}

final class WitlyMadeUpInboxOneRequestAloneScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_requests_alone_one"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.instagram: .connected]
    }
    
    override var waiting: [RoomSummary] {
        Array(WitlyMadeUp.waiting.prefix(1))
    }
}

final class WitlyMadeUpInboxEmptyTwoStoppedScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_stopped_two"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .stopped, .slack: .stopped]
    }
}

final class WitlyMadeUpInboxEmptyNotWorkingScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_not_working"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .notWorking]
    }
}

final class WitlyMadeUpInboxEmptySetupScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_setup"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.instagram: .unfinished]
    }
}

/// Slack is never set up again from the app.
class WitlyMadeUpInboxEmptySetupStuckScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_setup_stuck"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.slack: .unfinished]
    }
}

/// The same where Witly can't take reports.
final class WitlyMadeUpInboxEmptySetupStuckNoReportScreen: WitlyMadeUpInboxEmptySetupStuckScreen {
    override class var name: String {
        "inbox_empty_setup_stuck_no_report"
    }
    
    override var canReport: Bool {
        false
    }
}

final class WitlyMadeUpInboxEmptyReconnectingScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_reconnecting"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .reconnecting]
    }
}

final class WitlyMadeUpInboxEmptyBringingInScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_bringing_in"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .bringingIn]
    }
}

/// Connected, and nobody has written yet.
final class WitlyMadeUpInboxEmptyConnectedScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_connected"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .connected]
    }
}

/// The server doesn't say how the apps are doing.
final class WitlyMadeUpInboxEmptyUnknownScreen: WitlyMadeUpInboxFirstScreen {
    override class var name: String {
        "inbox_empty_unknown"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init("{}", status: 503)]) { $1 }
    }
}

/// Only Slack, which is connected and has no chats yet.
class WitlyMadeUpInboxNewAppScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_new_app"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { $0.platform != .slack }
    }
    
    override var selection: WitlyInboxSelection {
        .init(app: .slack)
    }
}

final class WitlyMadeUpInboxNewAppBringingInScreen: WitlyMadeUpInboxNewAppScreen {
    override class var name: String {
        "inbox_new_app_bringing_in"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .connected, .instagram: .connected, .slack: .bringingIn]
    }
}

// MARK: - Waiting for the phone

/// Chats are being brought in from WhatsApp, and the phone has stopped sending them.
class WitlyMadeUpInboxPhoneScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_waiting_for_phone"
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .bringingIn, .instagram: .connected]
    }
    
    override var phoneWait: WitlyPhoneWait {
        WitlyMadeUp.phoneWait(.always)
    }
}

/// The phone goes on after some seconds.
final class WitlyMadeUpInboxPhoneGoesOnScreen: WitlyMadeUpInboxPhoneScreen {
    override class var name: String {
        "inbox_waiting_for_phone_goes"
    }
    
    override var phoneWait: WitlyPhoneWait {
        WitlyMadeUp.phoneWait(.atFirst)
    }
}

/// Chats are being brought in, and after some seconds all are there.
final class WitlyMadeUpInboxImportingScreen: WitlyMadeUpInboxPhoneScreen {
    override class var name: String {
        "inbox_importing"
    }
    
    override var phoneWait: WitlyPhoneWait {
        WitlyMadeUp.phoneWait(.importing)
    }
}

final class WitlyMadeUpInboxPhoneOfflineScreen: WitlyMadeUpInboxPhoneScreen {
    override class var name: String {
        "inbox_waiting_for_phone_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

/// Chats are being caught up on for some seconds, as Element's "Syncing" says over the app.
final class WitlyMadeUpInboxPhoneSyncingScreen: WitlyMadeUpInboxPhoneScreen {
    override class var name: String {
        "inbox_waiting_for_phone_syncing"
    }
    
    override var phoneWait: WitlyPhoneWait {
        WitlyMadeUp.phoneWait(.always, isSyncingAtFirst: true)
    }
}

/// WhatsApp is chosen, and none of its chats is there yet.
final class WitlyMadeUpInboxPhoneAppScreen: WitlyMadeUpInboxPhoneScreen {
    override class var name: String {
        "inbox_waiting_for_phone_app"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        super.chats.filter { $0.platform != .whatsapp }
    }
    
    override var selection: WitlyInboxSelection {
        .init(app: .whatsapp)
    }
}

/// Without any chat. The server already calls WhatsApp connected, as it only estimates how long an import takes.
class WitlyMadeUpInboxEmptyPhoneScreen: WitlyMadeUpInboxPhoneScreen {
    override class var name: String {
        "inbox_empty_waiting_for_phone"
    }
    
    override var chats: [WitlyMadeUp.Chat] {
        []
    }
    
    override var bridges: KeyValuePairs<WitlyPlatform, WitlyMadeUp.Bridge> {
        [.whatsapp: .connected]
    }
}

final class WitlyMadeUpInboxEmptyPhoneOfflineScreen: WitlyMadeUpInboxEmptyPhoneScreen {
    override class var name: String {
        "inbox_empty_waiting_for_phone_offline"
    }
    
    override var isOffline: Bool {
        true
    }
}

// MARK: - Swipe and hold

class WitlyMadeUpInboxSwipedScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_swiped"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .buttons, name: "Kofi")
    }
}

/// A favourite, so the first button takes that back.
final class WitlyMadeUpInboxSwipedFavouriteScreen: WitlyMadeUpInboxSwipedScreen {
    override class var name: String {
        "inbox_swiped_favourite"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .buttons, name: "Priya")
    }
}

/// Muted, and with a long name.
final class WitlyMadeUpInboxSwipedMutedScreen: WitlyMadeUpInboxSwipedScreen {
    override class var name: String {
        "inbox_swiped_muted"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .buttons, name: "Flat 4 (no drama)")
    }
}

/// To the right.
final class WitlyMadeUpInboxSwipedReadScreen: WitlyMadeUpInboxSwipedScreen {
    override class var name: String {
        "inbox_swiped_read"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .read, name: "Kofi")
    }
}

/// A chat from Instagram, which can't be removed from Chats.
class WitlyMadeUpInboxHeldScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_held"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .menu, name: "Kofi")
    }
}

/// Unread and muted.
final class WitlyMadeUpInboxHeldMutedScreen: WitlyMadeUpInboxHeldScreen {
    override class var name: String {
        "inbox_held_muted"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .menu, name: "Flat 4 (no drama)")
    }
}

/// A chat from WhatsApp, at the top.
final class WitlyMadeUpInboxHeldWhatsAppScreen: WitlyMadeUpInboxHeldScreen {
    override class var name: String {
        "inbox_held_whatsapp"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .menu, name: "Priya")
    }
}

/// The last chat, whose menu has no room below it.
final class WitlyMadeUpInboxHeldLastScreen: WitlyMadeUpInboxHeldScreen {
    override class var name: String {
        "inbox_held_last"
    }
    
    override var opened: WitlyInboxOpened? {
        .init(part: .menu, name: "Leila")
    }
}

/// A chat can be muted, and nothing else works: not "Undo" either.
final class WitlyMadeUpInboxFailingScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_failing"
    }
    
    override var actionsProxy: ClientProxyMock {
        let settings = NotificationSettingsProxyMock(with: .init())
        settings.getUserDefinedRoomNotificationModeRoomIdReturnValue = nil
        settings.restoreDefaultNotificationModeRoomIdThrowableError = RoomProxyError.eventNotFound
        let clientProxy = super.actionsProxy
        clientProxy.notificationSettings = settings
        clientProxy.roomForIdentifierClosure = { _ in nil }
        return clientProxy
    }
}

// MARK: - Search

/// Nothing found, with the field at the top of Chats, as before iOS 26.
final class WitlyMadeUpInboxNoHitsScreen: WitlyMadeUpInboxScreen {
    override class var name: String {
        "inbox_no_hits"
    }
    
    override var search: String {
        "Karaoke"
    }
}

/// Many were found and the list is scrolled: the field and "Ask Witly instead" stay.
final class WitlyMadeUpInboxScrolledSearchScreen: WitlyMadeUpInboxScrolledScreen {
    override class var name: String {
        "inbox_scrolled_search"
    }
    
    override var search: String {
        "a"
    }
}

/// Scrolls the list once it is there, and only once.
private struct WitlyMadeUpScroll: UIViewRepresentable {
    let offset: CGFloat
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        guard offset > 0 else { return view }
        Task { [weak view, offset] in
            for _ in 0..<100 {
                try? await Task.sleep(for: .milliseconds(100))
                guard let window = view?.window, let list = Self.list(in: window, longerThan: offset) else { continue }
                list.setContentOffset(.init(x: 0, y: offset - list.adjustedContentInset.top), animated: false)
                return
            }
        }
        return view
    }
    
    func updateUIView(_ view: UIView, context: Context) { }
    
    private static func list(in view: UIView, longerThan offset: CGFloat) -> UIScrollView? {
        if let list = view as? UIScrollView, list.bounds.height > 300, list.contentSize.height > list.bounds.height + offset {
            return list
        }
        return view.subviews.lazy.compactMap { Self.list(in: $0, longerThan: offset) }.first
    }
}

private struct WitlyMadeUpInboxView: View {
    static let manyApps = WitlyInboxApp.list(Set(WitlyPlatformIdentity.selectable)) + (4...12).map {
        WitlyInboxApp(platform: WitlyPlatformIdentity.selectable[$0 % 3], name: "App \($0)")
    }
    
    @State private var viewModel: HomeScreenViewModel
    private let index: WitlyPlatformIndex
    private let appsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never>
    private let listUpdates: AnyPublisher<Void, Never>
    private let newsUpdates: AnyPublisher<WitlyInboxNews, Never>
    private let requests: WitlyRequests
    private let opensAppsMenu: Bool
    private let showsEndOfFilters: Bool
    private let userSession: UserSessionMock
    private let search: String
    private let canReport: Bool
    private let opened: WitlyInboxOpened?
    @State private var chatActions: WitlyChatActions
    @State private var drafts: WitlyDrafts
    private let isOfflineUpdates: AnyPublisher<Bool, Never>
    @State private var emptyInbox: WitlyEmptyInbox
    @State private var phoneWait: WitlyPhoneWait
    @State private var bar: WitlyMadeUpInboxBar?
    
    init(chats: [WitlyMadeUp.Chat], waiting: [RoomSummary] = [], waitingLater: [RoomSummary]? = nil, listsWaiting: Bool = true,
         selection: WitlyInboxSelection = .init(), opensAppsMenu: Bool = false, showsEndOfFilters: Bool = false, hasAllChats: Bool = true, search: String = "", isOffline: Bool = false, canReport: Bool = true, opened: WitlyInboxOpened? = nil,
         actionsProxy: ClientProxyMock = WitlyMadeUp.clientProxy, emptyInbox: WitlyEmptyInbox = .inert(),
         phoneWait: WitlyPhoneWait = WitlyMadeUp.phoneWait(.none)) {
        let summaries = waiting + chats.map(\.summary)
        index = hasAllChats ? WitlyMadeUp.platformIndex(summaries) : .inert()
        self.opensAppsMenu = opensAppsMenu
        self.showsEndOfFilters = showsEndOfFilters
        self.search = search
        self.canReport = canReport
        self.opened = opened
        _chatActions = .init(initialValue: .init(clientProxy: actionsProxy))
        isOfflineUpdates = Just(isOffline).eraseToAnyPublisher()
        _emptyInbox = .init(initialValue: emptyInbox)
        _phoneWait = .init(initialValue: phoneWait)
        
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.roomSummaryProvider = WitlyMadeUp.roomList(listsWaiting ? summaries : chats.map(\.summary))
        clientProxy.staticRoomSummaryProvider = WitlyMadeUp.roomList(summaries)
        clientProxy.platformIndex = index
        _drafts = .init(initialValue: .init(of: clientProxy.roomSummaryProvider))
        appsWithChats = clientProxy.witlyAppsWithChats
        listUpdates = clientProxy.roomSummaryProvider.witlyListUpdates
        requests = WitlyMadeUp.requests(in: summaries, later: waitingLater.map { $0 + chats.map(\.summary) })
        newsUpdates = clientProxy.staticRoomSummaryProvider.witlyNews(index: index.snapshotPublisher, requestIDs: requests.$requestIDs)
        userSession = UserSessionMock(.init(clientProxy: clientProxy))
        let viewModel = HomeScreenViewModel(userSession: userSession,
                                            availableSessionsPublisher: .init([.init(userSession: userSession)]),
                                            selectedRoomPublisher: CurrentValueSubject<String?, Never>(nil).asCurrentValuePublisher(),
                                            analyticsService: AnalyticsServiceMock(.init()),
                                            bugReportService: BugReportServiceMock(.init()),
                                            userIndicatorController: UserIndicatorControllerMock())
        viewModel.context.witlySelection = selection
        if !search.isEmpty {
            viewModel.context.witlySearch = search
        }
        _viewModel = .init(initialValue: viewModel)
    }
    
    var body: some View {
        if WitlyRedesign.showsBar {
            // Not a group, which doesn't appear while it is empty.
            ZStack {
                if let bar {
                    bar.navigationTabCoordinator.toPresentable()
                }
            }
            .onAppear {
                if bar == nil {
                    bar = .init(inbox: AnyView(inbox), userSession: userSession, assistant: WitlyMadeUp.assistant(clientProxy: userSession.clientProxy))
                }
            }
        } else {
            inbox
        }
    }
    
    private var inbox: some View {
        ElementNavigationStack {
            WitlyInboxScreen(context: viewModel.context,
                             platformIndex: index.snapshotPublisher,
                             appsWithChats: appsWithChats,
                             listUpdates: listUpdates,
                             newsUpdates: newsUpdates,
                             requests: requests,
                             emptyInbox: emptyInbox,
                             chatActions: chatActions,
                             phoneWait: phoneWait,
                             drafts: drafts,
                             isOfflineUpdates: isOfflineUpdates,
                             hasSearchField: !search.isEmpty || !WitlyRedesign.hasSearchTab,
                             opensAppsMenu: opensAppsMenu,
                             showsEndOfFilters: showsEndOfFilters,
                             opened: opened,
                             onReportProblem: canReport ? { } : nil)
        }
    }
}

/// The inbox by itself in the real bar, with `WITLY_BAR=1`. You is empty, as only the whole app has it.
private final class WitlyMadeUpInboxBar {
    private final class Page: CoordinatorProtocol {
        private let page: AnyView
        
        init(_ page: AnyView) {
            self.page = page
        }
        
        func toPresentable() -> AnyView {
            page
        }
    }
    
    let navigationTabCoordinator = NavigationTabCoordinator<UserSessionFlowCoordinator.HomeTab>()
    // periphery:ignore - retaining purpose
    private let tabs: WitlyTabs
    
    init(inbox: AnyView, userSession: UserSessionProtocol, assistant: WitlyAssistant) {
        tabs = WitlyTabs(userSession: userSession, assistant: assistant, navigationTabCoordinator: navigationTabCoordinator)
        navigationTabCoordinator.setTabs(tabs.tabs(chats: .init(coordinator: Page(inbox),
                                                                details: .init(tag: .chats, title: L10n.screenHomeTabChats,
                                                                               icon: \.chat, selectedIcon: \.chatSolid))))
    }
}

struct WitlyInboxScreen_Previews: PreviewProvider {
    static var previews: some View {
        WitlyMadeUpInboxView(chats: WitlyMadeUp.chats).previewDisplayName("Chats")
        WitlyMadeUpInboxView(chats: WitlyMadeUp.chats).preferredColorScheme(.dark).previewDisplayName("Chats, dark")
        WitlyMadeUpInboxView(chats: WitlyMadeUp.chats).dynamicTypeSize(.accessibility5).previewDisplayName("Chats, largest text")
        WitlyMadeUpInboxView(chats: WitlyMadeUp.chats, opensAppsMenu: true).previewDisplayName("Apps")
        WitlyMadeUpInboxView(chats: [WitlyMadeUp.chats[1]], selection: .init(filters: [.favourites])).previewDisplayName("No favourites")
        WitlyMadeUpInboxView(chats: [WitlyMadeUp.chats[3]], selection: .init(filters: [.unreads])).previewDisplayName("All read")
        WitlyInboxAppsSheet(app: .constant(nil), apps: WitlyMadeUpInboxView.manyApps) { }.previewDisplayName("Twelve apps")
    }
}
#endif

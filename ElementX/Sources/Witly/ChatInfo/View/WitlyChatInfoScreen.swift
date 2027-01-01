//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SFSafeSymbols
import SwiftUI

/// Chat info, "the Board": who it is, quick buttons, what matters most as tiles, then the rest as rows. What the buttons do
/// is that of Element's `RoomDetailsScreenViewModel`.
struct WitlyChatInfoScreen: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// As tall as a line of the text beside it.
    @ScaledMetric(relativeTo: .footnote) private var logoSize = 17.0
    
    @Bindable var context: RoomDetailsScreenViewModel.Context
    let model: WitlyChatInfoModel
    
    @State private var hasNews = false
    @State private var isTopicExpanded = false
    /// The height of the topic with all its lines, and of what shows before a tap.
    @State private var topicHeight = CGFloat.zero
    @State private var shortTopicHeight = CGFloat.zero
    
    private var state: RoomDetailsScreenViewState {
        context.viewState
    }
    
    /// Only then does a tap show more.
    private var isTopicCut: Bool {
        topicHeight > shortTopicHeight + 1
    }
    
    /// Only while the app is installed.
    private var otherApp: WitlyOtherAppLink? {
        model.otherApp.flatMap { $0.isInstalled ? $0 : nil }
    }
    
    private var isLargeText: Bool {
        dynamicTypeSize.isAccessibilitySize
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                identity
                topic
                quickButtons
                openAppNote
                WitlyChatPageFoot(text: UntranslatedL10n.screenWitlyChatInfoOnlyWitly)
                openAppRow
                tiles
                moreRows
                peopleRows
                // A group from an app where leaving is hidden has none of them on a server that takes no reports.
                if state.reportRoomEnabled || state.dmRecipientInfo != nil || leaving != .hidden {
                    lastRows
                }
            }
            .witlyRoomForConnection()
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, 24)
        }
        .witlyChatPage(title: UntranslatedL10n.screenWitlyChatInfoTitle)
        .witlyMutedNotice(model.alerts, hasProblem: context.alertInfo != nil)
        .onChange(of: state.areNotificationsMuted) { _, isMuted in model.alerts.changed(isMuted: isMuted) }
        .modifier(WitlyChatInfoQuestions(context: context, removal: leaving.removal))
        .track(screen: .RoomDetails)
        .interactiveQuickLook(item: $context.mediaPreviewItem, allowEditing: false)
        .onAppear { model.pageAppeared() }
        // Again each time, so that the dot goes once the user has looked.
        .task { hasNews = await model.hasNews?() ?? false }
        .task { await model.loadPhotos() }
    }
    
    // MARK: - Who it is
    
    private var identity: some View {
        let layout = isLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            RoomAvatarImage(avatar: state.details.avatar, avatarSize: .custom(72), mediaProvider: context.mediaProvider) { url in
                context.send(viewAction: .displayAvatar(url))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(state.details.name ?? "")
                    .font(WitlyTokens.Fonts.message)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                appAndPeople
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
    }
    
    /// "WhatsApp · 7 people". With the largest text each has a line of its own, without the dot.
    private var appAndPeople: some View {
        let app = model.platform.displayName
        let people = state.witlyIsGroup ? peopleCount : nil
        return HStack(alignment: isLargeText ? .top : .center, spacing: 6) {
            WitlyAppLogo(platform: model.platform, size: logoSize)
            Text([app, people].compactMap(\.self).joined(separator: isLargeText ? "\n" : " · "))
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
        }
    }
    
    private var peopleCount: String {
        UntranslatedL10n.screenWitlyChatInfoPeople(max(state.joinedMembersCount - model.botCount, 0))
    }
    
    /// Three lines of it, and all of it after a tap.
    @ViewBuilder
    private var topic: some View {
        if let topic = state.witlyTopic {
            let short = topicText(state.topicSummary ?? topic).lineLimit(3)
            Group {
                if isTopicExpanded {
                    topicText(topic)
                } else {
                    short
                }
            }
            // Both are measured at the width that the topic has.
            .background(alignment: .top) {
                topicText(topic)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topicHeight = $0 }
                    .hidden()
                short
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shortTopicHeight = $0 }
                    .hidden()
            }
            .padding(.horizontal, 6)
            .contentShape(.rect)
            .onTapGesture {
                guard isTopicCut else { return }
                isTopicExpanded.toggle()
            }
            .accessibilityAddTraits(isTopicCut ? .isButton : [])
            .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.topic)
        }
    }
    
    private func topicText(_ text: AttributedString) -> some View {
        Text(text)
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.muted)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    // MARK: - Quick buttons
    
    /// Three beside each other. With the largest text below each other, each as wide as the page.
    private var quickButtons: some View {
        let layout = isLargeText
            ? AnyLayout(VStackLayout(spacing: WitlyTokens.Space.betweenQuickButtons))
            : AnyLayout(HStackLayout(spacing: WitlyTokens.Space.betweenQuickButtons))
        return layout {
            muteButton
            favouriteButton
            if state.witlyIsGroup, state.canInviteUsers {
                quickButton(L10n.actionInvite, icon: \.userAdd) { context.send(viewAction: .processTapInvite) }
                    .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.invite)
            }
            if !state.witlyIsGroup, let otherApp {
                quickButton(otherApp.title, icon: \.arrowUpRight) { Task { await otherApp.open() } }
                    .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.openApp)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
    
    /// Under the quick button of a chat between two.
    @ViewBuilder
    private var openAppNote: some View {
        if !state.witlyIsGroup, let otherApp {
            WitlyChatPageFoot(text: otherApp.note)
        }
    }
    
    /// A group has "Invite" beside its quick buttons, so there it is a row. It stands after the line about Mute and Favourite,
    /// which isn't about it.
    @ViewBuilder
    private var openAppRow: some View {
        if state.witlyIsGroup, let otherApp {
            WitlyBoardGroup {
                WitlyBoardRow(icon: .compound(\.arrowUpRight), title: otherApp.title, note: otherApp.note, leads: false) {
                    Task { await otherApp.open() }
                }
                .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.openApp)
            }
        }
    }
    
    private var muteButton: some View {
        quickButton(state.notificationShortcutButtonTitle, icon: state.areNotificationsMuted ? \.notifications : \.notificationsOff,
                    isOn: state.areNotificationsMuted) {
            if case .loaded(let settings) = state.notificationSettingsState {
                model.alerts.willMute(from: settings)
            }
            context.send(viewAction: .processToggleMuteNotifications)
        }
        .disabled(state.isProcessingMuteToggleAction || !state.notificationSettingsState.isLoaded)
        .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.mute)
    }
    
    private var favouriteButton: some View {
        quickButton(context.isFavourite ? UntranslatedL10n.screenWitlyChatInfoUnfavourite : L10n.commonFavourite,
                    icon: context.isFavourite ? \.favouriteSolid : \.favourite, isOn: context.isFavourite) {
            context.isFavourite.toggle()
            context.send(viewAction: .toggleFavourite(isFavourite: context.isFavourite))
        }
        .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.favourite)
    }
    
    private func quickButton(_ title: String, icon: KeyPath<CompoundIcons, Image>, isOn: Bool = false, action: @escaping () -> Void) -> some View {
        let layout = isLargeText ? AnyLayout(HStackLayout(spacing: WitlyBoardRow.iconSpacing)) : AnyLayout(VStackLayout(spacing: 6))
        return Button(action: action) {
            layout {
                CompoundIcon(icon, size: .medium, relativeTo: WitlyTokens.Fonts.note)
                    .foregroundStyle(accent.text)
                    .accessibilityHidden(true)
                Text(title)
                    .font(WitlyTokens.Fonts.note.weight(.semibold))
                    .foregroundStyle(isOn ? accent.text : WitlyTokens.ink)
                    .multilineTextAlignment(isLargeText ? .leading : .center)
            }
            .padding(.vertical, 9)
            .padding(.horizontal, isLargeText ? WitlyTokens.Space.insideTile : 3)
            .frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity, alignment: isLargeText ? .leading : .center)
            .background(isOn ? accent.tint : WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.quickButton))
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
    }
    
    // MARK: - Tiles
    
    private var tiles: some View {
        VStack(spacing: WitlyTokens.Space.betweenTiles) {
            mediaTile
            if isLargeText {
                witlyTile
                alertsTile
                knowsTile
                pinsTile
            } else {
                Grid(horizontalSpacing: WitlyTokens.Space.betweenTiles, verticalSpacing: WitlyTokens.Space.betweenTiles) {
                    GridRow {
                        // Without the switch there is nothing to say about Witly here.
                        if model.chatSwitch == nil { pinsTile } else { witlyTile }
                        alertsTile
                    }
                    GridRow {
                        knowsTile
                        if model.chatSwitch != nil { pinsTile }
                    }
                }
            }
        }
    }
    
    private var mediaTile: some View {
        Button { context.send(viewAction: .processTapMediaEvents) } label: {
            HStack(spacing: 9) {
                tileText(UntranslatedL10n.screenWitlyChatMenuMedia, value: UntranslatedL10n.screenWitlyChatInfoMediaAll, colour: accent.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                fan
                WitlyBoardChevron()
            }
            .padding(.vertical, 10)
            .padding(.horizontal, WitlyTokens.Space.insideTile)
            .frame(minHeight: 92)
            .background(accent.tint, in: .rect(cornerRadius: WitlyTokens.Radius.tile))
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.media)
    }
    
    /// The newest photo is on top.
    private var fan: some View {
        let photos = Array(model.photos.prefix(isLargeText ? 2 : 3).reversed())
        return HStack(spacing: -18) {
            ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                LoadableImage(mediaSource: photo.source, blurhash: photo.blurhash, size: photo.size, mediaProvider: context.mediaProvider) {
                    $0.scaledToFill()
                } placeholder: {
                    WitlyTokens.field
                }
                .frame(width: 43, height: 54)
                .clipShape(.rect(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(accent.tint, lineWidth: 2) }
                .rotationEffect(.degrees(index == photos.count - 1 ? 10 : index == 0 ? -9 : 0))
            }
        }
        .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var witlyTile: some View {
        if let chatSwitch = model.chatSwitch {
            tile(UntranslatedL10n.screenWitlyOffSwitchTitle, value: chatSwitch.isOn ? UntranslatedL10n.screenWitlySettingsOn : UntranslatedL10n.screenWitlySettingsOff) {
                WitlyMascotView(chatSwitch.isOn ? .rest : .doze, size: 38, isAnimated: true)
            } action: {
                model.openWitlyInChat()
            }
            .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.witly)
        }
    }
    
    private var alertsTile: some View {
        tile(L10n.screenRoomDetailsNotificationTitle, value: state.witlyAlertsText) {
            tileIcon(state.areNotificationsMuted ? \.notificationsOff : \.notifications)
        } action: {
            context.send(viewAction: .processTapNotifications)
        }
        .disabled(state.notificationSettingsState.isLoading)
        .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.notifications)
    }
    
    private var knowsTile: some View {
        tile(UntranslatedL10n.screenWitlyKnowsTitle, value: UntranslatedL10n.screenWitlySettingsLocked, isNew: hasNews) {
            tileIcon(\.lock)
        } action: {
            context.send(viewAction: .processTapWitlyKnows)
        }
        .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.chatInfoRow)
    }
    
    private var pinsTile: some View {
        tile(UntranslatedL10n.screenWitlyChatInfoPins, value: state.witlyPinsText) {
            tileIcon(\.pin)
        } action: {
            context.send(viewAction: .processTapPinnedEvents)
        }
        .disabled(state.pinnedEventsActionState.isLoading)
        .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.pins)
    }
    
    private func tileIcon(_ icon: KeyPath<CompoundIcons, Image>) -> some View {
        CompoundIcon(icon, size: .custom(25), relativeTo: WitlyTokens.Fonts.body)
            .foregroundStyle(accent.text)
    }
    
    private func tile(_ title: String, value: String, isNew: Bool = false, @ViewBuilder art: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                art()
                    .frame(minHeight: 30)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                tileText(title, value: value)
            }
            .padding(WitlyTokens.Space.insideTile)
            .frame(maxWidth: .infinity, minHeight: 114, maxHeight: .infinity, alignment: .topLeading)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.tile))
            .overlay(alignment: .topTrailing) {
                if isNew {
                    Circle()
                        .fill(accent.text)
                        .frame(width: 8, height: 8)
                        .padding(14)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel([title, isNew ? UntranslatedL10n.screenWitlyKnowsNew : nil, value].compactMap(\.self).joined(separator: ", "))
    }
    
    private func tileText(_ title: String, value: String, colour: Color = WitlyTokens.ink) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(colour)
            Text(value)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
        }
        .multilineTextAlignment(.leading)
    }
    
    // MARK: - Rows
    
    @ViewBuilder
    private var moreRows: some View {
        let hasImagePacks = state.hasImagePacks && model.canChangeAccess(state)
        let hasSecurity = model.hasSecurity(state)
        if model.showsPolls || hasImagePacks || hasSecurity {
            WitlyBoardGroup {
                if model.showsPolls {
                    row(\.polls, L10n.screenPollsHistoryTitle, .processTapPolls)
                        .accessibilityIdentifier(A11yIdentifiers.roomDetailsScreen.pollsHistory)
                }
                if hasImagePacks {
                    row(\.reaction, L10n.screenRoomImagePacksTitle, .processTapImagePacks)
                }
                if hasSecurity {
                    WitlyBoardRow(icon: .system(.shield), title: UntranslatedL10n.screenWitlyChatInfoSecurity) {
                        model.openSecurity(context: context)
                    }
                    .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.security)
                }
            }
        }
    }
    
    /// Each only where today's chat info offers it. Their pages are in `Witly/Groups/`.
    @ViewBuilder
    private var peopleRows: some View {
        if state.dmRecipientInfo != nil {
            WitlyBoardGroup {
                pageRow(\.userProfile, L10n.screenRoomDetailsProfileRowTitle, .processTapRecipientProfile)
            }
        } else if state.witlyIsGroup {
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyChatInfoGroup) {
                pageRow(\.user, L10n.commonPeople, value: peopleCount, .processTapPeople)
                    .accessibilityIdentifier(A11yIdentifiers.roomDetailsScreen.people)
                if model.canChangeDetails(state) {
                    row(\.edit, UntranslatedL10n.screenWitlyChatInfoGroupDetails, .processTapEdit)
                }
                if state.canEditRolesOrPermissions {
                    row(\.admin, UntranslatedL10n.screenWitlyChatInfoRoles, .processTapRolesAndPermissions)
                }
                if state.canSeeKnockingRequests {
                    pageRow(\.askToJoin, L10n.screenRoomDetailsRequestsToJoinTitle, value: state.knockRequestsCount > 0 ? "\(state.knockRequestsCount)" : nil,
                            .processTapRequestsToJoin)
                }
            }
        }
    }
    
    /// Report, block and leave. Step 25 of the redesign changes them.
    private var lastRows: some View {
        WitlyBoardGroup {
            if state.reportRoomEnabled {
                actionRow(\.chatProblem, UntranslatedL10n.screenWitlyChatInfoReportAction, note: UntranslatedL10n.screenWitlyChatInfoReportNote,
                          isDanger: false, .processTapReport)
            }
            if let person = state.dmRecipientInfo?.member {
                actionRow(\.block, person.isIgnored ? L10n.screenDmDetailsUnblockUser : L10n.screenDmDetailsBlockUser,
                          note: state.witlyBlock.note(isBlocked: person.isIgnored), isDanger: !person.isIgnored,
                          person.isIgnored ? .processTapUnignore : .processTapIgnore)
                    .disabled(state.isProcessingIgnoreRequest)
                    .accessibilityIdentifier(WitlyChatInfoA11yIdentifiers.block)
            }
            if leaving != .hidden {
                actionRow(\.leave, leaving.removal == nil ? UntranslatedL10n.screenWitlyChatInfoLeaveAction : UntranslatedL10n.screenWitlyChatInfoRemoveAction,
                          .processTapLeave)
            }
        }
    }
    
    private var leaving: WitlyLeaving {
        state.witlyLeaving(model.platform, isFromAnotherApp: model.isFromAnotherApp)
    }
    
    private func row(_ icon: KeyPath<CompoundIcons, Image>, _ title: String, value: String? = nil, _ action: RoomDetailsScreenViewAction) -> some View {
        WitlyBoardRow(icon: .compound(icon), title: title, value: value) { context.send(viewAction: action) }
    }
    
    /// One whose page would open twice after two quick taps.
    private func pageRow(_ icon: KeyPath<CompoundIcons, Image>, _ title: String, value: String? = nil, _ action: RoomDetailsScreenViewAction) -> some View {
        WitlyBoardRow(icon: .compound(icon), title: title, value: value) { model.open(action, context: context) }
    }
    
    /// One that does something here, so it has no arrow.
    private func actionRow(_ icon: KeyPath<CompoundIcons, Image>, _ title: String, note: String? = nil, isDanger: Bool = true,
                           _ action: RoomDetailsScreenViewAction) -> some View {
        WitlyChatActionRow(icon: icon, title: title, note: note, isDanger: isDanger) { context.send(viewAction: action) }
    }
}

private struct WitlyChatActionRow: View {
    @Environment(\.isEnabled) private var isEnabled
    
    let icon: KeyPath<CompoundIcons, Image>
    let title: String
    let note: String?
    let isDanger: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            WitlyBoardRowLayout {
                WitlyBoardRowText(title: title, note: note, isDanger: isDanger)
            } icon: {
                WitlyBoardIconView(icon: .compound(icon), isDanger: isDanger)
            } end: {
                if !isEnabled {
                    ProgressView()
                }
            }
        }
        .buttonStyle(WitlyBoardPressedStyle())
    }
}

/// What Element asks before it leaves or blocks, and its other alerts, word for word as in `RoomDetailsScreen`. Only a chat that goes
/// from Chats has words of its own (`WitlyChatRemoval`). The question before blocking is our card, whose words can all be read.
private struct WitlyChatInfoQuestions: ViewModifier {
    @Bindable var context: RoomDetailsScreenViewModel.Context
    let removal: WitlyChatRemoval?
    
    private var leaveQuestion: Binding<WitlyLeaveQuestion?> {
        Binding(get: { context.leaveRoomAlertItem.map { WitlyLeaveQuestion($0, removal: removal) } },
                set: { question in
                    if question == nil {
                        context.leaveRoomAlertItem = nil
                    }
                })
    }
    
    private var blockQuestion: Binding<WitlyQuestion?> {
        Binding(get: {
            context.ignoreUserRoomAlertItem.map { item in
                .blocking(title: item.title, message: item.description, confirm: item.confirmationTitle, cancel: item.cancelTitle,
                          isBlock: item.action == .ignore) { context.send(viewAction: item.viewAction) }
            }
        }, set: { question in
            if question == nil {
                context.ignoreUserRoomAlertItem = nil
            }
        })
    }
    
    func body(content: Content) -> some View {
        content
            .alert(item: $context.alertInfo)
            .alert(item: leaveQuestion) { question in
                Button(L10n.actionCancel, role: .cancel) { }
                    .keyboardShortcut(.defaultAction)
                Button(question.confirmTitle, role: .destructive) { context.send(viewAction: .confirmLeave) }
            } message: { question in
                Text(question.message)
            }
            .witlyQuestion(blockQuestion, holding: context.witlyHold)
    }
}

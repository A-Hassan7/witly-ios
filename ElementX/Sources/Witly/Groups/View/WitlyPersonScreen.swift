//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Profile" of a person in a chat. What its rows do and ask is that of Element's page and of its sheet for a member.
struct WitlyPersonScreen: View {
    @Environment(\.witlyAccent) private var accent
    @ObservedObject var context: RoomMemberDetailsScreenViewModel.Context
    let model: WitlyPersonModel
    
    @ScaledMetric(relativeTo: .body) private var iconSize = 24.0
    @State private var hasNews = false
    @State private var oneTap = WitlyOneTap()
    
    private var state: RoomMemberDetailsScreenViewState {
        context.viewState
    }
    
    private var person: RoomMemberDetails? {
        state.memberDetails.map { model.shown($0) }
    }
    
    var body: some View {
        WitlyInChatPage(title: L10n.screenRoomMemberDetailsTitle) {
            if let person {
                identity(person)
                if state.showWithdrawVerificationSection {
                    withdrawVerification(person)
                }
                if !state.isOwnMemberDetails {
                    witlyRows(model.witly, name: person.witlyName)
                        // Again each time, so that the dot goes once the user has looked.
                        .task(id: model.witly) { await loadNews(model.witly) }
                    if !model.isBetweenTwo || model.otherApp != nil {
                        WitlyBoardGroup {
                            if !model.isBetweenTwo {
                                messageRow(model.witly)
                            }
                            if let otherApp = model.otherApp {
                                openAppRow(otherApp)
                            }
                            if let manage = model.manage?.context {
                                manageRows(manage)
                            }
                        }
                    }
                    lastRows(person)
                }
            }
        }
        .task(id: state.memberDetails?.id) {
            if let person { await model.loadManage(person) }
        }
        .modifier(WitlyPersonQuestions(context: context, name: person?.name))
        .background {
            if let manage = model.manage?.context {
                WitlyManageQuestions(context: manage)
            }
        }
        .track(screen: .User)
        .onAppear {
            oneTap.appeared()
            model.appeared()
        }
    }
    
    private func identity(_ person: RoomMemberDetails) -> some View {
        VStack(spacing: 10) {
            WitlyPersonPicture(name: person.witlyName, userID: person.id, avatarURL: person.avatarURL, size: 72, mediaProvider: context.mediaProvider) { url in
                context.send(viewAction: .displayAvatar(url))
            }
            .accessibilityLabel(person.avatarURL == nil ? L10n.a11yAvatar : L10n.a11yViewAvatar)
            Text(person.witlyName)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            if let app = model.platform.displayName {
                Text(app)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.muted)
            }
            if state.showVerifiedBadge {
                Label(L10n.commonVerified, icon: \.verified)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(maxWidth: .infinity)
    }
    
    // MARK: - Witly
    
    @ViewBuilder
    private func witlyRows(_ witly: WitlyPersonModel.Witly, name: String) -> some View {
        switch witly {
        case .thisChat(let roomID):
            privateRows(title: UntranslatedL10n.screenWitlyOffSwitchTitle, roomID: roomID)
        case .privateChat(let roomID):
            privateRows(title: UntranslatedL10n.screenWitlyPersonPrivateChat(name), roomID: roomID)
        case .groupOnly(let roomID):
            // The link belongs to the line, so without one there is neither.
            if model.canRuleOutPrivateChat {
                VStack(spacing: 8) {
                    WitlyChatPageFoot(text: UntranslatedL10n.screenWitlyPersonNoPrivateChat(name))
                    WitlyBoardGroup {
                        witlyRow(title: UntranslatedL10n.screenWitlyPersonWitlyInGroup, mascot: .rest, size: 26, roomID: roomID)
                    }
                }
            }
        }
    }
    
    private func privateRows(title: String, roomID: String) -> some View {
        WitlyBoardGroup {
            witlyRow(title: title, mascot: .idea, size: 28, roomID: roomID)
            knowsRow(roomID: roomID)
        }
    }
    
    private func witlyRow(title: String, mascot: WitlyMascotState, size: CGFloat, roomID: String) -> some View {
        // Not `.picture`, which stays beside the text when that is large. The mascot goes above it, as every icon does.
        Button { oneTap.open { model.links.openInChat(roomID) } } label: {
            WitlyBoardRowLayout {
                WitlyBoardRowText(title: title)
            } icon: {
                WitlyMascotView(mascot, size: max(size, iconSize))
                    .accessibilityHidden(true)
            } end: {
                WitlyBoardChevron()
            }
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.witly)
    }
    
    /// Says that there is something new, and nothing else: this is outside the lock.
    private func knowsRow(roomID: String) -> some View {
        Button { oneTap.open { model.links.openKnows(roomID) } } label: {
            WitlyBoardRowLayout {
                WitlyBoardRowText(title: UntranslatedL10n.screenWitlyKnowsTitle, value: UntranslatedL10n.screenWitlySettingsLocked)
            } icon: {
                WitlyBoardIconView(icon: .compound(\.lock))
            } end: {
                HStack(spacing: 8) {
                    if hasNews {
                        Circle()
                            .fill(accent.text)
                            .frame(width: 8, height: 8)
                    }
                    WitlyBoardChevron()
                }
            }
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityLabel([UntranslatedL10n.screenWitlyKnowsTitle, hasNews ? UntranslatedL10n.screenWitlyKnowsNew : nil,
                             UntranslatedL10n.screenWitlySettingsLocked].compactMap(\.self).joined(separator: ", "))
        .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.knows)
    }
    
    private func loadNews(_ witly: WitlyPersonModel.Witly) async {
        guard let roomID = witly.privateRoomID else { return }
        hasNews = await model.links.hasNews(roomID)
    }
    
    // MARK: - Rows
    
    private func messageRow(_ witly: WitlyPersonModel.Witly) -> some View {
        WitlyBoardRow(icon: .compound(\.chat), title: L10n.commonMessage) {
            if let roomID = witly.privateRoomID {
                oneTap.open { model.openChat(roomID) }
            } else {
                // Asks first, as it starts a chat.
                context.send(viewAction: .openDirectChat)
            }
        }
        .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.message)
    }
    
    private func openAppRow(_ otherApp: WitlyOtherAppLink) -> some View {
        WitlyBoardRow(icon: .compound(\.arrowUpRight), title: otherApp.title, note: otherApp.note, leads: false) {
            Task { await otherApp.open() }
        }
        .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.openApp)
    }
    
    @ViewBuilder
    private func manageRows(_ manage: ManageRoomMemberSheetViewModel.Context) -> some View {
        if manage.viewState.witlyCanRemove {
            WitlyBoardRow(icon: .compound(\.leave), title: UntranslatedL10n.screenWitlyPersonRemove, isDanger: true, leads: false) {
                manage.send(viewAction: .kick)
            }
            .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.remove)
        }
        if manage.viewState.witlyCanBan {
            WitlyBoardRow(icon: .compound(\.block), title: UntranslatedL10n.screenWitlyPersonBan,
                          note: model.platform.displayName.map { UntranslatedL10n.screenWitlyPersonBanNote($0) }, isDanger: true, leads: false) {
                manage.send(viewAction: .ban)
            }
            .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.ban)
        }
        if manage.viewState.witlyCanUnban {
            WitlyBoardRow(icon: .compound(\.restart), title: L10n.screenBottomSheetManageRoomMemberUnban, leads: false) {
                manage.send(viewAction: .unban)
            }
            .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.unban)
        }
    }
    
    /// Verifying and blocking, as on Element's page.
    private func lastRows(_ person: RoomMemberDetails) -> some View {
        WitlyBoardGroup {
            if state.witlyShowsVerify {
                WitlyBoardRow(icon: .compound(\.lock), title: L10n.commonVerifyUser) { context.send(viewAction: .verifyUser) }
            }
            WitlyBoardRow(icon: .compound(\.block), title: person.isIgnored ? L10n.screenRoomMemberDetailsUnblockUser : L10n.screenRoomMemberDetailsBlockUser,
                          note: state.witlyBlock.note(isBlocked: person.isIgnored), isDanger: !person.isIgnored, leads: false) {
                context.send(viewAction: person.isIgnored ? .showUnignoreAlert : .showIgnoreAlert)
            }
            .disabled(state.isProcessingIgnoreRequest)
            .opacity(state.isProcessingIgnoreRequest ? 0.5 : 1)
            .accessibilityIdentifier(person.isIgnored ? A11yIdentifiers.roomMemberDetailsScreen.unignore : A11yIdentifiers.roomMemberDetailsScreen.ignore)
        }
    }
    
    private func withdrawVerification(_ person: RoomMemberDetails) -> some View {
        VStack(spacing: 4) {
            Text(L10n.cryptoIdentityChangeProfilePinViolation(person.witlyName))
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(WitlyTokens.danger)
                .multilineTextAlignment(.center)
            WitlyTextButton(title: L10n.cryptoIdentityChangeWithdrawVerificationAction) { context.send(viewAction: .withdrawVerification) }
        }
    }
}

/// What Element asks on its page, word for word as in `RoomMemberDetailsScreen`. The question before blocking is our card.
private struct WitlyPersonQuestions: ViewModifier {
    @ObservedObject var context: RoomMemberDetailsScreenViewModel.Context
    /// The newest one, which Element's page may not have yet.
    let name: String?
    
    private var blockQuestion: Binding<WitlyQuestion?> {
        Binding(get: {
            context.ignoreUserAlert.map { item in
                .blocking(title: item.title, message: item.description, confirm: item.confirmationTitle, cancel: item.cancelTitle,
                          isBlock: item.action == .ignore) { context.send(viewAction: item.viewAction) }
            }
        }, set: { question in
            if question == nil {
                context.ignoreUserAlert = nil
            }
        })
    }
    
    func body(content: Content) -> some View {
        content
            .witlyQuestion(blockQuestion, holding: context.witlyHold)
            .alert(item: $context.alertInfo)
            .sheet(item: $context.inviteConfirmationUser) { user in
                SendInviteConfirmationView(userToInvite: user, mediaProvider: context.mediaProvider,
                                           witlyName: name) { context.send(viewAction: .createDirectChat) }
            }
            .interactiveQuickLook(item: $context.mediaPreviewItem, allowEditing: false)
    }
}

/// What Element asks before it removes or bans, word for word as in `ManageRoomMemberSheetView`.
private struct WitlyManageQuestions: View {
    @Bindable var context: ManageRoomMemberSheetViewModel.Context
    
    var body: some View {
        Color.clear
            .alert(item: Binding(get: { context.alertInfo?.witlyRed }, set: { context.alertInfo = $0 }))
    }
}

extension AlertInfo<ManageRoomMemberSheetViewAlertType> {
    /// With the button in red that removes or bans, which Element leaves in the usual colour.
    var witlyRed: Self {
        var question = self
        switch id {
        case .kick, .ban: question.secondaryButton?.role = .destructive
        case .unban: break
        }
        return question
    }
}

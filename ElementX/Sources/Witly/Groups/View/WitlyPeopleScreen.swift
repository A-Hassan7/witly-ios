//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "People" of a group, by name. A tap opens the person's page, which has what Element's sheet offers.
struct WitlyPeopleScreen: View {
    @ObservedObject var context: RoomMembersListScreenViewModel.Context
    
    @State private var query: String
    
    init(context: RoomMembersListScreenViewModel.Context, query: String = "") {
        self.context = context
        _query = State(initialValue: query)
    }
    
    var body: some View {
        let people = WitlyPeopleList(state: context.viewState, query: query)
        WitlyInChatPage(title: L10n.commonPeople) {
            WitlyPeopleSearchField(text: $query)
            if people.isEmpty, !query.isBlank {
                WitlyChatPageFoot(text: UntranslatedL10n.screenWitlyPeopleNobodyFound)
            }
            group(people.invited, heading: L10n.screenRoomMemberListPendingHeaderTitle(people.invited.count), isFromAnotherApp: people.isFromAnotherApp)
            group(people.joined, heading: nil, isFromAnotherApp: people.isFromAnotherApp)
            group(people.banned, heading: L10n.screenRoomMemberListBannedHeaderTitle(people.banned.count), isFromAnotherApp: people.isFromAnotherApp)
            if context.viewState.canInviteUsers {
                WitlyTextButton(title: L10n.actionInviteFriends) { context.send(viewAction: .invite) }
                    .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.invite)
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .alert(item: $context.alertInfo)
        .track(screen: .RoomMembers)
    }
    
    @ViewBuilder
    private func group(_ members: [RoomMemberDetails], heading: String?, isFromAnotherApp: Bool) -> some View {
        if !members.isEmpty {
            WitlyRowGroup(heading: heading, lines: .afterPicture) {
                ForEach(members) { member in
                    row(member, role: member.witlyRole(isFromAnotherApp: isFromAnotherApp))
                }
            }
        }
    }
    
    private func row(_ member: RoomMemberDetails, role: String?) -> some View {
        Button { open(member) } label: {
            HStack(spacing: WitlyFlirtingScreen.pictureSpacing) {
                LoadableAvatarImage(url: member.avatarURL, name: member.witlyName, contentID: member.id,
                                    avatarSize: .custom(WitlyFlirtingScreen.pictureSize), mediaProvider: context.mediaProvider)
                    // Leaves the room to the names.
                    .dynamicTypeSize(.large)
                    .accessibilityHidden(true)
                WitlyRowText(title: member.witlyName, subtitle: role)
                    .foregroundStyle(WitlyTokens.ink)
                WitlyRowChevron(color: WitlyTokens.muted)
            }
            .modifier(WitlyRowFrame())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.person)
    }
    
    /// The flow lets only the first of several quick taps through. `WitlyOneTap` would miss the end of the sheet to invite people.
    private func open(_ member: RoomMemberDetails) {
        context.send(viewAction: .selectMember(member))
        // Element shows a sheet first, for everybody but the user. This is its "View profile".
        context.manageMemeberViewModel?.context.send(viewAction: .displayDetails)
    }
}

private struct WitlyPeopleSearchField: View {
    @Environment(\.witlyAccent) private var accent
    @FocusState private var isFocused: Bool
    
    @Binding var text: String
    
    var body: some View {
        HStack(spacing: 8) {
            CompoundIcon(\.search, size: .small, relativeTo: WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
                .accessibilityHidden(true)
            TextField(text: $text, prompt: Text(UntranslatedL10n.screenWitlyPeopleSearch).foregroundStyle(WitlyTokens.muted)) {
                Text(UntranslatedL10n.screenWitlyPeopleSearch)
            }
            .font(WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.ink)
            .focused($isFocused)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .frame(minHeight: WitlyTokens.tapSize)
            .accessibilityIdentifier(WitlyGroupsA11yIdentifiers.search)
            
            if !text.isEmpty {
                Button { text = "" } label: {
                    CompoundIcon(\.close, size: .small, relativeTo: WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.actionClear)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 0)
        .background(WitlyTokens.field, in: .capsule)
        .overlay {
            Capsule().strokeBorder(accent.text, lineWidth: isFocused ? 2 : 0)
        }
        .contentShape(.capsule)
        .onTapGesture { isFocused = true }
    }
}

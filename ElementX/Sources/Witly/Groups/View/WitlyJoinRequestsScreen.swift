//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Requests to join" a group of Witly's own.
struct WitlyJoinRequestsScreen: View {
    @ObservedObject var context: KnockRequestsListScreenViewModel.Context
    
    private var state: KnockRequestsListScreenViewState {
        context.viewState
    }
    
    var body: some View {
        WitlyInChatPage(title: L10n.screenKnockRequestsListTitle) {
            if state.shouldDisplayEmptyView {
                WitlyChatPageHero(title: UntranslatedL10n.screenWitlyJoinRequestsEmptyTitle, messages: [UntranslatedL10n.screenWitlyJoinRequestsEmptyMessage]) {
                    WitlyMascotView(.read, size: 88, isAnimated: true)
                }
                .padding(.top, 20)
            } else if state.shouldDisplayRequests {
                ForEach(state.displayedRequests) { request in
                    WitlyJoinRequestCard(request: request, state: state, mediaProvider: context.mediaProvider) { context.send(viewAction: $0) }
                }
                if state.shouldDisplayAcceptAllButton {
                    WitlyTextButton(title: L10n.screenKnockRequestsListAcceptAllButtonTitle) { context.send(viewAction: .acceptAllRequests) }
                }
            }
        }
        // "Accept" doesn't ask, so a second tap would let in the next person.
        .witlyRestsWhenRowsGo(state.displayedRequests.map(\.id))
        .alert(item: $context.alertInfo)
    }
}

/// Who asks, why, and what the user may answer.
private struct WitlyJoinRequestCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let request: KnockRequestCellInfo
    let state: KnockRequestsListScreenViewState
    let mediaProvider: MediaProviderProtocol?
    let onAnswer: (KnockRequestsListScreenViewAction) -> Void
    
    private var name: String {
        UserProfile(userID: request.userID, displayName: request.displayName).witlyName
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            WitlyPersonRow(name: name, note: request.timestamp, userID: request.userID, avatarURL: request.avatarURL, mediaProvider: mediaProvider, spacing: 14)
            if let reason = request.reason, !reason.isBlank {
                Text(reason)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // "Accept" doesn't ask, so it stays on the right, where Element has it. With the largest text a word needs all of the width.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 4) {
                    accept
                    decline
                }
            } else {
                HStack(spacing: 8) {
                    decline
                    accept
                }
            }
            if state.canBan {
                WitlyTextButton(title: L10n.screenKnockRequestsListDeclineAndBanActionTitle, isDestructive: true) { onAnswer(.ban(eventID: request.eventID)) }
            }
        }
        .padding(WitlyTokens.Space.insideTile)
        .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
        .accessibilityElement(children: .contain)
    }
    
    @ViewBuilder
    private var accept: some View {
        if state.canAccept {
            WitlyMainButton(title: L10n.actionAccept) { onAnswer(.acceptRequest(eventID: request.eventID)) }
        }
    }
    
    @ViewBuilder
    private var decline: some View {
        if state.canDecline {
            WitlyTextButton(title: L10n.actionDecline) { onAnswer(.declineRequest(eventID: request.eventID)) }
        }
    }
}

//
// Copyright 2025 Element Creations Ltd.
// Copyright 2023-2025 New Vector Ltd.
//
// SPDX-License-Identifier: AGPL-3.0-only OR LicenseRef-Element-Commercial.
// Please see LICENSE files in the repository root for full details.
//

import Compound
import SwiftUI

struct TimelineItemStatusView: View {
    let timelineItem: EventBasedTimelineItemProtocol
    let adjustedDeliveryStatus: TimelineItemDeliveryStatus?
    @EnvironmentObject private var context: TimelineViewModel.Context
    
    private var isLastOutgoingMessage: Bool {
        timelineItem.isOutgoing && context.viewState.timelineState.uniqueIDs.last == timelineItem.id.uniqueID
    }
    
    var body: some View {
        mainContent
    }
    
    @ViewBuilder
    private var mainContent: some View {
        if context.viewState.timelineKind == .pinned {
            // Do not display any status when is a pinned events timeline
            EmptyView()
        } else if context.viewState.showReadReceipts, !timelineItem.properties.orderedReadReceipts.isEmpty {
            readReceipts
        } else if WitlyPicture.tick(for: timelineItem, status: adjustedDeliveryStatus, in: context) == nil { // WITLY SEAM (reels): else it is beside the time.
            deliveryStatusBadge
        }
    }
    
    @ViewBuilder
    var deliveryStatusBadge: some View {
        switch adjustedDeliveryStatus {
        case .sending where context.viewState.timelineState.witlyWaitingItemIDs.contains(timelineItem.id):
            witlyWaitingLabel
        case .sending:
            TimelineDeliveryStatusView(deliveryStatus: .sending)
        case .sent, .none:
            if isLastOutgoingMessage, timelineItem.properties.witlyUndelivered == nil { // WITLY SEAM (bridge notices)
                // We only display the sent icon for the latest outgoing message
                TimelineDeliveryStatusView(deliveryStatus: .sent)
            }
        case .sendingFailed:
            // Bubbles handle the case internally
            EmptyView()
        }
    }
    
    /// WITLY SEAM (waiting-messages)
    private var witlyWaitingLabel: some View {
        Button { context.send(viewAction: .itemSendInfoTapped(itemID: timelineItem.id)) } label: {
            Text(L10n.commonWaiting)
                .font(.compound.bodyXS)
                .foregroundStyle(.compound.textSecondary)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("witly-chat-waiting")
    }
    
    var readReceipts: some View {
        TimelineReadReceiptsView(timelineItem: timelineItem)
            .environmentObject(context)
    }
}

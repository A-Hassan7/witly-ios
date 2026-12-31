//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Element's pinned messages in the new look, with its timeline and what a tap or a hold on a message does.
struct WitlyChatPinsScreen: View {
    @ObservedObject var context: PinnedEventsTimelineScreenViewModel.Context
    @ObservedObject var timelineContext: TimelineViewModel.Context
    
    private var isSelecting: Bool {
        timelineContext.viewState.messageSelection.isActive
    }
    
    var body: some View {
        Group {
            if timelineContext.viewState.pinnedEventIDs.isEmpty {
                ScrollView {
                    WitlyKnowsHero(mascot: .rest, size: 98, title: UntranslatedL10n.screenWitlyChatPinsEmpty,
                                   message: UntranslatedL10n.screenWitlyChatPinsEmptyMessage)
                        .padding(.top, 40)
                }
                .scrollBounceBehavior(.basedOnSize)
            } else {
                TimelineView(timelineContext: timelineContext)
                    .background { WitlyChatWallpaper() }
                    .safeAreaInset(edge: .top, spacing: 0) {
                        WitlyBoardHeading(title: UntranslatedL10n.screenWitlyChatPinsMessage)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, WitlyTokens.Space.screenEdge)
                            .padding(.vertical, 8)
                            .background(WitlyTokens.paper)
                    }
            }
        }
        .witlyChatPage(title: UntranslatedL10n.screenWitlyChatInfoPins)
        .toolbar {
            if isSelecting {
                TimelineMessageSelectionToolbar { timelineContext.send(viewAction: .clearMessageSelection) }
            } else {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.actionClose) { context.send(viewAction: .close) }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isSelecting {
                TimelineMessageSelectionActionBar(context: timelineContext)
            }
        }
        .interactiveDismissDisabled()
        .timelineMediaPreview(viewModel: $context.mediaPreviewViewModel)
    }
}

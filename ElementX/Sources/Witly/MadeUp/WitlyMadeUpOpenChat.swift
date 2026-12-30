//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// A made-up chat in Element's own screen for one, as `RoomScreenCoordinator` puts it together.
final class WitlyMadeUpOpenChat {
    let composer = ComposerToolbarViewModel.mock()
    let suggestions: WitlyRoomSuggestionsViewModel
    private let room: RoomScreenViewModel
    private let timeline: TimelineViewModel
    
    /// - Parameters:
    ///   - chat: Who it is with.
    ///   - items: In place of the chat's own messages.
    ///   - showsIdeaCard: The card and the new message field, whatever the switch says.
    init(_ chat: WitlyMadeUp.Chat, items: [RoomTimelineItemProtocol]? = nil, showsIdeaCard: Bool = WitlyRedesign.showsIdeaCard) {
        let roomProxy = chat.roomProxy
        let clientProxy = WitlyMadeUp.clientProxy
        let userSession = UserSessionMock(.init(clientProxy: clientProxy, userSettings: .mock()))
        let timelineController = TimelineControllerMock(.init(roomProxy: roomProxy, timelineItems: items ?? chat.timelineItems,
                                                              paginationState: .init(backward: .endReached, forward: .endReached)))
        room = RoomScreenViewModel.mock(roomProxyMock: roomProxy, userSession: userSession)
        timeline = TimelineViewModel(roomProxy: roomProxy,
                                     timelineController: timelineController,
                                     userSession: userSession,
                                     mediaPlayerProvider: MediaPlayerProviderMock(),
                                     userIndicatorController: UserIndicatorControllerMock(),
                                     appMediator: AppMediatorMock(.init()),
                                     analyticsService: AnalyticsServiceMock(.init()),
                                     emojiProvider: EmojiProvider(userSettings: .mock()),
                                     linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                     timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        let assistant = WitlyMadeUp.assistant(clientProxy: clientProxy)
        suggestions = WitlyRoomSuggestionsViewModel(roomID: chat.id,
                                                    timelineController: timelineController,
                                                    apiClient: AGChatAPIClient(session: WitlySession()),
                                                    styleControlsStore: assistant.styleControls,
                                                    assistant: assistant)
        suggestions.platform = chat.platform
        if showsIdeaCard {
            suggestions.ideaCard = .init(composer: composer.context, undoStay: .seconds(3600))
        }
    }
    
    var screen: some View {
        ElementNavigationStack {
            RoomScreen(context: room.context,
                       timelineContext: timeline.context,
                       composerToolbar: ComposerToolbar(context: composer.context),
                       witlySuggestionsViewModel: suggestions)
        }
    }
}
#endif

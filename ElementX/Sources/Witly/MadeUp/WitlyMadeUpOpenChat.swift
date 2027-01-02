//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// A made-up chat in Element's own screen for one, as `RoomScreenCoordinator` puts it together.
final class WitlyMadeUpOpenChat {
    let composer: ComposerToolbarViewModel
    let suggestions: WitlyRoomSuggestionsViewModel
    let room: RoomScreenViewModel
    private let timeline: TimelineViewModel
    private let timelineController: TimelineControllerMock
    private let mediaProvider: MediaProviderMock?
    
    /// - Parameters:
    ///   - chat: Who it is with.
    ///   - ownRoomProxy: In place of a new one of the chat, where `ownTimelineController` needs the same.
    ///   - items: In place of the chat's own messages.
    ///   - showsIdeaCard: The card and the new message field, whatever the switch says.
    ///   - hasMapKey: Without one, whatever this build has.
    ///   - isImporting: Whether the chat's app still brings in chats.
    ///   - typing: Who is typing, by what the line calls them.
    ///   - hasCall: Whether a call is running in it, which the user hasn't joined.
    ///   - suggestions: In place of the chat's own ideas, with the card for `composer` if it has one.
    ///   - ownTimelineController: The app's own list of messages, in place of the mock with `items`. `show(_:)` doesn't reach it.
    ///   - focussedEventID: The message that it opens at.
    init(_ chat: WitlyMadeUp.Chat, roomProxy ownRoomProxy: JoinedRoomProxyMock? = nil, items: [RoomTimelineItemProtocol]? = nil, showsIdeaCard: Bool = WitlyRedesign.showsIdeaCard,
         hasMapKey: Bool = true, hasCall: Bool = false, isImporting: Bool = false, typing: [String] = [],
         composer: ComposerToolbarViewModel = .mock(), suggestions: WitlyRoomSuggestionsViewModel? = nil,
         ownTimelineController: TimelineControllerProtocol? = nil, focussedEventID: String? = nil) {
        self.composer = composer
        let roomProxy = ownRoomProxy ?? chat.roomProxy
        (roomProxy.infoPublisher.value as? RoomInfoProxyMock)?.hasRoomCall = hasCall
        roomProxy.typingMembersPublisher = CurrentValueSubject(typing).asCurrentValuePublisher()
        let clientProxy = WitlyMadeUp.clientProxy
        if isImporting, let eventType = WitlyHistoryImport.eventType(of: chat.platform) {
            clientProxy.witlyAccountDataEventEventTypeClosure = { .success($0 == eventType ? #"{"state": "importing"}"# : nil) }
        }
        let userSettings = UserSettings.mock()
        if !hasMapKey {
            let maps = userSettings.account.mapTilerConfiguration
            let own = maps.publisher.value
            maps.applyRemoteValue(.init(baseURL: own.baseURL, apiKey: nil, lightStyleID: own.lightStyleID, darkStyleID: own.darkStyleID))
        }
        let userSession = UserSessionMock(.init(clientProxy: clientProxy, userSettings: userSettings))
        let timelineController = TimelineControllerMock(.init(roomProxy: roomProxy, timelineItems: items ?? chat.timelineItems,
                                                              paginationState: .init(backward: .endReached, forward: .endReached)))
        self.timelineController = timelineController
        mediaProvider = userSession.mediaProvider as? MediaProviderMock
        room = RoomScreenViewModel.mock(roomProxyMock: roomProxy, userSession: userSession)
        timeline = TimelineViewModel(roomProxy: roomProxy,
                                     focussedEventID: focussedEventID,
                                     timelineController: ownTimelineController ?? timelineController,
                                     userSession: userSession,
                                     mediaPlayerProvider: MediaPlayerProviderMock(),
                                     userIndicatorController: UserIndicatorControllerMock(),
                                     appMediator: AppMediatorMock(.init()),
                                     analyticsService: AnalyticsServiceMock(.init()),
                                     emojiProvider: EmojiProvider(userSettings: .mock()),
                                     linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                     timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        if let suggestions {
            self.suggestions = suggestions
            return
        }
        let assistant = WitlyMadeUp.assistant(clientProxy: clientProxy)
        let ownSuggestions = WitlyRoomSuggestionsViewModel(roomID: chat.id,
                                                           timelineController: ownTimelineController ?? timelineController,
                                                           apiClient: AGChatAPIClient(session: WitlySession()),
                                                           styleControlsStore: assistant.styleControls,
                                                           assistant: assistant)
        ownSuggestions.platform = chat.platform
        if showsIdeaCard {
            ownSuggestions.ideaCard = .init(composer: composer.context, hasField: WitlyIdeaCard.canTakeIdea(in: roomProxy.infoPublisher.value, showsIdeaCard: true),
                                            undoStay: .seconds(3600), lowCreditsStay: .seconds(3600))
        }
        self.suggestions = ownSuggestions
    }
    
    var screen: some View {
        ElementNavigationStack {
            WitlyMadeUpOpened {
                RoomScreen(context: self.room.context,
                           timelineContext: self.timeline.context,
                           composerToolbar: ComposerToolbar(context: self.composer.context),
                           witlySuggestionsViewModel: self.suggestions)
            }
        }
    }
    
    /// Adds a message at the end, or puts it in the place of the one that is the same message.
    func show(_ item: RoomTimelineItemProtocol) {
        var items = timelineController.timelineItems
        if let index = items.firstIndex(where: { $0.id.uniqueID == item.id.uniqueID }) {
            items[index] = item
        } else {
            items.append(item)
        }
        timelineController.timelineItems = items
        timelineController.callbacks.send(.updatedTimelineItems(timelineItems: items, isSwitchingTimelines: false))
    }
    
    /// Loads these pictures in place of the mock's own. `picture` gets the address, and gives nil for one that is gone.
    func loadPictures(_ picture: @escaping (URL) -> UIImage?) {
        mediaProvider?.imageFromSourceSizeClosure = { _, _ in nil }
        mediaProvider?.loadImageRetryingOnReconnectionSizeClosure = { source, _ in
            let image = picture(source.url)
            return Task {
                guard let image else { throw MediaProviderError.failedRetrievingImage }
                return image
            }
        }
        mediaProvider?.loadImageDataFromSourceClosure = { source in
            guard let image = picture(source.url) else { return .failure(.failedRetrievingImage) }
            return .success(WitlyMadeUp.gif([image, image]))
        }
    }
    
    /// As a tap on what stands in place of the time of a message, such as "Edit not sent".
    func tapSendInfo(of itemID: TimelineItemIdentifier) {
        timeline.context.send(viewAction: .itemSendInfoTapped(itemID: itemID))
    }
    
    /// The list of who reacted.
    func showReactions(of itemID: TimelineItemIdentifier, key: String) {
        timeline.context.send(viewAction: .displayReactionSummary(itemID: itemID, key: key))
    }
    
    /// With the card, returns once the message field is there.
    func waitUntilOpen() async {
        while suggestions.ideaCard?.fieldHeight == 0, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}

/// Opens a page on top of an empty one, so that it has Back. Not on an iPad, where a chat stands beside the list and has none.
private struct WitlyMadeUpOpened<Page: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var isOpen = false
    @State private var wasOpened = false
    @ViewBuilder let page: () -> Page
    
    var body: some View {
        if horizontalSizeClass == .regular {
            page()
        } else {
            Color.compound.bgCanvasDefault
                .navigationTitle("Chats")
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(isPresented: $isOpen, destination: page)
                .onAppear {
                    guard !wasOpened else { return }
                    wasOpened = true
                    isOpen = true
                }
        }
    }
}
#endif

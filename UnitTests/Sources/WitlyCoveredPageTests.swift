//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// A page that opens over a chat takes the cursor out of its message field, on made-up chats.
struct WitlyCoveredPageTests {
    private let navigationStackCoordinator = NavigationStackCoordinator()
    
    @Test("A page over a chat takes the focus from the message field and leaves the draft")
    func pageOverAChat() {
        let chat = RoomScreenCoordinator(parameters: .init(userSession: UserSessionMock(.init()),
                                                           roomProxy: JoinedRoomProxyMock(.init(name: "Priya")),
                                                           timelineController: TimelineControllerMock(.init()),
                                                           mediaPlayerProvider: MediaPlayerProviderMock(),
                                                           emojiProvider: EmojiProvider(userSettings: .mock()),
                                                           linkMetadataProvider: LinkMetadataProvider(userSession: UserSessionMock(.init())),
                                                           completionSuggestionService: CompletionSuggestionServiceMock(configuration: .init()),
                                                           appMediator: AppMediatorMock(.init()),
                                                           analytics: AnalyticsServiceMock(.init()),
                                                           composerDraftService: ComposerDraftServiceMock(.init()),
                                                           timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                           userIndicatorController: UserIndicatorControllerMock()))
        navigationStackCoordinator.setRootCoordinator(chat)
        startTyping(in: chat)
        
        navigationStackCoordinator.push(PageCoordinator())
        
        checkFieldIsLeft(in: chat)
    }
    
    @Test("A page over a thread, which lies on a chat itself, does the same")
    func pageOverAThread() {
        let thread = ThreadTimelineScreenCoordinator(parameters: .init(userSession: UserSessionMock(.init()),
                                                                       roomProxy: JoinedRoomProxyMock(.init(name: "Priya")),
                                                                       focussedEventID: nil,
                                                                       timelineController: TimelineControllerMock(.init()),
                                                                       mediaPlayerProvider: MediaPlayerProviderMock(),
                                                                       emojiProvider: EmojiProvider(userSettings: .mock()),
                                                                       linkMetadataProvider: LinkMetadataProvider(userSession: UserSessionMock(.init())),
                                                                       completionSuggestionService: CompletionSuggestionServiceMock(configuration: .init()),
                                                                       appMediator: AppMediatorMock(.init()),
                                                                       analytics: AnalyticsServiceMock(.init()),
                                                                       composerDraftService: ComposerDraftServiceMock(.init()),
                                                                       timelineControllerFactory: TimelineControllerFactoryMock(.init()),
                                                                       userIndicatorController: UserIndicatorControllerMock()))
        navigationStackCoordinator.setRootCoordinator(PageCoordinator())
        navigationStackCoordinator.push(thread)
        startTyping(in: thread)
        
        navigationStackCoordinator.push(PageCoordinator())
        
        checkFieldIsLeft(in: thread)
    }
    
    // MARK: - Helpers
    
    private func startTyping(in page: WitlyCoveredPage) {
        page.witlyComposer.process(timelineAction: .setText(plainText: "See you at eight", htmlText: nil))
        page.witlyComposer.process(timelineAction: .setFocus)
        #expect(page.witlyComposer.context.composerFocused)
    }
    
    private func checkFieldIsLeft(in page: WitlyCoveredPage) {
        #expect(!page.witlyComposer.context.composerFocused)
        #expect(page.witlyComposer.context.plainComposerText.string == "See you at eight")
    }
}

private class PageCoordinator: CoordinatorProtocol { }

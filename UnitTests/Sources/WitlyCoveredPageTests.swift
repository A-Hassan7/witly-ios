//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing
import WysiwygComposer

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
    
    @Test("The message field gets the focus with the cursor after its draft")
    func focusOnADraft() throws {
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first))
        window.rootViewController = UIHostingController(rootView: MessageComposerTextField(placeholder: "Message",
                                                                                           text: .constant(.init(string: "See you")),
                                                                                           presendCallback: .constant(nil),
                                                                                           selectedRange: .constant(.init(location: 0, length: 0)),
                                                                                           maxHeight: 250,
                                                                                           keyHandler: { _ in },
                                                                                           pasteHandler: { _ in }))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        let field = try #require(textView(in: window))
        #expect(field.text == "See you")
        field.selectedRange = .init(location: 0, length: 0)
        
        #expect(field.becomeFirstResponder())
        
        #expect(field.selectedRange == .init(location: 7, length: 0))
    }
    
    @Test("So does the field with the formatting bar")
    func focusOnADraftWithFormatting() {
        let wysiwygViewModel = WysiwygComposerViewModel()
        let viewModel = ComposerToolbarViewModel(roomProxy: JoinedRoomProxyMock(.init()),
                                                 wysiwygViewModel: wysiwygViewModel,
                                                 completionSuggestionService: CompletionSuggestionServiceMock(configuration: .init()),
                                                 mediaProvider: MediaProviderMock(.init()),
                                                 mentionDisplayHelper: ComposerMentionDisplayHelper.mock,
                                                 userSettings: .mock(),
                                                 analyticsService: AnalyticsServiceMock(.init()),
                                                 composerDraftService: ComposerDraftServiceMock(.init()))
        let field = wysiwygViewModel.textView
        field.text = "See you"
        field.selectedRange = .init(location: 0, length: 0)
        
        withExtendedLifetime(viewModel) {
            NotificationCenter.default.post(name: UITextView.textDidBeginEditingNotification, object: field)
        }
        
        #expect(field.selectedRange == .init(location: 7, length: 0))
    }
    
    @Test("A cursor within the draft stays")
    func cursorWithinADraft() {
        let field = UITextView()
        field.text = "See you"
        field.selectedRange = .init(location: 3, length: 0)
        
        field.witlyStartAfterDraft()
        
        #expect(field.selectedRange == .init(location: 3, length: 0))
    }
    
    // MARK: - Helpers
    
    private func textView(in view: UIView) -> UITextView? {
        view as? UITextView ?? view.subviews.lazy.compactMap { textView(in: $0) }.first
    }
    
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

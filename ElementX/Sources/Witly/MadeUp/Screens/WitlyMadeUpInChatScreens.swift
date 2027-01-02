//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Combine
import SwiftUI

/// "Witly in this chat" as it is in the app, without Flirting. With `WITLY_CHAT=reading` and `WITLY_IDEA_CARD=1` for a chat that is only for reading.
class WitlyMadeUpInChatScreen: WitlyMadeUpScreen {
    fileprivate let coordinator = NavigationStackCoordinator()
    private var flow: WitlyInChatFlowCoordinator?
    private static var shown: WitlyMadeUpInChatScreen?
    
    override class var name: String {
        "in-chat"
    }
    
    /// "Flirting" in Developer options.
    fileprivate var showsFlirting: Bool {
        false
    }
    
    fileprivate var assistant: WitlyAssistant {
        WitlyMadeUp.assistant(showsFlirting: showsFlirting)
    }
    
    fileprivate func open(_ flow: WitlyInChatFlowCoordinator, _ assistant: WitlyAssistant) {
        flow.openChat(roomID: WitlyMadeUp.chats[0].id)
    }
    
    /// On a navigation stack, so that what the page leads to opens as well.
    override func start(in context: Context) -> CoordinatorProtocol? {
        Self.shown = self
        let assistant = assistant
        let flow = WitlyInChatFlowCoordinator(navigationStackCoordinator: coordinator, assistant: assistant, mediaProvider: nil, onShowIdeas: { _ in },
                                              hasField: WitlyIdeaCard.canTakeIdea(in: WitlyMadeUp.chats[0].roomProxy.infoPublisher.value))
        self.flow = flow
        coordinator.setRootCoordinator(PlaceholderScreenCoordinator(hideBrandChrome: true))
        open(flow, assistant)
        WitlyMadeUp.scrollIfAsked()
        return coordinator
    }
}

/// The same while Developer options show Flirting, which is off in the chat.
class WitlyMadeUpInChatFlirtingOffScreen: WitlyMadeUpInChatScreen {
    override class var name: String {
        "in-chat-flirting-off"
    }
    
    override fileprivate var showsFlirting: Bool {
        true
    }
}

/// The same with Flirting on.
final class WitlyMadeUpInChatFlirtingOnScreen: WitlyMadeUpInChatFlirtingOffScreen {
    override class var name: String {
        "in-chat-flirting"
    }
    
    override fileprivate func open(_ flow: WitlyInChatFlowCoordinator, _ assistant: WitlyAssistant) {
        super.open(flow, assistant)
        Task { await assistant.styleControls.setRoomOverride(roomID: WitlyMadeUp.chats[0].id, controlID: WitlyStyleControlsStore.flirtID, optionID: "on") }
    }
}

/// The same with Witly off.
final class WitlyMadeUpInChatOffScreen: WitlyMadeUpInChatScreen {
    override class var name: String {
        "in-chat-off"
    }
    
    override fileprivate var assistant: WitlyAssistant {
        WitlyMadeUp.assistant(isOff: true)
    }
}

/// The same with a server that lists no switches.
final class WitlyMadeUpInChatNoSwitchesScreen: WitlyMadeUpInChatFlirtingOffScreen {
    override class var name: String {
        "in-chat-no-switches"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /ai/catalog": #"{"prompts": [{"feature": "suggestions/me_wittier", "is_default": true, "style_controls": []}]}"#]) { $1 }
    }
}

/// "Flirting", with one chat where it is on.
final class WitlyMadeUpFlirtingScreen: WitlyMadeUpInChatFlirtingOffScreen {
    override class var name: String {
        "flirting"
    }
    
    override fileprivate func open(_ flow: WitlyInChatFlowCoordinator, _ assistant: WitlyAssistant) {
        flow.openFlirting(appsWithChats: WitlyMadeUp.clientProxy.witlyAppsWithChats) { WitlyMadeUp.knownChats }
        Task { await assistant.styleControls.setRoomOverride(roomID: WitlyMadeUp.chats[2].id, controlID: WitlyStyleControlsStore.flirtID, optionID: "on") }
    }
}

/// "Flirting" with an app that has no chats yet.
class WitlyMadeUpFlirtingNoChatsScreen: WitlyMadeUpInChatFlirtingOffScreen {
    override class var name: String {
        "flirting-no-chats"
    }
    
    fileprivate var appsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never> {
        Just([]).eraseToAnyPublisher()
    }
    
    override fileprivate func open(_ flow: WitlyInChatFlowCoordinator, _ assistant: WitlyAssistant) {
        flow.openFlirting(appsWithChats: appsWithChats) { [] }
    }
}

/// "Flirting" without an app.
final class WitlyMadeUpFlirtingNoAppScreen: WitlyMadeUpFlirtingNoChatsScreen {
    override class var name: String {
        "flirting-no-app"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": "[]"]) { $1 }
    }
}

/// "Flirting" with an app that has to be connected again.
final class WitlyMadeUpFlirtingStoppedScreen: WitlyMadeUpFlirtingNoChatsScreen {
    override class var name: String {
        "flirting-stopped"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer([.whatsapp: .stopped]))]) { $1 }
    }
}

/// The same once its account is gone completely. Its chats are none that "Flirting" lists.
final class WitlyMadeUpFlirtingSignedOutScreen: WitlyMadeUpFlirtingNoChatsScreen {
    override class var name: String {
        "flirting-signed-out"
    }
    
    override fileprivate var appsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never> {
        Just([.whatsapp]).eraseToAnyPublisher()
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer([.whatsapp: .signedOut]))]) { $1 }
    }
}

/// The same with two of them.
final class WitlyMadeUpFlirtingStoppedSeveralScreen: WitlyMadeUpFlirtingNoChatsScreen {
    override class var name: String {
        "flirting-stopped-several"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer([.whatsapp: .stopped, .slack: .stopped]))]) { $1 }
    }
}

/// "Flirting" while it isn't known which apps are connected.
final class WitlyMadeUpFlirtingUnknownScreen: WitlyMadeUpFlirtingNoChatsScreen {
    override class var name: String {
        "flirting-unknown"
    }
    
    override var answers: [String: WitlyMadeUpAnswer] {
        super.answers.merging(["GET /bridges": .init(WitlyMadeUp.bridgesAnswer([.whatsapp: .unheardOf]))]) { $1 }
    }
}

/// The page with the check before Witly is turned off. What Witly learned here goes.
class WitlyMadeUpInChatTurnOffScreen: WitlyMadeUpScreen {
    override class var name: String {
        "in-chat-turn-off"
    }
    
    fileprivate var service: WitlyPreviewContextService {
        .init(offCheckResult: .init(code: "1", things: 23, media: ["photo": 3], aboutYou: 2, askAnswers: 1))
    }
    
    /// Whether the button is tapped too.
    fileprivate var confirms: Bool {
        false
    }
    
    override var view: AnyView {
        WitlyMadeUp.scrollIfAsked()
        let model = WitlyInChatModel(roomID: WitlyMadeUp.chats[0].id, assistant: WitlyMadeUp.assistant(service: service), apiClient: .init(session: WitlySession()))
        let confirms = confirms
        return AnyView(ElementNavigationStack {
            WitlyInChatScreen(model: model)
                .task {
                    model.chatSwitch.set(false)
                    guard confirms, let check = model.chatSwitch.check else { return }
                    await check.check()
                    await check.forget()
                }
        })
    }
}

final class WitlyMadeUpInChatTurnOffOneScreen: WitlyMadeUpInChatTurnOffScreen {
    override class var name: String {
        "in-chat-turn-off-one"
    }
    
    override fileprivate var service: WitlyPreviewContextService {
        .init(offCheckResult: .init(code: "1", things: 1))
    }
}

/// Witly learned nothing here, but other things go.
final class WitlyMadeUpInChatTurnOffOtherScreen: WitlyMadeUpInChatTurnOffScreen {
    override class var name: String {
        "in-chat-turn-off-other"
    }
    
    override fileprivate var service: WitlyPreviewContextService {
        .init(offCheckResult: .init(code: "1", media: ["photo": 3], aboutYou: 2, askAnswers: 1))
    }
}

/// Only saved answers of Ask Witly go.
final class WitlyMadeUpInChatTurnOffAnswersScreen: WitlyMadeUpInChatTurnOffScreen {
    override class var name: String {
        "in-chat-turn-off-answers"
    }
    
    override fileprivate var service: WitlyPreviewContextService {
        .init(offCheckResult: .init(code: "1", askAnswers: 3))
    }
}

final class WitlyMadeUpInChatTurnOffNothingScreen: WitlyMadeUpInChatTurnOffScreen {
    override class var name: String {
        "in-chat-turn-off-nothing"
    }
    
    override fileprivate var service: WitlyPreviewContextService {
        .init(offCheckResult: .init(code: "1"))
    }
}

/// The check never ends.
final class WitlyMadeUpInChatTurnOffCheckingScreen: WitlyMadeUpInChatTurnOffScreen {
    override class var name: String {
        "in-chat-turn-off-checking"
    }
    
    override fileprivate var service: WitlyPreviewContextService {
        .init(isStuck: true)
    }
}

final class WitlyMadeUpInChatTurnOffCheckFailedScreen: WitlyMadeUpInChatTurnOffScreen {
    override class var name: String {
        "in-chat-turn-off-check-failed"
    }
    
    override fileprivate var service: WitlyPreviewContextService {
        .init(error: AGChatAPIError(status: 503, detail: ""))
    }
}

final class WitlyMadeUpInChatTurnOffOfflineScreen: WitlyMadeUpInChatTurnOffScreen {
    override class var name: String {
        "in-chat-turn-off-offline"
    }
    
    override fileprivate var service: WitlyPreviewContextService {
        .init(error: URLError(.notConnectedToInternet))
    }
}

/// The check worked, and turning off didn't.
final class WitlyMadeUpInChatTurnOffFailedScreen: WitlyMadeUpInChatTurnOffScreen {
    override class var name: String {
        "in-chat-turn-off-failed"
    }
    
    override fileprivate var service: WitlyPreviewContextService {
        .init(forgetError: AGChatAPIError(status: 503, detail: ""))
    }
    
    override fileprivate var confirms: Bool {
        true
    }
}

/// The same without an answer, so that it may have worked.
final class WitlyMadeUpInChatTurnOffUnconfirmedScreen: WitlyMadeUpInChatTurnOffScreen {
    override class var name: String {
        "in-chat-turn-off-unconfirmed"
    }
    
    override fileprivate var service: WitlyPreviewContextService {
        .init(forgetError: URLError(.networkConnectionLost))
    }
    
    override fileprivate var confirms: Bool {
        true
    }
}

/// Priya's chat with the menu of ⋯ open. With `WITLY_LOOK=1` it has the picture of the chat, as in the app.
class WitlyMadeUpChatMenuScreen: WitlyMadeUpScreen {
    override class var name: String {
        "chat-menu"
    }
    
    fileprivate var highlighted: WitlyChatMenuItem? {
        nil
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpChatMenuView(highlighted: highlighted))
    }
}

/// The same with the finger that held ⋯ over a row.
final class WitlyMadeUpChatMenuSlideScreen: WitlyMadeUpChatMenuScreen {
    override class var name: String {
        "chat-menu-slide"
    }
    
    override fileprivate var highlighted: WitlyChatMenuItem? {
        .media
    }
}

private struct WitlyMadeUpChatMenuView: View {
    let highlighted: WitlyChatMenuItem?
    @State private var chat = WitlyMadeUpOpenChat(WitlyMadeUp.chats[0], showsIdeaCard: true)
    
    var body: some View {
        chat.screen
            .task {
                await chat.waitUntilOpen()
                chat.suggestions.openChatMenu()
                if let highlighted {
                    chat.suggestions.chatMenuSlide.show(highlighted)
                }
            }
    }
}
#endif

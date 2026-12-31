//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// Opens "Witly in this chat" and "Flirting" on a navigation stack, and what they lead to. Keep it while it `hasScreens`.
final class WitlyInChatFlowCoordinator {
    private let navigationStackCoordinator: NavigationStackCoordinator
    private let assistant: WitlyAssistant
    private let mediaProvider: MediaProviderProtocol?
    private let apiClient: AGChatAPIClient
    private let knowsFlowCoordinator: WitlyKnowsFlowCoordinator
    private let onConnectApp: (WitlyConnectedAppsStep?) -> Void
    private let onAsk: (String) -> Void
    private let onShowIdeas: ((String) -> Void)?
    private let hasField: Bool
    let findField: ((String) async -> Bool)? // Not private, for the tests.
    private var openPages = 0
    
    /// Whether a page it opened is still on the stack. Then it has to be kept, as the page needs it for its rows.
    var hasScreens: Bool {
        openPages > 0
    }
    
    /// - Parameters:
    ///   - onConnectApp: shows Connected apps, with the step on top if there is one. Over the app if nil, which doesn't work over another sheet.
    ///   - onAsk: shows Ask Witly for the chat with this ID. The same if nil.
    ///   - onShowIdeas: brings the user to the chat with this ID and shows its reply ideas. What this opened is gone by then.
    ///     Nil while an idea has nowhere to go there.
    ///   - hasField: whether the user can write in the chat, if this is for only one.
    ///   - findField: finds that out for the chat with this ID.
    ///   - onOpenMessage: shows a message behind a note of "Why these replies?" on top of it. What this opened goes for it if nil.
    init(navigationStackCoordinator: NavigationStackCoordinator, assistant: WitlyAssistant, mediaProvider: MediaProviderProtocol?,
         apiClient: AGChatAPIClient = .init(session: WitlySession()),
         onConnectApp: ((WitlyConnectedAppsStep?) -> Void)? = nil, onAsk: ((String) -> Void)? = nil, onShowIdeas: ((String) -> Void)?,
         hasField: Bool = true, findField: ((String) async -> Bool)? = nil, onOpenMessage: ((WitlyContextSource) -> Void)? = nil) {
        self.navigationStackCoordinator = navigationStackCoordinator
        self.assistant = assistant
        self.mediaProvider = mediaProvider
        self.apiClient = apiClient
        self.onConnectApp = onConnectApp ?? { assistant.actions.send(.showConnectedApps(opening: $0)) }
        self.onAsk = onAsk ?? { assistant.actions.send(.showConversation(.room(id: $0))) }
        self.onShowIdeas = onShowIdeas
        self.hasField = hasField
        self.findField = findField
        knowsFlowCoordinator = .init(navigationStackCoordinator: navigationStackCoordinator, knows: assistant.knows, mediaProvider: mediaProvider,
                                     onOpenMessage: onOpenMessage)
    }
    
    func openChat(roomID: String) {
        openChat(roomID: roomID, from: currentCoordinator)
    }
    
    /// - Parameters:
    ///   - appsWithChats: `witlyAppsWithChats` of the client.
    ///   - chats: those on the phone right now. Asked again while there are none.
    func openFlirting(appsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never>, chats: @escaping () -> [WitlyKnowsChat]) {
        let previous = currentCoordinator
        Task { await assistant.styleControls.loadSwitches(from: apiClient) }
        let model = WitlyFlirtingModel(chats: chats, apps: .init(service: apiClient), appsWithChats: appsWithChats)
        push(WitlyFlirtingScreen(model: model, styleControls: assistant.styleControls, mediaProvider: mediaProvider) { [onConnectApp] step in
            onConnectApp(step)
        } onChoose: { [weak self] chat in
            self?.openChat(roomID: chat.id, from: previous)
        })
    }
    
    func openKnows(_ destination: WitlyKnowsDestination) { // Not private, for the tests.
        // A second quick tap, also on the other row.
        guard !knowsFlowCoordinator.hasScreens else { return }
        knowsFlowCoordinator.open(destination)
    }
    
    // MARK: - Private
    
    private var currentCoordinator: CoordinatorProtocol? {
        navigationStackCoordinator.stackCoordinators.last ?? navigationStackCoordinator.rootCoordinator
    }
    
    private func openChat(roomID: String, from previous: CoordinatorProtocol?) {
        let model = WitlyInChatModel(roomID: roomID, assistant: assistant, apiClient: apiClient, hasField: hasField, findField: findField)
        let showIdeas: (() -> Void)? = onShowIdeas.map { onShowIdeas in
            { [weak self, weak previous] in
                guard let self else { return }
                if let previous {
                    navigationStackCoordinator.pop(to: previous)
                }
                onShowIdeas(roomID)
            }
        }
        push(WitlyInChatScreen(model: model, onShowIdeas: showIdeas) { [onAsk] in
            onAsk(roomID)
        } onOpenKnows: { [weak self] in
            self?.openKnows(.card(.chat(roomID: roomID)))
        } onOpenWhy: { [weak self] in
            self?.openKnows(.trace(.replies(roomID: roomID)))
        })
    }
    
    private func push(_ view: some View) {
        openPages += 1
        navigationStackCoordinator.push(WitlyInChatScreenCoordinator(view: AnyView(view))) { [weak self] in
            self?.openPages -= 1
        }
    }
}

private final class WitlyInChatScreenCoordinator: CoordinatorProtocol {
    private let view: AnyView
    
    init(view: AnyView) {
        self.view = view
    }
    
    func toPresentable() -> AnyView {
        view
    }
}

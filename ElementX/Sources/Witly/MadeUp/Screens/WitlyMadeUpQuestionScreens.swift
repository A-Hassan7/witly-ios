//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

// Questions of Element's that no other made-up screen leads to. Every button closes them.

/// Before the first message to somebody.
final class WitlyMadeUpInviteQuestionScreen: WitlyMadeUpScreen {
    override class var name: String {
        "question-invite"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { close in
            SendInviteConfirmationView(userToInvite: .init(user: .init(userID: "@nina:example.com", displayName: "Nina", avatarURL: nil), isUnknown: false),
                                       mediaProvider: nil, onInvite: close)
        })
    }
}

/// The same for somebody whom the user has no chat with yet.
final class WitlyMadeUpInviteNewContactQuestionScreen: WitlyMadeUpScreen {
    override class var name: String {
        "question-invite-new"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { close in
            SendInviteConfirmationView(userToInvite: .init(user: .init(userID: "@nina:example.com", displayName: "Nina", avatarURL: nil), isUnknown: true),
                                       mediaProvider: nil, onInvite: close)
        })
    }
}

/// Before a photo or a file is removed.
final class WitlyMadeUpRemoveFileQuestionScreen: WitlyMadeUpScreen {
    private let viewModel = TimelineMediaPreviewRedactConfirmationView_Previews.makeViewModel(contentType: .jpeg)
    
    override class var name: String {
        "question-remove-file"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [viewModel] close in
            if case .media(let item) = viewModel.state.currentItem {
                TimelineMediaPreviewRedactConfirmationView(item: item, context: viewModel.context, preferredColorScheme: nil)
                    .onReceive(viewModel.actions) { _ in close() }
            }
        })
    }
}

/// A message that didn't go to a verified person whose identity is new.
final class WitlyMadeUpNotSentQuestionScreen: WitlyMadeUpScreen {
    private let viewModel = ResolveVerifiedUserSendFailureScreenViewModel(failure: .changedIdentity(users: ["@nina:example.com"]), sendHandle: .mock,
                                                                          roomProxy: JoinedRoomProxyMock(.init()),
                                                                          userIndicatorController: UserIndicatorControllerMock())
    
    override class var name: String {
        "question-not-sent"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [viewModel] close in
            ResolveVerifiedUserSendFailureScreen(context: viewModel.context)
                .onReceive(viewModel.actionsPublisher) { _ in close() }
        })
    }
}
#endif

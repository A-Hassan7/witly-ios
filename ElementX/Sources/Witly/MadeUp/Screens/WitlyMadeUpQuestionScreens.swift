//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

// Questions of Element's that no other made-up screen leads to. A button closes them, except where it says so.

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

/// Before a log-out by somebody who has another device. It has no close button.
final class WitlyMadeUpRemoveDeviceQuestionScreen: WitlyMadeUpScreen {
    private let viewModel: SecureBackupLogoutConfirmationScreenViewModel = {
        let clientProxy = WitlyMadeUp.clientProxy
        clientProxy.secureBackupController = SecureBackupControllerMock(.init())
        return .init(userSession: UserSessionMock(.init(clientProxy: clientProxy)), mode: .confirmationOnly)
    }()
    
    override class var name: String {
        "question-remove-device"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { [viewModel] close in
            ElementNavigationStack {
                SecureBackupLogoutConfirmationScreen(context: viewModel.context)
            }
            .onReceive(viewModel.actions) { _ in close() }
        })
    }
}

/// The address of a chat, with the keyboard open. "Continue" doesn't close it, as there is no such chat.
final class WitlyMadeUpJoinByAddressScreen: WitlyMadeUpScreen {
    override class var name: String {
        "question-join-address"
    }
    
    override var view: AnyView {
        AnyView(WitlyMadeUpSheet { _ in
            JoinRoomByAddressView(context: JoinRoomByAddressView_Previews.viewModel.context)
        })
    }
}

/// What the "i" beside the caption of a photo opens, over the page of that photo.
final class WitlyMadeUpCaptionNoteScreen: WitlyMadeUpScreen {
    private let viewModel = MediaUploadPreviewScreen_Previews.viewModel
    
    override class var name: String {
        "question-captions"
    }
    
    override var view: AnyView {
        AnyView(ElementNavigationStack { [viewModel] in
            MediaUploadPreviewScreen(context: viewModel.context)
        }
        .task { [viewModel] in
            // The button it belongs to has to stand first.
            try? await Task.sleep(for: .seconds(1))
            viewModel.context.isPresentingMediaCaptionWarning = true
        })
    }
}
#endif

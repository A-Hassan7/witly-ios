//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// "Send to a chat": Element's chat picker over a page that stays. A tap on a chat chooses it, and sends nothing.
    func witlyChoosesChat(isPresented: Binding<Bool>, assistant: WitlyAssistant, onChoose: @escaping (WitlyAssistant.Destination) -> Void) -> some View {
        sheet(isPresented: isPresented) {
            WitlyChatPicker(assistant: assistant, onChoose: onChoose)
        }
    }
}

private struct WitlyChatPicker: View {
    let assistant: WitlyAssistant
    let onChoose: (WitlyAssistant.Destination) -> Void
    
    /// Made only once: a new one would end the search of the one before, as all of them share a list of chats.
    @State private var viewModel: RoomSelectionScreenViewModel?
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ZStack {
            if let viewModel {
                picker(viewModel)
            }
        }
        .onAppear {
            if viewModel == nil {
                viewModel = assistant.makeChatPicker?()
            }
        }
        .onDisappear { viewModel?.stop() }
    }
    
    private func picker(_ viewModel: RoomSelectionScreenViewModel) -> some View {
        ElementNavigationStack {
            RoomSelectionScreen(context: viewModel.context, witlyPicksOne: true)
        }
        .onReceive(viewModel.context.$viewState.compactMap(\.selectedRooms.first).first()) { room in
            onChoose(.init(chosen: room))
            dismiss()
        }
        .onReceive(viewModel.actionsPublisher) { action in
            if case .dismiss = action {
                dismiss()
            }
        }
    }
}

extension RoomSelectionScreenViewModel {
    /// Only the chats of this account, as the page below belongs to it.
    static func picker(userSession: UserSessionProtocol, appMediator: AppMediatorProtocol,
                       userIndicatorController: UserIndicatorControllerProtocol) -> RoomSelectionScreenViewModel {
        .init(payload: .mediaFiles(roomID: nil, mediaFiles: []), userSession: userSession, sessionsPublisher: .init([userSession]),
              appMediator: appMediator, userIndicatorController: userIndicatorController)
    }
}

extension WitlyAssistant.Destination {
    /// One without a name has a word for that. Otherwise its button would ask for a chat again.
    init(chosen room: RoomSelectionRoom) {
        self.init(roomID: room.id, name: room.title.isEmpty || room.title == room.id ? L10n.commonNoRoomName : room.title)
    }
}

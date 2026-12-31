//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension View {
    /// "Send to": Element's chat picker over a page that stays. A tap on a chat chooses it, and sends nothing.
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

/// A chat in the list "Send to" with large text. Element's row keeps a place free at its end, which cuts the words off.
struct WitlyLargeChatRow<Picture: View>: View {
    let room: RoomSelectionRoom
    let isSelected: Bool
    let action: () -> Void
    /// None with very large text.
    @ViewBuilder let picture: Picture
    
    var body: some View {
        ListRow(kind: .custom {
            Button(action: action) {
                HStack(spacing: ListRowPadding.horizontal) {
                    ListRowAccessory.multiSelection(isSelected)
                    picture
                    words
                }
                .padding(.horizontal, ListRowPadding.horizontal)
                .padding(.vertical, ListRowPadding.vertical)
                .accessibilityElement(children: .combine)
            }
            .accessibilityAddTraits(.isToggle)
        })
    }
    
    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            WitlyWholeWords(text: room.title)
                .font(.compound.bodyLG)
                .foregroundStyle(.compound.textPrimary)
            if let line = room.witlyDescription(isTextLarge: true) {
                WitlyWholeWords(text: line)
                    .font(.compound.bodySM)
                    .foregroundStyle(.compound.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension RoomSelectionRoom {
    /// The line below the name. Without one the name stands in the middle of the picture.
    /// - Parameter isTextLarge: then it is the app's name, as in Forward. With very large text there is no picture with a logo.
    func witlyDescription(isTextLarge: Bool) -> String? {
        if isTextLarge, let app = platform.displayName {
            return app
        }
        return description.isEmpty ? nil : description
    }
    
    /// Names the app too, as the same person can be there once for each.
    var witlyLabel: String {
        [title, platform.displayName, description].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: ", ")
    }
}

extension WitlyAssistant.Destination {
    /// One without a name has a word for that. Otherwise its button would ask for a chat again.
    init(chosen room: RoomSelectionRoom) {
        self.init(roomID: room.id, name: room.title.isEmpty || room.title == room.id ? L10n.commonNoRoomName : room.title)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Forward": the chats to send a message to. It is Element's page in the look of the redesign, on the same view model, which
/// also says how many can be chosen.
struct WitlyForwardScreen: View {
    /// How long a second tap on Send is taken for the same one.
    private static let sendPause = Duration.seconds(1)
    
    @ObservedObject var context: MessageForwardingScreenViewModel.Context
    
    @Environment(\.witlyAccent) private var accent
    @State private var isAtEnd = false
    @State private var isPaused = false
    
    private var chosenCount: Int {
        context.viewState.selectedRoomIDs.count
    }
    
    var body: some View {
        WitlyInChatPage(title: L10n.actionForward) {
            if !context.viewState.rooms.isEmpty {
                WitlyRowGroup(heading: UntranslatedL10n.screenWitlyMessageForwardChoose, lines: .afterPicture) {
                    ForEach(context.viewState.rooms) { room in
                        row(room)
                    }
                }
                .padding(.top, WitlyTokens.Space.betweenGroups)
            }
            // More chats are loaded when the end is in view.
            Color.clear
                .frame(height: 1)
                .accessibilityHidden(true)
                .onScrollVisibilityChange { isVisible in
                    isAtEnd = isVisible
                    loadMoreIfNeeded()
                }
        }
        .onChange(of: context.viewState.rooms.count) { loadMoreIfNeeded() }
        .onAppear { context.send(viewAction: .reachedTop) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WitlyMainButton(title: chosenCount == 0 ? L10n.actionSend : UntranslatedL10n.screenWitlyMessageForwardSend(chosenCount), action: send)
                .disabled(chosenCount == 0)
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.vertical, 10)
                .background(WitlyTokens.paper, ignoresSafeAreaEdges: .bottom)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.actionCancel) {
                    context.send(viewAction: .cancel)
                }
            }
        }
        .searchController(query: $context.searchQuery, showsCancelButton: false)
        .compoundSearchField()
        .disableAutocorrection(true)
    }
    
    // MARK: - Private
    
    private func row(_ room: MessageForwardingRoom) -> some View {
        let isChosen = context.viewState.selectedRoomIDs.contains(room.id)
        let isFull = context.viewState.isAtRoomSelectionLimit && !isChosen
        return Button { context.send(viewAction: .selectRoom(roomID: room.id)) } label: {
            HStack(spacing: WitlyFlirtingScreen.pictureSpacing) {
                RoomAvatarImage(avatar: room.avatar, avatarSize: .custom(WitlyFlirtingScreen.pictureSize), mediaProvider: context.mediaProvider)
                    .overlay(alignment: .bottomTrailing) {
                        if room.platform != .unknown {
                            WitlyAppLogo(platform: room.platform, size: 14)
                                .padding(2)
                                .background(WitlyTokens.paper, in: .circle)
                                .offset(x: 3, y: 2)
                        }
                    }
                    // Leaves the room to the names.
                    .dynamicTypeSize(.large)
                    .accessibilityHidden(true)
                WitlyRowText(title: room.title.isEmpty ? L10n.commonNoRoomName : room.title, subtitle: room.platform.displayName)
                    .foregroundStyle(WitlyTokens.ink)
                if isChosen {
                    CompoundIcon(\.check)
                        .foregroundStyle(accent.text)
                        .accessibilityHidden(true)
                }
            }
            .modifier(WitlyRowFrame())
        }
        .buttonStyle(.plain)
        .disabled(isFull)
        .opacity(isFull ? 0.5 : 1)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
    
    private func loadMoreIfNeeded() {
        guard isAtEnd else { return }
        context.send(viewAction: .reachedBottom)
    }
    
    /// The page closes once it is sent, and stays if it couldn't be. A second quick tap would send it twice.
    private func send() {
        guard !isPaused else { return }
        isPaused = true
        context.send(viewAction: .send)
        Task {
            try? await Task.sleep(for: Self.sendPause)
            isPaused = false
        }
    }
}

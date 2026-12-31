//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Forward": the chats to send a message to. It is Element's page in the look of the redesign, on the same view model, which
/// also says how many can be chosen.
struct WitlyForwardScreen: View {
    @ObservedObject var context: MessageForwardingScreenViewModel.Context
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isAtEnd = false
    
    private var picture: WitlyMessagePicture {
        .init(dynamicTypeSize: dynamicTypeSize)
    }
    
    private var chosenCount: Int {
        context.viewState.selectedRoomIDs.count
    }
    
    var body: some View {
        WitlyInChatPage(title: L10n.actionForward) {
            if !context.viewState.rooms.isEmpty {
                WitlyRowGroup(heading: UntranslatedL10n.screenWitlyMessageForwardChoose, lines: .from(picture.nameInset)) {
                    ForEach(context.viewState.rooms) { room in
                        row(room)
                    }
                }
                .padding(.top, WitlyTokens.Space.betweenGroups)
                // One chosen now wouldn't get it any more.
                .disabled(context.viewState.witlyIsSending)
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
            WitlyMainButton(title: chosenCount == 0 ? L10n.actionSend : UntranslatedL10n.screenWitlyMessageForwardSend(chosenCount),
                            isBusy: context.viewState.witlyIsSending) {
                context.send(viewAction: .send)
            }
            .disabled(chosenCount == 0 || context.viewState.witlyIsSending)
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
            HStack(alignment: picture.alignment, spacing: picture.spacing) {
                roomPicture(room)
                    .overlay(alignment: .bottomTrailing) {
                        if room.platform != .unknown {
                            WitlyAppLogo(platform: room.platform, size: picture.logoSize)
                                .padding(2)
                                .background(WitlyTokens.paper, in: .circle)
                                .offset(x: 3, y: 2)
                        }
                    }
                    // The size is the one above, which leaves the room to the names.
                    .dynamicTypeSize(.large)
                    .accessibilityHidden(true)
                words(of: room, isChosen: isChosen)
            }
            .modifier(WitlyRowFrame())
        }
        .buttonStyle(.plain)
        .disabled(isFull)
        .opacity(isFull ? 0.5 : 1)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
    
    /// The name, the app and the tick.
    @ViewBuilder
    private func words(of room: MessageForwardingRoom, isChosen: Bool) -> some View {
        let name = room.title.isEmpty ? L10n.commonNoRoomName : room.title
        if dynamicTypeSize.isAccessibilitySize {
            // Only the name shares its line with the tick, which leaves the app's name its size.
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top, spacing: picture.spacing) {
                    WitlyWholeWords(text: name)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isChosen {
                        // It is higher than a line of the name, and the rows below stay where they are.
                        tick.frame(height: 0, alignment: .top)
                    }
                }
                if let app = room.platform.displayName {
                    WitlyWholeWords(text: app)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
        } else {
            WitlyRowText(title: name, subtitle: room.platform.displayName)
                .foregroundStyle(WitlyTokens.ink)
            if isChosen {
                tick
            }
        }
    }
    
    private var tick: some View {
        CompoundIcon(\.check)
            .foregroundStyle(accent.text)
            .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private func roomPicture(_ room: MessageForwardingRoom) -> some View {
        if !room.avatar.hasURL, !WitlyPersonPicture.hasLetter(room.title, of: Self.contentID(of: room)) {
            WitlyPersonPicture(name: room.title, userID: Self.contentID(of: room), avatarURL: nil, size: picture.size, mediaProvider: context.mediaProvider)
        } else {
            RoomAvatarImage(avatar: room.avatar, avatarSize: .custom(picture.size), mediaProvider: context.mediaProvider)
        }
    }
    
    /// What `RoomAvatarImage` takes the colour from.
    private static func contentID(of room: MessageForwardingRoom) -> String {
        if case .heroes(let people) = room.avatar, let person = people.first {
            person.id
        } else {
            room.id
        }
    }
    
    private func loadMoreIfNeeded() {
        guard isAtEnd else { return }
        context.send(viewAction: .reachedBottom)
    }
}

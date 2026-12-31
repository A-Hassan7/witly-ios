//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Element's shared media in the new look, the newest at the top. What a tap or a hold does is that of its
/// `MediaEventsTimelineScreenViewModel`.
struct WitlyChatMediaScreen: View {
    @Bindable var context: MediaEventsTimelineScreenViewModel.Context
    
    @State private var sheetHeight = CGFloat.zero
    @State private var finger = WitlyFinger()
    
    private var state: MediaEventsTimelineScreenViewState {
        context.viewState
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                segments
                if state.shouldShowEmptyState {
                    WitlyKnowsHero(mascot: .rest, size: 98, title: state.screenMode == .media
                        ? UntranslatedL10n.screenWitlyChatMediaPhotosEmpty
                        : UntranslatedL10n.screenWitlyChatMediaFilesEmpty)
                        .padding(.top, 24)
                } else {
                    switch state.screenMode {
                    case .media: photos
                    case .files: files
                    }
                    end
                }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.vertical, 6)
        }
        .background { WitlyFingerMoveWatch(finger: finger) }
        .witlyChatPage(title: UntranslatedL10n.screenWitlyChatMenuMedia)
        .environmentObject(state.activeTimelineContext)
        .environment(\.timelineContext, state.activeTimelineContext)
        .timelineMediaPreview(viewModel: $context.mediaPreviewViewModel)
        .sheet(item: $context.mediaPreviewSheetViewModel) { sheet in
            if let mediaItem = sheet.state.currentItem.mediaItem {
                TimelineMediaPreviewDetailsView(item: mediaItem, context: sheet.context, preferredColorScheme: nil, sheetHeight: $sheetHeight)
                    .presentationDetents([.height(sheetHeight)])
            }
        }
    }
    
    private var segments: some View {
        HStack(spacing: 3) {
            segment(UntranslatedL10n.screenWitlyChatMediaPhotos, mode: .media)
            segment(UntranslatedL10n.screenWitlyChatMediaFiles, mode: .files)
        }
        .padding(4)
        .background(WitlyTokens.field, in: .rect(cornerRadius: 18))
        .fixedSize(horizontal: false, vertical: true)
    }
    
    private func segment(_ title: String, mode: MediaEventsTimelineScreenMode) -> some View {
        let isSelected = state.screenMode == mode
        return Button { context.send(viewAction: .changeScreenMode(mode)) } label: {
            Text(title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(isSelected ? WitlyTokens.ink : WitlyTokens.muted)
                .multilineTextAlignment(.center)
                .padding(5)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, maxHeight: .infinity)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 15)
                            .fill(WitlyTokens.paper)
                            .shadow(color: .black.opacity(0.13), radius: 2.5, y: 1)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    // MARK: - Photos and videos
    
    private var photos: some View {
        // Three beside each other on a phone, and more on an iPad.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100, maximum: 180), spacing: 6)], spacing: 6) {
            ForEach(state.groups) { group in
                Section {
                    ForEach(group.items) { item in
                        holdButton(item) {
                            photo(item)
                                .clipShape(.rect(cornerRadius: WitlyTokens.Radius.smallPicture))
                                .contentShape(.rect)
                        }
                    }
                } header: {
                    WitlyBoardHeading(title: group.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                }
            }
        }
    }
    
    @ViewBuilder
    private func photo(_ item: RoomTimelineItemViewState) -> some View {
        switch item.type {
        case .image(let item): ImageMediaEventsTimelineView(timelineItem: item)
        case .video(let item):
            VideoMediaEventsTimelineView(timelineItem: item)
                // Its length is written on the picture, which doesn't grow with the text.
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                // White on a dark fade, as it lies on a photo.
                .environment(\.colorScheme, .dark)
        // Of the other tab, for a moment after a change.
        default: EmptyView()
        }
    }
    
    // MARK: - Files
    
    private var files: some View {
        LazyVStack(spacing: WitlyTokens.Space.betweenGroups) {
            ForEach(state.groups) { group in
                WitlyBoardGroup(title: group.title) {
                    ForEach(group.items) { item in
                        file(item)
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func file(_ item: RoomTimelineItemViewState) -> some View {
        switch item.type {
        case .file(let file): fileRow(item, icon: \.document, name: file.content.filename, size: file.content.fileSize)
        case .audio(let audio): fileRow(item, icon: \.audio, name: audio.content.filename, size: audio.content.fileSize)
        case .voice(let voice):
            // Element's player, with its own button.
            VoiceMessageMediaEventsTimelineView(timelineItem: voice, playerState: playerState(of: voice))
                .padding(10)
                .accessibleLongPress(named: L10n.actionOpenContextMenu) {
                    context.send(viewAction: .longPressedItem(item: item))
                }
        default: EmptyView()
        }
    }
    
    private func fileRow(_ item: RoomTimelineItemViewState, icon: KeyPath<CompoundIcons, Image>, name: String, size: UInt?) -> some View {
        // As a `WitlyBoardRow`, which can't be held.
        holdButton(item) {
            WitlyBoardRowLayout {
                WitlyBoardRowText(title: name, note: size.map { Int64($0).formatted(.byteCount(style: .file)) })
            } icon: {
                WitlyBoardIconView(icon: .compound(icon))
            } end: {
                WitlyBoardChevron()
            }
        }
    }
    
    private func playerState(of voice: VoiceMessageRoomTimelineItem) -> AudioPlayerState {
        state.activeTimelineContext.viewState.audioPlayerStateProvider?(voice.id)
            ?? AudioPlayerState(id: .timelineItemIdentifier(voice.id), title: L10n.commonVoiceMessage, duration: 0)
    }
    
    /// A tap opens the item, and a hold its details.
    private func holdButton(_ item: RoomTimelineItemViewState, @ViewBuilder label: () -> some View) -> some View {
        WitlyHoldButton(finger: finger, holdName: L10n.actionOpenContextMenu) {
            context.send(viewAction: .tappedItem(item: item))
        } onHold: {
            context.send(viewAction: .longPressedItem(item: item))
        } label: {
            label()
        }
    }
    
    // MARK: - End
    
    private var end: some View {
        // Only a lazy stack says when it comes into view, which is when older ones are loaded.
        LazyVStack(spacing: WitlyTokens.Space.betweenGroups) {
            if state.screenMode == .media, !state.groups.isEmpty {
                WitlyChatPageFoot(text: UntranslatedL10n.screenWitlyChatMediaFoot)
            }
            ProgressView()
                .padding()
                .opacity(state.canBackPaginate ? 1 : 0)
                .accessibilityHidden(!state.canBackPaginate)
            Color.clear
                .frame(height: 1)
                .onAppear { context.send(viewAction: .oldestItemDidAppear) }
                .onDisappear { context.send(viewAction: .oldestItemDidDisappear) }
        }
    }
}

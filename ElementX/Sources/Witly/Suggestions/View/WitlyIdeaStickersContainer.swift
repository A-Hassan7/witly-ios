//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Puts the ideas of a room over its screen, and decides from the chat and the composer how they peek out.
/// Its own type so that the seam in `RoomScreen.swift` is a single line (see `PATCHES.md`).
struct WitlyIdeaStickersContainer: View {
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    @ObservedObject var timelineContext: TimelineViewModelType.Context
    @ObservedObject var composerContext: ComposerToolbarViewModelType.Context
    /// A warning about someone's identity shows above the bar. A joke next to it would make it look like one.
    let hasWarning: Bool
    let edge: Anchor<CGPoint>?
    
    @State private var isFannedOut = false
    /// The newest item once its bubble has had the time to say where it is. One without a bubble never does.
    @State private var settledID: TimelineItemIdentifier.UniqueID?
    @Environment(\.layoutDirection) private var layoutDirection
    
    private var isHidden: Bool {
        hasWarning
            || composerContext.composerFocused
            || !composerContext.viewState.composerMode.isTextEditingEnabled // Recording.
            || !timelineContext.viewState.isAtBottomAndLive
            || timelineContext.viewState.messageSelection.isActive
    }
    
    var body: some View {
        // With the idea card they are beside it, see `WitlyIdeaPeek`.
        let ideas = viewModel.isOff || viewModel.ideaCard != nil ? [] : viewModel.state.ideas
        GeometryReader { geometry in
            if let edge, let card = viewModel.ideaCard, card.isMenuShown {
                // A tap on the chat closes the menu of the mascot, which starts at the edge.
                Color.clear
                    .contentShape(.rect)
                    .frame(height: max(0, geometry[edge].y))
                    .onTapGesture(perform: card.closeMenu)
                    .accessibilityHidden(true)
            }
            if let edge {
                let freeWidth = freeWidth(in: geometry.frame(in: .global))
                let peek = peek(for: ideas.count, freeWidth: freeWidth)
                WitlyIdeaStickersView(ideas: ideas, edge: geometry[edge].y, peek: peek ?? .full, freeWidth: freeWidth,
                                      isHidden: isHidden || peek == nil, isFannedOut: $isFannedOut)
                    .onChange(of: isHidden || peek == nil ? [] : ideas, initial: true) { _, visible in
                        viewModel.assistant.creations.counts.shown(visible)
                    }
                    .onChange(of: peek == .raised && !isHidden && !ideas.isEmpty) { _, needsRoom in
                        if needsRoom {
                            setRoom(true)
                        }
                    }
                    // Not while the user reads further up, where it would move what they read.
                    .onChange(of: ideas.isEmpty && timelineContext.viewState.isAtBottomAndLive) { _, isOver in
                        if isOver {
                            setRoom(false)
                        }
                    }
            }
        }
        .overlay(alignment: .top) { WitlyTopNotices(viewModel: viewModel) }
        .overlay { WitlyChatMenu(viewModel: viewModel) }
        .onDisappear(perform: viewModel.closeMenus)
        .onChange(of: hasWarning, initial: true) { viewModel.ideaCard?.hasWarning = hasWarning }
        .onChange(of: timelineContext.viewState.isAtBottomAndLive, initial: true) { _, isAtBottom in
            viewModel.ideaCard?.isChatAtBottom = isAtBottom
        }
        .task(id: newestID) {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            settledID = newestID
        }
    }
    
    private var newestID: TimelineItemIdentifier.UniqueID? {
        timelineContext.viewState.timelineState.itemsDictionary.keys.last
    }
    
    private var newestBubble: WitlyNewestBubble? {
        timelineContext.witlyNewestBubble.flatMap { $0.id == newestID ? $0 : nil }
    }
    
    private func freeWidth(in frame: CGRect) -> CGFloat? {
        guard let bubble = newestBubble, !bubble.isOutgoing else { return nil }
        return layoutDirection == .leftToRight ? frame.maxX - bubble.maxX : bubble.minX - frame.minX
    }
    
    /// Nil as long as it isn't known what they would cover.
    private func peek(for count: Int, freeWidth: CGFloat?) -> WitlyIdeaStickersView.Peek? {
        if viewModel.ideasHaveRoom {
            .raised
        } else if newestBubble != nil {
            .fitting(count, freeWidth: freeWidth)
        } else {
            settledID == newestID ? .raised : nil
        }
    }
    
    private func setRoom(_ hasRoom: Bool) {
        guard viewModel.ideasHaveRoom != hasRoom else { return }
        withElementAnimation { viewModel.ideasHaveRoom = hasRoom }
    }
}

/// The short notices of the idea card, at the top of the chat, so that they aren't in the way of the newest message. They are drawn over
/// the card, which reaches up to there on an iPhone on its side with large text.
struct WitlyTopNotices: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    
    var body: some View {
        let saysUsesCredits = viewModel.ideaCard?.saysUsesCredits == true
        VStack(spacing: 0) {
            if viewModel.saysIdeaIsGone {
                notice(WitlyIdeaGoneNotice())
            }
            if saysUsesCredits {
                notice(WitlyUsesCreditsNotice())
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: viewModel.saysIdeaIsGone)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: saysUsesCredits)
        // They stand over the chat and the card, which can still be used there.
        .allowsHitTesting(false)
    }
    
    private func notice(_ notice: some View) -> some View {
        notice
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
            .transition(.opacity)
    }
}

/// Room above the bar for the stickers, where they would cover the newest message otherwise. The chat moves up by it.
struct WitlyIdeasRoom: View {
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    
    var body: some View {
        if viewModel.ideasHaveRoom {
            Color.clear.frame(height: WitlyIdeaStickersView.room)
        }
    }
}

/// How far the newest message of a chat reaches to either side of the screen, with its reactions.
nonisolated struct WitlyNewestBubble: Equatable {
    let id: TimelineItemIdentifier.UniqueID
    let isOutgoing: Bool
    let minX: CGFloat
    let maxX: CGFloat
}

extension View {
    /// The stickers come up from behind the first view that has this.
    func witlyIdeasEdge() -> some View {
        anchorPreference(key: WitlyIdeasEdgeKey.self, value: .top) { $0 }
    }
    
    /// Tells the stickers how far this bubble reaches, if it is the newest one.
    func witlyNewestBubble(_ item: EventBasedTimelineItemProtocol, in context: TimelineViewModelType.Context) -> some View {
        let isNewest = context.viewState.timelineKind == .live && context.viewState.timelineState.itemsDictionary.keys.last == item.id.uniqueID
        return onGeometryChange(for: WitlyNewestBubble?.self) { geometry in
            guard isNewest else { return nil }
            let frame = geometry.frame(in: .global)
            return .init(id: item.id.uniqueID, isOutgoing: item.isOutgoing, minX: frame.minX, maxX: frame.maxX)
        } action: { bubble in
            guard let bubble, context.witlyNewestBubble != bubble else { return }
            context.witlyNewestBubble = bubble
        }
    }
}

struct WitlyIdeasEdgeKey: PreferenceKey {
    static let defaultValue: Anchor<CGPoint>? = nil
    
    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
        value = value ?? nextValue()
    }
}

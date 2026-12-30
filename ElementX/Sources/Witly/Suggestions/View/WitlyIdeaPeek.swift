//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension WitlyRoomSuggestionsViewModel {
    /// The ideas for pictures that peek out beside the idea card, the front one first. They come and go with the card.
    var peekingIdeas: [WitlyIdea] {
        guard let ideaCard, ideaCard.offersMaking, !ideaCard.hasWarning, isIdeaShowing else { return [] }
        // Not one of a kind that the server is known not to make now.
        guard let kinds = assistant.creations.makeKinds else { return state.ideas }
        return state.ideas.filter { idea in kinds.contains { $0.id == idea.format.kind } }
    }
    
    /// Opens the Make sheet, filled in. A second tap doesn't open it again, and nothing is made or charged before Make.
    func openIdea(_ idea: WitlyIdea) {
        guard ideaToMake == nil, peekingIdeas.contains(idea) else { return }
        assistant.creations.counts.tapped(idea)
        ideaToMake = idea
    }
}

/// Lets the ideas for pictures peek out from behind the message field, at the left of the idea card, and opens the Make sheet
/// for them. For the area above the field: whatever is lower than its bottom edge is hidden.
struct WitlyIdeaPeek: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    /// What the phone answers with a light tap.
    @State private var taps = 0
    
    func body(content: Content) -> some View {
        let ideas = viewModel.peekingIdeas
        content
            .overlay(alignment: .bottomLeading) {
                ZStack(alignment: .top) {
                    if !ideas.isEmpty {
                        WitlyIdeaPeekButton(ideas: ideas) { idea in
                            taps += 1
                            viewModel.openIdea(idea)
                        }
                        .transition(transition)
                    }
                }
                .frame(width: WitlyIdeaPeekButton.size.width, height: WitlyIdeaPeekButton.visibleHeight, alignment: .top)
                // Only the bottom is cut. The shadow and the turned corners reach over the other sides.
                .mask { Rectangle().padding([.top, .horizontal], -16) }
                .padding(.leading, 16)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: ideas)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: taps)
            .onChange(of: ideas.first, initial: true) { _, front in
                // The one behind it can't be seen yet.
                viewModel.assistant.creations.counts.shown(front.map { [$0] } ?? [])
            }
            .sheet(item: $viewModel.ideaToMake) { idea in
                WitlyMakeSheet(assistant: viewModel.assistant, draft: .init(idea: idea, scope: .room(id: viewModel.roomID)), isInChat: true,
                               onIdeaGone: { viewModel.removeIdea(idea.id) },
                               onMade: { _ in viewModel.removeIdea(idea.id) })
            }
    }
    
    /// Up from behind the field, and back.
    private var transition: AnyTransition {
        reduceMotion ? .identity : .offset(y: WitlyIdeaPeekButton.visibleHeight)
    }
}

/// One idea as a small sticker, with a second one behind it. A tap is for the one in front.
struct WitlyIdeaPeekButton: View {
    static let size = CGSize(width: 58, height: 60)
    /// The rest is behind the message field.
    static let visibleHeight: CGFloat = 44
    private static let stickerSize = CGSize(width: 42, height: 54)
    
    let ideas: [WitlyIdea]
    let onTap: (WitlyIdea) -> Void
    
    var body: some View {
        if let front = ideas.first {
            Button { onTap(front) } label: {
                ZStack(alignment: .topLeading) {
                    if ideas.count > 1 {
                        sticker(at: 1) { EmptyView() }
                            .rotationEffect(.degrees(5))
                            .offset(x: 9, y: 1)
                    }
                    sticker(at: 0) { picture(of: front) }
                        .rotationEffect(.degrees(-4))
                        .offset(x: 6, y: 6)
                }
                .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
                .frame(height: Self.visibleHeight, alignment: .top)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Self.label(of: front))
            .accessibilityActions {
                ForEach(ideas.dropFirst()) { idea in
                    Button(Self.label(of: idea)) { onTap(idea) }
                }
            }
            .accessibilityIdentifier("witly-idea-peek")
        }
    }
    
    // MARK: - Private
    
    private static func label(of idea: WitlyIdea) -> String {
        "\(idea.format.accessibilityLabel). \(idea.words)"
    }
    
    private func sticker(at index: Int, @ViewBuilder picture: () -> some View) -> some View {
        ZStack { picture() }
            .foregroundStyle(WitlyIdeaSticker.colors(at: index).words)
            .frame(width: Self.stickerSize.width, height: Self.stickerSize.height)
            .background {
                RoundedRectangle(cornerRadius: 11)
                    .fill(WitlyIdeaSticker.colors(at: index).background)
                    .strokeBorder(.white, lineWidth: 3)
                    .compositingGroup() // Or the border throws its shadow on the colour.
                    .shadow(color: .black.opacity(0.27), radius: 4, y: 2)
            }
    }
    
    /// The same size at every text size, as the sticker is.
    @ViewBuilder
    private func picture(of idea: WitlyIdea) -> some View {
        if let emoji = idea.emoji, !emoji.isEmpty {
            Text(emoji)
                .font(.system(size: 26))
                .fixedSize()
        } else {
            Image.compound[keyPath: idea.format.icon]
                .resizable()
                .frame(width: 24, height: 24)
        }
    }
}

// MARK: - Previews

struct WitlyIdeaPeek_Previews: PreviewProvider, TestablePreview {
    static let meme = WitlyIdea(id: "meme", format: .meme, emoji: "🎤", words: "JUST ONE SONG…")
    static let video = WitlyIdea(id: "video", format: .video, words: "A red cape flies up in the spotlight")
    
    static var previews: some View {
        peek([meme, video])
            .previewDisplayName("Two")
        peek([meme])
            .previewDisplayName("One")
        peek([video])
            .previewDisplayName("Without an emoji")
    }
    
    private static func peek(_ ideas: [WitlyIdea]) -> some View {
        VStack(spacing: 0) {
            WitlyIdeaPeekButton(ideas: ideas) { _ in }
                .mask { Rectangle().padding([.top, .horizontal], -16) }
                .padding([.top, .horizontal], 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WitlyTokens.Chat.wall)
            WitlyTokens.Chat.paper.frame(height: 60)
        }
        .previewLayout(.sizeThatFits)
    }
}

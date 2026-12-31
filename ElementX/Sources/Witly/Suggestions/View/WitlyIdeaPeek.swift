//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

extension WitlyRoomSuggestionsViewModel {
    /// The ideas for pictures that peek out beside the idea card, in the order of the round. They come and go with the card, and
    /// never stand there without it. So once a reply was used and sent, they are over with its card.
    var peekingIdeas: [WitlyIdea] {
        guard let ideaCard, isIdeaShowing, ideaCard.showsStickers, ideaCard.offersMaking, !ideaCard.hasWarning else { return [] }
        return state.ideas.filter { idea in
            guard let kind = idea.format.kind else { return assistant.popular.isAvailable }
            // Not one of a kind that the server is known not to make now.
            return assistant.creations.makeKinds?.contains { $0.id == kind } ?? true
        }
    }
    
    /// The same once they are to be seen. They start with the card.
    var visibleIdeas: [WitlyIdea] {
        isCardUp ? peekingIdeas : []
    }
    
    /// The one that a tap is for.
    var frontIdea: WitlyIdea? {
        let ideas = peekingIdeas
        return ideas.first { $0.id == ideaInFront } ?? ideas.first
    }
    
    /// Opens the Make sheet, filled in. Nothing is made or charged before Make. For a popular one it opens the page for popular memes
    /// and GIFs, and only then KLIPY is asked for its words. A second tap doesn't open it again.
    func openIdea(_ idea: WitlyIdea) {
        guard ideaToMake == nil, peekingIdeas.contains(idea) else { return }
        assistant.creations.counts.tapped(idea)
        ideaToMake = idea
    }
}

/// Lets the ideas for pictures peek out from behind the message field, at the left of the idea card, and opens the Make sheet
/// for them. For what is above the field and the quiet line: whatever is lower than its bottom edge is hidden.
struct WitlyIdeaPeek: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    /// What the phone answers with a light tap.
    @State private var taps = 0
    
    func body(content: Content) -> some View {
        content
            // Behind the card, so that they can never cover its words.
            .background(alignment: .bottomLeading) { stickers }
            .sensoryFeedback(.impact(weight: .light), trigger: taps)
            .onChange(of: viewModel.isCardUp ? viewModel.frontIdea : nil, initial: true) { _, front in
                // The one behind it can't be seen yet.
                viewModel.assistant.creations.counts.shown(front.map { [$0] } ?? [])
            }
            .sheet(item: $viewModel.ideaToMake, onDismiss: viewModel.ideaSheetClosed) { idea in
                if let kind = idea.format.popularKind {
                    WitlyPopularSheet(assistant: viewModel.assistant, roomID: viewModel.roomID, kind: kind, words: idea.words,
                                      onSent: { [weak viewModel, counts = viewModel.assistant.creations.counts] in
                                          counts.sent(idea)
                                          viewModel?.removeIdea(idea.id)
                                      })
                } else {
                    WitlyMakeSheet(assistant: viewModel.assistant, draft: .init(idea: idea, scope: .room(id: viewModel.roomID)),
                                   ideas: [idea] + viewModel.peekingIdeas.filter { $0.id != idea.id },
                                   onIdeaGone: { viewModel.ideaInSheetHasGone(idea.id) },
                                   onIdeaOver: { viewModel.removeIdea($0) },
                                   onMade: { _ in })
                }
            }
    }
    
    private var stickers: some View {
        let ideas = viewModel.visibleIdeas
        return ZStack(alignment: .top) {
            if !ideas.isEmpty, let front = viewModel.frontIdea {
                WitlyIdeaPeekButton(ideas: ideas, front: front) { idea in
                    taps += 1
                    viewModel.openIdea(idea)
                }
                .transition(reduceMotion ? .identity : .offset(y: WitlyIdeaPeekButton.visibleHeight))
            }
        }
        .frame(width: WitlyIdeaPeekButton.size.width, height: WitlyIdeaPeekButton.visibleHeight, alignment: .top)
        .modifier(WitlyBehindField())
        .padding(.leading, 16)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: ideas)
    }
}

/// Cuts only the bottom. The shadows and the turned corners reach over the other sides.
private struct WitlyBehindField: ViewModifier {
    func body(content: Content) -> some View {
        content.mask { Rectangle().padding([.top, .horizontal], -16) }
    }
}

/// One idea as a small sticker, with a second one behind it. A tap is for the one in front.
struct WitlyIdeaPeekButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    static let size = CGSize(width: 58, height: 60)
    /// The rest is behind the message field.
    static let visibleHeight: CGFloat = 44
    
    let ideas: [WitlyIdea]
    let front: WitlyIdea
    let onTap: (WitlyIdea) -> Void
    
    private var frontIndex: Int {
        ideas.firstIndex(of: front) ?? 0
    }
    
    var body: some View {
        Button { onTap(front) } label: {
            ZStack(alignment: .topLeading) {
                WitlyIdeaStickerStack(ideas: ideas, frontIndex: frontIndex, position: Double(frontIndex))
                    // With Reduce Motion one picture fades into the other, and nothing moves.
                    .id(reduceMotion ? front.id : "")
                    .transition(.opacity)
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.5), value: frontIndex)
            .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
            .frame(height: Self.visibleHeight, alignment: .top)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.label(of: front))
        .accessibilityActions {
            ForEach(ideas.filter { $0.id != front.id }) { idea in
                Button(Self.label(of: idea)) { onTap(idea) }
            }
        }
        .accessibilityIdentifier("witly-idea-peek")
    }
    
    // MARK: - Private
    
    private static func label(of idea: WitlyIdea) -> String {
        "\(idea.format.accessibilityLabel). \(idea.words)"
    }
}

/// The stickers while they stand still and while they change places: the one in front goes down behind the message field, the
/// other one takes its place, and the first comes up again behind it.
private struct WitlyIdeaStickerStack: View, Animatable {
    let ideas: [WitlyIdea]
    /// The one that is in front, or is on its way there.
    let frontIndex: Int
    /// The index of the one in front, and between two of them while they change places.
    var position: Double
    
    var animatableData: Double {
        get { position }
        set { position = newValue }
    }
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(ideas.enumerated()), id: \.element.id) { index, idea in
                // 0 in front, 1 behind.
                let depth = min(1, abs(Double(index) - position))
                sticker(idea, depth: depth)
                    .rotationEffect(.degrees(-4 + 9 * depth))
                    .offset(x: 6 + 3 * depth, y: 6 - 5 * depth + (index == frontIndex ? 0 : dive))
                    .zIndex(-depth)
                    .transition(.offset(y: WitlyIdeaPeekButton.visibleHeight))
            }
        }
    }
    
    /// Halfway it is out of sight, which is when the other one gets in front of it.
    private var dive: Double {
        WitlyIdeaPeekButton.visibleHeight * sin(.pi * position)
    }
    
    private func sticker(_ idea: WitlyIdea, depth: Double) -> some View {
        let colors = WitlyIdeaSticker.colors(at: idea.place)
        return picture(of: idea)
            // The one behind is blank.
            .opacity(1 - depth)
            .foregroundStyle(colors.words)
            .frame(width: 42, height: 54)
            .background {
                RoundedRectangle(cornerRadius: 11)
                    .fill(colors.background)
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

/// Why the Make sheet closed by itself. `WitlyTopNotices` has it.
struct WitlyIdeaGoneNotice: View {
    var body: some View {
        Text(UntranslatedL10n.screenWitlyCreateSheetIdeaGone)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(WitlyTokens.paper)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(WitlyTokens.ink, in: .rect(cornerRadius: 24))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .onAppear {
                // The sheet has just closed, and VoiceOver would drop it for what it reads next.
                var announcement = AttributedString(UntranslatedL10n.screenWitlyCreateSheetIdeaGone)
                announcement.accessibilitySpeechAnnouncementPriority = .high
                AccessibilityNotification.Announcement(announcement).post()
            }
    }
}

// MARK: - Previews

struct WitlyIdeaPeek_Previews: PreviewProvider, TestablePreview {
    static let meme = WitlyIdea(id: "meme", format: .meme, emoji: "🎤", words: "JUST ONE SONG…")
    static let video = WitlyIdea(id: "video", format: .video, words: "A red cape flies up in the spotlight", place: 1)
    
    static var previews: some View {
        peek([meme, video], front: meme)
            .previewDisplayName("Two")
        peek([meme, video], front: video)
            .previewDisplayName("The second in front")
        peek([meme], front: meme)
            .previewDisplayName("One")
        peek([video], front: video)
            .previewDisplayName("Without an emoji")
        WitlyIdeaGoneNotice()
            .padding(.vertical)
            .previewLayout(.sizeThatFits)
            .previewDisplayName("Gone")
    }
    
    private static func peek(_ ideas: [WitlyIdea], front: WitlyIdea) -> some View {
        VStack(spacing: 0) {
            WitlyIdeaPeekButton(ideas: ideas, front: front) { _ in }
                .modifier(WitlyBehindField())
                .padding([.top, .horizontal], 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WitlyTokens.Chat.wall)
            WitlyTokens.Chat.paper.frame(height: 60)
        }
        .previewLayout(.sizeThatFits)
    }
}

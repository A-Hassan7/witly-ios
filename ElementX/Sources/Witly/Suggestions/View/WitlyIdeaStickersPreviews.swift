//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The stickers over a small chat of plain shapes with the real bar. Every word in it is invented.
struct WitlyIdeaStickersView_Previews: PreviewProvider, TestablePreview {
    static let meme = WitlyIdea(id: "1", format: .meme, emoji: "👜", words: "Missing: one gym bag. Last seen 3 January.")
    static let video = WitlyIdea(id: "2", format: .video, emoji: "🏃", words: "A treadmill gathers dust")
    static let longest = [WitlyIdea(id: "1", format: .meme, emoji: "🏋️", words: "Breaking: local man extends free trial for the ninth consecutive month."),
                          WitlyIdea(id: "2", format: .image, emoji: "🏆", words: "A trophy for almost going, on a shelf of trophies for almost going out")]
    static let withoutEmoji = [WitlyIdea(id: "1", format: .meme, words: meme.words), WitlyIdea(id: "2", format: .video, words: video.words)]
    
    static var previews: some View {
        PreviewChat(ideas: [])
            .previewDisplayName("None")
        PreviewChat(ideas: [meme])
            .previewDisplayName("One")
        PreviewChat(ideas: [meme], isFannedOut: true)
            .previewDisplayName("One, fanned out")
        PreviewChat(ideas: [meme, video])
            .previewDisplayName("Two")
        PreviewChat(ideas: [meme, video], isFannedOut: true)
            .previewDisplayName("Two, fanned out")
        PreviewChat(ideas: longest, isFannedOut: true)
            .previewDisplayName("70 characters")
        PreviewChat(ideas: withoutEmoji)
            .previewDisplayName("No emoji")
        PreviewChat(ideas: withoutEmoji, isFannedOut: true)
            .previewDisplayName("No emoji, fanned out")
        PreviewChat(ideas: [meme, video], newest: .own)
            .previewDisplayName("Own last message")
        PreviewChat(ideas: [meme, video], newest: .long)
            .previewDisplayName("Long incoming message")
        PreviewChat(ideas: [meme], newest: .long)
            .previewDisplayName("Long incoming message, one")
        PreviewChat(ideas: withoutEmoji, newest: .long)
            .previewDisplayName("Long incoming message, no emoji")
        PreviewChat(ideas: [meme, video], newest: .widest)
            .previewDisplayName("Widest incoming message")
        PreviewChat(ideas: [meme, video], newest: .widest, hasRoom: true)
            .previewDisplayName("Moved up")
        PreviewChat(ideas: [meme, video], isLate: true)
            .previewDisplayName("Arriving late")
        PreviewChat(ideas: [meme, video], isFannedOut: true)
            .dynamicTypeSize(.accessibility5)
            .previewDisplayName("Largest text, fanned out")
        PreviewChat(ideas: [meme, video])
            .dynamicTypeSize(.accessibility5)
            .previewDisplayName("Largest text")
    }
}

private struct PreviewChat: View {
    enum Newest: String {
        case short = "not me"
        case own = "This is your year"
        case long = "gym, starting monday. bought the\nbag and everything"
        case widest = "gym, starting monday. I have bought the bag and the shoes and everything"
    }
    
    let ideas: [WitlyIdea]
    var newest = Newest.short
    /// They come some seconds after the replies.
    var isLate = false
    /// Where there would be too little beside the message.
    var hasRoom = false
    @State private var isFannedOut: Bool
    @State private var hasIdeas: Bool
    /// Of the newest message, when it is from someone else.
    @State private var bubbleEdge: CGFloat?
    
    init(ideas: [WitlyIdea], newest: Newest = .short, hasRoom: Bool = false, isFannedOut: Bool = false, isLate: Bool = false) {
        self.ideas = ideas
        self.newest = newest
        self.isLate = isLate
        self.hasRoom = hasRoom
        _isFannedOut = .init(initialValue: isFannedOut)
        _hasIdeas = .init(initialValue: !isLate)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Spacer()
            bubble("Who is up for a run?", isOwn: true)
            bubble(newest.rawValue, isOwn: newest == .own)
                .padding(.bottom, newest == .own ? 28 : hasRoom ? 3 + WitlyIdeaStickersView.room : 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WitlyRoomBackgroundView(background: WitlyBrand.colorScheme.roomBackground).ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                WitlySuggestionsBarView(state: .init(phase: .ready, suggestions: WitlySuggestionsBarView_Previews.sampleSuggestions),
                                        onTapSuggestion: { _ in }, onRegenerate: { }, onOpenWitly: { })
                    .witlyIdeasEdge()
                Capsule()
                    .strokeBorder(Color.compound.borderInteractiveSecondary)
                    .frame(height: 42)
                    .padding(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .background(Color.compound.bgCanvasDefault.ignoresSafeArea())
            }
        }
        .overlayPreferenceValue(WitlyIdeasEdgeKey.self) { edge in
            GeometryReader { geometry in
                if let edge {
                    let freeWidth = newest == .own ? nil : geometry.size.width - (bubbleEdge ?? 0)
                    WitlyIdeaStickersView(ideas: hasIdeas ? ideas : [], edge: geometry[edge].y,
                                          peek: hasRoom ? .raised : .fitting(ideas.count, freeWidth: freeWidth), freeWidth: freeWidth,
                                          isFannedOut: $isFannedOut)
                }
            }
        }
        .task {
            guard isLate else { return }
            try? await Task.sleep(for: .seconds(2))
            hasIdeas = true
        }
    }
    
    private func bubble(_ text: String, isOwn: Bool) -> some View {
        Text(text)
            .font(.compound.bodyLG)
            .foregroundStyle(.compound.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isOwn ? WitlyBrand.colorScheme.bubbleOutgoing : WitlyBrand.colorScheme.bubbleIncoming, in: RoundedRectangle(cornerRadius: 12))
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxX } action: { maxX in
                if !isOwn {
                    bubbleEdge = maxX
                }
            }
            .padding(isOwn ? .leading : .trailing, 48)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: isOwn ? .trailing : .leading)
    }
}

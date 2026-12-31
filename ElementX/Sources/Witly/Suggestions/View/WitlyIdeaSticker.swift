//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// One idea as a sticker, straight and in its own size. `WitlyIdeaStickersView` tilts and places it.
struct WitlyIdeaSticker: View {
    static let size = CGSize(width: 176, height: 222)
    private static let corner: CGFloat = 26
    private static let border: CGFloat = 6
    /// Longer words are smaller, so that all of them fit.
    private static let smallWordsFrom = 46
    
    let idea: WitlyIdea
    /// Its place among the ideas, which decides the colour.
    let index: Int
    /// As wide as there is room, and growing with the words: for the accessibility text sizes.
    var isFlexible = false
    /// Only the emoji, or the icon of its kind, so large that it can be seen on a sticker that is drawn very small.
    var isEmojiOnly = false
    
    /// How much larger the words are than at the default text size.
    @ScaledMetric(relativeTo: .title2) private var textScale: CGFloat = 1
    
    /// The same in every theme, light and dark.
    static func colors(at index: Int) -> (background: Color, words: Color) {
        index == 0 ? (Color(red: 1, green: 0xD8 / 255, blue: 0x4A / 255), Color(red: 0x2A / 255, green: 0x1C / 255, blue: 0))
            : (Color(red: 1, green: 0x8A / 255, blue: 0x66 / 255), Color(red: 0x33 / 255, green: 0x10 / 255, blue: 0x06 / 255))
    }
    
    var body: some View {
        content
            .foregroundStyle(Self.colors(at: index).words)
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
            .padding(Self.border)
            .frame(width: isFlexible ? nil : Self.size.width, height: isFlexible ? nil : Self.size.height)
            .frame(maxWidth: isFlexible ? .infinity : nil, minHeight: Self.size.height)
            .background {
                RoundedRectangle(cornerRadius: Self.corner)
                    .fill(Self.colors(at: index).background)
                    .strokeBorder(.white, lineWidth: Self.border)
                    .compositingGroup() // Or the border throws its shadow on the colour.
                    .shadow(color: .black.opacity(0.28), radius: 9, y: 6)
            }
            .contentShape(RoundedRectangle(cornerRadius: Self.corner))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(idea.format.accessibilityLabel). \(idea.words)")
    }
    
    @ViewBuilder
    private var content: some View {
        if isEmojiOnly {
            Group {
                if let emoji = idea.emoji {
                    Text(emoji)
                        .font(.system(size: 111))
                        .fixedSize()
                } else {
                    Image.compound[keyPath: idea.format.icon]
                        .resizable()
                        .frame(width: 111, height: 111)
                        .padding(.top, 10) // An emoji has as much above it.
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else if isFlexible {
            content(emojiSize: 44 * textScale)
        } else {
            // The words matter more than the emoji.
            ViewThatFits(in: .vertical) {
                content(emojiSize: 44)
                content(emojiSize: 24)
                content(emojiSize: nil)
            }
        }
    }
    
    private func content(emojiSize: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let emoji = idea.emoji, let emojiSize {
                Text(emoji)
                    .font(.system(size: emojiSize))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Spacer(minLength: 2)
            Text(idea.words)
                .font(.system(size: (idea.words.count < Self.smallWordsFrom ? 22 : 18) * (isFlexible ? textScale : 1), weight: .heavy, design: .rounded))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                Image.compound[keyPath: idea.format.icon]
                    .resizable()
                    .frame(width: isFlexible ? 16 * textScale : 16, height: isFlexible ? 16 * textScale : 16)
                Text(idea.format.name)
                    .font(.system(size: isFlexible ? 13 * textScale : 13, weight: .bold, design: .rounded))
            }
            .padding(.top, 8)
        }
    }
}

extension WitlyIdea.Format {
    var name: String {
        switch self {
        case .meme, .popularMeme: UntranslatedL10n.screenWitlyIdeasMeme
        case .image: UntranslatedL10n.screenWitlyCreateKindImage
        case .video: L10n.commonVideo
        case .popularGIF: UntranslatedL10n.screenWitlyPopularGif
        }
    }
    
    var accessibilityLabel: String {
        switch self {
        case .meme: UntranslatedL10n.screenWitlyIdeasMemeLabel
        case .image: UntranslatedL10n.screenWitlyIdeasImageLabel
        case .video: UntranslatedL10n.screenWitlyIdeasVideoLabel
        case .popularMeme: UntranslatedL10n.screenWitlyIdeasPopularMemeLabel
        case .popularGIF: UntranslatedL10n.screenWitlyIdeasPopularGifLabel
        }
    }
    
    var icon: KeyPath<CompoundIcons, Image> {
        switch self {
        case .meme, .popularMeme, .popularGIF: \.reaction
        case .image: \.image
        case .video: \.videoCall
        }
    }
}

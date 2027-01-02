//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Two ideas to start from, and the way to the popular memes and GIFs. A tap on an idea only fills the sheet in.
struct WitlyMakeTiles: View {
    let ideas: [WitlyMakeIdea]
    /// Witly looks for the idea that comes here.
    let waitingPlace: Int?
    /// Keeps room for two lines below the pictures, also while none needs them.
    var hasTwoLines = false
    let isChosen: (WitlyMakeIdea) -> Bool
    let onChoose: (WitlyMakeIdea) -> Void
    /// Nil while the server has them switched off.
    let onPopular: (() -> Void)?
    /// Sending a popular one closes the sheet, and with it what is known about an open order.
    let isLocked: Bool
    
    @Environment(\.witlyMakeRoom) private var room
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Beside each other hardly a word would fit.
                VStack(spacing: 12) { tiles }
            } else {
                // The highest caption gives all of them their height.
                HStack(alignment: .top, spacing: room.isNarrow ? 8 : 12) { tiles }
            }
        }
        .disabled(isLocked)
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private var tiles: some View {
        // By place, so that one that takes the place of another fades in there, and VoiceOver stays on it.
        ForEach(Array(ideas.enumerated()), id: \.offset) { place, idea in
            // On top of each other while one fades into the other, or they would need two places.
            ZStack(alignment: .top) {
                if place == waitingPlace {
                    waitingTile
                        .transition(.opacity)
                } else {
                    tile(of: idea)
                        .transition(.opacity)
                }
            }
        }
        if let onPopular {
            tile(UntranslatedL10n.screenWitlyCreateSheetPopularShort, pictureID: "popular", action: onPopular) {
                drawing(Asset.witlyPrintCup, saturation: 0.42)
            }
            .accessibilityLabel(UntranslatedL10n.screenWitlyCreateSheetPopular)
        }
    }
    
    private func tile(of idea: WitlyMakeIdea) -> some View {
        tile(idea.caption, pictureID: idea.id, isSelected: isChosen(idea)) { onChoose(idea) } picture: {
            switch idea {
            case .witly(let idea):
                WitlyTokens.Make.grounds[idea.place % WitlyTokens.Make.grounds.count]
                    .overlay { emoji(of: idea) }
            case .cat: drawing(Asset.witlyPrintCat)
            case .snail: drawing(Asset.witlyPrintSnail)
            }
        }
    }
    
    /// No button, as there is nothing to choose yet.
    private var waitingTile: some View {
        label(UntranslatedL10n.screenWitlyCreateSheetLooking, pictureID: "looking") {
            WitlyTokens.Make.note
                .overlay { WitlyMascotView(.think, size: 44, isAnimated: true) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("witly-make-looking")
    }
    
    /// With large text on a short phone there are only words. The pictures would leave no room for the note.
    private var showsPictures: Bool {
        !(dynamicTypeSize.isAccessibilitySize && room.isShort)
    }
    
    private func tile(_ caption: String, pictureID: String, isSelected: Bool = false, action: @escaping () -> Void,
                      @ViewBuilder picture: () -> some View) -> some View {
        WitlySteadyButton(action: action) {
            label(caption, pictureID: pictureID, isSelected: isSelected, picture: picture)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    private func label(_ caption: String, pictureID: String, isSelected: Bool = false, @ViewBuilder picture: () -> some View) -> some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 8))
        return layout {
            if showsPictures {
                ZStack { picture().id(pictureID).transition(.opacity) }
                    .frame(width: isLarge ? 104 : nil, height: room.isShort ? 64 : 86)
                    .frame(maxWidth: isLarge ? nil : .infinity)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 20)
                                .strokeBorder(WitlyTokens.muted, lineWidth: 1.5)
                                .padding(-4.5)
                        }
                    }
                    .accessibilityHidden(true)
            }
            Text(caption)
                .contentTransition(.opacity)
                .font((room.isNarrow ? WitlyTokens.Fonts.smallest : WitlyTokens.Fonts.note).weight(.medium))
                .foregroundStyle(WitlyTokens.ink)
                .underline(isSelected && !showsPictures)
                .multilineTextAlignment(isLarge ? .leading : .center)
                .modifier(WitlyMakeCaptionLines(isLarge: isLarge, hasTwoLines: hasTwoLines))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: isLarge ? .leading : .center)
        }
        .frame(minHeight: WitlyTokens.tapSize)
    }
    
    private func drawing(_ image: ImageAsset, saturation: Double = 0.73) -> some View {
        // A picture that fills would make its place wider.
        Color.clear.overlay {
            image.swiftUIImage
                .resizable()
                .scaledToFill()
                .saturation(saturation)
        }
    }
    
    @ViewBuilder
    private func emoji(of idea: WitlyIdea) -> some View {
        if let emoji = idea.emoji, !emoji.isEmpty {
            Text(emoji).font(.system(size: room.isShort ? 34 : 44))
        } else {
            Image.compound[keyPath: idea.format.icon]
                .resizable()
                .scaledToFit()
                .frame(width: 34, height: 34)
                .foregroundStyle(WitlyTokens.Make.onGround)
        }
    }
}

private struct WitlyMakeCaptionLines: ViewModifier {
    let isLarge: Bool
    let hasTwoLines: Bool
    
    func body(content: Content) -> some View {
        if isLarge {
            content
        } else {
            content.lineLimit(2, reservesSpace: hasTwoLines)
        }
    }
}

/// The message it is made from, and who wrote it.
struct WitlyMakeAuthor {
    /// Nil if nobody knows it.
    let name: String?
    let userID: String
    var avatarURL: URL?
    var mediaProvider: MediaProviderProtocol?
}

struct WitlyMakeOrigin: View {
    /// iOS draws a sheet that doesn't fill the screen about 4% smaller, with all that is in it. So this is still 44 for the finger.
    private static let buttonHeight: CGFloat = 46
    
    let text: String
    let author: WitlyMakeAuthor?
    /// "Use these words" beside it. Nil for one without words of its own, such as a photo.
    var onUse: (() -> Void)?
    var canUse = true
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    private var name: String? {
        author.map { $0.name ?? UntranslatedL10n.screenWitlySettingsBlockedUnknown }
    }
    
    var body: some View {
        // With large text there is no room beside it. Not on its grey, where violet couldn't be read in dark.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            message
            if let onUse {
                useButton(action: onUse)
            }
        }
    }
    
    /// Looks like a small `WitlyTextButton`, which is 44 high.
    private func useButton(action: @escaping () -> Void) -> some View {
        WitlySteadyButton(action: action) {
            Text(UntranslatedL10n.screenWitlyCreateSheetUseWords)
                .font(WitlyTokens.Fonts.note.weight(.semibold))
                .multilineTextAlignment(.leading)
                .foregroundStyle(canUse ? accent.text : WitlyTokens.muted)
                .frame(minHeight: Self.buttonHeight)
                .contentShape(.rect)
        }
        .buttonStyle(WitlyBoardPressedStyle())
        .disabled(!canUse)
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        .accessibilityIdentifier("witly-make-use-words")
    }
    
    private var message: some View {
        HStack(spacing: 8) {
            if let author, let name {
                WitlyPersonPicture(name: name, userID: author.userID, avatarURL: author.avatarURL, size: 30, mediaProvider: author.mediaProvider)
                    .accessibilityHidden(true)
            }
            Text(words)
                .foregroundStyle(WitlyTokens.ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 5 : 3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(WitlyTokens.Make.quote, in: .rect(cornerRadius: 13))
        .accessibilityElement(children: .combine)
    }
    
    private var words: AttributedString {
        var words = AttributedString(text)
        words.font = WitlyTokens.Fonts.preview
        guard let name else { return words }
        var start = AttributedString("\(name) ")
        start.font = WitlyTokens.Fonts.mood
        return start + words
    }
}

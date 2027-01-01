//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The picture, name and second line of a person in a list. At the accessibility text sizes the picture is as large as in Chats and level with the name.
struct WitlyPersonRow: View {
    private static let largeSize: CGFloat = 54
    private static let largeSpacing: CGFloat = 14
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let name: String
    var note: String?
    let userID: String
    let avatarURL: URL?
    let mediaProvider: MediaProviderProtocol?
    /// Between the picture and the name, at the other text sizes.
    var spacing = WitlyFlirtingScreen.pictureSpacing
    
    /// Where the name starts in a row, and so the line above it.
    static func nameInset(at dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        return WitlyTokens.Space.insideRowHorizontal + (isLarge ? largeSize + largeSpacing : WitlyFlirtingScreen.pictureSize + WitlyFlirtingScreen.pictureSpacing)
    }
    
    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        HStack(alignment: isLarge ? .top : .center, spacing: isLarge ? Self.largeSpacing : spacing) {
            WitlyPersonPicture(name: name, userID: userID, avatarURL: avatarURL, size: isLarge ? Self.largeSize : WitlyFlirtingScreen.pictureSize,
                               mediaProvider: mediaProvider)
                // The size is the one above, which leaves the room to the names.
                .dynamicTypeSize(.large)
                .accessibilityHidden(true)
            if isLarge {
                VStack(alignment: .leading, spacing: 2) {
                    WitlyWholeWords(text: name)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.ink)
                    if let note, !note.isEmpty {
                        WitlyWholeWords(text: note)
                            .font(WitlyTokens.Fonts.note)
                            .foregroundStyle(WitlyTokens.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                WitlyRowText(title: name, subtitle: note)
                    .foregroundStyle(WitlyTokens.ink)
            }
        }
    }
}

/// The picture of a person, else the first letter of their name, else the sign for a person. It grows with the text.
struct WitlyPersonPicture: View {
    let name: String
    let userID: String
    let avatarURL: URL?
    let size: CGFloat
    let mediaProvider: MediaProviderProtocol?
    var onTap: ((URL) -> Void)?
    
    var body: some View {
        if avatarURL == nil, !Self.hasLetter(name, of: userID) {
            WitlyPersonSign(userID: userID, size: size)
        } else {
            LoadableAvatarImage(url: avatarURL, name: name, contentID: userID, avatarSize: .custom(size), mediaProvider: mediaProvider, onTap: onTap)
        }
    }
    
    /// Not for a phone number or somebody unknown, where a letter would say nothing.
    static func hasLetter(_ name: String, of userID: String) -> Bool {
        WitlyPersonName.isName(name, of: userID)
    }
}

/// The sign for a person where Element's pictures would show the "U" of "Unknown person" or the "+" of a phone number. It fills the picture.
struct WitlyNamelessPicture: View {
    /// Of the person, for the colour.
    let contentID: String
    
    /// Only in the new look. Today's app keeps the letter.
    /// - Parameter contentID: of the person, also for the chat with them. The ID of a chat doesn't say which app it is from, so its letter stays.
    static func stands(for name: String?, of contentID: String, showsLook: Bool = WitlyRedesign.showsLook) -> Bool {
        guard showsLook, let name else { return false }
        // Our own words for somebody, also on Matrix.
        let isUnknown = name == WitlyPersonName.unknown && contentID.hasPrefix("@")
        return isUnknown || WitlyBridgeIdentity.isFromAnotherApp(userID: contentID) && !WitlyPersonName.isName(name, of: contentID)
    }
    
    var body: some View {
        let color = Color.compound.decorativeColor(for: contentID)
        GeometryReader { geometry in
            Image.compound.userProfileSolid
                .resizable()
                .scaledToFit()
                .frame(width: geometry.size.width * 0.6)
                // Else VoiceOver reads the name of the file, where a page doesn't hide the picture or name it.
                .accessibilityLabel(L10n.a11yAvatar)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(color.text)
        .background(color.background)
        .aspectRatio(1, contentMode: .fill)
    }
}

private struct WitlyPersonSign: View {
    private let userID: String
    private let size: CGFloat
    @ScaledMetric private var scaledSize: CGFloat
    
    init(userID: String, size: CGFloat) {
        self.userID = userID
        self.size = size
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }
    
    var body: some View {
        let color = Color.compound.decorativeColor(for: userID)
        CompoundIcon(\.userProfileSolid, size: .custom(size * 0.6), relativeTo: WitlyTokens.Fonts.body)
            .foregroundStyle(color.text)
            .frame(width: scaledSize, height: scaledSize)
            .background(color.background, in: .circle)
    }
}

/// Text that gets smaller until its longest word fits on a line, as iOS would break the word with a hyphen.
struct WitlyWholeWords: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let text: String
    var alignment = TextAlignment.leading
    
    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Self.sizes(from: dynamicTypeSize), id: \.self) { size in
                WitlyWidestWord(text: text, alignment: alignment)
                    .dynamicTypeSize(size)
            }
        }
    }
    
    /// The user's own size first, and none below the usual one.
    static func sizes(from size: DynamicTypeSize) -> [DynamicTypeSize] {
        [size] + DynamicTypeSize.allCases.filter { $0 < size && $0 >= .large }.reversed()
    }
    
    /// Each with what is written right after it. Also of languages that put no spaces between them.
    static func words(in text: String) -> [String] {
        var words = [String]()
        text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { _, _, range, _ in
            words += text[range].split(whereSeparator: \.isWhitespace).map(String.init)
        }
        return words
    }
}

/// A text that says that it needs the width of its longest word, for `ViewThatFits`.
struct WitlyWidestWord: View {
    let text: String
    var alignment = TextAlignment.leading
    
    var body: some View {
        WitlyWidestWordLayout {
            Text(text)
                .multilineTextAlignment(alignment)
            VStack(spacing: 0) {
                ForEach(Array(WitlyWholeWords.words(in: text).enumerated()), id: \.offset) { word in
                    Text(word.element)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .hidden()
        }
    }
}

/// Lays out a text, the first view, and gives the width of the second as the one that it needs.
struct WitlyWidestWordLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = subviews[1].sizeThatFits(.unspecified).width.rounded(.up)
        if let offered = proposal.width {
            var size = subviews[0].sizeThatFits(proposal)
            // `ViewThatFits` looks once more, with the size from here. Were that a fraction of a point less than the width below, it would draw a
            // smaller text in the corner of the room for this one.
            if offered >= width {
                size.width = max(size.width, width)
            }
            return size
        }
        return CGSize(width: width, height: subviews[0].sizeThatFits(.init(width: width, height: nil)).height)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: .init(bounds.size))
        subviews[1].place(at: bounds.origin, proposal: .unspecified)
    }
    
    /// Or the words of the second view would count as lines too.
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        subviews[0].dimensions(in: .init(bounds.size))[explicit: guide]
    }
}

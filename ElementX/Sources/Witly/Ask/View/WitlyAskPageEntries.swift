//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The parts of the conversation in `WitlyAskPage`.

/// What the user asked, as their own message.
struct WitlyAskBubble: View {
    @Environment(\.witlyAccent) private var accent
    
    let text: String
    var photo: UIImage?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 190, height: 120)
                    .clipShape(.rect(cornerRadius: WitlyTokens.Radius.smallPicture))
                    .accessibilityLabel(L10n.commonImage)
            }
            if !text.isEmpty {
                Text(text)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(accent.onBubble)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 13)
        .frame(minHeight: WitlyTokens.tapSize)
        .background(accent.bubble, in: .rect(topLeadingRadius: WitlyTokens.Radius.bubble, bottomLeadingRadius: WitlyTokens.Radius.bubble,
                                             bottomTrailingRadius: WitlyTokens.Radius.bubbleTail, topTrailingRadius: WitlyTokens.Radius.bubble))
        .padding(.leading, 60)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// What Witly says, beside the mascot.
private struct WitlyAskSpeech<Content: View>: View {
    let mascot: WitlyMascotState
    var isAnimated = false
    @ViewBuilder let content: Content
    
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            WitlyMascotView(mascot, size: 31, isAnimated: isAnimated)
            VStack(alignment: .leading, spacing: 4) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The first line stands beside the mascot's face.
            .padding(.top, 3)
        }
    }
}

/// What Witly is doing while it works on an answer. It doesn't look anything up for "thanks", so it only says that it does
/// once the server has said so.
struct WitlyAskThinking: View {
    /// The latest one.
    let step: WitlyAskStep?
    let isSlow: Bool
    
    private var title: String {
        switch step {
        case .none: UntranslatedL10n.screenWitlyAskStepThinking
        case .searching: UntranslatedL10n.screenWitlyAskStepSearching
        case .reading: UntranslatedL10n.screenWitlyAskStepReading
        case .searchingWeb: UntranslatedL10n.screenWitlyAskStepSearchingWeb
        }
    }
    
    var body: some View {
        WitlyAskSpeech(mascot: .think, isAnimated: true) {
            Text(title)
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(WitlyTokens.muted)
            if isSlow {
                Text(UntranslatedL10n.screenWitlyAskSlow)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// An answer, with small buttons under it. The text comes from a model that read other people's messages, so it is shown
/// as it is: no Markdown, no links and nothing that loads by itself.
struct WitlyAskReply: View {
    /// The offer to use the user's general area.
    struct Area {
        /// The iPhone doesn't allow it, so only its settings can.
        let isRefused: Bool
        let onUse: () -> Void
        let onOpenSettings: () -> Void
    }
    
    @Environment(\.witlyAccent) private var accent
    
    let answer: WitlyAskAnswer
    let thumbnails: WitlyAskThumbnailLoaderProtocol
    var area: Area?
    /// Opens the Make sheet again that belongs to this answer.
    var onEditIdea: (() -> Void)?
    /// Shows what the answer used. Nil when there is nothing true to say about that.
    var onKnows: (() -> Void)?
    /// All of the sources, or the one whose number was tapped in the text.
    let onSources: (WitlyAskReferences) -> Void
    
    @State private var isCopied = false
    
    private var hasSources: Bool {
        !answer.sources.isEmpty || !answer.webSources.isEmpty
    }
    
    var body: some View {
        WitlyAskSpeech(mascot: .idea) {
            text
            if !answer.images.isEmpty {
                WitlyAskImagesView(images: answer.images, loader: thumbnails)
                    .padding(.vertical, 4)
            }
            if answer.showsNotFromChatsNote {
                Text(UntranslatedL10n.screenWitlyAskNotFromChats)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
            if let area {
                areaOffer(area)
            }
            // Side by side, unless the text is too large for that.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { tools }
                VStack(alignment: .leading, spacing: 0) { tools }
            }
        }
        .task(id: isCopied) {
            guard isCopied else { return }
            try? await Task.sleep(for: WitlyTokens.Stay.shortMessage)
            isCopied = false
        }
    }
    
    private var text: some View {
        Text(WitlyAskAnswerView.attributedText(for: answer))
            .font(WitlyTokens.Fonts.body)
            .lineSpacing(2)
            .foregroundStyle(WitlyTokens.ink)
            .tint(accent.text)
            .environment(\.openURL, OpenURLAction { url in
                if let source = WitlyAskAnswerView.source(for: url, in: answer) {
                    onSources(.one(source.number))
                }
                return .handled
            })
            .contentShape(.contextMenuPreview, .rect(cornerRadius: WitlyTokens.Radius.smallPicture))
            .contextMenu {
                Button(action: copy) {
                    Label { Text(L10n.actionCopy) } icon: { CompoundIcon(\.copy) }
                }
            }
            .accessibilityAction(named: L10n.actionCopy, copy)
    }
    
    @ViewBuilder
    private var tools: some View {
        WitlyAskQuietButton(title: isCopied ? UntranslatedL10n.screenWitlyAskCopied : L10n.actionCopy, icon: isCopied ? \.check : \.copy, action: copy)
        if hasSources {
            WitlyAskQuietButton(title: UntranslatedL10n.screenWitlyAskSources, icon: \.link) { onSources(.all) }
                .accessibilityValue(WitlyAskAnswerView.referencesTitle(for: answer))
        }
        if let onEditIdea {
            WitlyAskQuietButton(title: UntranslatedL10n.screenWitlyAskEditIdea, icon: \.edit, action: onEditIdea)
        }
        if let onKnows {
            Button(action: onKnows) {
                CompoundIcon(\.info, size: .small, relativeTo: WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .frame(minWidth: WitlyTokens.tapSize, minHeight: WitlyTokens.tapSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(UntranslatedL10n.screenWitlyAskWhyThisAnswer)
            .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.infoButton)
        }
    }
    
    @ViewBuilder
    private func areaOffer(_ area: Area) -> some View {
        if area.isRefused {
            Text(UntranslatedL10n.screenWitlyAskAreaRefused)
                .font(WitlyTokens.Fonts.note)
                .foregroundStyle(WitlyTokens.muted)
            WitlyTextButton(title: L10n.commonSettings, isSmall: true, action: area.onOpenSettings)
        } else {
            WitlyTextButton(title: UntranslatedL10n.screenWitlyAskAreaUse, isSmall: true, action: area.onUse)
        }
    }
    
    private func copy() {
        UIPasteboard.general.string = answer.textWithoutNumbers
        isCopied = true
    }
}

/// A small, quiet button with an icon, as under an answer.
struct WitlyAskQuietButton: View {
    let title: String
    let icon: KeyPath<CompoundIcons, Image>
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                CompoundIcon(icon, size: .xSmall, relativeTo: WitlyTokens.Fonts.note)
                Text(title)
                    .font(WitlyTokens.Fonts.note)
                    .lineLimit(1)
            }
            .foregroundStyle(WitlyTokens.muted)
            .frame(minHeight: WitlyTokens.tapSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A button that is only text in the user's colour.
struct WitlyTextButton: View {
    @Environment(\.witlyAccent) private var accent
    
    let title: String
    var isSmall = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(isSmall ? WitlyTokens.Fonts.note.weight(.semibold) : WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(accent.text)
                .frame(minHeight: WitlyTokens.tapSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The mascot and a few words in place of an answer or of a list, with at most one thing to do about it.
struct WitlyQuietState: View {
    @Environment(\.witlyAccent) private var accent
    
    let mascot: WitlyMascotState
    let title: String
    let message: String?
    let isAnimated: Bool
    let actionTitle: String?
    let action: (() -> Void)?
    
    init(_ mascot: WitlyMascotState, title: String, message: String? = nil, isAnimated: Bool = true,
         actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.mascot = mascot
        self.title = title
        self.message = message
        self.isAnimated = isAnimated
        self.actionTitle = actionTitle
        self.action = action
    }
    
    var body: some View {
        VStack(spacing: 10) {
            WitlyMascotView(mascot, size: 98, isAnimated: isAnimated)
            Text(title)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message)
                    .font(WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.muted)
            }
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(WitlyTokens.Fonts.bodyStrong)
                        .foregroundStyle(accent.onFill)
                        .padding(.vertical, 9)
                        .padding(.horizontal, 18)
                        .frame(minWidth: 155, minHeight: 48)
                        .background(accent.fill, in: .capsule)
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
            }
        }
        .multilineTextAlignment(.center)
        // Large text would be cut off otherwise.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 14)
        .padding(.vertical, 20)
    }
}

/// Something to know, without the mascot.
struct WitlyAskNote: View {
    let title: String
    var message: String?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.ink)
            if let message {
                Text(message)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, WitlyTokens.Space.insideRowVertical)
        .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
        .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
        .accessibilityElement(children: .combine)
    }
}

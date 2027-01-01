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
                    .accessibilityLabel("\(L10n.commonYou), \(text)")
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 13)
        .frame(minHeight: WitlyTokens.tapSize)
        .background(accent.bubble, in: .rect(topLeadingRadius: WitlyTokens.Radius.bubble, bottomLeadingRadius: WitlyTokens.Radius.bubble,
                                             bottomTrailingRadius: WitlyTokens.Radius.bubbleTail, topTrailingRadius: WitlyTokens.Radius.bubble))
        // At most about 87% of the width.
        .padding(.leading, 46)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// What Witly says, beside the mascot. That stands there once, however long the answer is.
private struct WitlyAskSpeech<Content: View>: View {
    let mascot: WitlyMascotState
    var isAnimated = false
    @ViewBuilder let content: Content
    
    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            WitlyMascotView(mascot, size: 31, isAnimated: isAnimated)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private extension View {
    /// The grey bubble around Witly's words, only as wide as they are.
    func witlyAskBubble() -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 24, bottomTrailingRadius: 24, topTrailingRadius: 24)
        return padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(WitlyTokens.soft, in: shape)
            .overlay {
                shape.strokeBorder(WitlyTokens.edge, lineWidth: 1)
                    .allowsHitTesting(false)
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
        case .none: UntranslatedL10n.screenWitlyAskThinking
        case .searching: UntranslatedL10n.screenWitlyAskStepSearching
        case .reading: UntranslatedL10n.screenWitlyAskStepReading
        case .searchingWeb: UntranslatedL10n.screenWitlyAskStepSearchingWeb
        }
    }
    
    var body: some View {
        WitlyAskSpeech(mascot: .think, isAnimated: true) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.ink)
                if isSlow {
                    Text(UntranslatedL10n.screenWitlyAskSlow)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .witlyAskBubble()
        }
        .accessibilityElement(children: .combine)
        // Once, and not again with each step.
        .onAppear { AccessibilityNotification.Announcement(title).post() }
    }
}

/// An answer in its bubble, with small buttons under it. The text comes from a model that read other people's messages, so it is shown
/// as it is: no Markdown, no links and nothing that loads by itself. Only its paragraphs and lists are laid out (`WitlyAskProse`).
struct WitlyAskReply: View {
    /// The offer to use the user's general area.
    struct Area {
        /// The iPhone doesn't allow it, so only its settings can.
        let isRefused: Bool
        let onUse: () -> Void
        let onOpenSettings: () -> Void
    }
    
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
        WitlyAskSpeech(mascot: .read) {
            bubble
            Group {
                // Side by side, unless the text is too large for that.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) { tools }
                    VStack(alignment: .leading, spacing: 0) { tools }
                }
                .padding(.top, 2)
                if let note = answer.outsideNote {
                    Text(note)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
                if let area {
                    areaOffer(area)
                }
            }
            .padding(.leading, 11)
        }
        .task(id: isCopied) {
            guard isCopied else { return }
            try? await Task.sleep(for: WitlyTokens.Stay.shortMessage)
            isCopied = false
        }
    }
    
    private var bubble: some View {
        VStack(alignment: .leading, spacing: 10) {
            WitlyAskProseView(answer: answer) { onSources(.one($0.number)) }
                .contentShape(.contextMenuPreview, .rect(cornerRadius: WitlyTokens.Radius.smallPicture))
                .contextMenu {
                    Button(action: copy) {
                        Label { Text(L10n.actionCopy) } icon: { CompoundIcon(\.copy) }
                    }
                }
            if !answer.images.isEmpty {
                WitlyAskImagesView(images: answer.images, loader: thumbnails)
            }
            if let onEditIdea {
                WitlyAskEditIdeaButton(action: onEditIdea)
            }
        }
        .witlyAskBubble()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyAskAnswerFrom)
    }
    
    @ViewBuilder
    private var tools: some View {
        WitlyAskQuietButton(title: isCopied ? UntranslatedL10n.screenWitlyAskCopied : L10n.actionCopy, action: copy) {
            CompoundIcon(isCopied ? \.check : \.copy, size: .xSmall, relativeTo: WitlyTokens.Fonts.note)
        }
        if hasSources {
            WitlyAskQuietButton(title: UntranslatedL10n.screenWitlyAskSources) { onSources(.all) } icon: {
                Image(systemName: "book")
                    .imageScale(.large)
            }
            .accessibilityValue(WitlyAskAnswerView.referencesTitle(for: answer))
        }
        if let onKnows {
            WitlySteadyButton(action: onKnows) {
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

/// The words of an answer: its first sentence, its paragraphs and its lists.
private struct WitlyAskProseView: View {
    @Environment(\.witlyAccent) private var accent
    
    let answer: WitlyAskAnswer
    let onSource: (WitlyAskSource) -> Void
    
    var body: some View {
        let sections = answer.helpSections
        VStack(alignment: .leading, spacing: WitlyAskHelpTitle.sectionSpacing) {
            if sections.isEmpty {
                blocks(of: WitlyAskProse(answer.text))
            }
            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                VStack(alignment: .leading, spacing: WitlyAskHelpTitle.spacing) {
                    WitlyAskHelpTitle(title: section.title)
                    blocks(of: WitlyAskProse(section.text, hasLead: false))
                }
            }
        }
        .font(WitlyTokens.Fonts.body)
        .lineSpacing(4)
        .foregroundStyle(WitlyTokens.ink)
        .tint(accent.text)
        .environment(\.openURL, OpenURLAction { url in
            if let source = WitlyAskAnswerView.source(for: url, in: answer) {
                onSource(source)
            }
            return .handled
        })
    }
    
    private func blocks(of prose: WitlyAskProse) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(prose.blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let lead, let rest):
                    words(paragraph(lead: lead, rest: rest))
                case .list(let items):
                    list(items)
                }
            }
        }
    }
    
    private func list(_ items: [WitlyAskProse.Item]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.number ?? "•")
                        .fontWeight(.bold)
                        .foregroundStyle(accent.text)
                        .accessibilityHidden(item.number == nil)
                    words(WitlyAskAnswerView.attributedText(for: answer, part: item.text))
                }
            }
        }
    }
    
    private func words(_ text: AttributedString) -> some View {
        Text(text)
            .fixedSize(horizontal: false, vertical: true)
    }
    
    private func paragraph(lead: String, rest: String) -> AttributedString {
        var text = WitlyAskAnswerView.attributedText(for: answer, part: lead)
        text.font = WitlyTokens.Fonts.bodyStrong
        return text + WitlyAskAnswerView.attributedText(for: answer, part: rest)
    }
}

/// Opens the Make sheet with Witly's idea.
struct WitlyAskEditIdeaButton: View {
    @Environment(\.witlyAccent) private var accent
    
    /// In the bubble of an answer. Otherwise it stands on the page, which has its colour.
    var isInBubble = true
    let action: () -> Void
    
    var body: some View {
        WitlySteadyButton(action: action) {
            HStack(spacing: 6) {
                CompoundIcon(\.edit, size: .small, relativeTo: WitlyTokens.Fonts.heading)
                Text(UntranslatedL10n.screenWitlyAskEditIdea)
                    .font(WitlyTokens.Fonts.heading)
            }
            .foregroundStyle(accent.text)
            .padding(.horizontal, 16)
            .frame(minHeight: WitlyTokens.tapSize)
            .background(isInBubble ? WitlyTokens.input : WitlyTokens.soft, in: .rect(cornerRadius: 24))
            .contentShape(.rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
    }
}

/// A small, quiet button with an icon, as under an answer.
private struct WitlyAskQuietButton<Icon: View>: View {
    let title: String
    let action: () -> Void
    @ViewBuilder let icon: Icon
    
    var body: some View {
        WitlySteadyButton(action: action) {
            HStack(spacing: 5) {
                icon
                Text(title)
                    .lineLimit(1)
            }
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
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
                WitlySteadyButton(action: action) {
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

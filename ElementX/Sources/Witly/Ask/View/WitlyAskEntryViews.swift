//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

struct WitlyAskQuestionView: View {
    let text: String
    var photo: UIImage?
    
    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 120, height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .accessibilityLabel(L10n.commonImage)
            }
            if !text.isEmpty {
                Text(text)
                    .font(.compound.bodyLG)
                    .foregroundStyle(.compound.textPrimary)
                    .textSelection(.enabled)
                    .padding(.vertical, 9)
                    .padding(.horizontal, 14)
                    .background(WitlyBrand.colorScheme.bubbleOutgoing, in: RoundedRectangle(cornerRadius: 18))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 48)
    }
}

/// What Witly is doing while it works on an answer. It doesn't look anything up for "thanks", so it only says that it does
/// once the server has said so.
struct WitlyAskProgressView: View {
    let steps: [WitlyAskStep]
    let isSlow: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if steps.isEmpty {
                line(UntranslatedL10n.screenWitlyAskStepThinking, isDone: false)
            }
            ForEach(steps, id: \.self) { step in
                let isDone = step != steps.last
                line(title(of: step, isDone: isDone), isDone: isDone)
            }
            if isSlow {
                Text(UntranslatedL10n.screenWitlyAskSlow)
                    .font(.compound.bodySM)
                    .foregroundStyle(.compound.textSecondary)
                    .padding(.top, 2)
            }
        }
        .witlyAnswerBubble()
        .animation(.default, value: steps)
    }
    
    private func line(_ title: String, isDone: Bool) -> some View {
        HStack(spacing: 10) {
            if isDone {
                CompoundIcon(\.check, size: .small, relativeTo: .compound.bodyMD)
                    .foregroundStyle(WitlyBrand.colorScheme.accentText)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 20, height: 20)
            }
            Text(title)
                .font(.compound.bodyMD)
                .foregroundStyle(isDone ? .compound.textSecondary : .compound.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }
    
    private func title(of step: WitlyAskStep, isDone: Bool) -> String {
        switch step {
        case .searching: isDone ? UntranslatedL10n.screenWitlyAskStepSearched : UntranslatedL10n.screenWitlyAskStepSearching
        case .reading: isDone ? UntranslatedL10n.screenWitlyAskStepRead : UntranslatedL10n.screenWitlyAskStepReading
        case .searchingWeb: isDone ? UntranslatedL10n.screenWitlyAskStepSearchedWeb : UntranslatedL10n.screenWitlyAskStepSearchingWeb
        }
    }
}

/// An answer with the messages it is based on. The text comes from a model that read other people's messages, so
/// it is shown as it is: no Markdown, no links and nothing that loads by itself.
struct WitlyAskAnswerView: View {
    let answer: WitlyAskAnswer
    let sources: WitlyAskSourceLoaderProtocol
    let mediaProvider: MediaProviderProtocol?
    /// They stay out of the way until the user asks for them.
    @Binding var references: WitlyAskReferences
    /// Only the latest answer has a button to copy it. The others are copied with a long press.
    var isLatest = true
    /// Shows what the answer used. Nil when there is nothing true to say about that.
    var onKnows: (() -> Void)?
    var thumbnails: WitlyAskThumbnailLoaderProtocol = WitlyAskThumbnailLoader()
    let onOpen: (WitlyAskSource) -> Void
    
    @State private var isCopied = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            bubble
                .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: WitlyAnswerBubble.cornerRadius))
                .contextMenu {
                    Button(action: copy) {
                        Label { Text(L10n.actionCopy) } icon: { CompoundIcon(\.copy) }
                    }
                }
            // The tool below follows from what the user asked, so there is nothing to keep.
            if isLatest, answer.create == nil {
                copyButton
            }
        }
    }
    
    private var bubble: some View {
        VStack(alignment: .leading, spacing: 12) {
            let sections = answer.helpSections
            if sections.isEmpty {
                words(Self.attributedText(for: answer))
            } else {
                VStack(alignment: .leading, spacing: WitlyAskHelpTitle.sectionSpacing) {
                    ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                        VStack(alignment: .leading, spacing: WitlyAskHelpTitle.spacing) {
                            WitlyAskHelpTitle(title: section.title)
                                .foregroundStyle(.compound.textPrimary)
                            words(Self.attributedText(for: answer, part: section.text))
                        }
                    }
                }
            }
            
            ForEach(answer.sources.filter { references.shows($0.number) }) { source in
                WitlyAskSourceView(source: source, loader: sources, mediaProvider: mediaProvider) { onOpen(source) }
                    .transition(.opacity)
            }
            
            if references == .all, !answer.webSources.isEmpty {
                WitlyAskWebSourcesView(searches: answer.searches, sources: answer.webSources)
                    .transition(.opacity)
            }
            
            if !answer.images.isEmpty {
                WitlyAskImagesView(images: answer.images, loader: thumbnails)
            }
            
            // The tool below follows from what the user asked, not from their messages.
            if answer.create == nil, hasReferences || answer.note != nil || onKnows != nil {
                footer
            }
        }
        .witlyAnswerBubble()
    }
    
    private func words(_ text: AttributedString) -> some View {
        Text(text)
            .font(.compound.bodyLG)
            .foregroundStyle(.compound.textPrimary)
            .tint(WitlyBrand.colorScheme.accentText)
            .environment(\.openURL, OpenURLAction { url in
                if let source = Self.source(for: url, in: answer) {
                    withAnimation { references.toggle(source.number) }
                }
                return .handled
            })
            .accessibilityAction(named: L10n.actionCopy, copy)
    }
    
    /// One quiet line: what the answer is based on, or that it is from Witly's help or not from the chats.
    private var footer: some View {
        HStack(spacing: 16) {
            if hasReferences {
                referencesButton
            } else if let note = answer.note {
                Text(note.text)
                    .font(.compound.bodySM)
                    .foregroundStyle(.compound.textSecondary)
            }
            if let onKnows {
                Spacer(minLength: 0)
                WitlyKnowsInfoButton(action: onKnows)
            }
        }
    }
    
    private var hasReferences: Bool {
        !answer.sources.isEmpty || !answer.webSources.isEmpty
    }
    
    private var referencesButton: some View {
        let isShowingAll = references == .all
        return WitlySteadyButton {
            withAnimation { references = isShowingAll ? .hidden : .all }
        } label: {
            HStack(spacing: 4) {
                Text(Self.referencesTitle(for: answer))
                    .font(.compound.bodySM)
                CompoundIcon(isShowingAll ? \.chevronUp : \.chevronDown, size: .xSmall, relativeTo: .compound.bodySM)
            }
            .foregroundStyle(.compound.textSecondary)
            // Small to look at, not to hit.
            .contentShape(Rectangle().inset(by: -13))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isShowingAll ? UntranslatedL10n.screenWitlyAskReferencesHide : UntranslatedL10n.screenWitlyAskReferencesShow)
        .accessibilityValue(Self.referencesTitle(for: answer))
    }
    
    private var copyButton: some View {
        WitlySteadyButton(action: copy) {
            CompoundIcon(isCopied ? \.check : \.copy, size: .small, relativeTo: .compound.bodySM)
                .foregroundStyle(.compound.iconSecondary)
                .frame(minWidth: 44, minHeight: 32)
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isCopied ? UntranslatedL10n.screenWitlyAskCopied : L10n.actionCopy)
    }
    
    private func copy() {
        UIPasteboard.general.string = answer.textWithoutNumbers
        isCopied = true
    }
    
    /// What the references are, such as "2 messages, 3 websites".
    static func referencesTitle(for answer: WitlyAskAnswer) -> String {
        var parts: [String] = []
        if !answer.sources.isEmpty {
            parts.append(UntranslatedL10n.screenWitlyAskReferencesMessages(answer.sources.count))
        }
        if !answer.webSources.isEmpty {
            parts.append(UntranslatedL10n.screenWitlyAskReferencesWebsites(answer.webSources.count))
        }
        return parts.joined(separator: ", ")
    }
    
    private static let sourceScheme = "witly-source"
    
    /// The text with each `[1]` that has a source as a tappable ①.
    /// - Parameter part: only this part of it.
    static func attributedText(for answer: WitlyAskAnswer, part: String? = nil) -> AttributedString {
        var result = AttributedString()
        var rest = (part ?? answer.text)[...]
        while let match = rest.firstMatch(of: #/\[(\d+)\]/#) {
            result += AttributedString(rest[..<match.range.lowerBound])
            if let number = Int(match.1), answer.sources.contains(where: { $0.number == number }) {
                var link = AttributedString(circled(number))
                link.link = URL(string: "\(sourceScheme):\(number)")
                result += link
            }
            rest = rest[match.range.upperBound...]
        }
        result += AttributedString(rest)
        return result
    }
    
    static func source(for url: URL, in answer: WitlyAskAnswer) -> WitlyAskSource? {
        guard url.scheme == sourceScheme, let number = Int(url.absoluteString.dropFirst(sourceScheme.count + 1)) else { return nil }
        return answer.sources.first { $0.number == number }
    }
    
    /// Also starts the source's row in the sheet of the redesign.
    static func circled(_ number: Int) -> String {
        guard (1...20).contains(number), let scalar = Unicode.Scalar(0x2460 + number - 1) else { return "[\(number)]" }
        return String(Character(scalar))
    }
}

/// The title of a text from Witly's help, above it in its bubble, in both looks. It wraps and is never cut, and takes the colour
/// of the text from where it stands.
struct WitlyAskHelpTitle: View {
    /// Between it and its text.
    static let spacing: CGFloat = 4
    /// Between one section and the next.
    static let sectionSpacing: CGFloat = 16
    
    let title: String
    
    var body: some View {
        Text(title)
            .font(WitlyTokens.Fonts.bodyStrong)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// What Witly says, on the left like any message that came in, and wide enough for long answers.
private struct WitlyAnswerBubble: ViewModifier {
    static let cornerRadius: CGFloat = 18
    
    func body(content: Content) -> some View {
        content
            .padding(.vertical, 11)
            .padding(.horizontal, 14)
            .background(Color.compound.bgSubtleSecondary, in: RoundedRectangle(cornerRadius: Self.cornerRadius))
            .overlay {
                // Witly's own colour, so that it doesn't pass for a message from a person.
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .strokeBorder(WitlyBrand.colorScheme.accentTint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 24)
    }
}

private extension View {
    func witlyAnswerBubble() -> some View {
        modifier(WitlyAnswerBubble())
    }
}

/// A message an answer is based on, as it is in the chat.
struct WitlyAskSourceView: View {
    private enum Content {
        case loading
        case message(WitlyAskSourcePreview)
        case unavailable
    }
    
    let source: WitlyAskSource
    let loader: WitlyAskSourceLoaderProtocol
    let mediaProvider: MediaProviderProtocol?
    let onOpen: () -> Void
    
    @State private var content = Content.loading
    
    var body: some View {
        WitlySteadyButton(action: onOpen) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("\(source.number)")
                        .font(.compound.bodyXSSemibold)
                        // Larger ones don't fit in the circle.
                        .dynamicTypeSize(...DynamicTypeSize.large)
                        .foregroundStyle(WitlyBrand.colorScheme.accentText)
                        .frame(minWidth: 20, minHeight: 20)
                        .overlay { Circle().strokeBorder(WitlyBrand.colorScheme.accentText) }
                    if case let .message(preview) = content {
                        RoomAvatarImage(avatar: preview.avatar, avatarSize: .custom(32), mediaProvider: mediaProvider)
                            .overlay(alignment: .bottomTrailing) {
                                WitlyPlatformBadge(platform: preview.platform)
                                    .offset(x: 4, y: 4)
                            }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(preview.name)
                                .font(.compound.bodySMSemibold)
                                .foregroundStyle(.compound.textPrimary)
                                .lineLimit(1)
                            Text(Self.date(preview.date))
                                .font(.compound.bodyXS)
                                .foregroundStyle(.compound.textSecondary)
                        }
                        .padding(.leading, 4)
                    }
                }
                message
                    .padding(.leading, 28)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isButton)
        .task(id: source.eventID) {
            content = await loader.preview(for: source).map { .message($0) } ?? .unavailable
        }
    }
    
    @ViewBuilder
    private var message: some View {
        switch content {
        case .loading:
            WitlySkeletonLines()
                .padding(12)
                .background(Color.compound.bgSubtleSecondary, in: RoundedRectangle(cornerRadius: 12))
        case .message(let preview):
            Text(preview.text)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textPrimary)
                .multilineTextAlignment(.leading)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(WitlyBrand.colorScheme.bubbleIncoming, in: RoundedRectangle(cornerRadius: 12))
        case .unavailable:
            Text(UntranslatedL10n.screenWitlyAskSourceUnavailable)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textSecondary)
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.compound.borderInteractiveSecondary) }
        }
    }
    
    private var accessibilityLabel: String {
        let title = UntranslatedL10n.screenWitlyAskSourceA11y(source.number)
        guard case let .message(preview) = content else {
            return "\(title), \(UntranslatedL10n.screenWitlyAskSourceUnavailable)"
        }
        return [title, preview.name, preview.platform.displayName, Self.date(preview.date), preview.text]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
    
    private static func date(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
}

/// The way back from a message to the answer it belongs to, at the top of the chat.
struct WitlyBackToAnswerButton: View {
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .semibold))
                Text(UntranslatedL10n.screenWitlyAskBackToAnswer)
                    .font(.compound.bodyMDSemibold)
            }
            .foregroundStyle(WitlyBrand.colorScheme.onAccent)
            .padding(.horizontal, 18)
            .frame(minHeight: 42)
            .background(WitlyBrand.colorScheme.accent, in: Capsule())
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            .witlyTapArea()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Previews

struct WitlyAskEntryViews_Previews: PreviewProvider, TestablePreview {
    static var previews: some View {
        VStack(alignment: .leading, spacing: 20) {
            WitlyAskQuestionView(text: "When does Sam land?")
            WitlyAskProgressView(steps: [], isSlow: false)
            WitlyAskProgressView(steps: [.searching], isSlow: false)
            WitlyAskProgressView(steps: [.reading, .searching], isSlow: false)
            WitlyAskProgressView(steps: [.searching, .reading], isSlow: true)
            WitlyAskSourceView(source: .init(number: 3, roomID: "!gone:example.com", eventID: "$3"), loader: WitlyPreviewSourceLoader(), mediaProvider: nil) { }
            WitlyBackToAnswerButton { }
        }
        .padding(16)
        .previewLayout(.sizeThatFits)
        
        answer(.hidden)
            .previewDisplayName("References hidden")
        answer(.one(1))
            .previewDisplayName("One reference")
        answer(.all)
            .previewDisplayName("All references")
    }
    
    private static func answer(_ references: WitlyAskReferences) -> some View {
        WitlyAskAnswerView(answer: .preview, sources: WitlyPreviewSourceLoader(), mediaProvider: nil, references: .constant(references)) { _ in }
            .padding(16)
            .previewLayout(.sizeThatFits)
    }
}

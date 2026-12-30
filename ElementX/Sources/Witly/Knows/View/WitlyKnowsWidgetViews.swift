//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The icon and colour of a topic, wherever it shows.
struct WitlyKnowsTopicStyle {
    let systemImage: String
    let color: Color
    var tintOpacity = 0.14
    /// In place of `systemImage`, for one that changes its shape in the dark.
    var icon: KeyPath<CompoundIcons, Image>?
    
    /// Soft enough for the colour itself to be read on it, in light and dark.
    var tint: Color {
        color.opacity(tintOpacity)
    }
    
    static var words: Self {
        .init(systemImage: "pencil", color: WitlyBrand.colorScheme.accentText)
    }
    
    static var rules: Self {
        .init(systemImage: "text.bubble", color: WitlyBrand.colorScheme.accentText)
    }
    
    static var messages: Self {
        .init(systemImage: "bubble.left", color: .compound.textInfoPrimary)
    }
}

extension WitlyKnowsTopic.Kind {
    var style: WitlyKnowsTopicStyle {
        switch self {
        case .relationship: .init(systemImage: "heart", color: .compound.textDecorative5)
        case .group: .init(systemImage: "info.circle", color: .compound.textDecorative2)
        case .people: .init(systemImage: "person.2", color: WitlyBrand.colorScheme.accentText)
        case .talk: .messages
        case .jokes: .init(systemImage: "face.smiling", color: .compound.textDecorative6)
        case .happened: .init(systemImage: "clock", color: .compound.textSuccessPrimary)
        case .me: .init(systemImage: "person", color: WitlyBrand.colorScheme.accentText)
        case .other: .init(systemImage: "ellipsis", color: .compound.textSecondary)
        }
    }
    
    /// On the page of a chat, or on the user's own without one.
    func title(for chat: WitlyKnowsChat?) -> String {
        switch self {
        case .relationship: UntranslatedL10n.screenWitlyKnowsTopicYouTwo
        case .group: UntranslatedL10n.screenWitlyKnowsTopicGroup
        case .people: chat == nil ? UntranslatedL10n.screenWitlyKnowsTopicYourPeople : UntranslatedL10n.screenWitlyKnowsTopicPeople
        case .talk: UntranslatedL10n.screenWitlyKnowsTopicTalk
        case .jokes: UntranslatedL10n.screenWitlyKnowsTopicJokes
        case .happened: chat == nil ? UntranslatedL10n.screenWitlyKnowsTopicNow : UntranslatedL10n.screenWitlyKnowsTopicHappened
        case .me:
            switch chat {
            case .none: UntranslatedL10n.screenWitlyKnowsTopicAboutYou
            case .some(let chat) where chat.isGroup: UntranslatedL10n.screenWitlyKnowsTopicYouInGroup
            case .some(let chat): UntranslatedL10n.screenWitlyKnowsTopicYouWith(chat.name)
            }
        case .other: UntranslatedL10n.screenWitlyKnowsTopicOther
        }
    }
}

/// The icon of a topic on its colour.
struct WitlyKnowsTopicIcon: View {
    let style: WitlyKnowsTopicStyle
    
    private let unscaledSize: CGFloat
    @ScaledMetric private var size: CGFloat
    
    init(style: WitlyKnowsTopicStyle, size: CGFloat = 34) {
        self.style = style
        unscaledSize = size
        _size = ScaledMetric(wrappedValue: size)
    }
    
    var body: some View {
        image
            .foregroundStyle(style.color)
            .frame(width: size, height: size)
            .background(style.tint, in: RoundedRectangle(cornerRadius: size * 0.28))
            .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var image: some View {
        if let icon = style.icon {
            // It grows with the text by itself.
            CompoundIcon(icon, size: .custom(unscaledSize * 0.66), relativeTo: .compound.bodyLG)
        } else {
            Image(systemName: style.systemImage)
                .font(.system(size: size * 0.48, weight: .semibold))
        }
    }
}

// MARK: - The user's own words

/// What the user wrote, all of it. A tap opens it for editing.
struct WitlyKnowsWordsBox: View {
    static let padding: CGFloat = 16
    
    let text: String
    let action: () -> Void
    
    @Environment(\.witlyKnowsLook) private var look
    
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(UntranslatedL10n.screenWitlyKnowsYourWords)
                        .font(.compound.bodySMSemibold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    CompoundIcon(\.edit, size: .xSmall, relativeTo: .compound.bodySMSemibold)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(look.accentText)
                Text(text)
                    .font(.compound.bodyLG)
                    .foregroundStyle(look.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .multilineTextAlignment(.leading)
            .padding(Self.padding)
            .background(look.tint, in: RoundedRectangle(cornerRadius: WitlyKnowsBox.cornerRadius))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityHint(L10n.actionEdit)
    }
}

/// In the place of the user's own words while there are none.
struct WitlyKnowsDescribeButton: View {
    let title: String
    let action: () -> Void
    
    @Environment(\.witlyKnowsLook) private var look
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                CompoundIcon(\.edit, size: .xSmall, relativeTo: .compound.bodyLGSemibold)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.compound.bodyLGSemibold)
            }
            .foregroundStyle(look.accentText)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .overlay {
                RoundedRectangle(cornerRadius: WitlyKnowsBox.cornerRadius)
                    .strokeBorder(look.accentText.opacity(look.isNew ? 0.52 : 0.6), style: .init(lineWidth: look.isNew ? 2 : 1.5, dash: [5, 4]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The way to the rest, below the widgets.
struct WitlyKnowsEverythingButton: View {
    let count: Int
    let isNew: Bool
    let action: () -> Void
    
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Button(action: action) {
            Group {
                if look.isNew, dynamicTypeSize.isAccessibilitySize {
                    WitlyKnowsLargeCountRow(count: count, label: UntranslatedL10n.screenWitlyKnowsEverything) { words } icon: { }
                } else {
                    HStack(spacing: 8) {
                        words
                        if isNew, !look.isNew {
                            WitlyKnowsNewDot()
                        }
                        WitlyKnowsCount(count: count)
                        if look.isNew {
                            WitlyKnowsChevron()
                        } else {
                            ListRowAccessory.navigationLink
                        }
                    }
                }
            }
            .padding(16)
            .background(look.box, in: RoundedRectangle(cornerRadius: WitlyKnowsBox.cornerRadius))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
    
    private var words: some View {
        Text(UntranslatedL10n.screenWitlyKnowsEverything)
            .font(.compound.bodyLGSemibold)
            .foregroundStyle(look.ink)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Widgets

private enum WitlyKnowsBox {
    static let cornerRadius = 20.0
}

struct WitlyKnowsWidgetsView: View {
    let model: WitlyKnowsCardModel
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (WitlyKnowsTopic.Kind) -> Void
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        ForEach(rows, id: \.first?.id) { row in
            HStack(spacing: 10) {
                ForEach(row) { widget in
                    WitlyKnowsWidgetView(widget: widget, model: model, mediaProvider: mediaProvider) { onOpen(widget.kind) }
                }
            }
            // As high as the higher one.
            .fixedSize(horizontal: false, vertical: true)
        }
    }
    
    /// Two small ones beside each other, unless the text is too large for that.
    private var rows: [[WitlyKnowsWidget]] {
        model.widgets.reduce(into: []) { rows, widget in
            if widget.isSmall, !dynamicTypeSize.isAccessibilitySize, let last = rows.last, last.count == 1, last[0].isSmall {
                rows[rows.count - 1].append(widget)
            } else {
                rows.append([widget])
            }
        }
    }
}

private struct WitlyKnowsWidgetView: View {
    let widget: WitlyKnowsWidget
    let model: WitlyKnowsCardModel
    let mediaProvider: MediaProviderProtocol?
    let action: () -> Void
    
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    WitlyKnowsTopicIcon(style: look.style(of: widget.kind), size: 24)
                    Text(title)
                        .font(.compound.bodySMSemibold)
                        .foregroundStyle(look.muted)
                    if !look.isNew, model.card.topic(widget.kind)?.lines.contains(where: model.isNew) == true {
                        WitlyKnowsNewDot()
                    }
                }
                content
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(look.box, in: RoundedRectangle(cornerRadius: WitlyKnowsBox.cornerRadius))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
    
    /// Shorter than that of its topic where only one thing shows.
    private var title: String {
        switch widget {
        case .chips: UntranslatedL10n.screenWitlyKnowsTopicTone
        case .highlight(.talk, _): UntranslatedL10n.screenWitlyKnowsTopicTone
        case .highlight(.jokes, _): UntranslatedL10n.screenWitlyKnowsTopicJoke
        default: look.title(of: widget.kind, for: model.chat)
        }
    }
    
    @ViewBuilder
    private var content: some View {
        switch widget {
        case .chips(let words, let line):
            WitlyKnowsFlowLayout(spacing: 6) {
                ForEach(words, id: \.self) { word in
                    Text(word)
                        .font(.compound.bodyMDSemibold)
                        .foregroundStyle(look.style(of: widget.kind).color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(look.style(of: widget.kind).tint, in: Capsule())
                }
            }
            guessMark(line)
        case .highlight(_, let line):
            // Its title is under the name already.
            let title = line == model.card.role ? nil : line.title
            Text(title ?? line.text)
                .font(title == nil ? .compound.bodyLG : .compound.bodyLGSemibold)
                .foregroundStyle(look.ink)
                .lineLimit(look.lineLimit(title == nil ? 2 : 3, at: dynamicTypeSize))
            guessMark(line)
        case .timeline(let lines):
            WitlyKnowsTimeline(lines: lines)
        case .people:
            WitlyKnowsFaces(members: model.members, count: max(0, (model.chat?.peopleCount ?? 0) - 1), mediaProvider: mediaProvider)
        }
    }
    
    @ViewBuilder
    private func guessMark(_ line: WitlyKnowsLine) -> some View {
        if line.isGuess {
            WitlyKnowsGuessMark()
        }
    }
}

/// What happened, with a dot for each day.
private struct WitlyKnowsTimeline: View {
    let lines: [WitlyKnowsLine]
    
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var dotSize = 8.0
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines) { line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle()
                        .fill(look.timeline)
                        .frame(width: dotSize, height: dotSize)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 1 }
                    VStack(alignment: .leading, spacing: 2) {
                        if let date = line.date {
                            Text(date.witlyKnowsDay)
                                .font(.compound.bodySM)
                                .foregroundStyle(look.muted)
                        }
                        Text(line.headline)
                            .font(.compound.bodyLG)
                            .foregroundStyle(look.ink)
                            .lineLimit(look.lineLimit(2, at: dynamicTypeSize))
                            .fixedSize(horizontal: false, vertical: true)
                        if line.isGuess {
                            WitlyKnowsGuessMark()
                        }
                    }
                }
                .padding(.bottom, line == lines.last ? 0 : 12)
                .background(alignment: .topLeading) {
                    if line != lines.last {
                        look.timelineLine
                            .frame(width: 1.5)
                            .padding(.top, dotSize * 2)
                            .padding(.leading, dotSize / 2 - 0.75)
                    }
                }
            }
        }
    }
}

/// The first few people in a group, and how many more there are.
private struct WitlyKnowsFaces: View {
    let members: [WitlyKnowsMember]
    /// Everyone but the user, which is known before their pictures are.
    let count: Int
    let mediaProvider: MediaProviderProtocol?
    
    private static let maxFaces = 5
    @Environment(\.witlyKnowsLook) private var look
    @ScaledMetric private var size = 36.0
    
    /// The last place is for the number when not everyone fits.
    private var shown: ArraySlice<WitlyKnowsMember> {
        members.prefix(members.count > Self.maxFaces ? Self.maxFaces - 1 : Self.maxFaces)
    }
    
    var body: some View {
        HStack(spacing: -size * 0.2) {
            if members.isEmpty {
                ForEach(0..<min(count, Self.maxFaces), id: \.self) { _ in
                    Circle()
                        .fill(look.quiet)
                        .frame(width: size, height: size)
                        .modifier(Ring())
                }
            } else {
                ForEach(shown, id: \.id) { member in
                    LoadableAvatarImage(url: member.avatarURL, name: member.name, contentID: member.id,
                                        avatarSize: .custom(36), mediaProvider: mediaProvider)
                        .modifier(Ring())
                }
                if members.count > shown.count {
                    Text(verbatim: "+\(members.count - shown.count)")
                        .font(.system(size: size * 0.36, weight: .bold))
                        .foregroundStyle(look.muted)
                        .frame(width: size, height: size)
                        .background(look.quiet, in: Circle())
                        .modifier(Ring())
                }
            }
        }
        // Larger ones don't fit beside each other.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(members.map(\.name).formatted(.list(type: .and)))
    }
    
    /// Keeps overlapping pictures apart.
    private struct Ring: ViewModifier {
        @Environment(\.witlyKnowsLook) private var look
        
        func body(content: Content) -> some View {
            content
                .padding(2)
                .background(look.box, in: Circle())
        }
    }
}

extension Date {
    /// "20 Dec", with the year when it isn't this one.
    var witlyKnowsDay: String {
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return formatted(Calendar.current.isDate(self, equalTo: .now, toGranularity: .year) ? format : format.year())
    }
}

/// Side by side, in as many rows as it takes.
private struct WitlyKnowsFlowLayout: Layout {
    let spacing: CGFloat
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let frames = frames(of: subviews, in: proposal.width ?? .infinity)
        return .init(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for (subview, frame) in zip(subviews, frames(of: subviews, in: bounds.width)) {
            subview.place(at: .init(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .init(frame.size))
        }
    }
    
    private func frames(of subviews: Subviews, in width: CGFloat) -> [CGRect] {
        var origin = CGPoint.zero
        var rowHeight = 0.0
        return subviews.map { subview in
            let size = subview.sizeThatFits(.init(width: width, height: nil))
            if origin.x > 0, origin.x + size.width > width {
                origin = .init(x: 0, y: origin.y + rowHeight + spacing)
                rowHeight = 0
            }
            defer {
                origin.x += size.width + spacing
                rowHeight = max(rowHeight, size.height)
            }
            return CGRect(origin: origin, size: size)
        }
    }
}

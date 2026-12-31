//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What an answer is based on: messages from the user's chats, then websites. As high as what is in it.
struct WitlyAskSourcesSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    let answer: WitlyAskAnswer
    /// All of them, or only the message whose number was tapped in the text.
    let references: WitlyAskReferences
    let loader: WitlyAskSourceLoaderProtocol
    let mediaProvider: MediaProviderProtocol?
    /// Told while the sheet starts to close.
    let onOpen: (WitlyAskSource) -> Void
    
    @State private var height: CGFloat = 240
    
    var messages: [WitlyAskSource] {
        answer.sources.filter { references.shows($0.number) }
    }
    
    var websites: [WitlyAskWebSource] {
        references == .all ? answer.webSources : []
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                if !messages.isEmpty {
                    section(UntranslatedL10n.screenWitlyAskSourcesMessages) {
                        ForEach(messages) { source in
                            WitlyAskSourceRow(source: source, showsNumber: answer.hasSourceNumbers, loader: loader, mediaProvider: mediaProvider) {
                                dismiss()
                                onOpen(source)
                            }
                        }
                    }
                }
                if !websites.isEmpty {
                    section(UntranslatedL10n.screenWitlyAskSourcesWebsites) {
                        WitlyAskWebsiteRows(searches: answer.searches, websites: websites)
                    }
                }
                WitlyTextButton(title: L10n.actionCancel) { dismiss() }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.top, 28)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(WitlyTokens.paper.ignoresSafeArea())
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
    }
    
    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 7) {
            Text(title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.muted)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }
}

/// A message an answer is based on, as it is in the chat.
private struct WitlyAskSourceRow: View {
    private enum Content {
        case loading
        case message(WitlyAskSourcePreview)
        case unavailable
    }
    
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let source: WitlyAskSource
    /// Only when the text has numbers to match it with.
    let showsNumber: Bool
    let loader: WitlyAskSourceLoaderProtocol
    let mediaProvider: MediaProviderProtocol?
    let onOpen: () -> Void
    
    @State private var content = Content.loading
    
    var body: some View {
        WitlySteadyButton(action: onOpen) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    // Large words need the whole width.
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 14) {
                            number
                            picture
                            Spacer(minLength: 0)
                            chevron
                        }
                        words
                    }
                } else {
                    HStack(spacing: 14) {
                        number
                        picture
                        words
                            .frame(maxWidth: .infinity, alignment: .leading)
                        chevron
                    }
                }
            }
            .padding(.vertical, 13)
            .padding(.horizontal, 14)
            .frame(minHeight: 68)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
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
    private var number: some View {
        if showsNumber {
            Text(WitlyAskAnswerView.circled(source.number))
                .font(WitlyTokens.Fonts.body)
                .foregroundStyle(accent.text)
        }
    }
    
    @ViewBuilder
    private var picture: some View {
        if case .message(let preview) = content {
            RoomAvatarImage(avatar: preview.avatar, avatarSize: .custom(42), mediaProvider: mediaProvider)
                .overlay(alignment: .bottomTrailing) {
                    if preview.platform != .unknown {
                        WitlyAppLogo(platform: preview.platform, size: 14)
                            .padding(2)
                            .background(WitlyTokens.soft, in: .circle)
                            .offset(x: 3, y: 2)
                    }
                }
                // The words need the room when they are large, as in the inbox.
                .dynamicTypeSize(.large)
                .accessibilityHidden(true)
        }
    }
    
    private var chevron: some View {
        CompoundIcon(\.chevronRight, size: .xSmall, relativeTo: WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.muted)
    }
    
    @ViewBuilder
    private var words: some View {
        switch content {
        case .loading:
            WitlySkeletonLines()
        case .message(let preview):
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        Text(preview.name)
                            .foregroundStyle(WitlyTokens.ink)
                        Text(WitlyAskDate.day(of: preview.date))
                            .foregroundStyle(WitlyTokens.muted)
                    } else {
                        Text(title(of: preview))
                    }
                }
                .font(WitlyTokens.Fonts.body)
                Text(preview.text)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 4)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        case .unavailable:
            Text(UntranslatedL10n.screenWitlyAskSourceUnavailable)
                .font(WitlyTokens.Fonts.preview)
                .foregroundStyle(WitlyTokens.muted)
                .multilineTextAlignment(.leading)
        }
    }
    
    /// "Priya · 28 Dec", on one line. At the accessibility sizes each has its own, so that none ends in a dot.
    private func title(of preview: WitlyAskSourcePreview) -> AttributedString {
        var name = AttributedString(preview.name)
        name.foregroundColor = WitlyTokens.ink
        var date = AttributedString(" · \(WitlyAskDate.day(of: preview.date))")
        date.foregroundColor = WitlyTokens.muted
        return name + date
    }
    
    private var accessibilityLabel: String {
        let title = UntranslatedL10n.screenWitlyAskSourceA11y(source.number)
        return switch content {
        case .loading:
            title
        case .message(let preview):
            [title, preview.name, preview.platform.displayName, WitlyAskDate.text(for: preview.date), preview.text]
                .compactMap(\.self)
                .joined(separator: ", ")
        case .unavailable:
            "\(title), \(UntranslatedL10n.screenWitlyAskSourceUnavailable)"
        }
    }
}

/// The pages an answer rests on, and what was searched for.
private struct WitlyAskWebsiteRows: View {
    let searches: [String]
    let websites: [WitlyAskWebSource]
    
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            VStack(spacing: 0) {
                ForEach(websites) { website in
                    if website.id != websites.first?.id {
                        WitlyTokens.edge
                            .frame(height: 1)
                            .padding(.leading, 50)
                            .padding(.trailing, WitlyTokens.Space.insideRowHorizontal)
                    }
                    WitlySteadyButton { openURL(website.url) } label: { row(website) }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityRemoveTraits(.isButton)
                        .accessibilityAddTraits(.isLink)
                }
            }
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
            if !searches.isEmpty {
                Text(UntranslatedL10n.screenWitlyAskSearchedFor(searches.joined(separator: ", ")))
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
            }
        }
    }
    
    private func row(_ website: WitlyAskWebSource) -> some View {
        HStack(spacing: 11) {
            CompoundIcon(\.arrowUpRight)
                .foregroundStyle(WitlyTokens.muted)
            VStack(alignment: .leading, spacing: 1) {
                // A past conversation has no titles.
                Text(website.title.isEmpty ? website.site : website.title)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                if !website.title.isEmpty {
                    Text(website.site)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                        .lineLimit(1)
                }
            }
            .multilineTextAlignment(.leading)
        }
        .padding(.vertical, WitlyTokens.Space.insideRowVertical)
        .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
        .frame(maxWidth: .infinity, minHeight: WitlyTokens.rowHeight, alignment: .leading)
        .contentShape(Rectangle())
    }
}

enum WitlyAskDate {
    /// "Today", "Yesterday" or "28 Dec", with the year only when it isn't this one.
    static func day(of date: Date) -> String {
        let calendar = Calendar.current
        guard !calendar.isDateInToday(date), !calendar.isDateInYesterday(date) else {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.doesRelativeDateFormatting = true
            return formatter.string(from: date)
        }
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return date.formatted(calendar.isDate(date, equalTo: .now, toGranularity: .year) ? format : format.year())
    }
    
    /// "Yesterday at 18:42", as in today's Ask Witly.
    static func text(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
}

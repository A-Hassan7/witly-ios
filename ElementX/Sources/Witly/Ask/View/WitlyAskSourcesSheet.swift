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
            VStack(alignment: .leading, spacing: 17) {
                header
                if !messages.isEmpty {
                    section(UntranslatedL10n.screenWitlyAskSourcesMessages) {
                        ForEach(messages) { source in
                            WitlyAskSourceRow(source: source, showsNumber: answer.hasSourceNumbers, loader: loader) {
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
            }
            .padding(.horizontal, 17)
            .padding(.top, 14)
            .padding(.bottom, 20)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .background(WitlyTokens.input.ignoresSafeArea())
        .witlySheetHeight(height)
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }
    
    private var header: some View {
        HStack(spacing: 10) {
            Text(UntranslatedL10n.screenWitlyAskSources)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            WitlySteadyButton { dismiss() } label: {
                CompoundIcon(\.close)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(WitlyTokens.ink)
                    .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                    .background(WitlyTokens.soft, in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.actionClose)
        }
    }
    
    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(WitlyTokens.muted)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }
}

private extension View {
    /// A source stands in a box of its own.
    func witlyAskSourceBox() -> some View {
        let shape = RoundedRectangle(cornerRadius: WitlyTokens.Radius.group)
        return padding(.vertical, 10)
            .padding(.horizontal, 13)
            .frame(maxWidth: .infinity, minHeight: WitlyTokens.rowHeight, alignment: .leading)
            .background(WitlyTokens.paper, in: shape)
            .overlay { shape.strokeBorder(WitlyTokens.edge, lineWidth: 1) }
            .contentShape(shape)
    }
}

private struct WitlyAskSourceChevron: View {
    var body: some View {
        CompoundIcon(\.chevronRight, size: .xSmall, relativeTo: WitlyTokens.Fonts.body)
            .foregroundStyle(WitlyTokens.muted)
            .accessibilityHidden(true)
    }
}

/// Where the parts of a message's row stand. At the accessibility text sizes the number and the arrow are on a line of their own, so
/// that the words have the whole width.
struct WitlyAskSourceLayout<Number: View, Words: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    @ViewBuilder let number: Number
    @ViewBuilder let words: Words
    
    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    number
                    Spacer(minLength: 0)
                    WitlyAskSourceChevron()
                }
                words
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            HStack(spacing: 10) {
                number
                words
                    .frame(maxWidth: .infinity, alignment: .leading)
                WitlyAskSourceChevron()
            }
        }
    }
}

/// Where the parts of a website's row stand: the arrow beside the words. At the accessibility text sizes it goes above them, as in a message's
/// row, but only where a word wouldn't fit beside it.
struct WitlyAskWebsiteLayout<Words: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    @ViewBuilder let words: Words
    
    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                beside
                WitlyAskSourceLayout { } words: { words }
            }
        } else {
            beside
        }
    }
    
    private var beside: some View {
        HStack(spacing: 10) {
            words
                .frame(maxWidth: .infinity, alignment: .leading)
            WitlyAskSourceChevron()
        }
    }
}

/// A website an answer is based on: its title, and its address below.
struct WitlyAskWebsiteRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let website: WitlyAskWebSource
    
    var body: some View {
        WitlyAskWebsiteLayout {
            VStack(alignment: .leading, spacing: 3) {
                // A past conversation has no titles.
                title(website.title.isEmpty ? website.site : website.title)
                    .font(WitlyTokens.Fonts.body.weight(.medium))
                    .foregroundStyle(WitlyTokens.ink)
                if !website.title.isEmpty {
                    Text(website.site)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                        .lineLimit(1)
                        // Only the words of the title move the arrow.
                        .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
            }
            .multilineTextAlignment(.leading)
        }
    }
    
    @ViewBuilder
    private func title(_ text: String) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            WitlyWidestWord(text: text)
        } else {
            Text(text)
                .lineLimit(2)
        }
    }
}

/// A message an answer is based on: what it says, and who said it when. At the accessibility text sizes who and when come first.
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
    let onOpen: () -> Void
    
    @State private var content = Content.loading
    
    var body: some View {
        WitlySteadyButton(action: onOpen) {
            WitlyAskSourceLayout {
                if showsNumber {
                    Text(WitlyAskAnswerView.circled(source.number))
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(accent.text)
                }
            } words: {
                words
            }
            .witlyAskSourceBox()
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
    private var words: some View {
        switch content {
        case .loading:
            WitlySkeletonLines()
        case .message(let preview):
            VStack(alignment: .leading, spacing: 3) {
                if dynamicTypeSize.isAccessibilitySize {
                    Group {
                        // Each has its own line, so that none ends in a dot.
                        Text(preview.name)
                        Text(WitlyAskDate.day(of: preview.date))
                    }
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    said(preview.text)
                } else {
                    said(preview.text)
                        .lineLimit(4)
                    Text(verbatim: "\(preview.name) · \(WitlyAskDate.day(of: preview.date))")
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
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
    
    private func said(_ text: String) -> some View {
        Text(verbatim: "“\(text)”")
            .font(WitlyTokens.Fonts.body.weight(.medium))
            .foregroundStyle(WitlyTokens.ink)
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
    
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(websites) { website in
                WitlySteadyButton { openURL(website.url) } label: { WitlyAskWebsiteRow(website: website).witlyAskSourceBox() }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityRemoveTraits(.isButton)
                    .accessibilityAddTraits(.isLink)
            }
            if !searches.isEmpty {
                Text(UntranslatedL10n.screenWitlyAskSearchedFor(searches.joined(separator: ", ")))
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.horizontal, 13)
            }
        }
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

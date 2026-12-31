//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// "Why these replies?" in the new look: each thing that shaped them, with its own source. `WitlyKnowsTraceScreen` shows it behind the
/// lock. The same page for an answer of Ask Witly still looks like today's.
struct WitlyKnowsWhyPage: View {
    let model: WitlyKnowsTraceModel
    let lock: WitlyKnowsLock
    let mediaProvider: MediaProviderProtocol?
    let sources: WitlyAskSourceLoaderProtocol?
    /// What Witly knows about the chat.
    let onOpenKnows: () -> Void
    let onOpenRules: () -> Void
    let onOpenMessage: (WitlyContextSource) -> Void
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric private var arrowSize = 16.0
    /// The first of the older messages, once they show.
    @AccessibilityFocusState private var focusedMessage: WitlyContextSource?
    
    var body: some View {
        Group {
            if let trace = model.shownTrace {
                scroll { content(trace) }
            } else if case .loading = model.state {
                loading
            } else {
                scroll {
                    WitlyKnowsPageStatus(state: model.state) { Task { await model.retry() } }
                }
            }
        }
        .overlay(alignment: .top) {
            WitlyTokens.edge
                .frame(height: 1)
        }
        .witlyKnowsSurface(.paper)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(UntranslatedL10n.screenWitlyKnowsWhyTheseReplies)
                    .font(WitlyTokens.Fonts.barTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    // The bar doesn't grow with the text.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .tint(accent.text)
    }
    
    private func scroll(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, WitlyTokens.Space.screenEdge)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The page can be in a sheet.
                .witlySteadyButtons()
        }
    }
    
    private var loading: some View {
        VStack(spacing: 11) {
            WitlyMascotView(.think, size: 58, isAnimated: lock.isOpen)
            Text(L10n.commonLoading)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(WitlyTokens.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        // Once, and not while the lock's cover is in front.
        .task(id: lock.isOpen) {
            guard lock.isOpen else { return }
            AccessibilityNotification.Announcement(L10n.commonLoading).post()
        }
    }
    
    @ViewBuilder
    private func content(_ trace: WitlyKnowsTrace) -> some View {
        Text(UntranslatedL10n.screenWitlyKnowsWhyHeading)
            .font(WitlyTokens.Fonts.message)
            .foregroundStyle(WitlyTokens.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 23)
        Text(trace.usesInstructions ? UntranslatedL10n.screenWitlyKnowsWhyUsed : UntranslatedL10n.screenWitlyKnowsWhyUsedMessages)
            .font(WitlyTokens.Fonts.note)
            .foregroundStyle(WitlyTokens.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
            .padding(.bottom, 4)
        ForEach(trace.whyGroups) { group in
            WitlyKnowsGroupHeading(text: heading(of: group.kind, for: trace.chat))
                .padding(.top, 8)
            VStack(spacing: 0) {
                ForEach(group.notes) { note in
                    row(note)
                        .overlay(alignment: .top) {
                            if note.id != group.notes.first?.id {
                                WitlyTokens.edge
                                    .frame(height: 1)
                            }
                        }
                }
            }
            .background(WitlyTokens.soft, in: .rect(cornerRadius: 16))
        }
        person(trace.chat)
        WitlyBoardFoot(text: UntranslatedL10n.screenWitlyKnowsWhyFoot)
            .padding(.top, 12)
    }
    
    private func heading(of kind: WitlyKnowsWhyGroup.Kind, for chat: WitlyKnowsChat) -> String {
        switch kind {
        case .chat: UntranslatedL10n.screenWitlyKnowsWhyFromChat
        case .rules: UntranslatedL10n.screenWitlyKnowsPageRules
        case .about: UntranslatedL10n.screenWitlyKnowsWhyAbout(chat.nameInSentence)
        case .you: UntranslatedL10n.screenWitlyKnowsTopicAboutYou
        }
    }
    
    // MARK: - A note
    
    private func row(_ note: WitlyKnowsWhyNote) -> some View {
        let isOpen = model.openNoteID == note.id
        return VStack(spacing: 0) {
            WitlySteadyButton {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { model.toggleNote(note.id) }
            } label: {
                HStack(spacing: 10) {
                    WitlyKnowsWhyWords(note: note, isOpen: isOpen)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: arrowSize, weight: .medium))
                        .foregroundStyle(accent.text)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 13)
                .frame(minHeight: 54)
                .contentShape(.rect)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? L10n.a11yStateExpanded : L10n.a11yStateCollapsed)
            .accessibilityIdentifier("witly-why-note")
            if isOpen {
                source(of: note)
                    .padding(.horizontal, 11)
                    .padding(.bottom, 12)
                    .transition(.opacity)
            }
        }
    }
    
    @ViewBuilder
    private func source(of note: WitlyKnowsWhyNote) -> some View {
        switch note.source {
        case .messages(let messages):
            VStack(spacing: 8) {
                ForEach(model.showsAllMessages ? messages : Array(messages.prefix(1)), id: \.self) { source in
                    WitlyKnowsWhyMessage(source: source, loader: sources, isUnlocked: lock.isOpen) { onOpenMessage(source) }
                        .accessibilityFocused($focusedMessage, equals: source)
                }
                if messages.count > 1, !model.showsAllMessages {
                    showMore(messages)
                }
            }
        case .rules:
            WitlyKnowsWhyButton(title: UntranslatedL10n.screenWitlyKnowsWhyWrote, note: UntranslatedL10n.screenWitlyKnowsPageRules, action: onOpenRules)
        case .words:
            WitlyKnowsWhyButton(title: UntranslatedL10n.screenWitlyKnowsWhyWrote, note: UntranslatedL10n.screenWitlyKnowsYourWords, action: onOpenKnows)
        case .unknown:
            WitlyKnowsWhyText(text: UntranslatedL10n.screenWitlyKnowsWhyNoSource)
        }
    }
    
    /// Opens the older messages in its place.
    private func showMore(_ messages: [WitlyContextSource]) -> some View {
        WitlySteadyButton {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { model.showAllMessages() }
            // The button is gone, so VoiceOver goes on with what came in its place.
            focusedMessage = messages[1]
        } label: {
            Text(UntranslatedL10n.screenWitlyKnowsWhyMore(messages.count - 1))
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(accent.text)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, alignment: .leading)
                .padding(.horizontal, 13)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("witly-why-show_more")
    }
    
    // MARK: - The person
    
    private func person(_ chat: WitlyKnowsChat) -> some View {
        WitlySteadyButton(action: onOpenKnows) {
            HStack(spacing: 11) {
                RoomAvatarImage(avatar: chat.avatar, avatarSize: .custom(43), mediaProvider: mediaProvider)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(chat.name.isEmpty ? L10n.commonNoRoomName : chat.name)
                        .font(WitlyTokens.Fonts.bodyStrong)
                        .foregroundStyle(WitlyTokens.ink)
                    Text(UntranslatedL10n.screenWitlyKnowsTitle)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                WitlyKnowsChevron()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 68)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.tile))
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("witly-why-person")
        .padding(.top, 20)
    }
}

/// What a note says. What there is more to it shows once it is open.
private struct WitlyKnowsWhyWords: View {
    let note: WitlyKnowsWhyNote
    let isOpen: Bool
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            layout {
                Text(note.title)
                    .font(isOpen ? WitlyTokens.Fonts.bodyStrong : WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if note.isGuess {
                    WitlyKnowsGuessMark()
                }
            }
            if isOpen, let text = note.text {
                Text(text)
                    .font(WitlyTokens.Fonts.preview)
                    .foregroundStyle(WitlyTokens.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    /// With large text the mark goes under the title.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
    }
}

// MARK: - Sources

/// The message behind a note. It is read from the chat on this device and not kept.
private struct WitlyKnowsWhyMessage: View {
    private enum Content {
        case loading
        case message(WitlyAskSourcePreview)
        case gone
    }
    
    let source: WitlyContextSource
    let loader: WitlyAskSourceLoaderProtocol?
    let isUnlocked: Bool
    let onOpen: () -> Void
    
    @State private var content = Content.loading
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Group {
            switch content {
            case .loading:
                WitlySkeletonLines()
                    .witlyKnowsWhyBox()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L10n.commonLoading)
            case .message(let preview):
                WitlyKnowsWhyButton(title: "“\(preview.text)”", note: "\(preview.sender ?? preview.name) · \(Self.day(preview.date))",
                                    lineLimit: dynamicTypeSize.isAccessibilitySize ? nil : 4, action: onOpen)
            case .gone:
                WitlyKnowsWhyText(text: UntranslatedL10n.screenWitlyKnowsWhyMessageGone)
            }
        }
        // Also when coming back from the message, which can be gone by then.
        .task(id: isUnlocked) {
            guard isUnlocked else {
                content = .loading
                return
            }
            let preview = await loader?.preview(for: .init(number: 1, roomID: source.roomID, eventID: source.eventID))
            guard !Task.isCancelled else { return }
            content = preview.map { .message($0) } ?? .gone
        }
    }
    
    private static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }
}

/// A source that opens something.
private struct WitlyKnowsWhyButton: View {
    let title: String
    let note: String
    var lineLimit: Int?
    let action: () -> Void
    
    @Environment(\.witlyAccent) private var accent
    @ScaledMetric private var arrowSize = 14.0
    
    var body: some View {
        WitlySteadyButton(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(WitlyTokens.Fonts.preview)
                        .foregroundStyle(WitlyTokens.ink)
                        .lineLimit(lineLimit)
                    Text(note)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: arrowSize, weight: .medium))
                    .foregroundStyle(accent.text)
                    .accessibilityHidden(true)
            }
            .witlyKnowsWhyBox()
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("witly-why-source")
    }
}

/// Why there is nothing to open.
private struct WitlyKnowsWhyText: View {
    let text: String
    
    var body: some View {
        Text(text)
            .font(WitlyTokens.Fonts.preview)
            .foregroundStyle(WitlyTokens.muted)
            .fixedSize(horizontal: false, vertical: true)
            .witlyKnowsWhyBox()
    }
}

private extension View {
    func witlyKnowsWhyBox() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(minHeight: WitlyTokens.tapSize)
            .background(WitlyTokens.input, in: .rect(cornerRadius: WitlyTokens.Radius.smallPicture))
    }
}

struct WitlyKnowsWhyPage_Previews: PreviewProvider, TestablePreview {
    static let sam = "!sam:example.com"
    static let football = "!football:example.com"
    
    static var previews: some View {
        page().previewDisplayName("Notes")
        page().dynamicTypeSize(.accessibility3).previewDisplayName("Notes, large text")
        page(sam, opens: .chat).previewDisplayName("A message")
        page(sam, severalMessages, opens: .chat).previewDisplayName("Several messages")
        page(sam, severalMessages, opens: .chat, showsAll: true).previewDisplayName("Several messages, all")
        page(sam, opens: .rules).previewDisplayName("A rule")
        page(football, opens: .about).previewDisplayName("A group, own words")
        page("!new:example.com", .init()).previewDisplayName("Only the messages")
        page(sam, .init(isStuck: true)).previewDisplayName("Loading")
        page(sam, .init(error: URLError(.notConnectedToInternet))).previewDisplayName("Offline")
    }
    
    static let severalMessages = WitlyPreviewContextService(briefs: [
        sam: .init(sections: ["history": [.init(title: "Sam borrowed your drill", text: "For the shelf in the hall",
                                                sources: (1...4).map { .init(roomID: sam, eventID: "$\($0)") })]])
    ])
    
    /// - Parameter opens: the group of which the last note is open.
    static func page(_ roomID: String = sam, _ service: WitlyPreviewContextService = .samples, opens kind: WitlyKnowsWhyGroup.Kind? = nil,
                     showsAll: Bool = false) -> some View {
        let knows = WitlyKnows.preview(service: service)
        let model = WitlyKnowsTraceModel(subject: .replies(roomID: roomID), loader: knows.loader)
        return ElementNavigationStack {
            WitlyKnowsTraceScreen(model: model, lock: knows.lock, mediaProvider: nil, sources: knows.sources) { _ in }
        }
        .environment(\.witlyShowsNewKnows, true)
        .task {
            await model.load()
            if let kind, let note = model.shownTrace?.whyGroups.first(where: { $0.kind == kind })?.notes.last {
                model.toggleNote(note.id)
                if showsAll {
                    model.showAllMessages()
                }
            }
        }
    }
}

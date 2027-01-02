//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Everything Witly knows on a page, one row for each topic.
struct WitlyKnowsTopicsScreen: View {
    let model: WitlyKnowsCardModel
    let lock: WitlyKnowsLock
    let onOpen: (WitlyKnowsTopic.Kind) -> Void
    
    @Environment(\.witlyShowsNewKnows) private var isNewLook
    
    var body: some View {
        Group {
            if isNewLook {
                WitlyKnowsTopicsPage(model: model, onOpen: onOpen)
            } else {
                form
            }
        }
        .witlyKnowsPrivacy(lock, title: UntranslatedL10n.screenWitlyKnowsEverything)
        .witlyMakesRoomForConnectionNotice(on: isNewLook ? WitlyKnowsSurface.soft.page : .compound.bgSubtleSecondaryLevel0,
                                           space: isNewLook ? 12 : 0, isPaused: lock.isCovered)
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private var form: some View {
        Form {
            Section {
                ForEach(model.card.topics) { topic in
                    WitlyKnowsTopicRow(style: topic.kind.style, title: topic.kind.title(for: model.chat), preview: topic.preview,
                                       count: topic.lines.count, isNew: topic.lines.contains(where: model.isNew),
                                       accessory: .navigationLink) { onOpen(topic.kind) }
                }
            }
        }
        .compoundList()
    }
}

/// The lines of one topic. That of the people in a group also lists them.
struct WitlyKnowsTopicScreen: View {
    let model: WitlyKnowsCardModel
    let kind: WitlyKnowsTopic.Kind
    let lock: WitlyKnowsLock
    let mediaProvider: MediaProviderProtocol?
    /// Reads the messages behind a line. Without it the lines don't say where they come from.
    let sources: WitlyAskSourceLoaderProtocol?
    let onOpen: (WitlyKnowsSubject) -> Void
    let onOpenMessage: (WitlyContextSource) -> Void
    
    /// The line that was tapped.
    @State private var openLineID: WitlyKnowsLine.ID?
    /// The check before a line is forgotten.
    @State private var forgetting: WitlyKnowsForgetModel?
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    private var lines: [WitlyKnowsLine] {
        model.card.topic(kind)?.lines ?? []
    }
    
    private var canAskWhy: Bool {
        sources != nil && lines.contains { !$0.sources.isEmpty }
    }
    
    var body: some View {
        Group {
            if look.isNew {
                WitlyKnowsTopicPage(lines: lines, canAskWhy: canAskWhy,
                                    people: kind == .people ? model.peopleBesideLines : nil, mediaProvider: mediaProvider, onOpen: onOpen, row: row)
            } else {
                form
            }
        }
        .witlyKnowsMessages(of: model)
        // The private one can have the person's name in it.
        .witlyKnowsPrivacy(lock, title: UntranslatedL10n.screenWitlyKnowsTitle, privateTitle: look.title(of: kind, for: model.chat))
        .witlyMakesRoomForConnectionNotice(on: look.isNew ? WitlyKnowsSurface.soft.page : .compound.bgSubtleSecondaryLevel0,
                                           space: look.isNew ? 12 : 0, isPaused: lock.isCovered)
        .navigationBarTitleDisplayMode(.inline)
        .witlyKnowsForget($forgetting, lock: lock)
        .task(id: lock.isOpen) {
            guard lock.isOpen, kind == .people else { return }
            await model.loadPeople()
        }
    }
    
    private func row(_ line: WitlyKnowsLine) -> WitlyKnowsFoundLineRow {
        WitlyKnowsFoundLineRow(line: line, isOpen: openLineID == line.id, isNew: model.isNew(line), loader: sources,
                               onTap: {
                                   withAnimation(look.isNew && reduceMotion ? nil : .default) { openLineID = openLineID == line.id ? nil : line.id }
                               },
                               onOpenMessage: onOpenMessage,
                               onForget: line.memoryID == nil ? nil : { forgetting = model.forgetModel(for: line) })
    }
    
    private var form: some View {
        Form {
            if !lines.isEmpty {
                Section {
                    ForEach(lines) { row($0) }
                } footer: {
                    if canAskWhy {
                        WitlyKnowsFooter(text: UntranslatedL10n.screenWitlyKnowsLinesFooter)
                    }
                }
            }
            if kind == .people, let people = model.people {
                peopleSections(people)
            }
        }
        .compoundList()
    }
    
    @ViewBuilder
    private func peopleSections(_ people: WitlyKnowsPeople) -> some View {
        if !people.talkMost.isEmpty {
            Section {
                entryRows(people.talkMost)
            } header: {
                Text(UntranslatedL10n.screenWitlyKnowsTalkMost)
                    .compoundListSectionHeader()
            }
        }
        if !people.alsoHere.isEmpty || !people.others.isEmpty {
            Section {
                entryRows(people.alsoHere)
                if !people.others.isEmpty {
                    ListRow(kind: .custom {
                        Text(people.others.formatted(.list(type: .and, width: .narrow)))
                            .font(.compound.bodyLG)
                            .foregroundStyle(.compound.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(ListRowPadding.insets)
                    })
                }
            } header: {
                Text(UntranslatedL10n.screenWitlyKnowsAlsoHere)
                    .compoundListSectionHeader()
            }
        }
    }
    
    private func entryRows(_ entries: [WitlyKnowsEntry]) -> some View {
        ForEach(entries) { entry in
            WitlyKnowsEntryRow(entry: entry, mediaProvider: mediaProvider) {
                onOpen(.chat(roomID: entry.id))
            }
        }
    }
}

// MARK: - Rows

extension WitlyKnowsTopic {
    /// The first line in a few words, with its day: "Borrowed your drill, 20 Dec".
    var preview: String {
        guard let line = kind == .happened ? latest.first : best else { return "" }
        // Titles such as "quick, warm" come without a capital.
        let headline = line.headline.prefix(1).localizedUppercase + line.headline.dropFirst()
        return [headline, line.date?.witlyKnowsDay].compactMap(\.self).joined(separator: ", ")
    }
}

/// A topic, or something else that was used, in a list.
struct WitlyKnowsTopicRow: View {
    enum Accessory {
        case navigationLink
        /// The row opens in place.
        case disclosure(isOpen: Bool)
    }
    
    let style: WitlyKnowsTopicStyle
    let title: String
    let preview: String
    var count: Int?
    var isNew = false
    var accessory: Accessory?
    /// Nil when there is nothing to open.
    var action: (() -> Void)?
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        ListRow(kind: .custom { row })
    }
    
    @ViewBuilder
    private var row: some View {
        if let action {
            Button(action: action) { content }
        } else {
            content
        }
    }
    
    private var content: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Beside the icon there is no room for the words.
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        WitlyKnowsTopicIcon(style: style)
                        Spacer()
                        details
                    }
                    words
                }
            } else {
                HStack(spacing: 12) {
                    WitlyKnowsTopicIcon(style: style)
                    words
                    details
                }
            }
        }
        .padding(.horizontal, ListRowPadding.horizontal)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
    
    private var words: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.compound.bodyLGSemibold)
                .foregroundStyle(.compound.textPrimary)
            if !preview.isEmpty {
                Text(preview)
                    .font(.compound.bodyMD)
                    .foregroundStyle(.compound.textSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    @ViewBuilder
    private var details: some View {
        if isNew {
            WitlyKnowsNewDot()
        }
        if let count {
            WitlyKnowsCount(count: count)
        }
        switch accessory {
        case .none:
            EmptyView()
        case .navigationLink:
            ListRowAccessory.navigationLink
        case .disclosure(let isOpen):
            CompoundIcon(\.chevronDown, size: .small, relativeTo: .compound.bodyLG)
                .foregroundStyle(.compound.iconTertiary)
                .rotationEffect(.degrees(isOpen ? 180 : 0))
                .accessibilityHidden(true)
        }
    }
}

/// How many things there are.
struct WitlyKnowsCount: View {
    let count: Int
    
    @Environment(\.witlyKnowsLook) private var look
    
    var body: some View {
        Text(count.formatted())
            .font(.compound.bodyMDSemibold)
            .foregroundStyle(look.muted)
            .fixedSize()
            .accessibilityLabel(WitlyKnowsTrace.things(count))
    }
}

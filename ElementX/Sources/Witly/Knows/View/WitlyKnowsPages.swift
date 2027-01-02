//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

// How the screens of What Witly knows look in the redesign. What they do, the lock over them and the check before a
// Forget stay in the screens themselves, which show one of these pages or today's form.

/// Everyone Witly knows something about.
struct WitlyKnowsListPage: View {
    @Bindable var model: WitlyKnowsListModel
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (WitlyKnowsSubject) -> Void
    let onDescribe: () -> Void
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    var body: some View {
        WitlyKnowsPage(surface: .paper) {
            if let overview = model.state.value {
                if overview.isEmpty, model.offChats.isEmpty, !model.isSearching {
                    WitlyKnowsHero(mascot: .rest, title: UntranslatedL10n.screenWitlyKnowsPageEmptyTitle,
                                   message: UntranslatedL10n.screenWitlyKnowsPageEmptyMessage) {
                        WitlyMainButton(title: UntranslatedL10n.screenWitlyKnowsDescribeYourself, action: onDescribe)
                    }
                } else {
                    WitlyKnowsSearchField(text: $model.query)
                    chats
                }
            } else {
                WitlyKnowsPageStatus(state: model.state) {
                    model.retry()
                }
            }
        }
    }
    
    @ViewBuilder
    private var chats: some View {
        let entries = model.entries
        let offChats = model.offChats
        if !model.isSearching {
            WitlyKnowsGroup(hasPictures: true) {
                WitlyKnowsPageRow(title: L10n.commonYou, subtitle: UntranslatedL10n.screenWitlyKnowsYourOwnPage, isPicture: true, action: { onOpen(.you) },
                                  icon: { WitlyKnowsYouPicture(size: WitlyKnowsChatRow.avatarSize) }, details: { })
            }
        }
        if !entries.isEmpty {
            WitlyKnowsGroup(heading: UntranslatedL10n.screenWitlyKnowsPeopleAndGroups, hasPictures: true) {
                ForEach(entries) { WitlyKnowsChatRow(entry: $0, mediaProvider: mediaProvider, onOpen: onOpen) }
            }
        } else if model.saysNobody {
            if model.isSearching {
                WitlyKnowsHero(mascot: .none, size: 68, title: UntranslatedL10n.screenWitlyKnowsPageNobodyFound)
            } else {
                WitlyKnowsGroupFooter(text: UntranslatedL10n.screenWitlyKnowsEmptyPeople)
            }
        }
        if model.seeAllCount != nil {
            WitlyTextButton(title: UntranslatedL10n.screenWitlyKnowsPageSeeAll) {
                withAnimation(reduceMotion ? nil : .default) { model.showsAll = true }
            }
            .padding(.top, 4)
        }
        remainder
        if !offChats.isEmpty {
            WitlyKnowsGroup(heading: UntranslatedL10n.screenWitlyOffListHeading, hasPictures: true) {
                ForEach(offChats) { chat in
                    WitlyKnowsChatRow(chat: chat, subtitle: UntranslatedL10n.screenWitlyOffPageListRow, mediaProvider: mediaProvider, onOpen: onOpen)
                        .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.offListRow)
                }
            }
        }
    }
    
    @ViewBuilder
    private var remainder: some View {
        switch model.remainder {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize)
                .accessibilityLabel(L10n.commonLoading)
        case .tryAgain(let isMissingChats):
            VStack(alignment: .leading, spacing: 0) {
                if isMissingChats {
                    WitlyKnowsGroupFooter(text: UntranslatedL10n.screenRoomlistPlatformsPartial)
                }
                WitlyTextButton(title: L10n.actionTryAgain, isSmall: true) {
                    model.checkAgain()
                }
                .disabled(model.isCheckingAgain)
                .padding(.horizontal, 12)
                .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.listTryAgain)
            }
        case nil:
            EmptyView()
        }
    }
}

private struct WitlyKnowsSearchField: View {
    @Binding var text: String
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(WitlyTokens.muted)
                .accessibilityHidden(true)
            TextField(text: $text) {
                Text(UntranslatedL10n.screenWitlyKnowsPageSearch)
                    .foregroundStyle(WitlyTokens.muted)
            }
            .foregroundStyle(WitlyTokens.ink)
            .autocorrectionDisabled()
        }
        .font(WitlyTokens.Fonts.body)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: WitlyTokens.tapSize)
        .background(WitlyTokens.field, in: .rect(cornerRadius: 22))
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}

/// A person or a group in a list.
private struct WitlyKnowsChatRow: View {
    static let avatarSize: CGFloat = 34
    
    let chat: WitlyKnowsChat
    let subtitle: String
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (WitlyKnowsSubject) -> Void
    
    var body: some View {
        WitlyKnowsPageRow(title: chat.name, subtitle: subtitle, isPicture: true, action: { onOpen(.chat(roomID: chat.id)) }, icon: {
            WitlyRowPicture(avatar: chat.avatar, size: Self.avatarSize, grows: true, mediaProvider: mediaProvider)
        }, details: { })
    }
}

/// The user's own, as large as `WitlyRowPicture`.
private struct WitlyKnowsYouPicture: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let size: CGFloat
    
    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        WitlyKnowsYouAvatar(size: isLarge ? WitlyRowPicture.largeSize : size)
            .dynamicTypeSize(isLarge ? .large : dynamicTypeSize)
    }
}

private extension WitlyKnowsChatRow {
    init(entry: WitlyKnowsEntry, mediaProvider: MediaProviderProtocol?, onOpen: @escaping (WitlyKnowsSubject) -> Void) {
        self.init(chat: entry.chat, subtitle: entry.chat.isGroup && !entry.isFailed ? UntranslatedL10n.screenWitlyKnowsGroupOf(entry.chat.peopleCount) : entry.firstLine,
                  mediaProvider: mediaProvider, onOpen: onOpen)
    }
}

// MARK: - A page

/// The user, a person or a group.
struct WitlyKnowsCardPage: View {
    private static let topSpace: CGFloat = 14
    
    let model: WitlyKnowsCardModel
    let mediaProvider: MediaProviderProtocol?
    let onOpenEverything: () -> Void
    let onOpenTopic: (WitlyKnowsTopic.Kind) -> Void
    /// "Your rules", from the user's own page.
    let onOpenRules: () -> Void
    /// Asks before the whole chat is forgotten.
    let onForget: () -> Void
    
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    /// The user made Witly forget the chat, and nothing new has come since.
    private var isForgotten: Bool {
        model.hasForgottenAll && model.card.lines.isEmpty
    }
    
    var body: some View {
        WitlyKnowsPage(surface: .soft) {
            header
                .padding(.top, Self.topSpace)
                .padding(.bottom, 14)
            if model.state.value != nil {
                if model.isOff {
                    // First, so that long words don't push "Turn on" down.
                    offNotice
                }
                VStack(spacing: WitlyTokens.Space.betweenTiles) {
                    words
                    if !model.isOff, !isForgotten {
                        known
                    }
                }
                if !model.isOff, isForgotten {
                    nothingElse
                }
                actions
                    .padding(.top, 32 - WitlyTokens.Space.betweenGroups)
            } else {
                WitlyKnowsPageStatus(state: model.state) {
                    Task { await model.retry() }
                }
            }
        }
        .witlyKnowsBlursUnderBar(topSpace: Self.topSpace)
    }
    
    /// Grows with the text only up to the accessibility sizes, where it stands above the name and would push everything down.
    private var picture: some View {
        let isAboveName = dynamicTypeSize.isAccessibilitySize
        let size: CGFloat = isAboveName ? 72 : 56
        return Group {
            if let chat = model.chat {
                RoomAvatarImage(avatar: chat.avatar, avatarSize: .custom(size), mediaProvider: mediaProvider)
                    .accessibilityHidden(true)
            } else {
                WitlyKnowsYouAvatar(size: size)
            }
        }
        .dynamicTypeSize(isAboveName ? .large : dynamicTypeSize)
    }
    
    private var header: some View {
        // Beside the picture there is no room for a large name.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            picture
            VStack(alignment: .leading, spacing: 2) {
                Text(model.name)
                    .font(WitlyTokens.Fonts.dialogTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                if !model.subtitle.isEmpty {
                    Text(look.subtitle(model.subtitle, at: dynamicTypeSize))
                        .font(WitlyTokens.Fonts.preview)
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    @ViewBuilder
    private var words: some View {
        let note = WitlyKnowsNote.words(about: model.subject)
        if model.card.words.isEmpty {
            WitlyKnowsDescribeButton(title: look.describeTitle(for: model.chat)) { model.edit(note) }
        } else {
            VStack(spacing: 0) {
                WitlyKnowsWordsBox(text: model.card.words) { model.edit(note) }
                if model.hasUnusedWords {
                    WitlyKnowsGroupFooter(text: UntranslatedL10n.screenWitlyOffWordsStay, inset: WitlyKnowsWordsBox.padding)
                }
            }
        }
    }
    
    @ViewBuilder
    private var known: some View {
        WitlyKnowsWidgetsView(model: model, mediaProvider: mediaProvider, onOpen: onOpenTopic)
        if let count = model.everythingCount {
            WitlyKnowsEverythingButton(count: count, isNew: false, action: onOpenEverything)
        } else {
            WitlyKnowsGroupFooter(text: UntranslatedL10n.screenWitlyKnowsMoreToCome)
        }
    }
    
    private var offNotice: some View {
        WitlyKnowsHero(mascot: .doze, size: 90, title: UntranslatedL10n.screenWitlyOffPageTitle,
                       message: UntranslatedL10n.screenWitlyOffPageForgets, spaceBelow: 20) {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyOffTurnOn) {
                Task { await model.chatSwitch?.turnOn() }
            }
            .disabled(model.chatSwitch?.isTurningOn == true)
            .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.turnOn)
        }
    }
    
    private var nothingElse: some View {
        WitlyKnowsHero(mascot: .rest, title: UntranslatedL10n.screenWitlyKnowsForgetNothingElse,
                       message: UntranslatedL10n.screenWitlyKnowsForgetStillLearns)
    }
    
    @ViewBuilder
    private var actions: some View {
        if model.subject == .you {
            WitlyKnowsGroup(footer: UntranslatedL10n.screenWitlyKnowsRulesYouFooter) {
                WitlyKnowsPageRow(title: UntranslatedL10n.screenWitlyKnowsPageRules,
                                  subtitle: model.card.rules.isEmpty ? UntranslatedL10n.screenWitlyKnowsPagePlaceholderRules : model.card.rules,
                                  systemImage: "ellipsis.bubble", iconColor: look.accentText,
                                  action: onOpenRules, details: { WitlyKnowsChevron() })
            }
        } else if model.isOff {
            // Nothing to forget: it knows nothing from this chat.
        } else if isForgotten {
            WitlyKnowsGroup {
                WitlyKnowsPageRow(title: UntranslatedL10n.screenWitlyOffRow, systemImage: "nosign", iconColor: look.accentText,
                                  action: { model.chatSwitch?.set(false) }, details: { })
                    .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.turnOff)
            }
        } else {
            WitlyKnowsGroup {
                WitlyKnowsPageRow(title: UntranslatedL10n.screenWitlyKnowsForgetChat, systemImage: "trash", color: WitlyTokens.danger,
                                  iconColor: WitlyTokens.danger, action: onForget, details: { })
                    .accessibilityIdentifier(WitlyKnowsA11yIdentifiers.forgetChat)
            }
        }
    }
}

// MARK: - Topics

/// Everything Witly knows on a page, one row for each topic.
struct WitlyKnowsTopicsPage: View {
    let model: WitlyKnowsCardModel
    let onOpen: (WitlyKnowsTopic.Kind) -> Void
    
    var body: some View {
        WitlyKnowsPage(surface: .soft) {
            WitlyKnowsGroup(lineInset: 62) {
                ForEach(model.card.topics) { topic in
                    WitlyKnowsPageTopicRow(topic: topic, chat: model.chat) { onOpen(topic.kind) }
                }
            }
        }
    }
}

private struct WitlyKnowsPageTopicRow: View {
    let topic: WitlyKnowsTopic
    let chat: WitlyKnowsChat?
    let action: () -> Void
    
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        WitlySteadyButton(action: action) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    WitlyKnowsLargeCountRow(count: topic.lines.count, label: [title, topic.preview].filter { !$0.isEmpty }.joined(separator: ", ")) {
                        words
                    } icon: {
                        icon
                    }
                } else {
                    HStack(spacing: 12) {
                        icon
                        words
                        WitlyKnowsCount(count: topic.lines.count)
                        WitlyKnowsChevron()
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
    
    private var icon: some View {
        WitlyKnowsTopicIcon(style: look.style(of: topic.kind))
    }
    
    private var title: String {
        look.title(of: topic.kind, for: chat)
    }
    
    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
                .foregroundStyle(WitlyTokens.ink)
            if !topic.preview.isEmpty {
                Text(topic.preview)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The lines of one topic. That of the people in a group also lists them.
///
/// A list, and not a `WitlyKnowsPage`, for the swipe on a line.
struct WitlyKnowsTopicPage: View {
    let lines: [WitlyKnowsLine]
    /// Whether a line can say where it comes from.
    let canAskWhy: Bool
    let people: WitlyKnowsPeople?
    let mediaProvider: MediaProviderProtocol?
    let onOpen: (WitlyKnowsSubject) -> Void
    let row: (WitlyKnowsLine) -> WitlyKnowsFoundLineRow
    
    var body: some View {
        List {
            if !lines.isEmpty {
                // No heading: it would only say the title of the page again.
                Color.clear
                    .frame(height: WitlyTokens.Space.betweenGroups)
                    .accessibilityHidden(true)
                    .witlyKnowsPlainRow()
                ForEach(lines) { line in
                    row(line)
                        .clipShape(shape(of: line))
                        .overlay(alignment: .top) {
                            if line.id != lines.first?.id {
                                WitlyKnowsRowLine(inset: 50)
                            }
                        }
                        .listRowInsets(.init(top: 0, leading: WitlyTokens.Space.screenEdge, bottom: 0, trailing: WitlyTokens.Space.screenEdge))
                        .listRowSeparator(.hidden)
                        .listRowBackground(shape(of: line).fill(WitlyKnowsSurface.paper.group).padding(.horizontal, WitlyTokens.Space.screenEdge))
                }
                if canAskWhy {
                    WitlyKnowsGroupFooter(text: UntranslatedL10n.screenWitlyKnowsPageLinesFooter)
                        .witlyKnowsPlainRow()
                }
            }
            if let people {
                self.people(people)
                    .witlyKnowsPlainRow()
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 1)
        .witlyKnowsSurface(.paper)
    }
    
    private func shape(of line: WitlyKnowsLine) -> UnevenRoundedRectangle {
        let top = line.id == lines.first?.id ? WitlyTokens.Radius.group : 0
        let bottom = line.id == lines.last?.id ? WitlyTokens.Radius.group : 0
        return .init(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top)
    }
    
    @ViewBuilder
    private func people(_ people: WitlyKnowsPeople) -> some View {
        if !people.talkMost.isEmpty {
            WitlyKnowsGroup(heading: UntranslatedL10n.screenWitlyKnowsTalkMost, hasPictures: true) {
                ForEach(people.talkMost) { WitlyKnowsChatRow(entry: $0, mediaProvider: mediaProvider, onOpen: onOpen) }
            }
        }
        if !people.alsoHere.isEmpty || !people.others.isEmpty {
            WitlyKnowsGroup(heading: UntranslatedL10n.screenWitlyKnowsAlsoHere, hasPictures: true) {
                ForEach(people.alsoHere) { WitlyKnowsChatRow(entry: $0, mediaProvider: mediaProvider, onOpen: onOpen) }
                if !people.others.isEmpty {
                    Text(people.others.formatted(.list(type: .and, width: .narrow)))
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, WitlyTokens.Space.insideRowHorizontal)
                        .padding(.vertical, ListRowPadding.vertical)
                        .containerValue(\.witlyKnowsHasWordsOnly, true)
                }
            }
        }
    }
}

private extension View {
    /// Something in the list that brings its own background.
    func witlyKnowsPlainRow() -> some View {
        listRowInsets(.init(top: 0, leading: WitlyTokens.Space.screenEdge, bottom: 0, trailing: WitlyTokens.Space.screenEdge))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

// MARK: - Editor

/// The box for the user's own words. Their rules have a page of their own.
struct WitlyKnowsEditorPage: View {
    @Bindable var editor: WitlyKnowsEditor
    let isFocused: FocusState<Bool>.Binding
    let onCancel: () -> Void
    let onSave: () -> Void
    let onGenerate: () -> Void
    /// What a first draft is made from.
    let draftNote: String
    let problemText: (WitlyKnowsEditor.DraftProblem) -> String
    
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.witlyNoticeRoomHeight) private var noticeRoom
    /// As wide as the icons of the other rows.
    @ScaledMetric private var iconWidth = 24.0
    
    var body: some View {
        WitlyKnowsPage(surface: .paper) {
            box
            WitlyKnowsGroupFooter(text: look.footer(for: editor))
            WitlyKnowsLengthLabel(length: editor.length)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 12)
            notices
            if editor.offersDraft || editor.offersStartBlank {
                draftRows
            }
            WitlyMainButton(title: L10n.actionSave, action: onSave)
                .disabled(!editor.canSave)
                .padding(.top, 12)
            WitlyTextButton(title: L10n.actionCancel, action: onCancel)
                .disabled(editor.isSaving)
                .padding(.top, 4)
        }
        .scrollDismissesKeyboard(.interactively)
    }
    
    private var box: some View {
        ZStack(alignment: .topLeading) {
            if editor.text.isEmpty {
                // The placeholder of a text field has one line only, too little when the text is large.
                Text(UntranslatedL10n.screenWitlyKnowsPagePlaceholder)
                    .foregroundStyle(WitlyTokens.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            TextField(text: $editor.text, prompt: Text(verbatim: ""), axis: .vertical) {
                Text(UntranslatedL10n.screenWitlyKnowsPagePlaceholder)
            }
            .accessibilityLabel(UntranslatedL10n.screenWitlyKnowsPagePlaceholder)
        }
        .font(WitlyTokens.Fonts.body)
        .foregroundStyle(WitlyTokens.ink)
        .focused(isFocused)
        .disabled(editor.isSaving)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        // Lower by what "Offline" takes above it, so that Save and Cancel stay above the keyboard.
        .frame(minHeight: max(156 - noticeRoom, WitlyTokens.tapSize), alignment: .top)
        .background(WitlyTokens.field, in: .rect(cornerRadius: WitlyTokens.Radius.textBox))
        .contentShape(Rectangle())
        .onTapGesture { isFocused.wrappedValue = true }
        .padding(.top, 6)
    }
    
    @ViewBuilder
    private var notices: some View {
        switch editor.saveProblem {
        case .none: EmptyView()
        case .failed: notice(UntranslatedL10n.screenWitlyKnowsSaveFailed, color: WitlyTokens.danger)
        case .addedElsewhere: notice(UntranslatedL10n.screenWitlyKnowsAddedElsewhere)
        }
        if editor.showsDrafts {
            if editor.hasDraft {
                notice(UntranslatedL10n.screenWitlyKnowsDraftNote)
            }
            if let problem = look.problemToShow(in: editor) {
                notice(problemText(problem))
            }
        }
    }
    
    private func notice(_ text: String, color: Color = WitlyTokens.ink) -> some View {
        Text(text)
            .font(WitlyTokens.Fonts.preview)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(look.tint, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
            .padding(.top, 8)
    }
    
    private var draftRows: some View {
        WitlyKnowsGroup(footer: editor.hasDraft || editor.draftProblem != nil ? nil : draftNote) {
            if editor.offersDraft {
                WitlyKnowsPageRow(title: generateTitle, subtitle: UntranslatedL10n.screenWitlyKnowsPageGenerateCredits,
                                  action: onGenerate) {
                    // The pencil of the other places to write something.
                    CompoundIcon(\.edit, size: .small, relativeTo: .compound.bodyLG)
                        .foregroundStyle(look.accentText)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)
                } details: {
                    if editor.isGenerating {
                        ProgressView()
                            .tint(look.accentText)
                    }
                }
            }
            if editor.offersStartBlank {
                WitlyKnowsPageRow(title: UntranslatedL10n.screenWitlyKnowsStartBlank, systemImage: "xmark", iconColor: look.accentText,
                                  action: { editor.startBlank() }, details: { })
            }
        }
        .disabled(editor.isGenerating || editor.isSaving)
    }
    
    private var generateTitle: String {
        if editor.isGenerating {
            UntranslatedL10n.screenWitlyKnowsGenerating
        } else {
            editor.hasDraft || editor.draftProblem != nil ? L10n.actionTryAgain : UntranslatedL10n.screenWitlyKnowsPageGenerate
        }
    }
}

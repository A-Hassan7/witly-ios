//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import NaturalLanguage
import SwiftUI

// Describing in the user's own words. There is no AI in it: each sentence becomes a line of the user's own.

extension WitlyKnowsEditor {
    /// Adds what the user said in their own words, a line for each sentence.
    func describe(_ text: String) async -> Bool {
        let new = Self.lines(from: text)
        return await save(in: .about, message: .saved(count: new.count)) { $0 + new }
    }
    
    /// How long the text on the backend gets with this added.
    func length(adding text: String) -> Int {
        Self.length(ownLines(.about).map(\.text) + Self.lines(from: text))
    }
    
    /// Each sentence without its full stop, as the other lines have none either.
    static func lines(from text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).flatMap { paragraph in
            let paragraph = String(paragraph)
            let tokenizer = NLTokenizer(unit: .sentence)
            tokenizer.string = paragraph
            return tokenizer.tokens(for: paragraph.startIndex..<paragraph.endIndex).map { range in
                let sentence = paragraph[range].trimmingCharacters(in: .whitespaces)
                return sentence.hasSuffix(".") && !sentence.hasSuffix("..") ? String(sentence.dropLast()) : sentence
            }
        }
        .filter { $0.contains { $0.isLetter || $0.isNumber || $0.unicodeScalars.contains { $0.properties.isEmojiPresentation } } }
    }
}

extension WitlyKnowsCardModel {
    var emptyTitle: String {
        chat == nil ? UntranslatedL10n.screenWitlyKnowsEmptyTitle : UntranslatedL10n.screenWitlyKnowsEmptyCard(name)
    }
    
    var describeTitle: String {
        switch chat {
        case .none: UntranslatedL10n.screenWitlyKnowsDescribeYourself
        case .some(let chat) where chat.isGroup: UntranslatedL10n.screenWitlyKnowsDescribeGroup
        case .some: UntranslatedL10n.screenWitlyKnowsDescribePerson(name)
        }
    }
    
    /// What the user writes about themselves isn't used for replies, so there are no hints about those on their own card.
    var describeHints: [String] {
        let chatHints = [UntranslatedL10n.screenWitlyKnowsHintTalkAbout, UntranslatedL10n.screenWitlyKnowsHintAvoid,
                         UntranslatedL10n.screenWitlyKnowsHintSound]
        return switch chat {
        case .none: [UntranslatedL10n.screenWitlyKnowsHintDo, UntranslatedL10n.screenWitlyKnowsHintMatters]
        case .some(let chat) where chat.isGroup: chatHints
        case .some: [UntranslatedL10n.screenWitlyKnowsHintWho(name)] + chatHints
        }
    }
    
    /// Who a person can be to the user, to pick from.
    var quickPicks: [String] {
        guard let chat, !chat.isGroup else { return [] }
        return [UntranslatedL10n.screenWitlyKnowsPickCousin, UntranslatedL10n.screenWitlyKnowsPickFriend,
                UntranslatedL10n.screenWitlyKnowsPickPartner, UntranslatedL10n.screenWitlyKnowsPickColleague]
    }
    
    func save(pick: String) async {
        _ = await editor.describe(UntranslatedL10n.screenWitlyKnowsPickLine(name, pick))
    }
}

/// One box for the user's own words. Each sentence becomes a line.
struct WitlyKnowsDescribeScreen: View {
    let model: WitlyKnowsCardModel
    let lock: WitlyKnowsLock
    let onClose: () -> Void
    
    @State private var text = ""
    @State private var isSaving = false
    @State private var hasFailed = false
    @FocusState private var isFocused: Bool
    
    private var length: Int {
        model.editor.length(adding: text)
    }
    
    private var canSave: Bool {
        !isSaving && !WitlyKnowsEditor.lines(from: text).isEmpty && length <= WitlyKnowsNote.maxLength
    }
    
    var body: some View {
        ElementNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField(model.describeTitle, text: $text, axis: .vertical)
                        .font(.compound.bodyLG)
                        .foregroundStyle(.compound.textPrimary)
                        .lineLimit(6...)
                        .focused($isFocused)
                        .disabled(isSaving)
                        .padding(16)
                        .background(Color.compound.bgCanvasDefaultLevel1, in: RoundedRectangle(cornerRadius: 20))
                    WitlyKnowsLengthLabel(length: length)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    if hasFailed {
                        Text(UntranslatedL10n.screenWitlyKnowsSaveFailed)
                            .font(.compound.bodyMD)
                            .foregroundStyle(.compound.textCriticalPrimary)
                    }
                    hints
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            // Also behind the keyboard, which has see-through corners.
            .background { Color.compound.bgSubtleSecondaryLevel0.ignoresSafeArea() }
            .navigationTitle(model.describeTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.actionCancel, action: onClose)
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.actionSave, action: save)
                        .disabled(!canSave)
                }
            }
            .witlyKnowsPrivacy(lock)
        }
        .interactiveDismissDisabled(!text.isEmpty)
        .onAppear { isFocused = true }
        .onChange(of: lock.isCovered) { _, isCovered in
            isFocused = !isCovered
        }
    }
    
    /// Ideas for what to write, not fields.
    private var hints: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(UntranslatedL10n.screenWitlyKnowsHintsTitle)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textSecondary)
            ForEach(model.describeHints, id: \.self) { hint in
                Text(hint)
                    .font(.compound.bodyMDSemibold)
                    .foregroundStyle(WitlyBrand.colorScheme.accentText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(WitlyBrand.colorScheme.accentTint, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }
    
    private func save() {
        isSaving = true
        hasFailed = false
        Task {
            let isSaved = await model.editor.describe(text)
            isSaving = false
            hasFailed = !isSaved
            if isSaved {
                onClose()
            }
        }
    }
}

/// On a card with nothing on it: describing comes first, and picking one word second.
struct WitlyKnowsEmptyCardSection: View {
    let model: WitlyKnowsCardModel
    
    @State private var isSaving = false
    
    var body: some View {
        Section {
            ListRow(kind: .custom {
                VStack(spacing: 16) {
                    Text(model.emptyTitle)
                        .font(.compound.bodyLGSemibold)
                        .foregroundStyle(.compound.textPrimary)
                    WitlyPrimaryButton(title: model.describeTitle) { model.isDescribing = true }
                    if !model.quickPicks.isEmpty {
                        Text(UntranslatedL10n.screenWitlyKnowsPickPrompt(model.name))
                            .font(.compound.bodyMD)
                            .foregroundStyle(.compound.textSecondary)
                        WitlyKnowsFlowLayout {
                            ForEach(model.quickPicks, id: \.self) { pick in
                                WitlyPillButton(title: pick) { save(pick) }
                            }
                            WitlyPillButton(title: UntranslatedL10n.screenWitlyKnowsPickOther) { model.isDescribing = true }
                        }
                        .disabled(isSaving)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, ListRowPadding.horizontal)
                .padding(.vertical, 20)
            })
        }
    }
    
    private func save(_ pick: String) {
        isSaving = true
        Task {
            await model.save(pick: pick)
            isSaving = false
        }
    }
}

/// Side by side, in as many centred rows as it takes.
private struct WitlyKnowsFlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let rows = rows(of: subviews, in: proposal.width ?? .infinity)
        return .init(width: proposal.width ?? rows.map(\.width).max() ?? 0,
                     height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1)))
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var y = bounds.minY
        for row in rows(of: subviews, in: bounds.width) {
            var x = bounds.midX - row.width / 2
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.init(width: bounds.width, height: nil))
                subviews[index].place(at: .init(x: x, y: y), proposal: .init(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }
    
    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }
    
    private func rows(of subviews: Subviews, in width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.init(width: width, height: nil))
            if let last = rows.last, !last.indices.isEmpty, last.width + spacing + size.width > width {
                rows.append(Row())
            }
            let isFirst = rows[rows.count - 1].indices.isEmpty
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += size.width + (isFirst ? 0 : spacing)
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

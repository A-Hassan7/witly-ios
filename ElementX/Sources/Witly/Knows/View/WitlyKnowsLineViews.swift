//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

// MARK: - The user's own lines

/// One of the user's own lines. A tap opens it for typing in place, a swipe removes it.
struct WitlyKnowsOwnLineRow: View {
    let line: WitlyKnowsLine
    let section: WitlyKnowsCardModel.Section
    let editor: WitlyKnowsEditor
    let lock: WitlyKnowsLock
    
    var body: some View {
        if editor.isEditing(line) {
            WitlyKnowsLineField(editor: editor, lock: lock) {
                Task { await editor.remove(line, in: section) }
            }
        } else {
            WitlyKnowsLineRow(line: line) {
                Task { await editor.change(line, in: section) }
            } details: { }
                .swipeActions(edge: .trailing) {
                    Button(L10n.actionRemove, role: .destructive) {
                        Task { await editor.remove(line, in: section) }
                    }
                }
        }
    }
}

/// "Add…", the last row of a section the user can write in.
struct WitlyKnowsAddRow: View {
    let section: WitlyKnowsCardModel.Section
    let editor: WitlyKnowsEditor
    let lock: WitlyKnowsLock
    
    var body: some View {
        if editor.isAdding(to: section) {
            WitlyKnowsLineField(editor: editor, lock: lock)
        } else {
            ListRow(kind: .custom {
                Button {
                    Task { await editor.add(to: section) }
                } label: {
                    Text(UntranslatedL10n.screenWitlyKnowsAdd)
                        .font(.compound.bodyLG)
                        .foregroundStyle(.compound.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(ListRowPadding.insets)
                        .contentShape(Rectangle())
                }
            })
        }
    }
}

/// The line that is open for typing. Leaving it saves it.
private struct WitlyKnowsLineField: View {
    let editor: WitlyKnowsEditor
    let lock: WitlyKnowsLock
    var onRemove: (() -> Void)?
    
    @FocusState private var isFocused: Bool
    
    private var text: Binding<String> {
        Binding { editor.edit?.text ?? "" } set: { editor.setText($0) }
    }
    
    var body: some View {
        ListRow(kind: .custom {
            VStack(alignment: .leading, spacing: 8) {
                TextField(UntranslatedL10n.screenWitlyKnowsAdd, text: text, axis: .vertical)
                    .font(.compound.bodyLG)
                    .foregroundStyle(.compound.textPrimary)
                    .submitLabel(.done)
                    .focused($isFocused)
                    .opacity(editor.edit?.isSaving == true ? 0.5 : 1)
                HStack {
                    if let onRemove {
                        WitlyKnowsLink(title: L10n.actionRemove, action: onRemove)
                    }
                    Spacer()
                    WitlyKnowsLengthLabel(length: editor.editLength)
                }
            }
            .padding(ListRowPadding.insets)
        })
        .onAppear { isFocused = true }
        .onChange(of: lock.isCovered) { _, isCovered in
            // The keyboard's suggestions would show words of it in the app switcher.
            if isCovered {
                isFocused = false
            }
        }
        .onChange(of: isFocused) { _, isFocused in
            guard !isFocused, !lock.isCovered else { return }
            Task { await editor.finish() }
        }
    }
}

/// Counts once there is little space left in what the backend keeps.
struct WitlyKnowsLengthLabel: View {
    let length: Int
    
    var body: some View {
        if length > WitlyKnowsNote.maxLength * 9 / 10 {
            Text(verbatim: "\(length.formatted())/\(WitlyKnowsNote.maxLength.formatted())")
                .font(.compound.bodySM)
                .foregroundStyle(length > WitlyKnowsNote.maxLength ? .compound.textCriticalPrimary : .compound.textSecondary)
        }
    }
}

private struct WitlyKnowsLink: View {
    let title: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.compound.bodyMDSemibold)
                .foregroundStyle(WitlyBrand.colorScheme.accentText)
                .contentShape(Rectangle().inset(by: -12))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Witly's lines

/// Something Witly worked out. A tap offers to show the messages it comes from.
struct WitlyKnowsFoundLineRow: View {
    let line: WitlyKnowsLine
    let isOpen: Bool
    var isNew = false
    let loader: WitlyAskSourceLoaderProtocol?
    @State var showsSources = false
    let onTap: () -> Void
    let onOpenMessage: (WitlyContextSource) -> Void
    
    private var sources: [WitlyContextSource] {
        guard loader != nil, case .witly(_, let sources, _) = line.origin else { return [] }
        return Array(sources.prefix(5))
    }
    
    var body: some View {
        WitlyKnowsLineRow(line: line, isNew: isNew, onTap: sources.isEmpty ? nil : onTap) {
            if isOpen, let loader {
                if showsSources {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(UntranslatedL10n.screenWitlyKnowsGotThisFrom)
                            .font(.compound.bodyMD)
                            .foregroundStyle(.compound.textSecondary)
                        ForEach(Array(sources.enumerated()), id: \.element) { index, source in
                            WitlyKnowsSourceView(source: .init(number: index + 1, roomID: source.roomID, eventID: source.eventID),
                                                 loader: loader) { onOpenMessage(source) }
                        }
                    }
                } else {
                    WitlyKnowsLink(title: UntranslatedL10n.screenWitlyKnowsWhy) {
                        withAnimation { showsSources = true }
                    }
                }
            }
        }
        .onChange(of: isOpen) { showsSources = false }
    }
}

/// A message behind a line. It is read from the chat on this device and not kept.
private struct WitlyKnowsSourceView: View {
    private enum Content {
        case loading
        case message(WitlyAskSourcePreview)
        case unavailable
    }
    
    let source: WitlyAskSource
    let loader: WitlyAskSourceLoaderProtocol
    let onOpen: () -> Void
    
    @State private var content = Content.loading
    
    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 2) {
                switch content {
                case .loading:
                    WitlySkeletonLines()
                case .message(let preview):
                    Text(verbatim: "\"\(preview.text)\"")
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textPrimary)
                        .lineLimit(4)
                    Text([preview.name, preview.platform.displayName, preview.date.formatted(.dateTime.day().month(.abbreviated))]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.compound.bodySM)
                        .foregroundStyle(.compound.textSecondary)
                case .unavailable:
                    Text(UntranslatedL10n.screenWitlyAskSourceUnavailable)
                        .font(.compound.bodyMD)
                        .foregroundStyle(.compound.textSecondary)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(Color.compound.bgSubtlePrimary, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .task(id: source.eventID) {
            content = await loader.preview(for: source).map { .message($0) } ?? .unavailable
        }
    }
}

// MARK: - Messages

/// "Saved." and the like at the bottom of a card, for a few seconds.
struct WitlyKnowsMessageBar: View {
    let editor: WitlyKnowsEditor
    
    var body: some View {
        if let message = editor.message {
            HStack(spacing: 16) {
                Text(message.text)
                    .font(.compound.bodyMD)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if editor.canUndo {
                    Button(UntranslatedL10n.screenWitlySuggestionsUndo) {
                        Task { await editor.undo() }
                    }
                    .font(.compound.bodyMDSemibold)
                    .buttonStyle(.plain)
                    .contentShape(Rectangle().inset(by: -12))
                }
            }
            .foregroundStyle(.compound.bgCanvasDefault)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color.compound.textPrimary, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

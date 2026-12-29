//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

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
    var color = WitlyBrand.colorScheme.accentText
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.compound.bodyMDSemibold)
                .foregroundStyle(color)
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
    /// Nil on a line that can't be forgotten on its own.
    var onForget: (() -> Void)?
    
    private var sources: [WitlyContextSource] {
        loader == nil ? [] : Array(line.sources.prefix(5))
    }
    
    var body: some View {
        WitlyKnowsLineRow(line: line, isNew: isNew, onTap: sources.isEmpty && onForget == nil ? nil : onTap) {
            if isOpen, let loader, !sources.isEmpty {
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
            if isOpen, let onForget {
                WitlyKnowsLink(title: UntranslatedL10n.screenWitlyKnowsForgetThis, color: .compound.textCriticalPrimary, action: onForget)
                    .padding(.vertical, 8)
            }
        }
        .swipeActions {
            if let onForget {
                // Not a destructive role: the row would leave before the user has confirmed.
                Button(UntranslatedL10n.screenWitlyKnowsForgetThis, action: onForget)
                    .tint(.compound.bgCriticalPrimary)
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

/// "Saved." and the like at the bottom of a page, for a few seconds.
struct WitlyKnowsMessageBar: View {
    let model: WitlyKnowsCardModel
    
    var body: some View {
        if let message = model.message {
            HStack(spacing: 16) {
                Text(message.text)
                    .font(.compound.bodyMD)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if model.canUndo {
                    Button(UntranslatedL10n.screenWitlySuggestionsUndo) {
                        Task { await model.undo() }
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

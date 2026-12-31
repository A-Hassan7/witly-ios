//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Counts once there is little space left in what the backend keeps.
struct WitlyKnowsLengthLabel: View {
    let length: Int
    
    @Environment(\.witlyKnowsLook) private var look
    
    var body: some View {
        if length > WitlyKnowsNote.maxLength * 9 / 10 {
            Text(verbatim: "\(length.formatted())/\(WitlyKnowsNote.maxLength.formatted())")
                .font(.compound.bodySM)
                .foregroundStyle(length > WitlyKnowsNote.maxLength ? look.danger : look.muted)
        }
    }
}

struct WitlyKnowsLink: View {
    let title: String
    let color: Color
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
    
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    private var sources: [WitlyContextSource] {
        loader == nil ? [] : Array(line.sources.prefix(5))
    }
    
    var body: some View {
        WitlyKnowsLineRow(line: line, isNew: isNew, isOpen: isOpen, onTap: sources.isEmpty && onForget == nil ? nil : onTap) {
            if isOpen, let loader, !sources.isEmpty {
                if showsSources {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(UntranslatedL10n.screenWitlyKnowsGotThisFrom)
                            .font(.compound.bodyMD)
                            .foregroundStyle(look.muted)
                        ForEach(Array(sources.enumerated()), id: \.element) { index, source in
                            WitlyKnowsSourceView(source: .init(number: index + 1, roomID: source.roomID, eventID: source.eventID),
                                                 loader: loader) { onOpenMessage(source) }
                        }
                    }
                } else {
                    WitlyKnowsLink(title: UntranslatedL10n.screenWitlyKnowsWhy, color: look.accentText) {
                        withAnimation(reduceMotion ? nil : .default) { showsSources = true }
                    }
                }
            }
            if isOpen, let onForget {
                WitlyKnowsLink(title: UntranslatedL10n.screenWitlyKnowsForgetThis, color: look.danger, action: onForget)
                    .padding(.vertical, 8)
            }
        }
        .swipeActions {
            if let onForget {
                // Not a destructive role: the row would leave before the user has confirmed.
                Button(UntranslatedL10n.screenWitlyKnowsForgetThis, action: onForget)
                    .tint(look.isNew ? WitlyTokens.destroy : .compound.bgCriticalPrimary)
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
    @Environment(\.witlyKnowsLook) private var look
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 2) {
                switch content {
                case .loading:
                    WitlySkeletonLines()
                case .message(let preview):
                    Text(verbatim: "\"\(preview.text)\"")
                        .font(.compound.bodyMD)
                        .foregroundStyle(look.ink)
                        .lineLimit(look.lineLimit(4, at: dynamicTypeSize))
                    Text([preview.name, preview.platform.displayName, preview.date.formatted(.dateTime.day().month(.abbreviated))]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.compound.bodySM)
                        .foregroundStyle(look.muted)
                case .unavailable:
                    Text(UntranslatedL10n.screenWitlyAskSourceUnavailable)
                        .font(.compound.bodyMD)
                        .foregroundStyle(look.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(look.quiet, in: RoundedRectangle(cornerRadius: look.isNew ? WitlyTokens.Radius.smallPicture : 12))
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
    
    @Environment(\.witlyKnowsLook) private var look
    
    var body: some View {
        if let message = model.message {
            HStack(spacing: 16) {
                Text(look.text(of: message))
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
            .foregroundStyle(look.isNew ? WitlyTokens.paper : .compound.bgCanvasDefault)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(look.ink, in: RoundedRectangle(cornerRadius: look.isNew ? WitlyTokens.Radius.notice : 14))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

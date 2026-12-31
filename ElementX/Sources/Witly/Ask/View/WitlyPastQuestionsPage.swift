//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The past questions, in the look of the redesign: all of them, or only those asked from one chat. `WitlyAskPage` pushes it, and so do
/// the AI credits.
struct WitlyPastQuestionsPage: View {
    private enum Deletion {
        case one(WitlyAskPastConversation)
        case all
        
        var title: String {
            switch self {
            case .one: UntranslatedL10n.screenWitlyAskPastDeleteTitle
            case .all: UntranslatedL10n.screenWitlyAskPastDeleteAllTitle
            }
        }
    }
    
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    @State var list: WitlyAskHistoryList
    /// A question that the user chose is in the conversation now. Without this the page only closes, as the conversation is behind it.
    var onOpened: (() -> Void)?
    
    @State private var deletion: Deletion?
    @State private var isDeletionPresented = false
    @State private var visibleHeight: CGFloat = 0
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                if list.hasFailed, !list.conversations.isEmpty {
                    WitlyAskNote(title: UntranslatedL10n.screenWitlyAskHistoryFailedTitle, message: UntranslatedL10n.screenWitlyAskHistoryFailedMessage)
                }
                content
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.vertical, 12)
            // Or a slow scroll also presses the button it starts on: Apple's FB18927179, see `WitlyMessageMenu`.
            .simultaneousGesture(TapGesture())
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { visibleHeight = $0 }
        .scrollBounceBehavior(.basedOnSize)
        .background(WitlyTokens.paper.ignoresSafeArea())
        .navigationTitle(UntranslatedL10n.screenWitlyAskPastTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .alert(deletion?.title ?? "", isPresented: $isDeletionPresented, presenting: deletion) { deletion in
            Button(L10n.actionDelete, role: .destructive) {
                Task { await delete(deletion) }
            }
            Button(L10n.actionCancel, role: .cancel) { }
                .keyboardShortcut(.defaultAction)
        } message: { _ in
            Text(UntranslatedL10n.screenWitlyAskPastDeleteMessage)
        }
        .task { await list.load() }
    }
    
    @ViewBuilder
    private var content: some View {
        if !list.conversations.isEmpty {
            questions
            // It would also delete those of other chats, which don't show here.
            if list.roomID == nil {
                WitlyTextButton(title: UntranslatedL10n.screenWitlyAskPastDeleteAll, isDestructive: true) { confirm(.all) }
            }
        } else if list.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: visibleHeight * 0.64)
        } else {
            Group {
                if list.hasFailed {
                    WitlyQuietState(.none, title: UntranslatedL10n.screenWitlyAskHistoryFailedTitle,
                                    message: UntranslatedL10n.screenWitlyAskHistoryFailedMessage, actionTitle: L10n.actionTryAgain) {
                        Task { await list.load() }
                    }
                } else {
                    WitlyQuietState(.rest, title: UntranslatedL10n.screenWitlyAskHistoryEmptyTitle,
                                    message: UntranslatedL10n.screenWitlyAskPastEmptyMessage)
                }
            }
            .frame(maxWidth: .infinity, minHeight: visibleHeight * 0.64)
        }
    }
    
    private var questions: some View {
        VStack(alignment: .leading, spacing: 7) {
            if list.roomID != nil {
                Text(UntranslatedL10n.screenWitlyAskPastThisChat)
                    .font(WitlyTokens.Fonts.heading)
                    .foregroundStyle(WitlyTokens.muted)
                    .padding(.horizontal, 12)
                    .accessibilityAddTraits(.isHeader)
            }
            LazyVStack(spacing: 0) {
                ForEach(list.conversations) { conversation in
                    if conversation.id != list.conversations.first?.id {
                        WitlyTokens.edge.frame(height: 1)
                    }
                    row(conversation)
                }
            }
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.group))
        }
    }
    
    private func row(_ conversation: WitlyAskPastConversation) -> some View {
        HStack(spacing: 8) {
            Button {
                Task {
                    guard await list.open(conversation) else { return }
                    if let onOpened {
                        onOpened()
                    } else {
                        dismiss()
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(conversation.title.isEmpty ? L10n.commonImage : conversation.title)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.ink)
                    details(of: conversation)
                        .font(WitlyTokens.Fonts.note)
                        .foregroundStyle(WitlyTokens.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: WitlyTokens.tapSize, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button(L10n.actionDelete, systemImage: "trash", role: .destructive) { confirm(.one(conversation)) }
            }
            if list.openingID == conversation.id {
                ProgressView()
                    .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
            } else {
                Button { confirm(.one(conversation)) } label: {
                    CompoundIcon(\.delete)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(WitlyTokens.danger)
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(UntranslatedL10n.screenWitlyAskPastDelete)
            }
        }
        .padding(.vertical, 4)
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .disabled(list.openingID != nil)
        .task {
            if conversation.id == list.conversations.last?.id {
                await list.loadMore()
            }
        }
    }
    
    /// Its chat and day, which is how people find an old question. Large words get lines of their own, so that none ends in a dot.
    @ViewBuilder
    private func details(of conversation: WitlyAskPastConversation) -> some View {
        let parts = [list.roomName(for: conversation), WitlyAskDate.day(of: conversation.updatedAt)].compactMap(\.self)
        if dynamicTypeSize.isAccessibilitySize {
            ForEach(parts, id: \.self) { Text($0) }
        } else {
            Text(parts.joined(separator: " · "))
        }
    }
    
    private func confirm(_ deletion: Deletion) {
        self.deletion = deletion
        isDeletionPresented = true
    }
    
    private func delete(_ deletion: Deletion) async {
        switch deletion {
        case .one(let conversation): await list.delete(conversation)
        case .all: await list.deleteAll()
        }
    }
}

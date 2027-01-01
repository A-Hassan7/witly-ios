//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The way to past conversations, at the top right of Ask Witly.
struct WitlyAskHistoryButton: View {
    enum Style {
        case round
        /// Between the tabs and the conversation in the panel of a chat.
        case pill
    }
    
    let conversation: WitlyAskConversation
    let assistant: WitlyAssistant
    let style: Style
    
    @State private var isPresented = false
    
    var body: some View {
        Group {
            switch style {
            case .round:
                WitlyRoundButton(icon: \.time, accessibilityLabel: UntranslatedL10n.screenWitlyAskHistoryTitle) { isPresented = true }
            case .pill:
                WitlyPillButton(title: UntranslatedL10n.screenWitlyAskHistoryTitle, icon: \.time) { isPresented = true }
            }
        }
        // The answer that is on its way shows here.
        .disabled(conversation.isAnswering)
        .opacity(conversation.isAnswering ? 0.4 : 1)
        .sheet(isPresented: $isPresented) {
            WitlyAskHistoryView(list: .init(conversation: conversation, assistant: assistant))
        }
    }
}

/// The past conversations: all of them from the inbox, or those asked from one chat.
struct WitlyAskHistoryView: View {
    @State var list: WitlyAskHistoryList
    
    @State private var isDeleteAllPresented = false
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(spacing: 0) {
            WitlySheetHeader(title: UntranslatedL10n.screenWitlyAskHistoryTitle, onClose: { dismiss() }) {
                // It would also delete those of other chats, which don't show here.
                if list.roomID == nil, !list.conversations.isEmpty {
                    WitlyRoundButton(icon: \.delete, accessibilityLabel: UntranslatedL10n.screenWitlyAskHistoryDeleteAll) {
                        isDeleteAllPresented = true
                    }
                    .alert(UntranslatedL10n.screenWitlyAskHistoryDeleteAllTitle, isPresented: $isDeleteAllPresented) {
                        Button(UntranslatedL10n.screenWitlyAskHistoryDeleteAll, role: .destructive) {
                            Task { await list.deleteAll() }
                        }
                        Button(L10n.actionCancel, role: .cancel) { }
                            .keyboardShortcut(.defaultAction)
                    }
                }
            }
            if list.hasFailed {
                WitlyNoticeCard(title: UntranslatedL10n.screenWitlyAskHistoryFailedTitle, message: UntranslatedL10n.screenWitlyAskHistoryFailedMessage)
                    .padding(16)
            }
            content
        }
        .background(Color.compound.bgCanvasDefault)
        .presentationDragIndicator(.visible)
        .task { await list.load() }
    }
    
    @ViewBuilder
    private var content: some View {
        if !list.conversations.isEmpty {
            rows
        } else if list.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if list.hasFailed {
            VStack {
                WitlyPillButton(title: L10n.actionTryAgain) {
                    Task { await list.load() }
                }
                Spacer()
            }
        } else {
            empty
        }
    }
    
    private var rows: some View {
        List(list.conversations) { conversation in
            Button {
                Task {
                    if await list.open(conversation) {
                        dismiss()
                    }
                }
            } label: {
                WitlyAskHistoryRow(conversation: conversation, roomName: list.roomName(for: conversation), isOpening: list.openingID == conversation.id)
            }
            .buttonStyle(.plain)
            .disabled(list.openingID != nil)
            .listRowBackground(Color.compound.bgCanvasDefault)
            .swipeActions {
                Button(L10n.actionDelete, role: .destructive) { delete(conversation) }
            }
            .contextMenu {
                Button(L10n.actionDelete, systemImage: "trash", role: .destructive) { delete(conversation) }
            }
            .task {
                if conversation.id == list.conversations.last?.id {
                    await list.loadMore()
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .witlyRestsWhenRowsGo(list.conversations.map(\.id), isPaused: isDeleteAllPresented)
    }
    
    /// Nothing asks first, and the row goes at once, before the server has answered. So the second of two taps would open the next question.
    private func delete(_ conversation: WitlyAskPastConversation) {
        WitlyLateTaps.shared.stop(for: WitlyRestTime.question)
        Task { await list.delete(conversation) }
    }
    
    private var empty: some View {
        VStack(spacing: 6) {
            Spacer()
            Text(UntranslatedL10n.screenWitlyAskHistoryEmptyTitle)
                .font(.compound.bodyLGSemibold)
                .foregroundStyle(.compound.textPrimary)
            Text(UntranslatedL10n.screenWitlyAskHistoryEmptyMessage)
                .font(.compound.bodyMD)
                .foregroundStyle(.compound.textSecondary)
            Spacer()
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
    }
}

private struct WitlyAskHistoryRow: View {
    let conversation: WitlyAskPastConversation
    let roomName: String?
    let isOpening: Bool
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title.isEmpty ? L10n.commonImage : conversation.title)
                    .font(.compound.bodyLG)
                    .foregroundStyle(.compound.textPrimary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                Text([roomName, Self.date(conversation.updatedAt)].compactMap { $0 }.joined(separator: " · "))
                    .font(.compound.bodySM)
                    .foregroundStyle(.compound.textSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
            .multilineTextAlignment(.leading)
            // The list would cut large text off otherwise.
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if isOpening {
                ProgressView()
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
    
    private static func date(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
}

/// What the list of past conversations shows and does.
@Observable
final class WitlyAskHistoryList {
    /// Without those that were deleted since, also from another list.
    var conversations: [WitlyAskPastConversation] {
        guard deletionsOfAll == assistant.history.deletionsOfAll else { return [] }
        return loaded.filter { !assistant.history.deletedIDs.contains($0.id) }
    }
    
    private(set) var isLoading = false
    /// The last thing the user did here didn't work.
    private(set) var hasFailed = false
    private(set) var openingID: String?
    
    private var loaded: [WitlyAskPastConversation] = []
    /// Those that came before `loaded` was asked for.
    private var deletionsOfAll = 0
    @ObservationIgnored private var next: String?
    @ObservationIgnored private let conversation: WitlyAskConversation
    @ObservationIgnored private let assistant: WitlyAssistant
    
    var roomID: String? {
        conversation.scope.roomID
    }
    
    init(conversation: WitlyAskConversation, assistant: WitlyAssistant) {
        self.conversation = conversation
        self.assistant = assistant
    }
    
    func load() async {
        await load(before: nil)
    }
    
    /// Also the conversation that was just left, which may still be on its way to the server.
    func loadLatest() async {
        await assistant.history.waitForSaves()
        await load()
    }
    
    func loadMore() async {
        guard let next else { return }
        await load(before: next)
    }
    
    /// Returns whether it is on the screen now. That it isn't wanted any more is no failure.
    func open(_ past: WitlyAskPastConversation) async -> Bool {
        guard openingID == nil else { return false }
        openingID = past.id
        defer { openingID = nil }
        return await attempt { try await assistant.open(past, in: conversation) }
    }
    
    func delete(_ past: WitlyAskPastConversation) async {
        await attempt { try await assistant.deleteConversation(id: past.id) }
    }
    
    func deleteAll() async {
        if await attempt({ try await assistant.deleteAllConversations() }) {
            loaded = []
            next = nil
        }
    }
    
    /// Only where conversations of several chats are together.
    func roomName(for past: WitlyAskPastConversation) -> String? {
        roomID == nil ? past.roomID.flatMap(assistant.sources.roomName) : nil
    }
    
    // MARK: - Private
    
    private func load(before: String?) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        let deletionsOfAll = assistant.history.deletionsOfAll
        await attempt {
            let page = try await assistant.history.service.conversations(roomID: roomID, before: before)
            let known = Set(before == nil ? [] : loaded.map(\.id))
            loaded = (before == nil ? [] : loaded) + page.conversations.filter { !known.contains($0.id) }
            if before == nil {
                self.deletionsOfAll = deletionsOfAll
            }
            next = page.next
        }
    }
    
    @discardableResult
    private func attempt(_ action: () async throws -> Void) async -> Bool {
        do {
            try await action()
            hasFailed = false
            return true
        } catch {
            WitlyLog.warning("ask: history failed: \(type(of: error))")
            hasFailed = !Task.isCancelled && !(error is CancellationError)
            return false
        }
    }
}

// MARK: - Previews

struct WitlyAskHistoryView_Previews: PreviewProvider, TestablePreview {
    static let filled = WitlyAssistant.preview(history: .init(saved: .samples))
    static let empty = WitlyAssistant.preview()
    static let failed = WitlyAssistant.preview(history: .init(isBroken: true))
    
    static var previews: some View {
        view(filled)
            .previewDisplayName("Filled")
        view(empty)
            .previewDisplayName("Empty")
        view(failed)
            .previewDisplayName("Failed")
    }
    
    private static func view(_ assistant: WitlyAssistant) -> some View {
        WitlyAskHistoryView(list: .init(conversation: assistant.conversation(for: .inbox), assistant: assistant))
    }
}

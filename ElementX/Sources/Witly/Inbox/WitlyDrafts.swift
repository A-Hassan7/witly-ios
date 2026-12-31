//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import MatrixRustSDK
import SwiftUI

/// What was typed in a chat and not sent, for the lists of chats. It only reads what the message field keeps on the phone.
@Observable
final class WitlyDrafts {
    struct Change {
        let roomID: String
        /// Nil once it was sent or emptied.
        let text: String?
    }
    
    /// What the message fields keep, as soon as they have.
    static let changes = PassthroughSubject<Change, Never>()
    
    private var texts: [String: String] = [:]
    /// The chats that don't have to be looked up any more.
    @ObservationIgnored private var known: Set<String> = []
    @ObservationIgnored private var loading: Set<String> = []
    @ObservationIgnored private var cancellable: AnyCancellable?
    private let load: (_ roomID: String) async throws -> ComposerDraft?
    
    init(load: @escaping (_ roomID: String) async throws -> ComposerDraft?) {
        self.load = load
        cancellable = Self.changes.sink { [weak self] change in
            self?.keep(change.text, for: change.roomID)
        }
    }
    
    /// - Parameter provider: the list that shows the chats.
    convenience init(of provider: RoomSummaryProviderProtocol) {
        self.init { roomID in
            guard let room = provider.roomListPublisher.value.first(where: { $0.id == roomID })?.room else {
                // A filter has just taken the chat away. Without an error it would count as looked up.
                throw CancellationError()
            }
            return try await room.loadComposerDraft(threadRoot: nil)
        }
    }
    
    /// Call it when a chat comes into view.
    func look(in room: HomeScreenRoom) {
        let roomID = room.id
        guard room.type == .room, !known.contains(roomID), loading.insert(roomID).inserted else { return }
        Task {
            defer { loading.remove(roomID) }
            do {
                let draft = try await load(roomID)
                // The message field may have kept another one meanwhile.
                guard !known.contains(roomID) else { return }
                keep(draft.flatMap { ComposerDraftProxy(from: $0).witlyListText }, for: roomID)
            } catch {
                // It is looked up again when the chat comes into view the next time.
                MXLog.info("No draft could be loaded for the list of chats: \(error)")
            }
        }
    }
    
    /// The chats with their drafts. One whose last message failed to send keeps saying so instead, until that is sent or deleted.
    /// - Parameter openRoomID: the chat that is open beside the list, whose message field shows the draft itself.
    func shown(_ rooms: [HomeScreenRoom], openRoomID: String? = nil) -> [HomeScreenRoom] {
        guard !texts.isEmpty else { return rooms }
        return rooms.map { room in
            // Nobody can write in a chat that was replaced.
            guard let text = texts[room.id], room.type == .room, !room.isTombstoned, room.lastMessageState != .failed,
                  room.id != openRoomID else { return room }
            var room = room
            room.witlyDraft = text
            return room
        }
    }
    
    private func keep(_ text: String?, for roomID: String) {
        known.insert(roomID)
        if texts[roomID] != text {
            texts[roomID] = text
        }
    }
}

extension ComposerDraftProxy {
    /// One line for a list of chats: a mention is only its name. Nil without words, and for a message that is being edited, which was
    /// sent already.
    var witlyListText: String? {
        if case .edit = draftType {
            return nil
        }
        var text = plainText.replacingOccurrences(of: #"\[([^\]]*)\]\((?:https://matrix\.to/|matrix:)[^)]*\)"#, with: "$1", options: .regularExpression)
        if htmlText != nil, let formatted = try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            text = String(formatted.characters)
        }
        let line = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        return line.isEmpty ? nil : line
    }
}

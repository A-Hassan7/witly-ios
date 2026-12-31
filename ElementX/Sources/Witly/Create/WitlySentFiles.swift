//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation
import MatrixRustSDK

/// Tells what became of a file of Witly's, sent at once or from Element's media preview: when it is in its chat, where it can still end
/// as "Not sent", and when its message is really sent. Opening the preview is neither.
enum WitlySentFiles {
    /// A file whose message is followed until it is sent. Only in memory, so not beyond a restart.
    private struct Followed {
        let roomID: String
        let action: () -> Void
        /// Whether new messages of the chat can be the one with the file.
        var isListening = false
        var isInItsChat = false
        /// The transactions that can be the file's and aren't sent. Nearly always one: nothing tells a message queued in the same moment
        /// from it, and then the file counts as sent only once both are.
        var unsent: Set<String> = []
        var hasMessage = false
    }
    
    private static var waiting: [URL: () -> Void] = [:]
    private static var followed: [URL: Followed] = [:]
    
    /// Once it is in its chat.
    static func whenInItsChat(_ file: URL, _ action: @escaping () -> Void) {
        waiting[file] = action
    }
    
    /// Once its message is really sent, also if that takes a "Try again". Never for one that stays "Not sent".
    static func whenReallySent(_ file: URL, to roomID: String, _ action: @escaping () -> Void) {
        followed[file] = .init(roomID: roomID, action: action)
    }
    
    // MARK: - What happens
    
    /// `WitlySendAtOnce` and `MediaUploadPreviewScreenViewModel` call these three, for any files: the first two around every try to
    /// get them into a chat, and the last one if that worked.
    static func willTry(_ files: [URL]) {
        for file in files {
            followed[file]?.isListening = true
        }
    }
    
    static func didTry(_ files: [URL]) {
        for file in files where followed[file]?.isInItsChat == false {
            followed[file]?.isListening = false
            followed[file]?.hasMessage = false
            followed[file]?.unsent = []
        }
    }
    
    static func inItsChat(_ files: [URL]) {
        for file in files {
            waiting.removeValue(forKey: file)?()
            guard var message = followed[file] else { continue }
            message.isInItsChat = true
            // The SDK can tell of the message a little later than this.
            message.isListening = !message.hasMessage
            followed[file] = message
            finishIfSent(file)
        }
    }
    
    /// Called by `ClientProxy` for the messages of all chats.
    static func heard(_ update: RoomSendQueueUpdate, in roomID: String) {
        for (file, var message) in followed where message.roomID == roomID {
            switch update {
            case .newLocalEvent(let transactionID) where message.isListening:
                message.unsent.insert(transactionID)
                message.hasMessage = true
                message.isListening = !message.isInItsChat
            case .sentEvent(let transactionID, _) where message.unsent.contains(transactionID):
                message.unsent.remove(transactionID)
            case .cancelledLocalEvent(let transactionID) where message.unsent.contains(transactionID):
                // Removed by the user before it was sent.
                followed[file] = nil
                continue
            default:
                // One that failed stays, and has the same transaction when it is tried again.
                continue
            }
            followed[file] = message
            finishIfSent(file)
        }
    }
    
    /// At a sign-out, those that were never sent.
    static func forgetAll() {
        waiting = [:]
        followed = [:]
        WitlySendAtOnce.forgetAll()
    }
    
    // MARK: - Private
    
    private static func finishIfSent(_ file: URL) {
        guard let message = followed[file], message.isInItsChat, message.hasMessage, message.unsent.isEmpty else { return }
        followed[file] = nil
        message.action()
    }
}

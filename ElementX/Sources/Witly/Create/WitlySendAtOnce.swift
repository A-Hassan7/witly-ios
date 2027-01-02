//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// Pictures and videos that go into a chat without Element's media preview, as the button that was tapped has named the chat.
///
/// `RoomFlowCoordinator` takes each of them once, so that nothing is sent twice.
enum WitlySendAtOnce {
    private enum Step {
        /// Until when its chat may take it.
        case onItsWay(until: ContinuousClock.Instant)
        case inItsChat
    }
    
    /// Our server isn't asked for its limit, as that needs a connection. What is too big for it is refused, and stands in the chat as not
    /// sent. Not `.max`, which is more than the export of a video can count.
    private static let maxUploadSize: UInt = 1 << 30
    
    private static var steps: [URL: Step] = [:]
    /// The messages that files reply to. Beside the steps, as Element's preview asks for it when the limit is over.
    private static var replies: [URL: (roomID: String, eventID: String)] = [:]
    /// What the question before a log-out counts.
    private static var announced: [URL: WitlySendsInProgress.Announcement] = [:]
    
    /// Returns once the file is in its chat or can't get there any more, so that its button can stay busy until then.
    /// - Parameters:
    ///   - eventID: the message of that chat that it replies to.
    ///   - limit: how long it may take to close the sheets and to open the chat. If that takes longer, Element's preview opens.
    ///     It holds for the file, so also once the sheet that it was sent from is gone.
    static func send(_ file: URL, to roomID: String, replyingTo eventID: String? = nil, through actions: PassthroughSubject<WitlyAssistantAction, Never>,
                     atMost limit: Duration = .seconds(30)) async {
        steps[file] = .onItsWay(until: .now + limit)
        replies[file] = eventID.map { (roomID: roomID, eventID: $0) }
        actions.send(.sendAtOnce(file: file, roomID: roomID))
        // Cancelled with the sheet that it was sent from. The file goes on its way.
        while isGoing(file), !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
    
    /// Counts a file from the tap on, until it is in the queue of its chat or can't get there any more. `WitlyAssistantNavigator` calls it.
    static func announce(_ file: URL, to sends: WitlySendsInProgress) {
        guard case .onItsWay(let end) = steps[file] else { return }
        let announcement = sends.announce(1)
        announced.updateValue(announcement, forKey: file)?.end()
        Task {
            try? await Task.sleep(until: end, clock: .continuous)
            guard announced[file] === announcement else { return }
            if case .inItsChat = steps[file] { return }
            // From now on Element's preview asks first.
            stopCounting(file)
        }
    }
    
    /// The file that a chat was opened for, if it is one of these. Only the first time.
    static func take(_ files: [URL]) -> URL? {
        guard files.count == 1, let file = files.first, case .onItsWay(let end) = steps[file], end >= .now else { return nil }
        steps[file] = .inItsChat
        return file
    }
    
    /// Sends these files as the reply that they were chosen for, at once or from Element's preview. Nil for files without one, and in any other chat.
    static func replySender(for files: [URL], in room: JoinedRoomProxyProtocol) -> MediaSenderProtocol? {
        guard files.count == 1, let reply = files.first.flatMap({ replies[$0] }), reply.roomID == room.id else { return nil }
        return WitlyReplyMediaSender(timeline: room.timeline, eventID: reply.eventID)
    }
    
    /// Sends a file that was taken. From then on it is a message like any other: one that fails says "Not sent" in the chat.
    /// - Parameters:
    ///   - sender: the chat's own timeline. `TimelineController` would empty the message field too.
    ///   - willSend: is called right before the message is there.
    static func deliver(_ file: URL, to sender: MediaSenderProtocol, preprocessor: MediaUploadingPreprocessor,
                        userIndicatorController: UserIndicatorControllerProtocol, willSend: () -> Void) async {
        defer { finish(file) }
        switch await preprocessor.processMedia(at: [file], maxUploadSize: maxUploadSize) {
        case .success(let media):
            willSend()
            WitlySentFiles.willTry([file])
            defer { WitlySentFiles.didTry([file]) }
            let send = { await sender.sendMedia(media, caption: nil, galleryEnabled: false) }
            let result = if let announcement = announced[file] {
                await announcement.send(send)
            } else {
                await send()
            }
            switch result {
            case .success:
                WitlySentFiles.inItsChat([file])
            case .failure:
                WitlyLog.error("create: a file didn't get into its chat")
                userIndicatorController.submitIndicator(.init(title: L10n.screenMediaUploadPreviewErrorFailedSending))
            }
        case .failure:
            WitlyLog.error("create: couldn't prepare a file for its chat")
            userIndicatorController.submitIndicator(.init(title: L10n.screenMediaUploadPreviewErrorFailedProcessing))
        }
    }
    
    /// It is in its chat, or can't get there.
    static func finish(_ file: URL) {
        steps[file] = nil
        replies[file] = nil
        stopCounting(file)
    }
    
    /// At a sign-out.
    static func forgetAll() {
        steps = [:]
        replies = [:]
        announced.keys.forEach(stopCounting)
    }
    
    // MARK: - Private
    
    private static func stopCounting(_ file: URL) {
        announced.removeValue(forKey: file)?.end()
    }
    
    private static func isGoing(_ file: URL) -> Bool {
        switch steps[file] {
        case .onItsWay(let end): end >= .now
        case .inItsChat: true
        case nil: false
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import MatrixRustSDK
import SwiftUI
import Testing

/// A file whose button has named the chat goes there without Element's preview, and never twice.
@MainActor
struct WitlySendAtOnceTests {
    private final class Sender: MediaSenderProtocol {
        let answer: Result<Int, TimelineProxyError>
        private(set) var sent: [(media: MediaInfo, caption: String?)] = []
        
        init(_ answer: Result<Int, TimelineProxyError> = .success(1)) {
            self.answer = answer
        }
        
        func sendMedia(_ mediaInfos: [MediaInfo], caption: String?, galleryEnabled: Bool) async -> Result<Int, TimelineProxyError> {
            sent += mediaInfos.map { ($0, caption) }
            return answer
        }
    }
    
    private let actions = PassthroughSubject<WitlyAssistantAction, Never>()
    private let indicators = UserIndicatorControllerMock()
    private let preprocessor = MediaUploadingPreprocessor(userSettings: .mock())
    
    @Test("The chat takes a file only once, and only one that was sent this way")
    func takenOnce() async throws {
        let file = try Self.picture()
        #expect(WitlySendAtOnce.take([file]) == nil, "Element's preview opens for any other file")
        
        var taken: [URL?] = []
        let cancellable = actions.sink { action in
            guard case .sendAtOnce(file, "!a:b") = action else { return }
            taken = [WitlySendAtOnce.take([file, file]), WitlySendAtOnce.take([file]), WitlySendAtOnce.take([file])]
            WitlySendAtOnce.finish(file)
        }
        defer { cancellable.cancel() }
        await WitlySendAtOnce.send(file, to: "!a:b", through: actions)
        #expect(taken == [nil, file, nil])
        #expect(WitlySendAtOnce.take([file]) == nil)
    }
    
    @Test("The button is busy until the file is in the chat")
    func waitsForTheChat() async throws {
        let file = try Self.picture()
        var isTaken = false
        let cancellable = actions.sink { _ in isTaken = WitlySendAtOnce.take([file]) != nil }
        defer { cancellable.cancel() }
        var isBack = false
        let task = Task {
            // The limit is only for the way there. A video can take longer than that.
            await WitlySendAtOnce.send(file, to: "!a:b", through: actions, atMost: .milliseconds(100))
            isBack = true
        }
        try await Task.sleep(for: .milliseconds(300))
        #expect(isTaken)
        #expect(!isBack)
        WitlySendAtOnce.finish(file)
        await task.value
    }
    
    @Test("If the chat never opens the button works again, and a late chat asks first")
    func theChatNeverOpens() async throws {
        let file = try Self.picture()
        await WitlySendAtOnce.send(file, to: "!a:b", replyingTo: "$held", through: actions, atMost: .milliseconds(20))
        #expect(WitlySendAtOnce.take([file]) == nil)
        let sender = WitlySendAtOnce.replySender(for: [file], in: JoinedRoomProxyMock(.init(id: "!a:b"))) as? WitlyReplyMediaSender
        #expect(sender?.eventID == "$held", "What that chat then sends still replies to the message")
        WitlySendAtOnce.finish(file)
    }
    
    @Test("The sheet that it was sent from closes, and the limit still holds")
    func theLimitOutlivesTheSheet() async throws {
        let inTime = try Self.picture()
        let tooLate = try Self.picture()
        for file in [inTime, tooLate] {
            let task = Task { await WitlySendAtOnce.send(file, to: "!a:b", through: actions, atMost: file == inTime ? .seconds(30) : .milliseconds(100)) }
            // Lets it start.
            try await Task.sleep(for: .milliseconds(20))
            task.cancel()
            await task.value
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(WitlySendAtOnce.take([inTime]) == inTime)
        #expect(WitlySendAtOnce.take([tooLate]) == nil, "Element's preview asks")
        WitlySendAtOnce.finish(inTime)
    }
    
    // MARK: - Really sent
    
    // Each has a chat of its own, as all tests share the list of files.
    
    @Test("Other messages of the chat and the same moment in another chat don't count for the file")
    func onlyItsOwnMessage() {
        let room = UUID().uuidString
        let file = URL.temporaryDirectory.appending(component: room)
        var count = 0
        WitlySentFiles.whenReallySent(file, to: room) { count += 1 }
        WitlySentFiles.heard(.newLocalEvent(transactionId: "before"), in: room)
        WitlySentFiles.willTry([file])
        WitlySentFiles.heard(.newLocalEvent(transactionId: "elsewhere"), in: "!c:d")
        WitlySentFiles.heard(.newLocalEvent(transactionId: "file"), in: room)
        WitlySentFiles.inItsChat([file])
        WitlySentFiles.didTry([file])
        WitlySentFiles.heard(.newLocalEvent(transactionId: "after"), in: room)
        for other in ["before", "after"] {
            WitlySentFiles.heard(.sentEvent(transactionId: other, eventId: "$1"), in: room)
        }
        WitlySentFiles.heard(.sentEvent(transactionId: "elsewhere", eventId: "$1"), in: "!c:d")
        #expect(count == 0)
        WitlySentFiles.heard(.sentEvent(transactionId: "file", eventId: "$2"), in: room)
        WitlySentFiles.heard(.sentEvent(transactionId: "file", eventId: "$2"), in: room)
        #expect(count == 1)
    }
    
    @Test("The SDK may tell of the message before or after the chat has the file", arguments: [true, false])
    func eitherOrder(isEarly: Bool) {
        let room = UUID().uuidString
        let file = URL.temporaryDirectory.appending(component: room)
        var count = 0
        func hear() {
            WitlySentFiles.heard(.newLocalEvent(transactionId: "file"), in: room)
            WitlySentFiles.heard(.sentEvent(transactionId: "file", eventId: "$1"), in: room)
        }
        WitlySentFiles.whenReallySent(file, to: room) { count += 1 }
        WitlySentFiles.willTry([file])
        if isEarly {
            hear()
        }
        #expect(count == 0)
        WitlySentFiles.inItsChat([file])
        WitlySentFiles.didTry([file])
        if !isEarly {
            hear()
        }
        #expect(count == 1)
    }
    
    @Test("One that never got into the chat, or that the user removed there, is not sent by a later message", arguments: [true, false])
    func neverSent(isRemoved: Bool) {
        let room = UUID().uuidString
        let file = URL.temporaryDirectory.appending(component: room)
        var count = 0
        WitlySentFiles.whenReallySent(file, to: room) { count += 1 }
        WitlySentFiles.willTry([file])
        if isRemoved {
            WitlySentFiles.heard(.newLocalEvent(transactionId: "file"), in: room)
            WitlySentFiles.inItsChat([file])
        }
        WitlySentFiles.didTry([file])
        WitlySentFiles.heard(.cancelledLocalEvent(transactionId: "file"), in: room)
        WitlySentFiles.heard(.newLocalEvent(transactionId: "later"), in: room)
        WitlySentFiles.heard(.sentEvent(transactionId: "later", eventId: "$1"), in: room)
        #expect(count == 0)
    }
    
    // MARK: - Into the chat
    
    @Test("It is sent once, without a caption, and is in the chat only when the chat took it", arguments: [true, false])
    func delivers(isSent: Bool) async throws {
        let file = try Self.picture()
        let sender = Sender(isSent ? .success(1) : .failure(.sdkError(CancellationError())))
        var countWhenSending: Int?
        var isCounted = false
        await WitlySendAtOnce.deliver(file, to: sender, preprocessor: preprocessor, userIndicatorController: indicators) {
            countWhenSending = sender.sent.count
            WitlySentFiles.whenInItsChat(file) { isCounted = true }
        }
        #expect(countWhenSending == 0, "The chat goes to its end before the picture is there")
        #expect(sender.sent.count == 1)
        #expect(sender.sent.first?.caption == nil)
        // Element prepares a copy, with the usual ending of its type: .jpeg.
        #expect(sender.sent.first?.media.url.deletingPathExtension().lastPathComponent == file.deletingPathExtension().lastPathComponent)
        #expect(isCounted == isSent)
        #expect(indicators.submitIndicatorDelayCallsCount == (isSent ? 0 : 1))
    }
    
    @Test("A reply that the chat doesn't take isn't sent without its message, and the user hears of it")
    func replyFails() async throws {
        let timeline = TimelineProxyMock(.init())
        timeline.witlySendImageUrlThumbnailURLImageInfoCaptionInReplyToEventIDReturnValue = .failure(.sdkError(CancellationError()))
        try await WitlySendAtOnce.deliver(Self.picture(), to: WitlyReplyMediaSender(timeline: timeline, eventID: "$held"), preprocessor: preprocessor,
                                          userIndicatorController: indicators) { }
        #expect(timeline.witlySendImageUrlThumbnailURLImageInfoCaptionInReplyToEventIDReceivedInvocations.map(\.inReplyToEventID) == ["$held"])
        #expect(timeline.sendImageUrlThumbnailURLImageInfoCaptionRequestHandleCallsCount == 0)
        #expect(indicators.submitIndicatorDelayCallsCount == 1)
    }
    
    @Test("A reply whose message was deleted after the download isn't sent, and the user hears of it", arguments: [("$held", false), ("$other", true)])
    func replyToDeletedMessage(deletedID: String, isSent: Bool) async throws {
        let provider = TimelineItemProviderMock()
        // Without other content it is a deleted one.
        provider.itemProxies = [.event(.init(item: EventTimelineItem(configuration: .init(eventID: deletedID)), uniqueID: .init("1")))]
        let timeline = TimelineProxyMock(.init(timelineItemProvider: provider))
        timeline.witlySendImageUrlThumbnailURLImageInfoCaptionInReplyToEventIDReturnValue = .success(())
        try await WitlySendAtOnce.deliver(Self.picture(), to: WitlyReplyMediaSender(timeline: timeline, eventID: "$held"), preprocessor: preprocessor,
                                          userIndicatorController: indicators) { }
        #expect(timeline.witlySendImageUrlThumbnailURLImageInfoCaptionInReplyToEventIDCallsCount == (isSent ? 1 : 0))
        #expect(timeline.sendImageUrlThumbnailURLImageInfoCaptionRequestHandleCallsCount == 0)
        #expect(indicators.submitIndicatorDelayCallsCount == (isSent ? 0 : 1))
    }
    
    @Test("A file that can't be read is not sent, and the user hears of it")
    func brokenFile() async {
        let sender = Sender()
        await WitlySendAtOnce.deliver(.temporaryDirectory.appending(component: "\(UUID().uuidString).jpg"), to: sender, preprocessor: preprocessor,
                                      userIndicatorController: indicators) { }
        #expect(sender.sent.isEmpty)
        #expect(indicators.submitIndicatorDelayCallsCount == 1)
    }
    
    @Test("A chat that was picked has a name for the button, also one without a name")
    func chosenChat() {
        let named = WitlyAssistant.Destination(chosen: .init(id: "!a:b", title: "Priya", description: "", avatar: .room(id: "!a:b", name: "Priya", avatarURL: nil)))
        #expect(named.sendTitle == "Send to Priya")
        #expect(named.namedRoomID == "!a:b")
        for title in ["", "!a:b"] {
            let nameless = WitlyAssistant.Destination(chosen: .init(id: "!a:b", title: title, description: "", avatar: .room(id: "!a:b", name: nil, avatarURL: nil)))
            #expect(nameless.namedRoomID == "!a:b")
        }
    }
    
    @Test("Two chats with the same person differ by their app, also with large text")
    func appsInTheList() {
        func room(_ platform: WitlyPlatformIdentity, description: String = "") -> RoomSelectionRoom {
            .init(id: "!a:b", title: "Priya", description: description, avatar: .room(id: "!a:b", name: "Priya", avatarURL: nil), platform: platform)
        }
        #expect(room(.whatsapp).witlyLabel == "Priya, WhatsApp")
        #expect(room(.instagram).witlyLabel == "Priya, Instagram")
        #expect(room(.slack, description: "Tess, Kofi").witlyLabel == "Priya, Slack, Tess, Kofi")
        #expect(room(.unknown).witlyLabel == "Priya")
        
        #expect(room(.whatsapp).witlyDescription(isTextLarge: false) == nil, "An empty line would push the name up")
        #expect(room(.whatsapp).witlyDescription(isTextLarge: true) == "WhatsApp")
        #expect(room(.slack, description: "Tess, Kofi").witlyDescription(isTextLarge: false) == "Tess, Kofi")
        #expect(room(.unknown).witlyDescription(isTextLarge: true) == nil)
    }
    
    // MARK: - Helpers
    
    private static func picture() throws -> URL {
        let file = URL.temporaryDirectory.appending(component: "\(UUID().uuidString).jpg")
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        try UIGraphicsImageRenderer(size: .init(width: 40, height: 40), format: format).jpegData(withCompressionQuality: 0.8) { context in
            UIColor.systemTeal.setFill()
            context.fill(.init(x: 0, y: 0, width: 40, height: 40))
        }.write(to: file)
        return file
    }
}

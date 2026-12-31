//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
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
            await WitlySendAtOnce.send(file, to: "!a:b", through: actions, atMost: .zero)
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
        await WitlySendAtOnce.send(file, to: "!a:b", through: actions, atMost: .milliseconds(20))
        #expect(WitlySendAtOnce.take([file]) == nil)
    }
    
    @Test("It is sent once, without a caption, and counts as sent only when the chat has it", arguments: [true, false])
    func delivers(isSent: Bool) async throws {
        let file = try Self.picture()
        let sender = Sender(isSent ? .success(1) : .failure(.sdkError(CancellationError())))
        var countWhenSending: Int?
        var isCounted = false
        await WitlySendAtOnce.deliver(file, to: sender, preprocessor: preprocessor, userIndicatorController: indicators) {
            countWhenSending = sender.sent.count
            // Only now, as the sign-outs of other tests forget all files.
            WitlySentFiles.whenSent(file) { isCounted = true }
        }
        #expect(countWhenSending == 0, "The chat goes to its end before the picture is there")
        #expect(sender.sent.count == 1)
        #expect(sender.sent.first?.caption == nil)
        #expect(sender.sent.first?.media.url.lastPathComponent == file.lastPathComponent)
        #expect(isCounted == isSent)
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

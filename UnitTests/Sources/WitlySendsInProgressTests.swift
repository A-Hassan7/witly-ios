//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import MatrixRustSDK
import MatrixRustSDKMocks
import Testing

/// The question before a log-out counts what was sent from the tap on send, not only what the SDK has.
///
/// `ClientProxy` and `TimelineProxy` are the real ones here, on a stand-in for the SDK.
@MainActor
final class WitlySendsInProgressTests {
    private static let session = Session(accessToken: "invented-token", refreshToken: nil, userId: "@user:one.example.com",
                                         deviceId: "instown", homeserverUrl: "https://one.example.com",
                                         oauthData: nil, slidingSyncVersion: .unstable)
    
    private let client = ClientSDKMock(.init(userID: WitlySendsInProgressTests.session.userId, session: WitlySendsInProgressTests.session))
    private let timeline = TimelineSDKMock()
    
    /// Everything that hangs goes on when this ends.
    private let connection = AsyncStream<Void>.makeStream()
    private let hanging = AsyncStream<Void>.makeStream()
    
    private var photo: URL {
        get throws { try resource("test_image.png") }
    }
    
    private var video: URL {
        get throws { try resource("landscape_test_video.mov") }
    }
    
    // MARK: Media
    
    /// The first media since the app has started waits for the size limit of the server.
    @Test(.timeLimit(.minutes(1)))
    func photosThatWaitForTheSizeLimitAreCounted() async throws {
        client.getMaxMediaUploadSizeClosure = { [connection] in
            for await _ in connection.stream { }
            return 100 * 1024 * 1024
        }
        let clientProxy = try await makeClientProxy()
        let viewModel = try makeViewModel([photo, photo, photo], clientProxy: clientProxy)
        #expect(await WitlyLogoutCheck.unsentMessages(clientProxy) == nil, "Nothing is sent before the tap.")
        
        viewModel.context.send(viewAction: .send)
        #expect(await WitlyLogoutCheck.unsentMessages(clientProxy) == UntranslatedL10n.screenWitlyLogoutUnsent(3))
        
        // "Forgot PIN?" on the lock screen.
        let warning = await WitlyLogoutCheck(clientProxy: clientProxy).warning(id: 0, isAfterAlert: false) { }
        #expect(warning?.message?.hasSuffix(UntranslatedL10n.screenWitlyLogoutUnsent(3)) == true)
        #expect(warning?.primaryButton.title == UntranslatedL10n.screenWitlyLogoutAnyway)
        
        let dismissed = deferFulfillment(viewModel.actions) { _ in true }
        timeline.sendImageParamsThumbnailSourceImageInfoReturnValue = SendAttachmentJoinHandleSDKMock()
        connection.continuation.finish()
        try await dismissed.fulfill()
        #expect(timeline.sendImageParamsThumbnailSourceImageInfoCallsCount == 3)
        #expect(await WitlyLogoutCheck.unsentMessages(clientProxy) == nil)
    }
    
    /// The user goes back while it hangs, and it is never sent.
    @Test(.timeLimit(.minutes(1)))
    func photosThatWereCancelledAreNotCounted() async throws {
        client.getMaxMediaUploadSizeClosure = { [connection] in
            for await _ in connection.stream { }
            return 100 * 1024 * 1024
        }
        defer { connection.continuation.finish() }
        let clientProxy = try await makeClientProxy()
        let viewModel = try makeViewModel([photo], clientProxy: clientProxy)
        
        viewModel.context.send(viewAction: .send)
        #expect(await clientProxy.witlyUnsentMessageCount() == 1)
        viewModel.stopProcessing() // Called by the coordinator when the page closes.
        #expect(await clientProxy.witlyUnsentMessageCount() == 0)
    }
    
    @Test
    func aVideoThatIsBeingPreparedIsCounted() async throws {
        client.getMaxMediaUploadSizeReturnValue = 100 * 1024 * 1024
        let clientProxy = try await makeClientProxy()
        let viewModel = try makeViewModel([video], clientProxy: clientProxy)
        
        viewModel.context.send(viewAction: .send)
        #expect(await clientProxy.witlyUnsentMessageCount() == 1)
        #expect(!timeline.sendVideoParamsThumbnailSourceVideoInfoCalled, "It is still being prepared.")
        viewModel.stopProcessing()
    }
    
    /// The SDK deletes another message of the chat and the connection hangs, so the first photo can't get into the queue. The
    /// others come after it, in every chat they were shared to.
    @Test(.timeLimit(.minutes(1)), arguments: [1, 2])
    func photosBehindAHangingDeletionAreAllCounted(chats: Int) async throws {
        client.getMaxMediaUploadSizeReturnValue = 100 * 1024 * 1024
        let clientProxy = try await makeClientProxy()
        let handle = SendAttachmentJoinHandleSDKMock()
        handle.joinClosure = { [connection, hanging] in
            hanging.continuation.yield()
            for await _ in connection.stream { }
        }
        timeline.sendImageParamsThumbnailSourceImageInfoReturnValue = handle
        let viewModel = try makeViewModel([photo, photo, photo], chats: chats, clientProxy: clientProxy)
        
        viewModel.context.send(viewAction: .send)
        for await _ in hanging.stream {
            break
        }
        #expect(timeline.sendImageParamsThumbnailSourceImageInfoCallsCount == 1)
        #expect(await clientProxy.witlyUnsentMessageCount() == 3 * chats)
        
        let dismissed = deferFulfillment(viewModel.actions) { _ in true }
        connection.continuation.finish()
        try await dismissed.fulfill()
        #expect(timeline.sendImageParamsThumbnailSourceImageInfoCallsCount == 3 * chats)
        #expect(await clientProxy.witlyUnsentMessageCount() == 0)
    }
    
    /// Three photos are one message then.
    @Test
    func aGalleryIsOneMessage() async throws {
        client.getMaxMediaUploadSizeReturnValue = 100 * 1024 * 1024
        let clientProxy = try await makeClientProxy()
        let viewModel = try makeViewModel([photo, photo, photo], isGallery: true, clientProxy: clientProxy)
        viewModel.context.send(viewAction: .send)
        #expect(await clientProxy.witlyUnsentMessageCount() == 1)
        viewModel.stopProcessing()
    }
    
    /// The recording is converted before it is sent.
    @Test
    func aVoiceMessageIsCountedWhileItIsConverted() async {
        let client = ClientProxyMock(.init())
        let sends = client.witlySends
        let recorder = VoiceMessageRecorderMock()
        recorder.isRecording = false
        recorder.previewAudioPlayerState = AudioPlayerState(id: .recorderPreview, title: "", duration: 10)
        recorder.recordingURL = URL(filePath: "/recording.m4a")
        var counts = [Int]()
        recorder.stopPlaybackClosure = { counts.append(sends.count) }
        recorder.sendVoiceMessageTimelineControllerAudioConverterInReplyToEventIDClosure = { _, _, _ in
            counts.append(sends.count)
            return .failure(.failedSendingVoiceMessage)
        }
        let userSession = UserSessionMock(.init(clientProxy: client))
        let handler = TimelineInteractionHandler(roomProxy: JoinedRoomProxyMock(.init()),
                                                 timelineController: TimelineControllerMock(.init()),
                                                 userSession: userSession,
                                                 mediaPlayerProvider: MediaPlayerProviderMock(),
                                                 voiceMessageRecorder: recorder,
                                                 userIndicatorController: UserIndicatorControllerMock(),
                                                 appMediator: AppMediatorMock(.init()),
                                                 analyticsService: AnalyticsServiceMock(.init()),
                                                 emojiProvider: EmojiProvider(userSettings: .mock()),
                                                 linkMetadataProvider: LinkMetadataProvider(userSession: userSession),
                                                 timelineControllerFactory: TimelineControllerFactoryMock(.init()))
        
        await handler.sendCurrentVoiceMessage(inReplyToEventID: nil)
        #expect(counts == [1, 1])
        #expect(sends.count == 0, "The user was told that it failed.")
    }
    
    // MARK: A button that names its chat
    
    /// The sheet closes and the chat opens first, then the picture is prepared, and then the queue of the chat hangs.
    @Test(.timeLimit(.minutes(1)))
    func aPictureThatIsSentAtOnceIsCountedFromTheTap() async throws {
        let clientProxy = try await makeClientProxy()
        let handle = SendAttachmentJoinHandleSDKMock()
        handle.joinClosure = { [connection, hanging] in
            hanging.continuation.yield()
            for await _ in connection.stream { }
        }
        timeline.sendImageParamsThumbnailSourceImageInfoReturnValue = handle
        var routes = [AppRoute]()
        let assistant = WitlyAssistant.inert()
        let navigator = makeNavigator(assistant, clientProxy: clientProxy) { routes.append($0) }
        navigator.start()
        let file = try photo
        
        let button = Task { await WitlySendAtOnce.send(file, to: "!a:b", through: assistant.actions) }
        try await waitUntil { clientProxy.witlySends.count > 0 }
        #expect(routes.isEmpty, "Its chat isn't open yet.")
        #expect(await clientProxy.witlyUnsentMessageCount() == 1)
        
        try await waitUntil { !routes.isEmpty }
        #expect(WitlySendAtOnce.take([file]) == file)
        #expect(await clientProxy.witlyUnsentMessageCount() == 1)
        
        var countWhenPrepared: Int?
        let delivery = Task {
            await WitlySendAtOnce.deliver(file,
                                          to: TimelineProxy(timeline: timeline, kind: .live, witlySends: clientProxy.witlySends),
                                          preprocessor: MediaUploadingPreprocessor(userSettings: .mock()),
                                          userIndicatorController: UserIndicatorControllerMock()) {
                countWhenPrepared = clientProxy.witlySends.count
            }
        }
        for await _ in hanging.stream {
            break
        }
        #expect(countWhenPrepared == 1)
        #expect(await clientProxy.witlyUnsentMessageCount() == 1, "Not once more for its timeline.")
        
        connection.continuation.finish()
        await delivery.value
        await button.value
        #expect(timeline.sendImageParamsThumbnailSourceImageInfoCallsCount == 1)
        #expect(await clientProxy.witlyUnsentMessageCount() == 0)
    }
    
    /// Element's preview asks then, so nothing is sent by itself any more.
    @Test(.timeLimit(.minutes(1)))
    func aPictureWhoseChatDoesNotOpenInTimeIsNotCounted() async throws {
        let client = ClientProxyMock(.init())
        let assistant = WitlyAssistant.inert()
        let navigator = makeNavigator(assistant, clientProxy: client) { _ in }
        navigator.start()
        
        let file = URL(filePath: "/\(UUID().uuidString).jpg")
        let button = Task { await WitlySendAtOnce.send(file, to: "!a:b", through: assistant.actions, atMost: .seconds(2)) }
        try await waitUntil { client.witlySends.count == 1 }
        await button.value
        try await waitUntil { client.witlySends.count == 0 }
        #expect(WitlySendAtOnce.take([file]) == nil)
    }
    
    // MARK: Several chats
    
    @Test(.timeLimit(.minutes(1)))
    func textThatIsSharedToSeveralChatsIsCountedForEach() async {
        let client = ClientProxyMock(.init())
        let sends = client.witlySends
        timeline.sendMsgClosure = { [connection, hanging] _ in
            hanging.continuation.yield()
            for await _ in connection.stream { }
            return SendHandleSDKMock()
        }
        let room = JoinedRoomProxyMock(.init())
        room.timeline = TimelineProxy(timeline: timeline, kind: .live, witlySends: sends)
        client.roomForIdentifierClosure = { $0 == "left" ? nil : .joined(room) }
        
        let sharing = Task {
            await RoomSelectionScreenShareSender().send(text: "Hello", toRoomIDs: ["left", "one", "two"],
                                                        using: UserSessionMock(.init(clientProxy: client)))
        }
        for await _ in hanging.stream {
            break
        }
        #expect(sends.count == 2, "Without the chat that can't get it.")
        
        connection.continuation.finish()
        #expect(await sharing.value == 2)
        #expect(sends.count == 0)
    }
    
    @Test
    func everyForwardedMessageIsCountedForEveryChat() {
        let client = ClientProxyMock(.init())
        client.roomForIdentifierClosure = { .joined(JoinedRoomProxyMock(.init(id: $0))) }
        let contents = [RoomMessageEventContentWithoutRelationSDKMock(), RoomMessageEventContentWithoutRelationSDKMock()]
        let viewModel = MessageForwardingScreenViewModel(forwardingPayload: .init(ids: [], roomID: "1", contents: contents),
                                                         userSession: UserSessionMock(.init(clientProxy: client)),
                                                         roomSummaryProvider: RoomSummaryProviderMock(.init(state: .loaded(.mockRooms))),
                                                         userIndicatorController: UserIndicatorControllerMock())
        for roomID in ["2", "3", "4"] {
            viewModel.context.send(viewAction: .selectRoom(roomID: roomID))
        }
        viewModel.context.send(viewAction: .send)
        #expect(client.witlySends.count == 6)
    }
    
    // MARK: The counter
    
    @Test
    func whatWasAnnouncedIsNotCountedTwice() async {
        let sends = WitlySendsInProgress()
        let announcement = sends.announce(3)
        #expect(sends.count == 3)
        announcement.skip(1)
        #expect(sends.count == 2)
        
        // Something else goes out meanwhile.
        sends.start()
        #expect(sends.count == 3)
        sends.finish()
        
        await announcement.send {
            sends.start()
            #expect(sends.count == 2)
            sends.finish()
            #expect(sends.count == 1)
        }
        #expect(sends.count == 0, "What was not handed over isn't sent any more.")
        announcement.end()
        #expect(sends.count == 0)
    }
    
    // MARK: - Private
    
    private func resource(_ name: String) throws -> URL {
        try #require(Bundle(for: Self.self).url(forResource: name, withExtension: nil))
    }
    
    private func makeClientProxy() async throws -> ClientProxy {
        // The warning of `WitlyLogoutCheck` asks for it. As on a bad connection there is no answer, and nothing else is asked then.
        let encryption = EncryptionSDKMock(.init())
        encryption.isLastDeviceThrowableError = ClientSDKMock.MockError.generic
        client.encryptionReturnValue = encryption
        return try await ClientProxy(client: client, networkMonitor: NetworkMonitorMock(.init()),
                                     userSettings: .mock(), analyticsService: AnalyticsServiceMock(.init()))
    }
    
    private func makeNavigator(_ assistant: WitlyAssistant, clientProxy: ClientProxyProtocol,
                               openRoute: @escaping (AppRoute) -> Void) -> WitlyAssistantNavigator<Int> {
        WitlyAssistantNavigator(assistant: assistant,
                                userSession: UserSessionMock(.init(clientProxy: clientProxy)),
                                navigationTabCoordinator: NavigationTabCoordinator<Int>(),
                                userIndicatorController: UserIndicatorControllerMock(),
                                appMediator: AppMediatorMock(.init()),
                                diagnosticsURL: nil,
                                makeReport: nil,
                                openRoute: openRoute,
                                showCredits: { },
                                forceLogout: { })
    }
    
    private func makeViewModel(_ media: [URL], chats: Int = 1, isGallery: Bool = false,
                               clientProxy: ClientProxy) -> MediaUploadPreviewScreenViewModel {
        MediaUploadPreviewScreenViewModel(mediaURLs: media,
                                          caption: nil,
                                          title: nil,
                                          shouldShowCaptionWarning: false,
                                          galleryEnabled: isGallery,
                                          mediaUploadingPreprocessor: MediaUploadingPreprocessor(userSettings: .mock()),
                                          mediaSenders: (0..<chats).map { _ in
                                              TimelineProxy(timeline: timeline, kind: .live, witlySends: clientProxy.witlySends)
                                          },
                                          clientProxy: clientProxy,
                                          userIndicatorController: UserIndicatorControllerMock())
    }
}

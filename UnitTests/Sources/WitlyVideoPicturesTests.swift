//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import AVFoundation
@testable import ElementX
import Kingfisher
import MatrixRustSDK
import SwiftUI
import Testing

// swiftlint:disable large_tuple

/// Videos that came without a preview. The videos are the app's own test files.
struct WitlyVideoPicturesTests {
    private let mediaProvider = MediaProviderMock(.init())
    private let cache = ImageCache(name: "WitlyVideoPicturesTests-\(UUID().uuidString)")
    private let permission = Self.makePermission()
    
    init() throws {
        try load("landscape_test_video.mov")
    }
    
    // MARK: - The shape
    
    @Test("Without a preview a video has its own shape within limits, or is a square", arguments: [
        (nil, nil, CGSize(width: 200, height: 200)),
        (0, 0, CGSize(width: 200, height: 200)),
        (720, 1280, CGSize(width: 168.75, height: 300)),
        (1280, 960, CGSize(width: 400, height: 300)),
        // Small, very tall and very wide.
        (96, 128, CGSize(width: 225, height: 300)),
        (300, 2400, CGSize(width: 168.75, height: 300)),
        (2400, 300, CGSize(width: 600, height: 300))
    ] as [(UInt64?, UInt64?, CGSize)])
    func shape(width: UInt64?, height: UInt64?, expected: CGSize) throws {
        #expect(try video(width: width, height: height).content.witlyFrameSize == expected)
    }
    
    @Test("With a preview a video keeps the shape of the preview")
    func shapeWithPreview() throws {
        #expect(try video(hasPreview: true).content.witlyFrameSize == ThumbnailInfo.mockVideoThumbnail.size)
    }
    
    // MARK: - The picture
    
    @Test("A small video gets its first picture from its file, and is loaded once",
          arguments: [(nil, nil), (720, 1280), (300, 2400), (2400, 300)] as [(UInt64?, UInt64?)])
    func smallVideo(width: UInt64?, height: UInt64?) async throws {
        let pictures = makePictures()
        let video = try video(width: width, height: height)
        #expect(pictures.isWithoutPicture(video, hidesMedia: false))
        
        await pictures.load(video, from: mediaProvider, permission: permission)
        let picture = try #require(pictures.picture(for: video))
        #expect(max(picture.size.width, picture.size.height) <= WitlyVideoLimits.longestSide)
        #expect(!pictures.isWithoutPicture(video, hidesMedia: false))
        #expect(pictures.isWithoutPicture(video, hidesMedia: true), "With media hidden it doesn't show.")
        
        await pictures.load(video, from: mediaProvider, permission: permission)
        #expect(mediaProvider.loadFileFromSourceFilenameCallsCount == 1)
    }
    
    @Test("A video with a preview is never loaded")
    func videoWithPreview() async throws {
        let pictures = makePictures()
        let video = try video(hasPreview: true)
        await pictures.load(video, from: mediaProvider, permission: permission)
        #expect(!mediaProvider.loadFileFromSourceFilenameCalled)
        #expect(!pictures.isWithoutPicture(video, hidesMedia: false))
    }
    
    @Test("What is loaded depends on the size of the file and the connection", arguments: [
        (WitlyVideoLimits.largestFileOnWiFi, .wifi, true),
        (WitlyVideoLimits.largestFileOnWiFi + 1, .wifi, false),
        (WitlyVideoLimits.largestFileOnMobileData, .mobileData, true),
        (WitlyVideoLimits.largestFileOnMobileData + 1, .mobileData, false),
        (1, .saving, false),
        (0, .wifi, false),
        (nil, .wifi, false)
    ] as [(UInt?, WitlyVideoConnection, Bool)])
    func limits(fileSize: UInt?, connection: WitlyVideoConnection, isLoaded: Bool) async throws {
        let pictures = makePictures(connection: connection)
        let video = try video(fileSize: fileSize)
        await pictures.load(video, from: mediaProvider, permission: permission)
        #expect(mediaProvider.loadFileFromSourceFilenameCalled == isLoaded)
        #expect((pictures.picture(for: video) != nil) == isLoaded)
    }
    
    @Test("A broken file keeps the area and isn't loaded again")
    func brokenFile() async throws {
        try load("test_pdf.pdf")
        let pictures = makePictures()
        let video = try video()
        await pictures.load(video, from: mediaProvider, permission: permission)
        await pictures.load(video, from: mediaProvider, permission: permission)
        #expect(pictures.isWithoutPicture(video, hidesMedia: false))
        #expect(mediaProvider.loadFileFromSourceFilenameCallsCount == 1)
    }
    
    @Test("A download that failed isn't tried again for some minutes", arguments: [(Duration.seconds(300), 1), (.zero, 2)])
    func failedDownload(pauseAfterFailure: Duration, downloads: Int) async throws {
        mediaProvider.loadFileFromSourceFilenameClosure = { _, _ in .failure(.failedRetrievingFile) }
        let pictures = makePictures(pauseAfterFailure: pauseAfterFailure)
        let video = try video()
        await pictures.load(video, from: mediaProvider, permission: permission)
        await pictures.load(video, from: mediaProvider, permission: permission)
        #expect(mediaProvider.loadFileFromSourceFilenameCallsCount == downloads)
        #expect(pictures.isWithoutPicture(video, hidesMedia: false))
    }
    
    @Test("A video whose preview can't be loaded is as one without a preview")
    func brokenPreview() async throws {
        let pictures = makePictures()
        let (video, other) = try (video(hasPreview: true), video(id: "$other", hasPreview: true))
        pictures.previewFailed(of: video)
        #expect(pictures.hasBrokenPreview(video))
        #expect(pictures.isWithoutPicture(video, hidesMedia: false))
        #expect(!pictures.hasBrokenPreview(other))
        
        await pictures.load(video, from: mediaProvider, permission: permission)
        #expect(pictures.picture(for: video) != nil)
    }
    
    @Test("The preview is tried again after some minutes")
    func brokenPreviewLater() async throws {
        let pictures = makePictures(pauseAfterFailure: .milliseconds(50))
        let video = try video(hasPreview: true)
        pictures.previewFailed(of: video)
        #expect(pictures.hasBrokenPreview(video))
        
        let end = ContinuousClock.now + .seconds(10)
        while pictures.hasBrokenPreview(video), end > .now {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!pictures.hasBrokenPreview(video))
        #expect(!pictures.isWithoutPicture(video, hidesMedia: false))
    }
    
    @Test("A video file can't make the phone load what it refers to")
    func outsideReferences() throws {
        let url = try #require(file("landscape_test_video.mov").url)
        #expect(WitlyCreationMedia.asset(at: url).referenceRestrictions.contains([.forbidLocalReferenceToRemote, .forbidLocalReferenceToLocal]))
    }
    
    @Test("A video that is too large gets its picture once it is played")
    func playedVideo() async throws {
        let pictures = makePictures()
        let video = try video(fileSize: 50_000_000)
        await pictures.load(video, from: mediaProvider, permission: permission)
        #expect(pictures.picture(for: video) == nil)
        
        try await pictures.makePicture(from: file("landscape_test_video.mov"), for: video)
        #expect(pictures.picture(for: video) != nil)
        #expect(!mediaProvider.loadFileFromSourceFilenameCalled)
    }
    
    @Test("Videos are loaded one at a time")
    func severalVideos() async throws {
        let pictures = makePictures()
        let file = try file("landscape_test_video.mov")
        var (running, most) = (0, 0)
        mediaProvider.loadFileFromSourceFilenameClosure = { _, _ in
            running += 1
            most = max(most, running)
            // Time for the others to start, if they could.
            try? await Task.sleep(for: .milliseconds(20))
            running -= 1
            return .success(file)
        }
        let videos = try (0..<3).map { try video(id: "$\($0)") }
        let loading = videos.map { video in
            Task { await pictures.load(video, from: mediaProvider, permission: permission) }
        }
        for task in loading {
            await task.value
        }
        #expect(most == 1)
        #expect(videos.allSatisfy { pictures.picture(for: $0) != nil })
    }
    
    // MARK: - Deleted messages
    
    @Test("The picture goes with its message, and isn't made again")
    func deletedMessage() async throws {
        let pictures = makePictures()
        let (video, other) = try (video(), video(id: "$other"))
        await pictures.load(video, from: mediaProvider, permission: permission)
        await pictures.load(other, from: mediaProvider, permission: permission)
        #expect(cache.isCached(forKey: "witly-video-picture-$video"))
        
        pictures.forgetDeleted(in: [deleted(video), other])
        #expect(pictures.picture(for: video) == nil)
        #expect(!cache.isCached(forKey: "witly-video-picture-$video"))
        #expect(pictures.picture(for: other) != nil)
        
        try await pictures.makePicture(from: file("landscape_test_video.mov"), for: video)
        #expect(pictures.picture(for: video) == nil)
    }
    
    @Test("An open chat drops the picture of a deleted message")
    func deletedMessageInAChat() async throws {
        let video = try video(id: "$\(UUID().uuidString)")
        try await WitlyVideoPictures.shared.makePicture(from: file("landscape_test_video.mov"), for: video)
        #expect(WitlyVideoPictures.shared.picture(for: video) != nil)
        
        let chat = TimelineViewModel.mock(timelineController: TimelineControllerMock(.init(timelineItems: [deleted(video)])))
        #expect(chat.context.viewState.timelineState.itemViewStates.count == 1)
        #expect(WitlyVideoPictures.shared.picture(for: video) == nil)
    }
    
    // MARK: - Requests and blocked people
    
    @Test("Nothing is loaded in a request, from somebody who is blocked, or while that isn't known", arguments: [
        (WitlyBridgeNote(), [], true),
        (WitlyBridgeNote(isRequest: true), [], false),
        (WitlyBridgeNote(isBlocked: true), [], false),
        (nil, [], false),
        (WitlyBridgeNote(), ["@kofi:example.com"], false),
        (WitlyBridgeNote(), nil, false)
    ] as [(WitlyBridgeNote?, [String]?, Bool)])
    func requestsAndBlockedPeople(note: WitlyBridgeNote?, blockedUsers: [String]?, isLoaded: Bool) async throws {
        let permission = Self.makePermission(note: { note }, blockedUsers: { blockedUsers })
        try await makePictures().load(video(), from: mediaProvider, permission: permission)
        #expect(mediaProvider.loadFileFromSourceFilenameCalled == isLoaded)
    }
    
    @Test("A request that was accepted is asked about again, and somebody blocked later counts at once")
    func laterChanges() async {
        var (note, blockedUsers, questions) = (WitlyBridgeNote(isRequest: true), [String](), 0)
        let permission = Self.makePermission(note: {
            questions += 1
            return note
        }, blockedUsers: { blockedUsers })
        #expect(await !permission.allows("@kofi:example.com"))
        
        note.isRequest = false
        #expect(await permission.allows("@kofi:example.com"))
        #expect(await permission.allows("@kofi:example.com"))
        #expect(questions == 2, "Once accepted it stays so.")
        
        blockedUsers = ["@kofi:example.com"]
        #expect(await !permission.allows("@kofi:example.com"))
    }
    
    @Test("Several videos of a request ask the bridge once")
    func pauseBetweenQuestions() async {
        var questions = 0
        let permission = Self.makePermission(pause: .seconds(3600)) {
            questions += 1
            return WitlyBridgeNote(isRequest: true)
        }
        #expect(await !permission.allows("@kofi:example.com"))
        #expect(await !permission.allows("@kofi:example.com"))
        #expect(questions == 1)
    }
    
    // MARK: - Helpers
    
    private static func makePermission(pause: Duration = .zero, note: @escaping () -> WitlyBridgeNote? = { .init() },
                                       blockedUsers: @escaping () -> [String]? = { [] }) -> WitlyVideoPermission {
        WitlyVideoPermission(roomID: "!video:example.com", pause: pause, blockedUsers: blockedUsers) { note() }
    }
    
    private func makePictures(connection: WitlyVideoConnection = .wifi, pauseAfterFailure: Duration = .seconds(300)) -> WitlyVideoPictures {
        WitlyVideoPictures(cache: cache, pause: .zero, pauseAfterFailure: pauseAfterFailure) { connection }
    }
    
    private func load(_ name: String) throws {
        let file = try file(name)
        mediaProvider.loadFileFromSourceFilenameClosure = { _, _ in .success(file) }
    }
    
    private func file(_ name: String) throws -> MediaFileHandleProxy {
        try .unmanaged(url: #require(Bundle(for: BundleFinder.self).url(forResource: name, withExtension: nil)))
    }
    
    private final class BundleFinder { }
    
    private func video(id: String = "$video", width: UInt64? = nil, height: UInt64? = nil, fileSize: UInt? = 1_000_000, hasPreview: Bool = false) throws -> VideoRoomTimelineItem {
        let source = try MediaSourceProxy(url: #require(URL(string: "mxc://example.com/video")), mimeType: "video/quicktime")
        return .init(id: .event(uniqueID: .init(id), eventOrTransactionID: .eventID(id)), timestamp: .mock, isOutgoing: false, isEditable: false, canBeRepliedTo: true,
                     sender: .init(id: "@kofi:example.com"),
                     content: .init(filename: "karaoke.mov",
                                    videoInfo: .init(source: source.underlyingSource, duration: 0, width: width, height: height, mimeType: "video/quicktime", fileSize: fileSize),
                                    thumbnailSource: hasPreview ? .mockVideoThumbnail : nil,
                                    thumbnailInfo: hasPreview ? .mockVideoThumbnail : nil))
    }
    
    private func deleted(_ video: VideoRoomTimelineItem) -> RedactedRoomTimelineItem {
        .init(id: video.id, body: "", timestamp: video.timestamp, isOutgoing: false, isEditable: false, canBeRepliedTo: false, sender: video.sender)
    }
}

// swiftlint:enable large_tuple

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Kingfisher
import Network
import SwiftUI

/// What may be loaded without being asked, to show the first picture of a video that came without one.
nonisolated enum WitlyVideoLimits {
    /// In bytes.
    static let largestFileOnWiFi: UInt = 10_000_000
    /// In bytes, also for somebody else's hotspot.
    static let largestFileOnMobileData: UInt = 3_000_000
    /// Of the picture, in pixels.
    static let longestSide: CGFloat = 600
}

/// How freely data and battery can be used right now.
nonisolated enum WitlyVideoConnection {
    case wifi
    case mobileData
    /// Without a connection, or with Low Data Mode or Low Power Mode on.
    case saving
    
    /// Zero if nothing may be loaded.
    var largestFile: UInt {
        switch self {
        case .wifi: WitlyVideoLimits.largestFileOnWiFi
        case .mobileData: WitlyVideoLimits.largestFileOnMobileData
        case .saving: 0
        }
    }
    
    static func current() async -> Self {
        guard !ProcessInfo.processInfo.isLowPowerModeEnabled else { return .saving }
        for await path in NWPathMonitor() {
            guard path.status == .satisfied, !path.isConstrained else { return .saving }
            return path.isExpensive ? .mobileData : .wifi
        }
        return .saving
    }
}

/// Whether videos of a chat may be loaded without being asked: not in a request, and not from somebody who is blocked.
final class WitlyVideoPermission {
    private let roomID: String
    /// Nil as long as the list isn't known.
    private let blockedUsers: () -> [String]?
    /// Nil without an answer.
    private let readNote: () async -> WitlyBridgeNote?
    /// Before the bridge's note is read again, as every video on the screen asks.
    private let pause: Duration
    
    private var isAccepted = false
    private var refusedAt: ContinuousClock.Instant?
    
    init(roomID: String, pause: Duration = .seconds(30), blockedUsers: @escaping () -> [String]?, readNote: @escaping () async -> WitlyBridgeNote?) {
        self.roomID = roomID
        self.pause = pause
        self.blockedUsers = blockedUsers
        self.readNote = readNote
    }
    
    convenience init(roomID: String, clientProxy: ClientProxyProtocol) {
        self.init(roomID: roomID) {
            clientProxy.ignoredUsersPublisher.value
        } readNote: {
            await WitlyBlockBridge.current(clientProxy).notes([roomID])[roomID]
        }
    }
    
    func allows(_ senderID: String) async -> Bool {
        guard !isBlocked(senderID) else { return false }
        if !isAccepted {
            if let refusedAt, refusedAt.duration(to: .now) < pause { return false }
            // Without an answer it could be a request.
            let note = await readNote()
            isAccepted = note.map { !$0.isRequest && !$0.isBlocked } ?? false
            refusedAt = isAccepted ? nil : .now
        }
        return isAccepted && !isBlocked(senderID)
    }
    
    private func isBlocked(_ senderID: String) -> Bool {
        blockedUsers()?.contains(senderID) != false || WitlyOpenBlocks.blocks.contains(roomID)
    }
}

/// The first pictures of videos that came without one, made on the phone from the video itself.
///
/// They are only in memory, with the other pictures of the chats. The video comes through the SDK, which decrypts it on the phone
/// and keeps it with all other media.
@Observable final class WitlyVideoPictures {
    static let shared = WitlyVideoPictures()
    
    /// By event ID. The cache can have dropped a picture since.
    private var made: Set<String> = []
    /// By event ID, of videos whose preview couldn't be loaded lately.
    private var brokenPreviews: Set<String> = []
    @ObservationIgnored private var failedAt: [String: ContinuousClock.Instant] = [:]
    @ObservationIgnored private var broken: Set<String> = []
    @ObservationIgnored private var deleted: Set<String> = []
    @ObservationIgnored private var newestTask: Task<Void, Never>?
    
    @ObservationIgnored private let cache: ImageCache
    /// So that scrolling past a video loads nothing.
    @ObservationIgnored private let pause: Duration
    /// After a download that failed, also of a preview.
    @ObservationIgnored private let pauseAfterFailure: Duration
    @ObservationIgnored private let connection: () async -> WitlyVideoConnection
    
    init(cache: ImageCache = .onlyInMemory, pause: Duration = .milliseconds(300), pauseAfterFailure: Duration = .seconds(300),
         connection: @escaping () async -> WitlyVideoConnection = { await WitlyVideoConnection.current() }) {
        self.cache = cache
        self.pause = pause
        self.pauseAfterFailure = pauseAfterFailure
        self.connection = connection
    }
    
    func picture(for item: VideoRoomTimelineItem) -> UIImage? {
        guard let eventID = item.id.eventID, made.contains(eventID) else { return nil }
        return cache.retrieveImageInMemoryCache(forKey: Self.key(eventID), options: nil)
    }
    
    /// Whether a video has nothing to show but the calm area with the play button.
    func isWithoutPicture(_ item: EventBasedTimelineItemProtocol, hidesMedia: Bool) -> Bool {
        guard let video = item as? VideoRoomTimelineItem, hasNoPreview(video) else { return false }
        return hidesMedia || picture(for: video) == nil
    }
    
    /// Whether it has to do without the preview that it came with.
    func hasBrokenPreview(_ item: VideoRoomTimelineItem) -> Bool {
        item.id.eventID.map(brokenPreviews.contains) ?? false
    }
    
    /// For some minutes the video counts as one that came without a preview. Then a row on the screen loads the preview again.
    func previewFailed(of item: VideoRoomTimelineItem) {
        // One that is still being sent gets another address.
        guard let eventID = item.id.eventID, brokenPreviews.insert(eventID).inserted else { return }
        Task { [weak self, pauseAfterFailure] in
            try? await Task.sleep(for: pauseAfterFailure)
            self?.brokenPreviews.remove(eventID)
        }
    }
    
    /// Loads the video if that is allowed and it is small enough, one at a time. Cancel it once the video is off the screen.
    func load(_ item: VideoRoomTimelineItem, from mediaProvider: MediaProviderProtocol, permission: WitlyVideoPermission) async {
        guard isMissing(for: item) else { return }
        try? await Task.sleep(for: pause)
        guard !Task.isCancelled else { return }
        
        let previous = newestTask
        let task = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await loadNow(item, from: mediaProvider, permission: permission)
        }
        newestTask = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }
    
    /// Also for a video that is too large to be loaded without being asked, once somebody plays it.
    func makePicture(from file: MediaFileHandleProxy, for item: VideoRoomTimelineItem) async {
        guard isMissing(for: item), let eventID = item.id.eventID, let url = file.url else { return }
        let picture = await WitlyCreationMedia.firstFrame(ofVideoAt: url, longestSide: WitlyVideoLimits.longestSide)
        // The SDK deletes the decrypted file with its handle.
        withExtendedLifetime(file) { }
        // The message may have been deleted meanwhile.
        guard !Task.isCancelled, !deleted.contains(eventID) else { return }
        if let picture {
            keep(picture, for: eventID)
        } else {
            broken.insert(eventID)
        }
    }
    
    /// Drops the pictures of messages that are deleted by now.
    func forgetDeleted(in items: [RoomTimelineItemProtocol]) {
        for case let item as RedactedRoomTimelineItem in items {
            guard let eventID = item.id.eventID, deleted.insert(eventID).inserted, made.contains(eventID) else { continue }
            made.remove(eventID)
            cache.removeImage(forKey: Self.key(eventID))
        }
    }
    
    // MARK: - Private
    
    private static func key(_ eventID: String) -> String {
        "witly-video-picture-\(eventID)"
    }
    
    private func hasNoPreview(_ item: VideoRoomTimelineItem) -> Bool {
        item.content.thumbnailSource == nil || hasBrokenPreview(item)
    }
    
    private func isMissing(for item: VideoRoomTimelineItem) -> Bool {
        guard let eventID = item.id.eventID, hasNoPreview(item) else { return false }
        return !broken.contains(eventID) && !deleted.contains(eventID) && picture(for: item) == nil
    }
    
    private func loadNow(_ item: VideoRoomTimelineItem, from mediaProvider: MediaProviderProtocol, permission: WitlyVideoPermission) async {
        guard isMissing(for: item), let eventID = item.id.eventID, let fileSize = item.content.videoInfo.fileSize, fileSize > 0,
              failedAt[eventID].map({ $0.duration(to: .now) >= pauseAfterFailure }) ?? true,
              await fileSize <= connection().largestFile,
              await permission.allows(item.sender.id),
              !Task.isCancelled else { return }
        switch await mediaProvider.loadFileFromSource(item.content.videoInfo.source, filename: item.content.filename) {
        case .success(let file):
            await makePicture(from: file, for: item)
        case .failure:
            // Scrolled away isn't failed.
            guard !Task.isCancelled else { return }
            failedAt[eventID] = .now
        }
    }
    
    private func keep(_ picture: UIImage, for eventID: String) {
        // Kingfisher's own five minutes would take it away from a chat that stays open. Each look at it starts the hour again.
        cache.store(picture, forKey: Self.key(eventID), options: .init([.memoryCacheExpiration(.seconds(3600))]), toDisk: false)
        made.insert(eventID)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import ImageIO
import Photos
import SwiftUI
import UniformTypeIdentifiers

/// Whether iOS lets Witly look at the user's photos.
nonisolated enum WitlyPhotoAccess {
    case notAsked
    case full
    /// Only those that the user picked. iOS itself offers to change them.
    case limited
    case denied
    /// By Screen Time, or by who manages the iPhone.
    case restricted
    
    var isAllowed: Bool {
        self == .full || self == .limited
    }
    
    init(_ status: PHAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notAsked
        case .authorized: self = .full
        case .limited: self = .limited
        case .restricted: self = .restricted
        case .denied: self = .denied
        @unknown default: self = .denied
        }
    }
}

/// What iOS asks before Witly adds the first picture to the user's photos. It is another question than the one about looking at them.
struct WitlyAddPhotosQuestion {
    /// iOS hasn't asked it yet.
    let isAhead: () -> Bool
    /// Returns whether the user said yes.
    let ask: () async -> Bool
    
    static let device = Self {
        WitlyPhotoAccess(PHPhotoLibrary.authorizationStatus(for: .addOnly)) == .notAsked
    } ask: {
        await WitlyPhotoAccess(PHPhotoLibrary.requestAuthorization(for: .addOnly)).isAllowed
    }
}

nonisolated struct WitlyRecentPhoto: Identifiable, Equatable {
    let id: String
    let date: Date?
}

/// A whole photo, as it goes on to be looked at and sent.
nonisolated struct WitlyPhotoFile {
    /// Without an extension.
    let name: String
    let type: UTType
    let data: Data
    
    /// What every app that Witly bridges takes. The iPhone's own HEIC isn't among them, and Element sends a photo as it is once
    /// "Optimise photo upload quality" is off.
    private static let typesThatArrive: [UTType] = [.jpeg, .png, .gif, .webP]
    
    /// Anything else becomes a JPEG in its full size. Not on the main thread, as that takes a moment.
    @concurrent static func thatArrives(name: String, type: UTType, data: Data) async throws -> Self {
        if typesThatArrive.contains(where: { type.conforms(to: $0) }) {
            return .init(name: name, type: type, data: data)
        }
        let jpeg = NSMutableData()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let destination = CGImageDestinationCreateWithData(jpeg as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // This takes along which way up it is.
        CGImageDestinationAddImageFromSource(destination, source, CGImageSourceGetPrimaryImageIndex(source),
                                             [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return .init(name: name, type: .jpeg, data: jpeg as Data)
    }
    
    /// In the form that a pasted photo has.
    var provider: NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = name
        provider.registerDataRepresentation(for: type, visibility: .ownProcess) { [data] completion in
            completion(data, nil)
            return nil
        }
        return provider
    }
}

/// The photos on the iPhone, as far as the + menu needs them.
protocol WitlyPhotoLibraryProtocol: AnyObject {
    var access: WitlyPhotoAccess { get }
    /// Shows the question of iOS, which it asks only once.
    func askForAccess() async -> WitlyPhotoAccess
    /// The newest first.
    func newest(_ count: Int) async -> [WitlyRecentPhoto]
    /// Something small at once, and then a sharper one. `size` is in pixels.
    func pictures(of photo: WitlyRecentPhoto, size: CGSize) -> AsyncStream<UIImage>
    /// The whole photo, from iCloud if it isn't on the iPhone. Stops when the task is cancelled.
    func file(of photo: WitlyRecentPhoto) async throws -> WitlyPhotoFile
    /// Whenever something about the photos changed, such as which ones Witly may see.
    func changes() -> AsyncStream<Void>
}

/// What the strip of recent photos shows. It lives as long as the open + menu: nothing is kept, sent or logged.
@Observable
final class WitlyRecentPhotos {
    enum State: Equatable {
        /// Until iOS has asked and the photos are read.
        case waiting
        case photos([WitlyRecentPhoto])
        /// Witly may not look at them.
        case off
    }
    
    static let count = 30
    
    private(set) var state = State.waiting
    /// The tapped photo, once reading it takes so long that the user should see it and can stop it.
    private(set) var slowID: WitlyRecentPhoto.ID?
    /// The tapped photo couldn't be read.
    var hasFailed = false
    @ObservationIgnored let library: WitlyPhotoLibraryProtocol
    @ObservationIgnored private var isAsking = false
    @ObservationIgnored private var readingID: WitlyRecentPhoto.ID?
    @ObservationIgnored private(set) var reading: Task<Void, Never>?
    @ObservationIgnored private(set) var patience: Task<Void, Never>?
    private let slowAfter: Duration
    
    init(library: WitlyPhotoLibraryProtocol, slowAfter: Duration = .milliseconds(500)) {
        self.library = library
        self.slowAfter = slowAfter
    }
    
    /// Asks for access if iOS hasn't yet, and then follows the photos until the menu closes.
    func load() async {
        if library.access == .notAsked {
            isAsking = true
            _ = await library.askForAccess()
            isAsking = false
        }
        await refresh()
        guard library.access.isAllowed else { return }
        for await _ in library.changes() {
            await refresh()
        }
    }
    
    /// Also when the user comes back from Settings.
    func refresh() async {
        guard !isAsking else { return }
        if library.access.isAllowed {
            let newest = await library.newest(Self.count)
            state = .photos(newest)
            // Its tile is gone, and with it the way to stop.
            if let readingID, !newest.contains(where: { $0.id == readingID }) {
                stopReading()
            }
        } else {
            state = .off
            stopReading()
        }
    }
    
    /// Reads the photo, which can take long if it is only in iCloud. Another tap on it then stops that, and a tap on another photo
    /// reads that one instead.
    func tap(_ photo: WitlyRecentPhoto, onRead: @escaping (WitlyPhotoFile) -> Void) {
        guard photo.id != readingID else {
            // Before the user can see that it takes long, it is only a quick second tap.
            if slowID != nil {
                stopReading()
            }
            return
        }
        stopReading()
        readingID = photo.id
        patience = Task {
            try? await Task.sleep(for: slowAfter)
            guard !Task.isCancelled else { return }
            slowID = photo.id
        }
        reading = Task {
            do {
                let file = try await library.file(of: photo)
                guard !Task.isCancelled else { return }
                stopReading()
                onRead(file)
            } catch {
                guard !Task.isCancelled else { return }
                stopReading()
                hasFailed = true
            }
        }
    }
    
    /// Also when the menu closes.
    func stopReading() {
        reading?.cancel()
        patience?.cancel()
        readingID = nil
        slowID = nil
    }
}

// MARK: - The iPhone's photos

final class WitlyPhotoLibrary: WitlyPhotoLibraryProtocol {
    private var assets = [String: PHAsset]()
    
    var access: WitlyPhotoAccess {
        .init(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }
    
    func askForAccess() async -> WitlyPhotoAccess {
        await .init(PHPhotoLibrary.requestAuthorization(for: .readWrite))
    }
    
    func newest(_ count: Int) async -> [WitlyRecentPhoto] {
        let newest = await Self.newestAssets(count)
        assets = Dictionary(newest.map { ($0.localIdentifier, $0) }) { first, _ in first }
        return newest.map { .init(id: $0.localIdentifier, date: $0.creationDate) }
    }
    
    func pictures(of photo: WitlyRecentPhoto, size: CGSize) -> AsyncStream<UIImage> {
        let asset = assets[photo.id]
        return AsyncStream { continuation in
            guard let asset else {
                continuation.finish()
                return
            }
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.resizeMode = .fast
            // A small one is always on the iPhone, so there is nothing to get from iCloud.
            options.isNetworkAccessAllowed = false
            // @Sendable so that it doesn't inherit MainActor isolation.
            let request = PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFill,
                                                                options: options) { @Sendable image, info in
                if let image {
                    continuation.yield(image)
                }
                if info?[PHImageResultIsDegradedKey] as? Bool != true {
                    continuation.finish()
                }
            }
            continuation.onTermination = { _ in PHImageManager.default().cancelImageRequest(request) }
        }
    }
    
    func file(of photo: WitlyRecentPhoto) async throws -> WitlyPhotoFile {
        guard let asset = assets[photo.id] else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try await Self.file(of: asset)
    }
    
    func changes() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let observer = WitlyPhotoLibraryObserver { continuation.yield() }
            PHPhotoLibrary.shared().register(observer)
            continuation.onTermination = { _ in PHPhotoLibrary.shared().unregisterChangeObserver(observer) }
        }
    }
    
    /// Not on the main thread, as a library can be large. Without videos, which would first have to be read as a whole.
    @concurrent private static func newestAssets(_ count: Int) async -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: #keyPath(PHAsset.creationDate), ascending: false)]
        options.fetchLimit = count
        let result = PHAsset.fetchAssets(with: .image, options: options)
        return result.objects(at: IndexSet(integersIn: 0..<result.count))
    }
    
    @concurrent private static func file(of asset: PHAsset) async throws -> WitlyPhotoFile {
        guard let resource = resource(of: asset), let type = UTType(resource.uniformTypeIdentifier) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let name = (resource.originalFilename as NSString).deletingPathExtension
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        let parts = AsyncThrowingStream<Data, Error> { continuation in
            let request = PHAssetResourceManager.default().requestData(for: resource, options: options) { @Sendable part in
                // A copy, as PhotoKit keeps its own only until this returns.
                continuation.yield(Data([UInt8](part)))
            } completionHandler: { @Sendable error in
                continuation.finish(throwing: error)
            }
            continuation.onTermination = { termination in
                if case .cancelled = termination {
                    PHAssetResourceManager.default().cancelDataRequest(request)
                }
            }
        }
        var data = Data()
        for try await part in parts {
            data.append(part)
        }
        // Being cancelled ends the parts without an error.
        try Task.checkCancellation()
        return try await WitlyPhotoFile.thatArrives(name: name, type: type, data: data)
    }
    
    /// As the user sees it in Photos: with the changes that they made to it.
    private nonisolated static func resource(of asset: PHAsset) -> PHAssetResource? {
        let resources = PHAssetResource.assetResources(for: asset)
        return resources.first { $0.type == .fullSizePhoto } ?? resources.first { $0.type == .photo }
    }
}

private final nonisolated class WitlyPhotoLibraryObserver: NSObject, PHPhotoLibraryChangeObserver, Sendable {
    private let onChange: @Sendable () -> Void
    
    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
    }
    
    func photoLibraryDidChange(_ changeInstance: PHChange) {
        onChange()
    }
}

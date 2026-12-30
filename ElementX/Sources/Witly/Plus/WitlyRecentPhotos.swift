//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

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

nonisolated struct WitlyRecentPhoto: Identifiable, Equatable {
    let id: String
    let date: Date?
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
    /// The whole photo. It is only read once somebody loads it.
    func file(of photo: WitlyRecentPhoto) -> NSItemProvider?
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
    @ObservationIgnored let library: WitlyPhotoLibraryProtocol
    @ObservationIgnored private var isAsking = false
    
    init(library: WitlyPhotoLibraryProtocol) {
        self.library = library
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
            state = await .photos(library.newest(Self.count))
        } else {
            state = .off
        }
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
    
    func file(of photo: WitlyRecentPhoto) -> NSItemProvider? {
        guard let asset = assets[photo.id], let resource = Self.resource(of: asset),
              let type = UTType(resource.uniformTypeIdentifier) else { return nil }
        let provider = NSItemProvider()
        provider.suggestedName = (resource.originalFilename as NSString).deletingPathExtension
        provider.registerDataRepresentation(for: type, visibility: .ownProcess) { completion in
            // Looked up again, as only the asset may cross threads.
            guard let resource = Self.resource(of: asset) else {
                completion(nil, CocoaError(.fileNoSuchFile))
                return nil
            }
            let options = PHAssetResourceRequestOptions()
            options.isNetworkAccessAllowed = true
            var data = Data()
            PHAssetResourceManager.default().requestData(for: resource, options: options) { data.append($0) } completionHandler: { error in
                completion(error == nil ? data : nil, error)
            }
            return nil
        }
        return provider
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

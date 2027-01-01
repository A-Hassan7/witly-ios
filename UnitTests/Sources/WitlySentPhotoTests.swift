//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// While a message is sent its picture has an address on the phone, which is gone once the upload has ended. Its view stays the same.
struct WitlySentPhotoTests {
    private let mediaProvider = MediaProviderMock()
    private let shown = Shown()
    
    /// The first one can also still be loading then.
    @Test("A picture that wasn't loaded before it was sent comes from its new address",
          arguments: [("image/jpeg", false), ("image/jpeg", true), ("image/gif", false)])
    func comesFromTheNewAddress(mimeType: String, isStillLoading: Bool) async throws {
        let (local, sent) = try (source("send-queue.localhost", mimeType), source("example.com", mimeType))
        load { $0 == sent ? Self.picture : nil } waits: { $0 == local && isStillLoading }
        
        let (window, controller) = try open(local)
        defer { window.isHidden = true }
        try await waitUntil { asked.contains(local) }
        #expect(!shown.isPicture)
        
        controller.rootView = image(sent)
        try await waitUntil { asked == [local, sent] }
        try await waitUntil { shown.isPicture }
    }
    
    @Test("A picture that shows already stays, and isn't loaded again")
    func staysWhenSent() async throws {
        let (local, sent) = try (source("send-queue.localhost", "image/jpeg"), source("example.com", "image/jpeg"))
        load { $0 == local ? Self.picture : nil }
        
        let (window, controller) = try open(local)
        defer { window.isHidden = true }
        try await waitUntil { shown.isPicture }
        
        shown.isPlaceholder = false
        controller.rootView = image(sent)
        try await Task.sleep(for: .milliseconds(300))
        #expect(!shown.isPlaceholder)
        #expect(asked == [local])
    }
    
    // MARK: - Helpers
    
    /// What the view has drawn so far.
    private final class Shown {
        var isPicture = false
        var isPlaceholder = false
    }
    
    private static let picture = UIGraphicsImageRenderer(size: .init(width: 40, height: 30)).image { context in
        UIColor.red.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
    }
    
    /// In their order, whether as a picture or as the data of a GIF.
    private var asked: [MediaSourceProxy] {
        mediaProvider.loadImageRetryingOnReconnectionSizeReceivedInvocations.map(\.source) + mediaProvider.loadImageDataFromSourceReceivedInvocations
    }
    
    private func source(_ host: String, _ mimeType: String) throws -> MediaSourceProxy {
        try MediaSourceProxy(url: #require(URL(string: "mxc://\(host)/photo")), mimeType: mimeType)
    }
    
    private func load(_ picture: @escaping (MediaSourceProxy) -> UIImage?, waits: @escaping (MediaSourceProxy) -> Bool = { _ in false }) {
        mediaProvider.imageFromSourceSizeClosure = { _, _ in nil }
        mediaProvider.loadImageRetryingOnReconnectionSizeClosure = { source, _ in
            let (image, isWaiting) = (picture(source), waits(source))
            return Task {
                if isWaiting {
                    try await Task.sleep(for: .seconds(60))
                }
                guard let image else { throw MediaProviderError.failedRetrievingImage }
                return image
            }
        }
        mediaProvider.loadImageDataFromSourceClosure = { source in
            guard let image = picture(source) else { return .failure(.failedRetrievingImage) }
            return .success(WitlyMadeUp.gif([image, image]))
        }
    }
    
    private func image(_ source: MediaSourceProxy) -> AnyView {
        AnyView(LoadableImage(mediaSource: source, mediaType: .timelineItem(uniqueID: .init("sent")), mediaProvider: mediaProvider) { picture in
            shown.isPicture = true
            return picture
        } placeholder: {
            shown.isPlaceholder = true
            return Color.gray
        })
    }
    
    private func open(_ source: MediaSourceProxy) throws -> (UIWindow, UIHostingController<AnyView>) {
        let window = try UIWindow(windowScene: #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        let controller = UIHostingController(rootView: image(source))
        window.rootViewController = controller
        window.isHidden = false
        return (window, controller)
    }
    
    /// A failure is reported where it was called, so that it says which step didn't come.
    private func waitUntil(_ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition(), sourceLocation: sourceLocation)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import ImageIO
import UIKit

protocol WitlyAskThumbnailLoaderProtocol {
    func thumbnail(at url: URL) async -> UIImage?
}

/// Loads the thumbnail of a picture that was found: over https, without cookies, and nothing is written to disk.
struct WitlyAskThumbnailLoader: WitlyAskThumbnailLoaderProtocol {
    private nonisolated static let maxBytes = 4_000_000
    private nonisolated static let maxPixels = 400
    
    static let configuration: URLSessionConfiguration = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 10
        return configuration
    }()
    
    private let session: URLSession
    
    /// - Parameter configuration: another one only for tests.
    init(configuration: URLSessionConfiguration = Self.configuration) {
        session = URLSession(configuration: configuration, delegate: HTTPSOnly(), delegateQueue: nil)
    }
    
    func thumbnail(at url: URL) async -> UIImage? {
        guard url.scheme?.lowercased() == "https",
              let (bytes, response) = try? await session.bytes(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              response.expectedContentLength <= Self.maxBytes else { return nil }
        return await Self.image(from: bytes)
    }
    
    @concurrent
    private static func image(from bytes: URLSession.AsyncBytes) async -> UIImage? {
        var data = Data()
        do {
            for try await byte in bytes {
                data.append(byte)
                // Not every server says how much is coming.
                guard data.count <= maxBytes else { return nil }
            }
        } catch {
            return nil
        }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: maxPixels] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: image)
    }
    
    /// A redirect mustn't lead away from https. With a completion handler, as the compiler (Swift 6.4) crashes on the async form.
    private final nonisolated class HTTPSOnly: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(request.url?.scheme?.lowercased() == "https" ? request : nil)
        }
    }
}

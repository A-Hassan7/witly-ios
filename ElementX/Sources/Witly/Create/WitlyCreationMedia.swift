//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import AVFoundation
import CoreImage
import SwiftUI

/// Works on the files of finished images and videos.
nonisolated enum WitlyCreationMedia {
    /// - Parameters:
    ///   - url: the file of the video.
    ///   - longestSide: of the picture, in pixels. Zero for the size of the video.
    @concurrent
    static func firstFrame(ofVideoAt url: URL, longestSide: CGFloat = 0) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: asset(at: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: longestSide, height: longestSide)
        guard let frame = try? await generator.image(at: .zero).image else { return nil }
        return UIImage(cgImage: frame)
    }
    
    /// A received file is opened without a tap, so it must not make the phone load anything else that it names.
    static func asset(at url: URL) -> AVURLAsset {
        AVURLAsset(url: url, options: [AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue])
    }
    
    static func duration(ofVideoAt url: URL) async -> Duration? {
        guard let time = try? await AVURLAsset(url: url).load(.duration), time.isNumeric else { return nil }
        return .seconds(time.seconds)
    }
    
    /// A copy with the "Made with AI" mark drawn into it, to save or send. It stays with the picture wherever it goes.
    static func markedCopy(of url: URL, kind: WitlyCreationKind, label: String, files: WitlyCreationFiles = .shared) async throws -> URL {
        let round = files.round
        let folder = files.markedCopies.appending(component: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        switch kind {
        case .image, .meme:
            let output = folder.appending(component: "Witly image.jpg")
            try await markImage(at: url, label: label, output: output)
            return try files.keep(output, from: round)
        case .video:
            let output = folder.appending(component: "Witly video.mp4")
            try await markVideo(at: url, label: label, output: output)
            return try files.keep(output, from: round)
        }
    }
    
    // MARK: - Private
    
    @concurrent
    private static func markImage(at url: URL, label: String, output: URL) async throws {
        guard let image = UIImage(contentsOfFile: url.path()) else { throw WitlyCreationProblem.failed }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let marked = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.92) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
            let mark = mark(label, for: size)
            mark.draw(at: markOrigin(of: mark.size, in: size))
        }
        try marked.write(to: output, options: .completeFileProtection)
    }
    
    private static func markVideo(at url: URL, label: String, output: URL) async throws {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first,
              let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw WitlyCreationProblem.failed
        }
        let (naturalSize, transform) = try await track.load(.naturalSize, .preferredTransform)
        let transformed = naturalSize.applying(transform)
        let size = CGSize(width: abs(transformed.width), height: abs(transformed.height))
        
        let mark = mark(label, for: size)
        guard let markImage = CIImage(image: mark) else { throw WitlyCreationProblem.failed }
        // Core Image counts from the bottom.
        let origin = markOrigin(of: mark.size, in: size)
        let placedMark = markImage.transformed(by: .init(translationX: origin.x, y: size.height - origin.y - mark.size.height))
        
        session.videoComposition = try await AVMutableVideoComposition.videoComposition(with: asset) { request in
            request.finish(with: placedMark.composited(over: request.sourceImage), context: nil)
        }
        try await session.export(to: output, as: .mp4)
    }
    
    private static func markOrigin(of mark: CGSize, in size: CGSize) -> CGPoint {
        let margin = min(size.width, size.height) * 0.03
        return CGPoint(x: margin, y: size.height - mark.height - margin)
    }
    
    /// White text on a dark capsule, sized to the picture.
    private static func mark(_ label: String, for size: CGSize) -> UIImage {
        let fontSize = max(min(size.width, size.height) * 0.032, 11)
        let text = NSAttributedString(string: label, attributes: [.font: UIFont.systemFont(ofSize: fontSize, weight: .semibold),
                                                                  .foregroundColor: UIColor.white])
        let textSize = text.size()
        let markSize = CGSize(width: (textSize.width + fontSize * 1.4).rounded(.up), height: (textSize.height + fontSize * 0.7).rounded(.up))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: markSize, format: format).image { _ in
            UIColor.black.withAlphaComponent(0.55).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: markSize), cornerRadius: markSize.height / 2).fill()
            text.draw(at: CGPoint(x: (markSize.width - textSize.width) / 2, y: (markSize.height - textSize.height) / 2))
        }
    }
}

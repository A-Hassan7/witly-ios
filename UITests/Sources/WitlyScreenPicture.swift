//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import XCTest

/// The pixels of a screenshot of the phone, one for each point, as the user sees them, also on its side.
struct WitlyScreenPicture {
    let width: Int
    let height: Int
    private let pixels: [UInt32]
    
    init?(_ image: UIImage, orientation: UIDeviceOrientation) {
        let width = Int(image.size.width)
        let height = Int(image.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // The picture may say how it is turned.
        let upright = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }
        guard let cgImage = upright.cgImage else { return nil }
        var pixels = [UInt32](repeating: 0, count: width * height)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cgImage, in: .init(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isDrawn else { return nil }
        guard orientation.isLandscape, width < height else {
            self.width = width
            self.height = height
            self.pixels = pixels
            return
        }
        // It is as the upright phone has it. With its top at the left, the phone's right side is up, and the other way round.
        let isTopLeft = orientation == .landscapeLeft
        self.width = height
        self.height = width
        self.pixels = (0..<width).flatMap { y in
            (0..<height).map { x in
                isTopLeft ? pixels[x * width + width - 1 - y] : pixels[(height - 1 - x) * width + y]
            }
        }
    }
    
    /// In a column, as a drawing can be at one of its places.
    /// - Parameter range: parts of the height.
    func mostCommon(x: Int, y range: ClosedRange<Double>) -> UInt32? {
        let rows = Int(range.lowerBound * Double(height))...Int(range.upperBound * Double(height))
        return Dictionary(grouping: rows.map { pixels[$0 * width + x] }) { $0 }.max { $0.value.count < $1.value.count }?.key
    }
    
    @MainActor static func now(_ orientation: UIDeviceOrientation) throws -> Self {
        try XCTUnwrap(Self(XCUIScreen.main.screenshot().image, orientation: orientation))
    }
    
    /// How much of a place looks clearly different in another picture of the same size, from 0 to 1.
    func difference(to other: Self, in place: CGRect) -> Double {
        let area = place.intersection(.init(x: 0, y: 0, width: width, height: height)).integral
        guard other.width == width, other.height == height, !area.isEmpty else { return 1 }
        let places = (Int(area.minY)..<min(height, Int(area.maxY))).flatMap { y in (Int(area.minX)..<min(width, Int(area.maxX))).map { y * width + $0 } }
        let changed = places.filter { place in
            [0, 8, 16].contains { abs(Int(pixels[place] >> $0 & 255) - Int(other.pixels[place] >> $0 & 255)) > 24 }
        }
        return Double(changed.count) / Double(places.count)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// The wallpaper of a chat on an iPhone on its side, where the list of messages ends at the safe area and the wallpaper doesn't.
@MainActor
struct WitlyWallpaperTests {
    /// The list has its own wallpaper, over the one behind it, so a drawing must not be cut where the list starts.
    @Test(arguments: [62.0, 59, 0, 132, 150])
    func theDrawingsGoOnBesideTheList(side: CGFloat) throws {
        let list = try pixels(of: WitlyWallpaper(), width: 300)
        let wide = try pixels(of: WitlyWallpaper(start: side), width: 300 + side, from: side, to: 300 + side)
        #expect(isSame(list, wide))
        #expect(Set(list).count > 1, "There are drawings.")
        guard side > 40 else { return }
        let beside = try pixels(of: WitlyWallpaper(start: side), width: 300 + side, from: 0, to: side)
        #expect(Set(beside).count > 1, "There are drawings beside the list too.")
    }
    
    @Test
    func theFirstDrawingStartsAtTheEdgeOrBeforeIt() {
        #expect(WitlyWallpaper.firstColumn(start: 0) == 0)
        #expect(WitlyWallpaper.firstColumn(start: 62) == -70)
        #expect(WitlyWallpaper.firstColumn(start: 132) == 0)
        #expect(WitlyWallpaper.firstColumn(start: 150) == -114)
    }
    
    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func itGoesToAllEdgesButTheTop(direction: LayoutDirection) async throws {
        let image = try await imageOnItsSide(direction: direction)
        #expect(try isWall(in: image, x: 2, y: 150), "behind the camera")
        #expect(try isWall(in: image, x: 397, y: 150), "on the other side")
        #expect(try isWall(in: image, x: 200, y: 298), "below the list")
        #expect(try !isWall(in: image, x: 200, y: 20), "The bar at the top has the page behind it.")
    }
    
    /// Such a list can be a part of the safe area. It isn't for the wallpaper.
    @Test
    func itStopsAtAListOfChatsBesideIt() {
        #expect(WitlyWideBackground.side(62) == 62)
        #expect(WitlyWideBackground.side(0) == 0)
        #expect(WitlyWideBackground.side(320) == 0)
    }
    
    // MARK: - Helpers
    
    /// But for what rounding makes of an edge.
    private func isSame(_ one: [UInt32], _ other: [UInt32]) -> Bool {
        one.count == other.count && zip(one, other).allSatisfy { one, other in
            [0, 8, 16].allSatisfy { shift in abs(Int(one >> shift & 0xFF) - Int(other >> shift & 0xFF)) <= 2 }
        }
    }
    
    /// A window of 400 by 300 with what iOS keeps free on an iPhone on its side.
    private func imageOnItsSide(direction: LayoutDirection) async throws -> CGImage {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = .init(x: 0, y: 0, width: 400, height: 300)
        let content = Color.clear
            .background { WitlyWideBackground(background: .solid(.red)) }
            .background(Color.blue.ignoresSafeArea())
            .environment(\.layoutDirection, direction)
        let controller = UIHostingController(rootView: content)
        controller.additionalSafeAreaInsets = .init(top: 44, left: 62, bottom: 21, right: 62)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return try #require(image.cgImage)
    }
    
    /// Red, and not the page's blue.
    private func isWall(in image: CGImage, x: Int, y: Int) throws -> Bool {
        let pixels = try pixels(of: image, crop: .init(x: x, y: y, width: 1, height: 1))
        return pixels[0] & 0xFF > 128
    }
    
    private func pixels(of wallpaper: WitlyWallpaper, width: CGFloat, from start: CGFloat = 0, to end: CGFloat? = nil) throws -> [UInt32] {
        let renderer = ImageRenderer(content: wallpaper.frame(width: width, height: 250))
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        return try pixels(of: image, crop: .init(x: start * 2, y: 0, width: ((end ?? width) - start) * 2, height: 500))
    }
    
    /// Red is in the lowest byte.
    private func pixels(of image: CGImage, crop: CGRect) throws -> [UInt32] {
        let part = try #require(image.cropping(to: crop))
        var pixels = [UInt32](repeating: 0, count: part.width * part.height)
        try pixels.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(data: buffer.baseAddress, width: part.width, height: part.height, bitsPerComponent: 8,
                                                 bytesPerRow: part.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(part, in: .init(x: 0, y: 0, width: part.width, height: part.height))
        }
        return pixels
    }
}

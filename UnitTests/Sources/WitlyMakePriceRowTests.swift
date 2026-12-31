//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import SwiftUI
import Testing

/// Make must not be whole while the keyboard cuts the price, so it never ends above it.
@MainActor
struct WitlyMakePriceRowTests {
    /// As wide as on an iPhone SE.
    @Test(arguments: DynamicTypeSize.allCases, ["You have plenty", "Large share · 2,000 left after", "A note\nthat takes\nmany more\nlines than\nthe button"])
    func makeNeverEndsAboveThePrice(size: DynamicTypeSize, note: String) async throws {
        let frames = Frames()
        let row = WitlyMakePriceRow {
            VStack(alignment: .leading, spacing: 2) {
                Text("1,000 credits")
                Text(note)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.price = $0 }
        } make: {
            Color.red
                .frame(height: 48)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.make = $0 }
        }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: row.frame(width: 335).dynamicTypeSize(size))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<200 where frames.price == nil || frames.make == nil {
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
        let price = try #require(frames.price)
        let make = try #require(frames.make)
        #expect(make.maxY >= price.maxY - 0.5)
        if size >= .xxLarge {
            #expect(make.minY >= price.maxY, "below it")
        } else {
            #expect(make.minX >= price.maxX, "beside it")
        }
    }
}

@MainActor
private final class Frames {
    var price: CGRect?
    var make: CGRect?
}

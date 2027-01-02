//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Kingfisher
import SwiftUI

/// A meme or GIF from KLIPY, which is kept in memory only. As large as it can be, on a plain ground until it is there.
struct WitlyPopularPicture: View {
    let popular: WitlyPopular
    let file: WitlyKlipyItem.File?
    /// Whether it is a GIF that may move now. With Reduce Motion it is still anyway.
    let isMoving: Bool
    /// Fills its frame, where the sides are cut off, instead of being whole.
    var isFilling = false
    /// Around one that is whole, and until it is there. Nil for `WitlyPopularWell`.
    var ground: AnyShapeStyle?
    /// Is called once with nil when it is there, or with what went wrong.
    var onEnd: (WitlyKlipyError?) -> Void = { _ in }
    
    @State private var data: Data?
    @State private var still: UIImage?
    @State private var hasFailed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.witlyIsPopularCard) private var isCard
    
    var body: some View {
        Rectangle()
            .fill(ground ?? AnyShapeStyle(WitlyPopularWell(isCard: isCard)))
            .overlay {
                if let still, let data, let file {
                    Color.clear
                        .aspectRatio(still.size, contentMode: isFilling ? .fill : .fit)
                        .overlay { picture(still, data: data, id: file.url.absoluteString) }
                } else if hasFailed {
                    Image(systemName: "photo")
                        .foregroundStyle(WitlyTokens.muted)
                }
            }
            .task { await load() }
    }
    
    // MARK: - Private
    
    @ViewBuilder
    private func picture(_ still: UIImage, data: Data, id: String) -> some View {
        if isMoving, !reduceMotion {
            KFAnimatedImage(source: .provider(RawImageDataProvider(data: data, cacheKey: id)))
                .placeholder { Image(uiImage: still).resizable() }
                .cacheMemoryOnly()
        } else {
            Image(uiImage: still).resizable()
        }
    }
    
    /// Runs again whenever it comes back into view.
    private func load() async {
        guard still == nil else { return }
        do {
            guard let file else { throw WitlyKlipyError.failed }
            let loaded = try await popular.data(of: file)
            guard let first = await WitlyPopularFrame.first(of: loaded) else { throw WitlyKlipyError.failed }
            data = loaded
            still = first
            onEnd(nil)
        } catch {
            guard !Task.isCancelled else { return }
            hasFailed = true
            onEnd(error as? WitlyKlipyError ?? .failed)
        }
    }
}

private nonisolated enum WitlyPopularFrame {
    /// The picture, or the first one of a GIF.
    @concurrent
    static func first(of data: Data) async -> UIImage? {
        UIImage(data: data)?.preparingForDisplay()
    }
}

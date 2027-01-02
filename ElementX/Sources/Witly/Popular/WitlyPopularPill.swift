//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Popular GIFs and memes in the row under a reply: two little pictures in place of words, as the row has little room.
struct WitlyPopularPill: View {
    let isNarrow: Bool
    /// At the accessibility text sizes. The text of the row stops growing before them.
    let isLarge: Bool
    let action: () -> Void
    
    private var usualTile: CGFloat {
        isNarrow ? 23 : 24.5
    }
    
    private var tile: CGFloat {
        isLarge ? 30 : usualTile
    }
    
    private var width: CGFloat {
        (isNarrow ? 62 : 68) + (WitlyPopularTiles.width(tileHeight: tile) - WitlyPopularTiles.width(tileHeight: usualTile))
    }
    
    var body: some View {
        WitlySteadyButton(action: action) {
            WitlyPopularTiles(tileHeight: tile)
                .frame(width: width, height: WitlyTokens.tapSize)
                .modifier(WitlyDubKeyBackground(shape: .capsule))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UntranslatedL10n.screenWitlyDubPopular)
        .accessibilityShowsLargeContentViewer { Text(UntranslatedL10n.screenWitlyDubPopular) }
        .accessibilityIdentifier("witly-dub-gifs")
    }
}

/// The picture on the pill, and the one place to change it: a tile with "GIF" in front of one with a laughing face, in the colours of the accent.
/// The same in light and dark, as the word is white.
private struct WitlyPopularTiles: View {
    /// What it is drawn on, with room for the turned corners. A tile is 27 high there.
    private static let board = CGSize(width: 62, height: 37)
    
    let tileHeight: CGFloat
    
    @Environment(\.witlyAccent) private var accent
    
    static func width(tileHeight: CGFloat) -> CGFloat {
        board.width * tileHeight / 27
    }
    
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / Self.board.width, y: size.width / Self.board.width)
            drawFace(in: context)
            drawGIF(in: context)
        }
        .frame(width: Self.width(tileHeight: tileHeight), height: Self.board.height * tileHeight / 27)
        .environment(\.colorScheme, .light)
        .accessibilityHidden(true)
    }
    
    /// Each tile is drawn around its middle.
    private func drawGIF(in context: GraphicsContext) {
        var context = context
        context.translateBy(x: 18.5, y: 19)
        context.rotate(by: .degrees(-7))
        drawTile(accent.text, in: context)
        context.draw(Text(UntranslatedL10n.screenWitlyPopularGif).font(.system(size: 11.5, weight: .heavy)).foregroundStyle(.white), at: .zero)
    }
    
    private func drawFace(in context: GraphicsContext) {
        var context = context
        context.translateBy(x: 44, y: 19)
        context.rotate(by: .degrees(8))
        drawTile(accent.fill, in: context)
        
        var eyes = Path()
        for side in [-1.0, 1] {
            eyes.move(to: .init(x: 7 * side, y: -5.5))
            eyes.addLine(to: .init(x: 3.5 * side, y: -3.7))
            eyes.addLine(to: .init(x: 7 * side, y: -1.9))
        }
        context.stroke(eyes, with: .color(accent.onFill), style: .init(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        
        var mouth = Path()
        mouth.move(to: .init(x: -6.5, y: 1.5))
        mouth.addLine(to: .init(x: 6.5, y: 1.5))
        mouth.addCurve(to: .init(x: 0, y: 9), control1: .init(x: 6.5, y: 6.5), control2: .init(x: 3.5, y: 9))
        mouth.addCurve(to: .init(x: -6.5, y: 1.5), control1: .init(x: -3.5, y: 9), control2: .init(x: -6.5, y: 6.5))
        context.fill(mouth, with: .color(accent.onFill))
    }
    
    private func drawTile(_ colour: Color, in context: GraphicsContext) {
        let tile = Path(roundedRect: .init(x: -13.75, y: -13.5, width: 27.5, height: 27), cornerRadius: 7)
        context.fill(tile, with: .color(colour))
        context.stroke(tile, with: .color(.white), lineWidth: 2)
    }
}

// MARK: - Previews

struct WitlyPopularPill_Previews: PreviewProvider {
    static var previews: some View {
        pills
            .previewDisplayName("Light")
        pills
            .preferredColorScheme(.dark)
            .previewDisplayName("Dark")
    }
    
    /// The usual one, the one on the smallest iPhone, and the one at the accessibility text sizes, in each accent.
    private static var pills: some View {
        VStack(spacing: 12) {
            ForEach(WitlyAccent.allCases) { accent in
                HStack(spacing: 7) {
                    WitlyPopularPill(isNarrow: false, isLarge: false) { }
                    WitlyPopularPill(isNarrow: true, isLarge: false) { }
                    WitlyPopularPill(isNarrow: false, isLarge: true) { }
                }
                .environment(\.witlyAccent, accent)
            }
        }
        .padding()
        .background(WitlyTokens.Chat.wall)
        .previewLayout(.sizeThatFits)
    }
}

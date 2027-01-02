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
        isNarrow ? 21.8 : 24.2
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

/// The picture on the pill and on the card of a held message, and the one place to change it: a tile with "GIF" in front of one with a face in sunglasses, in the colours of the
/// accent. Each has an edge in the colour of what it is on.
struct WitlyPopularTiles: View {
    /// What it is drawn on, with room for the turned corners. A tile is 27 high there.
    private static let board = CGSize(width: 60, height: 37)
    private static let tile = Path(roundedRect: .init(x: 0, y: 0, width: 27, height: 27), cornerRadius: 7)
    
    let tileHeight: CGFloat
    var edge = WitlyTokens.input
    
    @Environment(\.witlyAccent) private var accent
    
    /// The same in light and dark. In dark the colour for text is so light that the white letters on it couldn't be read.
    private var gifColour: Color {
        var light = EnvironmentValues()
        light.colorScheme = .light
        return Color(accent.text.resolve(in: light))
    }
    
    static func width(tileHeight: CGFloat) -> CGFloat {
        board.width * tileHeight / 27
    }
    
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / Self.board.width, y: size.width / Self.board.width)
            drawFace(in: Self.turned(context, x: 29.3, y: 6.5, degrees: 8))
            drawGIF(in: Self.turned(context, x: 3.1, y: 6, degrees: -7))
        }
        .frame(width: Self.width(tileHeight: tileHeight), height: Self.board.height * tileHeight / 27)
        .accessibilityHidden(true)
    }
    
    /// For a tile with its corner there, turned around its middle.
    private static func turned(_ context: GraphicsContext, x: CGFloat, y: CGFloat, degrees: Double) -> GraphicsContext {
        var context = context
        context.translateBy(x: x + 13, y: y + 13)
        context.rotate(by: .degrees(degrees))
        context.translateBy(x: -13, y: -13)
        return context
    }
    
    private func drawGIF(in context: GraphicsContext) {
        context.fill(Self.tile, with: .color(gifColour))
        context.stroke(Self.letters, with: .color(.white), style: Self.round(2.1))
        drawEdge(in: context)
    }
    
    private func drawFace(in context: GraphicsContext) {
        context.fill(Self.tile, with: .color(accent.fill))
        context.fill(Self.sunglasses, with: .color(accent.onFill))
        context.fill(Self.lights, with: .color(.white))
        context.stroke(Self.smile, with: .color(accent.onFill), style: Self.round(2.2))
        drawEdge(in: context)
    }
    
    private func drawEdge(in context: GraphicsContext) {
        context.stroke(Self.tile, with: .color(edge), lineWidth: 2)
    }
    
    private static func round(_ width: CGFloat) -> StrokeStyle {
        .init(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
    
    /// "GIF", as lines, so that it looks the same everywhere.
    private static let letters = Path { path in
        path.move(to: .init(x: 10.6, y: 11.3))
        path.addCurve(to: .init(x: 7.8, y: 9.8), control1: .init(x: 9.9, y: 10.3), control2: .init(x: 8.9, y: 9.8))
        path.addCurve(to: .init(x: 4.3, y: 13.6), control1: .init(x: 5.7, y: 9.8), control2: .init(x: 4.3, y: 11.4))
        path.addCurve(to: .init(x: 7.8, y: 17.4), control1: .init(x: 4.3, y: 15.8), control2: .init(x: 5.7, y: 17.4))
        path.addCurve(to: .init(x: 10.9, y: 14.3), control1: .init(x: 9.7, y: 17.4), control2: .init(x: 10.9, y: 16.2))
        path.addLine(to: .init(x: 8.3, y: 14.3))
        
        path.move(to: .init(x: 14.4, y: 9.8))
        path.addLine(to: .init(x: 14.4, y: 17.4))
        
        path.move(to: .init(x: 18.1, y: 17.4))
        path.addLine(to: .init(x: 18.1, y: 9.8))
        path.addLine(to: .init(x: 22.6, y: 9.8))
        path.move(to: .init(x: 18.1, y: 13.7))
        path.addLine(to: .init(x: 22, y: 13.7))
    }
    
    private static let sunglasses = Path { path in
        path.addLines([.init(x: 3.5, y: 7.5), .init(x: 23.5, y: 7.5), .init(x: 23.5, y: 9.7), .init(x: 22.2, y: 9.7), .init(x: 22.2, y: 12.3),
                       .init(x: 20.7, y: 12.3), .init(x: 20.7, y: 13.9), .init(x: 15.7, y: 13.9), .init(x: 15.7, y: 12.3), .init(x: 14.3, y: 12.3),
                       .init(x: 14.3, y: 10), .init(x: 12.7, y: 10), .init(x: 12.7, y: 12.3), .init(x: 11.2, y: 12.3), .init(x: 11.2, y: 13.9),
                       .init(x: 6.2, y: 13.9), .init(x: 6.2, y: 12.3), .init(x: 4.8, y: 12.3), .init(x: 4.8, y: 9.7), .init(x: 3.5, y: 9.7)])
        path.closeSubpath()
    }
    
    /// The two small ones in the sunglasses.
    private static let lights = Path { path in
        path.addRect(.init(x: 6.3, y: 9.5, width: 1.7, height: 1.5))
        path.addRect(.init(x: 16, y: 9.5, width: 1.7, height: 1.5))
    }
    
    private static let smile = Path { path in
        path.move(to: .init(x: 9, y: 18.5))
        path.addQuadCurve(to: .init(x: 18.5, y: 18), control: .init(x: 14, y: 22.1))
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

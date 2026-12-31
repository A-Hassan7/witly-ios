//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The wallpaper: one for light and one for dark, with small drawings. There is no other to choose.
struct WitlyWallpaper: View {
    @Environment(\.colorScheme) private var colorScheme
    
    /// An open chat has its own, `WitlyTokens.Chat.wall`.
    var color = WitlyTokens.wall
    /// How far from the left the drawings start. They go on to the left of it.
    var start: CGFloat = 0
    
    var body: some View {
        color.overlay {
            Canvas { context, size in
                var row: CGFloat = 0
                while row < size.height {
                    var column = Self.firstColumn(start: start)
                    while column < size.width {
                        context.stroke(Self.tile.offsetBy(dx: column, dy: row), with: .color(WitlyTokens.ink), style: .witlyRound(3))
                        column += Self.tileSize.width
                    }
                    row += Self.tileSize.height
                }
            }
            .opacity(colorScheme == .dark ? 0.07 : 0.055)
        }
        .accessibilityHidden(true)
    }
    
    /// Where the first drawing begins, at the left edge or before it.
    static func firstColumn(start: CGFloat) -> CGFloat {
        let rest = start.truncatingRemainder(dividingBy: tileSize.width)
        return rest > 0 ? rest - tileSize.width : rest
    }
    
    /// After this its drawings repeat.
    static let tileSize = CGSize(width: 132, height: 124)
    
    /// A winking ";)", a wave, a face, a speech bubble, and a cross with a semicolon.
    private static let tile: Path = {
        var tile = Path([
            .move(20, 20), .line(20, 20.1), .move(20, 33), .quad(21, 37, 17, 40), .move(29, 16), .quad(38, 27, 29, 38),
            .move(84, 24), .quad(92, 15, 100, 24), .quad(108, 33, 116, 24),
            .move(22, 82), .line(22, 82.1), .move(30, 82), .line(30, 82.1), .move(22, 87), .quad(26, 90, 30, 87),
            .move(76, 74), .line(104, 74), .line(104, 91), .line(88, 91), .line(80, 98), .line(80, 91), .line(76, 91), .close,
            .move(56, 56), .line(60, 60), .move(60, 56), .line(56, 60),
            .move(118, 60), .line(118, 60.1), .move(118, 68), .quad(118, 72, 115, 74)
        ])
        tile.addEllipse(in: .init(x: 17, y: 75, width: 18, height: 18))
        return tile
    }()
}

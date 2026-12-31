//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// The faces of the mascots in the message field, with the numbers of the drawing. They stand around the middle of each mascot's face
/// (`WitlyMascot.faceHeight`).
nonisolated extension WitlyLively {
    static let dubFaces: [WitlyLivelyFace: Features] = [
        .rest: .init(lines: [Eyes.rest, Mouth.rest]),
        .look: .init(lines: [Eyes.open, Mouth.rest]),
        .smile: .init(lines: [Eyes.open, Mouth.grin], cheeks: .small),
        .soft: .init(lines: [Eyes.soft, Mouth.soft]),
        .press: .init(lines: [Eyes.closed, Mouth.soft]),
        .left: .init(lines: [Eyes.open, Mouth.rest], x: -6),
        .up: .init(lines: [Eyes.open, Mouth.rest], x: -3, y: -6),
        .oh: .init(lines: [Eyes.open], ellipse: Mouth.round, x: -3, y: -4),
        .wink: .init(lines: [Eyes.wink, Mouth.grin], cheeks: .small),
        .happy: .init(lines: [Eyes.rest, Mouth.laugh], cheeks: .small),
        .yawn: .init(lines: [Eyes.soft], ellipse: Mouth.round),
        .sleep: .init(lines: [Eyes.closed, Mouth.soft], y: 4)
    ]
    
    /// Of Bloom, Kit and Mochi. Three are those of `WitlyMascotDrawing`, and the others are Dub's. Asleep they look as Dub does, without
    /// the "z" of the drawing.
    static let castFaces: [WitlyLivelyFace: Features] = dubFaces.merging([
        .rest: .init(lines: [Eyes.rest, Mouth.castRest]),
        .wink: .init(lines: [Eyes.castClosed, Eyes.castOpen, Mouth.castGrin], cheeks: .large),
        .happy: .init(lines: [Eyes.rest, Mouth.castLaugh], cheeks: .large)
    ]) { $1 }
    
    static let dubStillFaces: [WitlyLivelyMoment: WitlyLivelyFace] = [
        .entry: .look, .arrival: .up, .typing: .left, .ready: .wink, .thinking: .dots, .tap: .wink, .hold: .up, .sent: .smile, .quiet: .sleep
    ]
    
    /// After something was sent they laugh, where Dub smiles.
    static let castStillFaces: [WitlyLivelyMoment: WitlyLivelyFace] = dubStillFaces.merging([.sent: .happy]) { $1 }
    
    static let dubDots = Dots(spacing: 18, radius: 6)
    static let castDots = Dots(spacing: 18.72, radius: 6.136)
}

private nonisolated enum Eyes {
    static let rest = WitlyLively.Features.Line(steps: [.move(-22, -5), .quad(-17, -12, -11, -5), .move(11, -5), .quad(16, -12, 22, -5)], width: 7)
    static let open = WitlyLively.Features.Line(steps: [.move(-16, -9), .line(-16, -4), .move(16, -9), .line(16, -4)], width: 8.5)
    static let soft = WitlyLively.Features.Line(steps: [.move(-21, -7), .quad(-16, -2, -11, -7), .move(11, -7), .quad(16, -2, 21, -7)], width: 7)
    static let closed = WitlyLively.Features.Line(steps: [.move(-21, -5), .line(-11, -5), .move(11, -5), .line(21, -5)], width: 7)
    static let wink = WitlyLively.Features.Line(steps: [.move(-22, -5), .quad(-17, -12, -11, -5), .move(16, -9), .line(16, -4)], width: 7)
    static let castClosed = WitlyLively.Features.Line(steps: [.move(-22, -6), .quad(-16, -12, -10, -6)], width: 7.8)
    static let castOpen = WitlyLively.Features.Line(steps: [.move(16, -10), .line(16, -6.5)], width: 8.6)
}

private nonisolated enum Mouth {
    static let rest = WitlyLively.Features.Line(steps: [.move(-8, 8), .quad(-1, 14, 8, 8)], width: 6.5)
    static let grin = WitlyLively.Features.Line(steps: [.move(-14, 5), .quad(0, 23, 14, 5)], width: 6.5)
    static let soft = WitlyLively.Features.Line(steps: [.move(-5, 9), .line(5, 9)], width: 6.5)
    static let laugh = WitlyLively.Features.Line(steps: [.move(-11, 6), .line(11, 6), .quad(0, 23, -11, 6), .close], width: 6.5, isFilled: true)
    static let castRest = WitlyLively.Features.Line(steps: [.move(-8, 8), .quad(-1, 14, 8, 8)], width: 6.8)
    static let castGrin = WitlyLively.Features.Line(steps: [.move(-14, 5), .quad(0, 23, 14, 6)], width: 7.2)
    /// Without a line around it.
    static let castLaugh = WitlyLively.Features.Line(steps: [.move(-10, 4), .line(10, 4), .quad(15, 4, 12, 10), .curve(7, 21, -7, 21, -12, 10), .quad(-15, 4, -10, 4)],
                                                     width: 0, isFilled: true)
    static let round = CGRect(x: -5, y: 4, width: 10, height: 12)
}

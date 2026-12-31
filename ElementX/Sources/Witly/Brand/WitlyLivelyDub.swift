//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Dub's faces and movements in the message field, with the numbers of the drawing.
nonisolated extension WitlyLively {
    static let dub = WitlyLively(faces: Dub.faces, scores: Dub.scores, stillFaces: Dub.stillFaces)
}

/// Each has a type of its own, as all of it in one expression takes the compiler too long.
private nonisolated enum Dub {
    static let faces: [WitlyLivelyFace: WitlyLively.Features] = [
        .rest: .init(lines: [Eyes.rest, Mouth.rest]),
        .look: .init(lines: [Eyes.open, Mouth.rest]),
        .smile: .init(lines: [Eyes.open, Mouth.grin], hasCheeks: true),
        .soft: .init(lines: [Eyes.soft, Mouth.soft]),
        .press: .init(lines: [Eyes.closed, Mouth.soft]),
        .left: .init(lines: [Eyes.open, Mouth.rest], x: -6),
        .up: .init(lines: [Eyes.open, Mouth.rest], x: -3, y: -6),
        .oh: .init(lines: [Eyes.open], ellipse: Mouth.round, x: -3, y: -4),
        .wink: .init(lines: [Eyes.wink, Mouth.grin], hasCheeks: true),
        .happy: .init(lines: [Eyes.rest, Mouth.laugh], hasCheeks: true),
        .yawn: .init(lines: [Eyes.soft], ellipse: Mouth.round),
        .sleep: .init(lines: [Eyes.closed, Mouth.soft], y: 4)
    ]
    
    static let stillFaces: [WitlyLivelyMoment: WitlyLivelyFace] = [
        .entry: .look, .arrival: .up, .typing: .left, .ready: .wink, .thinking: .dots, .tap: .wink, .hold: .up, .sent: .smile, .quiet: .sleep
    ]
    
    static let scores: [WitlyLivelyMoment: WitlyLivelyScore] = [
        .entry: entry, .arrival: arrival, .typing: typing, .ready: ready, .thinking: thinking, .tap: tap, .hold: hold, .sent: sent, .quiet: quiet
    ]
    
    private static let entry = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (220, .init(.look, 0, 0.8, width: 1.05, height: 0.94)),
        (460, .init(.smile, 0, -1.7, width: 0.98, height: 1.05)),
        (660, .init(.rest, 0, 0.3)),
        (840, .init(.rest))
    ])
    
    private static let arrival = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (100, .init(.press, 0, 1, width: 1.11, height: 0.84)),
        (250, .init(.oh, -1, -5, degrees: -5, width: 0.95, height: 1.09)),
        (440, .init(.up, 0, 1, width: 1.08, height: 0.9)),
        (620, .init(.smile))
    ])
    
    private static let typing = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (110, .init(.look)),
        (230, .init(.left, -1.5, 0, degrees: -6)),
        (390, .init(.left, -1, 0, degrees: -4)),
        (560, .init(.soft))
    ])
    
    private static let ready = WitlyLivelyScore(keys: [
        (0, .init(.dots)),
        (110, .init(.press, 0, 1.4, width: 1.12, height: 0.82)),
        (290, .init(.happy, 0, -7, width: 0.95, height: 1.08)),
        (475, .init(.rest, 0, 1.3, width: 1.1, height: 0.88)),
        (640, .init(.wink))
    ])
    
    private static let thinking = WitlyLivelyScore(keys: [
        (0, .init(.look)),
        (190, .init(.dot1, degrees: -4)),
        (390, .init(.dot2, 0, -1.5)),
        (590, .init(.dot3, degrees: 4)),
        (840, .init(.dots))
    ])
    
    private static let tap = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (95, .init(.press, 0, 1.9, width: 1.13, height: 0.8)),
        (235, .init(.happy, 0, -6, width: 0.93, height: 1.11)),
        (385, .init(.rest, 0, 1, width: 1.07, height: 0.91)),
        (510, .init(.wink))
    ])
    
    private static let hold = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (130, .init(.press, 0, 2.6, width: 1.16, height: 0.73)),
        (450, .init(.press, 0, 2.6, width: 1.16, height: 0.73)),
        (650, .init(.happy, 0, -7, width: 0.94, height: 1.1)),
        (810, .init(.rest, 0, 1.3, width: 1.08, height: 0.87)),
        (970, .init(.up))
    ])
    
    private static let sent = WitlyLivelyScore(keys: [
        (0, .init(.left)),
        (100, .init(.press, 0, 1, width: 1.08, height: 0.9)),
        (270, .init(.happy, 2.5, -4, degrees: 9)),
        (430, .init(.smile, 0, 0.6, width: 1.05, height: 0.94)),
        (610, .init(.rest))
    ])
    
    private static let quiet = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (260, .init(.soft, 0, 0.7)),
        (520, .init(.yawn, 0, -1, width: 0.95, height: 1.09)),
        (960, .init(.sleep, 0, 2, width: 1.08, height: 0.83)),
        (1480, .init(.soft, 0, 1, width: 1.03, height: 0.94))
    ])
    
    private nonisolated enum Eyes {
        static let rest = WitlyLively.Features.Line(steps: [.move(-22, -5), .quad(-17, -12, -11, -5), .move(11, -5), .quad(16, -12, 22, -5)], width: 7)
        static let open = WitlyLively.Features.Line(steps: [.move(-16, -9), .line(-16, -4), .move(16, -9), .line(16, -4)], width: 8.5)
        static let soft = WitlyLively.Features.Line(steps: [.move(-21, -7), .quad(-16, -2, -11, -7), .move(11, -7), .quad(16, -2, 21, -7)], width: 7)
        static let closed = WitlyLively.Features.Line(steps: [.move(-21, -5), .line(-11, -5), .move(11, -5), .line(21, -5)], width: 7)
        static let wink = WitlyLively.Features.Line(steps: [.move(-22, -5), .quad(-17, -12, -11, -5), .move(16, -9), .line(16, -4)], width: 7)
    }
    
    private nonisolated enum Mouth {
        static let rest = WitlyLively.Features.Line(steps: [.move(-8, 8), .quad(-1, 14, 8, 8)], width: 6.5)
        static let grin = WitlyLively.Features.Line(steps: [.move(-14, 5), .quad(0, 23, 14, 5)], width: 6.5)
        static let soft = WitlyLively.Features.Line(steps: [.move(-5, 9), .line(5, 9)], width: 6.5)
        static let laugh = WitlyLively.Features.Line(steps: [.move(-11, 6), .line(11, 6), .quad(0, 23, -11, 6), .close], width: 6.5, isFilled: true)
        static let round = CGRect(x: -5, y: 4, width: 10, height: 12)
    }
}

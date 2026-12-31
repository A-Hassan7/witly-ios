//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Dub's movements in the message field, with the numbers of the drawing.
nonisolated extension WitlyLively {
    static let dub = WitlyLively(faces: dubFaces, scores: Dub.scores, stillFaces: dubStillFaces, dots: dubDots)
}

/// Each has a type of its own, as all of it in one expression takes the compiler too long.
private nonisolated enum Dub {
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
}

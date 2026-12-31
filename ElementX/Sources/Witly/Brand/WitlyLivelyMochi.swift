//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Mochi's movements in the message field, with the numbers of the drawing.
/// It spreads and stretches, and its base stays nearly level.
nonisolated extension WitlyLively {
    static let mochi = WitlyLively(faces: castFaces, scores: Mochi.scores, stillFaces: castStillFaces, dots: castDots)
}

/// Each has a type of its own, as all of it in one expression takes the compiler too long.
private nonisolated enum Mochi {
    static let scores: [WitlyLivelyMoment: WitlyLivelyScore] = [
        .entry: entry, .arrival: arrival, .typing: typing, .ready: ready, .thinking: thinking, .tap: tap, .hold: hold, .sent: sent, .quiet: quiet
    ]
    
    private static let entry = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (220, .init(.look, 0, 0.8, width: 1.06, height: 0.92)),
        (460, .init(.smile, 0, -1.2, width: 0.96, height: 1.1)),
        (660, .init(.rest, 0, 0.4, width: 1.03, height: 0.96)),
        (840, .init(.rest))
    ])
    
    private static let arrival = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (100, .init(.press, 0, 1, width: 1.1, height: 0.87)),
        (250, .init(.oh, -0.6, -3.6, degrees: -3, width: 0.92, height: 1.17)),
        (440, .init(.up, 0, 1.2, width: 1.09, height: 0.89)),
        (620, .init(.smile))
    ])
    
    private static let typing = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (110, .init(.look, 0, -0.4, width: 0.98, height: 1.04)),
        (230, .init(.left, -1.8, 0.3, degrees: -3, width: 1.05, height: 0.96)),
        (390, .init(.left, -1, 0.2, degrees: -2, width: 1.03, height: 0.98)),
        (560, .init(.soft))
    ])
    
    private static let ready = WitlyLivelyScore(keys: [
        (0, .init(.dots)),
        (110, .init(.press, 0, 1.6, width: 1.14, height: 0.82)),
        (290, .init(.happy, 0, -5, width: 0.89, height: 1.22)),
        (475, .init(.rest, 0, 1.6, width: 1.13, height: 0.84)),
        (640, .init(.wink))
    ])
    
    private static let thinking = WitlyLivelyScore(keys: [
        (0, .init(.look)),
        (190, .init(.dot1, 0, 0.3, degrees: -2, width: 1.04, height: 0.96)),
        (390, .init(.dot2, 0, -1, width: 0.96, height: 1.08)),
        (590, .init(.dot3, 0, 0.3, degrees: 2, width: 1.04, height: 0.96)),
        (840, .init(.dots))
    ])
    
    private static let tap = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (95, .init(.press, 0, 1.9, width: 1.15, height: 0.81)),
        (235, .init(.happy, 0, -4, width: 0.9, height: 1.2)),
        (385, .init(.rest, 0, 1.3, width: 1.11, height: 0.86)),
        (510, .init(.wink))
    ])
    
    private static let hold = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (130, .init(.press, 0, 2.2, width: 1.18, height: 0.78)),
        (450, .init(.press, 0, 2.2, width: 1.18, height: 0.78)),
        (650, .init(.happy, 0, -5, width: 0.88, height: 1.24)),
        (810, .init(.rest, 0, 1.6, width: 1.14, height: 0.83)),
        (970, .init(.up))
    ])
    
    private static let sent = WitlyLivelyScore(keys: [
        (0, .init(.left)),
        (100, .init(.press, -0.5, 1, width: 1.09, height: 0.89)),
        (270, .init(.happy, 2.8, -2.8, degrees: 5, width: 1.04, height: 1.06)),
        (430, .init(.smile, 0.5, 1, width: 1.08, height: 0.91)),
        (610, .init(.rest))
    ])
    
    private static let quiet = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (260, .init(.soft, 0, 0.7, width: 1.05, height: 0.94)),
        (520, .init(.yawn, 0, -1, width: 0.93, height: 1.16)),
        (960, .init(.sleep, 0, 1.8, width: 1.14, height: 0.81)),
        (1480, .init(.soft, 0, 1, width: 1.07, height: 0.91))
    ])
}

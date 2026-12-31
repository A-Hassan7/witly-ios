//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Bloom's movements in the message field, with the numbers of the drawing.
/// It turns its petals. A deep squash would close the gaps between them.
nonisolated extension WitlyLively {
    static let bloom = WitlyLively(faces: castFaces, scores: Bloom.scores, stillFaces: castStillFaces, dots: castDots)
}

/// Each has a type of its own, as all of it in one expression takes the compiler too long.
private nonisolated enum Bloom {
    static let scores: [WitlyLivelyMoment: WitlyLivelyScore] = [
        .entry: entry, .arrival: arrival, .typing: typing, .ready: ready, .thinking: thinking, .tap: tap, .hold: hold, .sent: sent, .quiet: quiet
    ]
    
    private static let entry = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (220, .init(.look, 0, 0.6, degrees: -5, width: 1.02, height: 0.98)),
        (460, .init(.smile, 0, -1.4, degrees: 7, width: 0.99, height: 1.02)),
        (660, .init(.rest, 0, 0.2, degrees: -2)),
        (840, .init(.rest))
    ])
    
    private static let arrival = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (100, .init(.press, 0, 0.8, degrees: 6, width: 1.04, height: 0.94)),
        (250, .init(.oh, -1, -4.5, degrees: -13, width: 0.99, height: 1.03)),
        (440, .init(.up, 0, 0.7, degrees: 4, width: 1.03, height: 0.96)),
        (620, .init(.smile))
    ])
    
    private static let typing = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (110, .init(.look, degrees: 3)),
        (230, .init(.left, -1, 0, degrees: -10)),
        (390, .init(.left, -0.7, 0, degrees: -6)),
        (560, .init(.soft))
    ])
    
    private static let ready = WitlyLivelyScore(keys: [
        (0, .init(.dots)),
        (110, .init(.press, 0, 1, degrees: -10, width: 1.05, height: 0.93)),
        (290, .init(.happy, 0, -6, degrees: 16, width: 0.98, height: 1.04)),
        (475, .init(.rest, 0, 0.8, degrees: -5, width: 1.04, height: 0.95)),
        (640, .init(.wink))
    ])
    
    private static let thinking = WitlyLivelyScore(keys: [
        (0, .init(.look)),
        (190, .init(.dot1, degrees: -8)),
        (390, .init(.dot2, 0, -1)),
        (590, .init(.dot3, degrees: 8)),
        (840, .init(.dots))
    ])
    
    private static let tap = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (95, .init(.press, 0, 1.3, degrees: -8, width: 1.05, height: 0.92)),
        (235, .init(.happy, 0, -5, degrees: 12, width: 0.98, height: 1.04)),
        (385, .init(.rest, 0, 0.7, degrees: -4, width: 1.03, height: 0.96)),
        (510, .init(.wink))
    ])
    
    private static let hold = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (130, .init(.press, 0, 1.7, degrees: -12, width: 1.06, height: 0.9)),
        (450, .init(.press, 0, 1.7, degrees: -12, width: 1.06, height: 0.9)),
        (650, .init(.happy, 0, -6, degrees: 17, width: 0.98, height: 1.04)),
        (810, .init(.rest, 0, 0.9, degrees: -5, width: 1.04, height: 0.95)),
        (970, .init(.up))
    ])
    
    private static let sent = WitlyLivelyScore(keys: [
        (0, .init(.left)),
        (100, .init(.press, 0, 0.7, degrees: -7, width: 1.04, height: 0.95)),
        (270, .init(.happy, 2, -3.5, degrees: 17)),
        (430, .init(.smile, 0, 0.4, degrees: -3, width: 1.02, height: 0.98)),
        (610, .init(.rest))
    ])
    
    private static let quiet = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (260, .init(.soft, 0, 0.4, degrees: 4)),
        (520, .init(.yawn, 0, -1, degrees: -4, width: 0.99, height: 1.03)),
        (960, .init(.sleep, 0, 1.4, degrees: 9, width: 1.04, height: 0.94)),
        (1480, .init(.soft, 0, 0.6, degrees: 5, width: 1.02, height: 0.98))
    ])
}

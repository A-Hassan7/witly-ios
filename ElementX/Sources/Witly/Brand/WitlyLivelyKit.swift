//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Kit's movements in the message field, with the numbers of the drawing.
/// It pounces, and its ears stay readable.
nonisolated extension WitlyLively {
    static let kit = WitlyLively(faces: castFaces, scores: Kit.scores, stillFaces: castStillFaces, dots: castDots)
}

/// Each has a type of its own, as all of it in one expression takes the compiler too long.
private nonisolated enum Kit {
    static let scores: [WitlyLivelyMoment: WitlyLivelyScore] = [
        .entry: entry, .arrival: arrival, .typing: typing, .ready: ready, .thinking: thinking, .tap: tap, .hold: hold, .sent: sent, .quiet: quiet
    ]
    
    private static let entry = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (220, .init(.look, 0, 0.5, width: 1.02, height: 0.96)),
        (460, .init(.smile, 0, -1.6, width: 0.99, height: 1.04)),
        (660, .init(.rest, 0, 0.2)),
        (840, .init(.rest))
    ])
    
    private static let arrival = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (100, .init(.press, 0.6, 1, degrees: 3, width: 1.05, height: 0.92)),
        (250, .init(.oh, -2, -6, degrees: -8, width: 0.98, height: 1.05)),
        (440, .init(.up, 0, 0.7, degrees: -2, width: 1.04, height: 0.94)),
        (620, .init(.smile))
    ])
    
    private static let typing = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (110, .init(.look, 0, -0.6)),
        (230, .init(.left, -2, 0.2, degrees: -9)),
        (390, .init(.left, -1.4, 0, degrees: -6)),
        (560, .init(.soft))
    ])
    
    private static let ready = WitlyLivelyScore(keys: [
        (0, .init(.dots)),
        (110, .init(.press, 0, 1.2, width: 1.06, height: 0.9)),
        (290, .init(.happy, 0, -7.5, degrees: -4, width: 0.97, height: 1.06)),
        (475, .init(.rest, 0, 1, degrees: 2, width: 1.05, height: 0.92)),
        (640, .init(.wink))
    ])
    
    private static let thinking = WitlyLivelyScore(keys: [
        (0, .init(.look)),
        (190, .init(.dot1, -0.7, 0, degrees: -5)),
        (390, .init(.dot2, 0, -1.8)),
        (590, .init(.dot3, 0.7, 0, degrees: 5)),
        (840, .init(.dots))
    ])
    
    private static let tap = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (95, .init(.press, 0, 1.4, width: 1.06, height: 0.89)),
        (235, .init(.happy, 0, -6.5, degrees: 4, width: 0.96, height: 1.07)),
        (385, .init(.rest, 0, 0.8, width: 1.04, height: 0.93)),
        (510, .init(.wink))
    ])
    
    private static let hold = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (130, .init(.press, 0, 1.8, width: 1.07, height: 0.86)),
        (450, .init(.press, 0, 1.8, width: 1.07, height: 0.86)),
        (650, .init(.happy, 0, -7.5, degrees: -5, width: 0.96, height: 1.07)),
        (810, .init(.rest, 0, 1, degrees: 2, width: 1.05, height: 0.92)),
        (970, .init(.up))
    ])
    
    private static let sent = WitlyLivelyScore(keys: [
        (0, .init(.left)),
        (100, .init(.press, -1, 0.8, degrees: -4, width: 1.04, height: 0.94)),
        (270, .init(.happy, 3.5, -5, degrees: 11, width: 0.98, height: 1.04)),
        (430, .init(.smile, 0.6, 0.6, degrees: 2, width: 1.03, height: 0.95)),
        (610, .init(.rest))
    ])
    
    private static let quiet = WitlyLivelyScore(keys: [
        (0, .init(.rest)),
        (260, .init(.soft, 0, 0.6, degrees: -3)),
        (520, .init(.yawn, 0, -1.5, width: 0.98, height: 1.05)),
        (960, .init(.sleep, 0, 1.4, degrees: -7, width: 1.05, height: 0.9)),
        (1480, .init(.soft, 0, 0.8, degrees: -4, width: 1.02, height: 0.96))
    ])
}

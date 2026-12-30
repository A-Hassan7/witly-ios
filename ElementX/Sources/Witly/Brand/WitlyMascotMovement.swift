//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// One moment of a movement: how far a part is stretched, moved, turned and faded.
nonisolated struct WitlyMascotPose: Equatable, Sendable {
    var width = 1.0
    var height = 1.0
    /// Downwards, in units of the drawing, which is 100 high.
    var drop = 0.0
    var degrees = 0.0
    var opacity = 1.0
    
    func mixed(with other: WitlyMascotPose, by share: Double) -> WitlyMascotPose {
        func mix(_ value: KeyPath<WitlyMascotPose, Double>) -> Double {
            self[keyPath: value] + (other[keyPath: value] - self[keyPath: value]) * share
        }
        return .init(width: mix(\.width), height: mix(\.height), drop: mix(\.drop), degrees: mix(\.degrees), opacity: mix(\.opacity))
    }
}

/// A movement of one part of the mascot, with the times and values of the drawing.
nonisolated struct WitlyMascotMovement: Sendable {
    let duration: TimeInterval
    var delay: TimeInterval = 0
    var repeats = true
    /// What it stretches and turns around.
    var pivot = CGPoint(x: 50, y: 50)
    /// By the share of `duration`, from 0 to 1.
    let poses: [(at: Double, pose: WitlyMascotPose)]
    
    func pose(at time: TimeInterval) -> WitlyMascotPose {
        let rounds = max(0, time - delay) / duration
        let progress = repeats ? rounds.truncatingRemainder(dividingBy: 1) : min(rounds, 1)
        guard let next = poses.firstIndex(where: { $0.at > progress }), next > 0 else { return poses.last?.pose ?? .init() }
        let (from, to) = (poses[next - 1], poses[next])
        return from.pose.mixed(with: to.pose, by: UnitCurve.easeInOut.value(at: (progress - from.at) / (to.at - from.at)))
    }
}

nonisolated extension WitlyMascotMovement {
    /// The whole mascot rises a little.
    static let drift = WitlyMascotMovement(duration: 5.8, pivot: .init(x: 50, y: 82), poses: [
        (0, .init()), (0.42, .init()), (0.63, .init(width: 1.015, height: 0.995, drop: -2)), (0.83, .init()), (1, .init())
    ])
    
    /// The eye that winks, open. It is gone after the wink.
    static let openEye = WitlyMascotMovement(duration: WitlyTokens.Motion.wink, repeats: false, pivot: eye, poses: [
        (0, .init()), (0.09, .init()), (0.2, .init(height: 0.12, opacity: 0)), (1, .init(height: 0.12, opacity: 0))
    ])
    
    /// The same eye closed, which stays.
    static let closedEye = WitlyMascotMovement(duration: WitlyTokens.Motion.wink, repeats: false, pivot: eye, poses: [
        (0, .init(height: 0.15, opacity: 0)), (0.16, .init(height: 0.15, opacity: 0)), (0.28, .init()), (1, .init())
    ])
    
    static let grin = WitlyMascotMovement(duration: 0.53, repeats: false, pivot: .init(x: 0, y: 9), poses: [
        (0, .init(width: 0.7, height: 0.52)), (0.08, .init(width: 0.7, height: 0.52)), (0.55, .init(width: 1.09, height: 1.1)), (1, .init())
    ])
    
    static let snore = WitlyMascotMovement(duration: WitlyTokens.Motion.doze, poses: [
        (0, .init(opacity: 0.85)), (0.5, .init(drop: -4, opacity: 0.5)), (1, .init(opacity: 0.85))
    ])
    
    /// One of the three dots, from 0.
    static func dot(_ index: Int) -> WitlyMascotMovement {
        .init(duration: WitlyTokens.Motion.thinkingDot, delay: Double(index) * WitlyTokens.Motion.thinkingDotDelay, poses: [
            (0, .init(opacity: 0.76)), (0.23, .init(drop: -7)), (0.46, .init(opacity: 0.76)), (1, .init(opacity: 0.76))
        ])
    }
    
    private static let eye = CGPoint(x: 16, y: -7)
}

nonisolated extension WitlyMascot {
    /// The body, without the face.
    var breath: WitlyMascotMovement {
        let deep: WitlyMascotPose = switch self {
        case .dub: .init(width: 1.018, height: 0.968)
        case .bloom: .init(degrees: 7)
        case .kit: .init(width: 0.99, height: 1.03)
        case .mochi: .init(width: 1.012, height: 0.962)
        }
        return .init(duration: WitlyTokens.Motion.breath, pivot: pivot, poses: [(0, .init()), (0.37, .init()), (0.62, deep), (0.9, .init()), (1, .init())])
    }
    
    /// The body, once, when an idea comes.
    var jump: WitlyMascotMovement {
        let jump: [(at: Double, pose: WitlyMascotPose)] = switch self {
        case .dub: [(0.35, .init(width: 0.97, height: 1.08))]
        case .bloom: [(0.35, .init(degrees: 14))]
        case .kit: [(0.35, .init(width: 0.965, height: 1.105))]
        case .mochi: [(0.27, .init(width: 1.026, height: 0.86)), (0.64, .init(width: 0.97, height: 1.1))]
        }
        return .init(duration: 0.52, repeats: false, pivot: pivot, poses: [(0, .init())] + jump + [(1, .init())])
    }
    
    private var pivot: CGPoint {
        switch self {
        case .dub: .init(x: 50, y: 73)
        case .bloom: .init(x: 50, y: 50)
        case .kit: .init(x: 50, y: 74)
        case .mochi: .init(x: 50, y: 88)
        }
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// A step of a drawn line, in the units of the drawing it comes from.
nonisolated enum WitlyPathStep: Sendable {
    case move(CGFloat, CGFloat)
    case line(CGFloat, CGFloat)
    /// The control point, then the end.
    case quad(CGFloat, CGFloat, CGFloat, CGFloat)
    /// Both control points, then the end.
    case curve(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)
    case close
}

nonisolated extension Path {
    init(_ steps: [WitlyPathStep]) {
        self.init()
        for step in steps {
            switch step {
            case .move(let x, let y): move(to: .init(x: x, y: y))
            case .line(let x, let y): addLine(to: .init(x: x, y: y))
            case .quad(let x1, let y1, let x, let y): addQuadCurve(to: .init(x: x, y: y), control: .init(x: x1, y: y1))
            case .curve(let x1, let y1, let x2, let y2, let x, let y):
                addCurve(to: .init(x: x, y: y), control1: .init(x: x1, y: y1), control2: .init(x: x2, y: y2))
            case .close: closeSubpath()
            }
        }
    }
}

nonisolated extension StrokeStyle {
    /// Every line of the drawings has round ends.
    static func witlyRound(_ width: CGFloat) -> StrokeStyle {
        .init(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
}

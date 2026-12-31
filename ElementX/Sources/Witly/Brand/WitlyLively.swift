//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// What moves the mascot in the message field. The design calls this "Lively".
nonisolated enum WitlyLivelyMoment: String, CaseIterable, Sendable {
    /// The chat was opened.
    case entry
    /// A message came in.
    case arrival
    /// The first letter of a draft.
    case typing
    /// Suggestions are there.
    case ready
    /// Suggestions, or something else, are being made.
    case thinking
    case tap
    case hold
    case sent
    /// Nothing has happened for a while.
    case quiet
}

/// The faces of these movements, with the drawing's names.
nonisolated enum WitlyLivelyFace: String, CaseIterable, Sendable {
    case rest, look, smile, soft, press, left, up, oh, wink, happy, yawn, sleep
    /// Three dots in place of a face, in a row.
    case dots
    /// The same with one of them raised.
    case dot1, dot2, dot3
}

/// Where the mascot is and how it looks, at one moment. The place is in points of a mascot that is 28 high, to the right and down.
nonisolated struct WitlyLivelyPose: Equatable, Sendable {
    var face: WitlyLivelyFace
    var x = 0.0
    var y = 0.0
    /// Clockwise.
    var degrees = 0.0
    var width = 1.0
    var height = 1.0
    /// How far each of the three dots is up, in units of the drawing, which is 100 high.
    var dots = [0.0, 0, 0]
    
    init(_ face: WitlyLivelyFace, _ x: Double = 0, _ y: Double = 0, degrees: Double = 0, width: Double = 1, height: Double = 1) {
        self.face = face
        self.x = x
        self.y = y
        self.degrees = degrees
        self.width = width
        self.height = height
    }
}

/// One movement, with the times and values of the drawing.
nonisolated struct WitlyLivelyScore: Sendable {
    /// In milliseconds, from 0.
    let keys: [(at: Double, pose: WitlyLivelyPose)]
    
    var duration: TimeInterval {
        (keys.last?.at ?? 0) / 1000
    }
    
    var end: WitlyLivelyPose {
        keys.last?.pose ?? .init(.rest)
    }
    
    /// The same with another face at its end.
    func ending(in face: WitlyLivelyFace) -> WitlyLivelyScore {
        guard let last = keys.last else { return self }
        var pose = last.pose
        pose.face = face
        return .init(keys: keys.dropLast() + [(at: last.at, pose: pose)])
    }
    
    /// Slow at both ends of each part. The face changes in the middle of it.
    func pose(at time: TimeInterval) -> WitlyLivelyPose {
        let time = time * 1000
        guard let next = keys.firstIndex(where: { $0.at >= time }) else { return end }
        guard next > 0 else { return keys[0].pose }
        let (from, to) = (keys[next - 1], keys[next])
        let share = (time - from.at) / (to.at - from.at)
        let eased = share * share * (3 - 2 * share)
        func mix(_ value: KeyPath<WitlyLivelyPose, Double>) -> Double {
            from.pose[keyPath: value] + (to.pose[keyPath: value] - from.pose[keyPath: value]) * eased
        }
        return .init(share < 0.5 ? from.pose.face : to.pose.face, mix(\.x), mix(\.y), degrees: mix(\.degrees), width: mix(\.width), height: mix(\.height))
    }
}

/// The three dots while something is being made. After the opening nothing else moves.
nonisolated enum WitlyLivelyDots {
    /// From one start to the next.
    static let interval: TimeInterval = 2.5
    /// Of one dot, up and down.
    static let jump: TimeInterval = 0.5
    /// From one dot to the next.
    static let delay: TimeInterval = 0.18
    /// 1.96 points of a mascot that is 28 high.
    static let height = 7.0
    /// In the opening: 2.52 points.
    static let openingHeight = 9.0
    /// Nothing moves from here to the next start, and nothing is drawn.
    static let duration = jump + 2 * delay
    
    static func pose(at time: TimeInterval) -> WitlyLivelyPose {
        var pose = WitlyLivelyPose(.dots)
        pose.dots = (0..<3).map { index -> Double in
            let share = (time - Double(index) * delay) / jump
            guard share > 0, share < 1 else { return 0 }
            return height * UnitCurve.easeInOut.value(at: share < 0.5 ? share * 2 : 2 - share * 2)
        }
        return pose
    }
}

/// How one mascot moves in the message field. Each has its own faces and movements. The body is that of `WitlyMascotDrawing`.
nonisolated struct WitlyLively: Sendable {
    /// The lines of a face, around its middle, in units of the drawing.
    nonisolated struct Features: Sendable {
        /// A line, or with `isFilled` a shape with a line around it.
        nonisolated struct Line: Sendable {
            let steps: [WitlyPathStep]
            let width: CGFloat
            var isFilled = false
        }
        
        var lines: [Line] = []
        /// An open mouth.
        var ellipse: CGRect?
        var x: CGFloat = 0
        var y: CGFloat = 0
        var cheeks: Cheeks?
    }
    
    nonisolated enum Cheeks: Sendable {
        case small, large
    }
    
    /// The three dots in place of a face.
    nonisolated struct Dots: Sendable {
        let spacing: CGFloat
        let radius: CGFloat
    }
    
    /// Of every face but the dots.
    let faces: [WitlyLivelyFace: Features]
    let scores: [WitlyLivelyMoment: WitlyLivelyScore]
    /// With Reduce Motion each movement is one still face.
    let stillFaces: [WitlyLivelyMoment: WitlyLivelyFace]
    let dots: Dots
}

nonisolated extension WitlyMascot {
    var lively: WitlyLively {
        switch self {
        case .dub: .dub
        case .bloom: .bloom
        case .kit: .kit
        case .mochi: .mochi
        }
    }
}

/// Draws a pose in the middle of what there is. The mascot can leave its own square, so the canvas has to be larger than that.
nonisolated struct WitlyLivelyDrawing {
    /// Around the mascot, for one that is 28 high.
    static let margin: CGFloat = 12
    static let usualSize: CGFloat = 28
    
    let mascot: WitlyMascot
    let lively: WitlyLively
    let pose: WitlyLivelyPose
    let bodyColor: Color
    let faceColor: Color
    /// Of the mascot at rest.
    let size: CGFloat
    
    func draw(in context: GraphicsContext, canvas: CGSize) {
        var context = context
        let points = size / Self.usualSize
        context.translateBy(x: canvas.width / 2 + CGFloat(pose.x) * points, y: canvas.height / 2 + CGFloat(pose.y) * points)
        context.rotate(by: .degrees(pose.degrees))
        context.scaleBy(x: CGFloat(pose.width) * size / 100, y: CGFloat(pose.height) * size / 100)
        context.translateBy(x: -50, y: -50)
        context.fill(Path(mascot.outline), with: .color(bodyColor))
        context.stroke(Path(mascot.shine), with: .color(.white.opacity(0.38)), style: .witlyRound(5))
        drawFace(in: context)
    }
    
    private func drawFace(in context: GraphicsContext) {
        guard let features = lively.faces[pose.face] else { return drawDots(in: context) }
        var face = context
        face.translateBy(x: 50 + features.x, y: mascot.faceHeight + features.y)
        face.scaleBy(x: 1.04, y: 1.04)
        switch features.cheeks {
        case .small:
            face.stroke(Path([.move(-22, 4), .line(-21, 4), .move(21, 4), .line(22, 4)]), with: .color(faceColor.opacity(0.15)), style: .witlyRound(10))
        case .large:
            for x: CGFloat in [-23, 23] {
                face.fill(Path(ellipseIn: CGRect(x: x - 6, y: -0.8, width: 12, height: 7.6)), with: .color(faceColor.opacity(0.14)))
            }
        case nil:
            break
        }
        for line in features.lines {
            draw(Path(line.steps), width: line.width, isFilled: line.isFilled, in: face)
        }
        if let ellipse = features.ellipse {
            draw(Path(ellipseIn: ellipse), width: 6.5, isFilled: true, in: face)
        }
    }
    
    private func draw(_ path: Path, width: CGFloat, isFilled: Bool, in face: GraphicsContext) {
        if isFilled {
            face.fill(path, with: .color(faceColor))
        }
        if width > 0 {
            face.stroke(path, with: .color(faceColor), style: .witlyRound(width))
        }
    }
    
    private func drawDots(in context: GraphicsContext) {
        for (index, face) in [WitlyLivelyFace.dot1, .dot2, .dot3].enumerated() {
            let height = pose.face == face ? WitlyLivelyDots.openingHeight : pose.dots[index]
            let radius = lively.dots.radius
            let center = CGPoint(x: 50 + CGFloat(index - 1) * lively.dots.spacing, y: mascot.faceHeight - CGFloat(height))
            context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(faceColor))
        }
    }
}

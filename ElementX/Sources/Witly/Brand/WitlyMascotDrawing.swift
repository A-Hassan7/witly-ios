//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Draws a mascot in one of its states, in a square of 100 by 100 as in the drawing. All four share the faces.
nonisolated struct WitlyMascotDrawing {
    let mascot: WitlyMascot
    let state: WitlyMascotState
    let bodyColor: Color
    let faceColor: Color
    /// Since it took this state. Nil when it is still.
    let time: TimeInterval?
    
    func draw(in context: GraphicsContext, size: CGSize) {
        var context = context
        context.scaleBy(x: size.width / 100, y: size.height / 100)
        let whole = moved(context, by: .drift)
        
        var body = whole
        if state == .idea {
            body = moved(body, by: mascot.jump)
        }
        body = moved(body, by: mascot.breath)
        body.fill(Path(mascot.outline), with: .color(bodyColor))
        body.stroke(Path(mascot.shine), with: .color(.white.opacity(0.38)), style: .witlyRound(5))
        
        var face = whole
        face.translateBy(x: 50, y: mascot.faceHeight)
        face.scaleBy(x: 1.04, y: 1.04)
        drawFace(in: face)
    }
    
    private func drawFace(in face: GraphicsContext) {
        switch state {
        case .rest:
            line([.move(-22, -5), .quad(-17, -12, -11, -5), .move(11, -5), .quad(16, -12, 22, -5)], 7, in: face)
            line([.move(-8, 8), .quad(-1, 14, 8, 8)], 6.8, in: face)
        case .idea:
            drawCheeks(in: face)
            var eyes = face
            eyes.scaleBy(x: -1, y: 1)
            line([.move(-16, -10), .line(-16, -6.5)], 8.6, in: eyes)
            line([.move(10, -6), .quad(16, -12, 22, -6)], 7.8, in: moved(eyes, by: .closedEye))
            if time != nil {
                line([.move(16, -10), .line(16, -6.5)], 8.6, in: moved(eyes, by: .openEye))
            }
            line([.move(-14, 5), .quad(0, 23, 14, 6)], 7.2, in: moved(face, by: .grin))
        case .think:
            for index in 0..<3 {
                dot(x: CGFloat(index - 1) * 18, y: 0, radius: 5.9, in: moved(face, by: .dot(index)))
            }
        case .read:
            drawCheeks(in: face)
            line([.move(-22, -5), .quad(-17, -12, -11, -5), .move(11, -5), .quad(16, -12, 22, -5)], 7, in: face)
            face.fill(Path([.move(-10, 4), .line(10, 4), .quad(15, 4, 12, 10), .curve(7, 21, -7, 21, -12, 10), .quad(-15, 4, -10, 4)]),
                      with: .color(faceColor))
        case .none:
            var brows = face
            brows.scaleBy(x: -1, y: 1)
            line([.move(-22, -7), .line(-13, -7), .move(11, -9), .line(20, -12)], 6.8, in: brows)
            dot(x: 0, y: 8, radius: 6, in: face)
        case .off:
            line([.move(-22, -8), .quad(0, -24, 22, -8), .move(-13, 2), .quad(0, -7, 13, 2)], 6.6, in: face)
            dot(x: 0, y: 13, radius: 4.6, in: face)
            // The gap beside the stroke.
            line([.move(-16, -17), .line(16, 16)], 13, bodyColor, in: face)
            line([.move(-16, -17), .line(16, 16)], 6.7, in: face)
        case .lock:
            // The shackle: a half circle from its left foot to its right one.
            var shackle = Path([.move(-10, -2), .line(-10, -8)])
            shackle.addArc(center: .init(x: 0, y: -8), radius: 10, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            shackle.addLine(to: .init(x: 10, y: -2))
            face.stroke(shackle, with: .color(faceColor), style: .witlyRound(6.5))
            face.fill(Path(roundedRect: .init(x: -18, y: -5, width: 36, height: 23), cornerRadius: 6, style: .circular), with: .color(faceColor))
            line([.move(0, 5), .line(0, 8)], 6, bodyColor, in: face)
        case .doze:
            line([.move(-23, 0), .quad(-18, 4, -13, 0), .move(2, 0), .quad(7, 4, 12, 0)], 6.5, in: face)
            dot(x: -5, y: 12, radius: 4.4, in: face)
            line([.move(8, -17), .line(20, -17), .line(9, -7), .line(21, -7)], 4.6, in: moved(face, by: .snore))
        }
    }
    
    private func drawCheeks(in face: GraphicsContext) {
        for x in [-23.0, 23] {
            face.fill(Path(ellipseIn: .init(x: x - 6, y: -0.8, width: 12, height: 7.6)), with: .color(faceColor.opacity(0.14)))
        }
    }
    
    // MARK: - Parts
    
    private func line(_ steps: [WitlyPathStep], _ width: CGFloat, _ color: Color? = nil, in context: GraphicsContext) {
        context.stroke(Path(steps), with: .color(color ?? faceColor), style: .witlyRound(width))
    }
    
    private func dot(x: CGFloat, y: CGFloat, radius: CGFloat, in context: GraphicsContext) {
        context.fill(Path(ellipseIn: .init(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)), with: .color(faceColor))
    }
    
    private func moved(_ context: GraphicsContext, by movement: WitlyMascotMovement) -> GraphicsContext {
        guard let time else { return context }
        let pose = movement.pose(at: time)
        var context = context
        context.translateBy(x: movement.pivot.x, y: movement.pivot.y + pose.drop)
        context.rotate(by: .degrees(pose.degrees))
        context.scaleBy(x: pose.width, y: pose.height)
        context.translateBy(x: -movement.pivot.x, y: -movement.pivot.y)
        context.opacity *= pose.opacity
        return context
    }
}

nonisolated extension WitlyMascot {
    var outline: [WitlyPathStep] {
        switch self {
        case .dub:
            [.move(6, 39), .curve(4, 22, 16, 13, 29, 21), .quad(34, 24, 37, 18), .curve(42, 6, 58, 6, 63, 18), .quad(66, 24, 71, 21),
             .curve(84, 13, 96, 22, 94, 39), .line(90, 62), .curve(87, 83, 72, 94, 55, 89), .quad(50, 87, 45, 89), .curve(28, 94, 13, 83, 10, 62), .close]
        case .bloom:
            [.move(34, 18), .curve(36, -3, 64, -3, 66, 18), .curve(84, 5, 99, 30, 84, 41), .curve(107, 46, 99, 74, 79, 71), .curve(87, 94, 59, 104, 50, 84),
             .curve(41, 104, 13, 94, 21, 71), .curve(1, 74, -7, 46, 16, 41), .curve(1, 30, 16, 5, 34, 18), .close]
        case .kit:
            [.move(10, 33), .curve(10, 10, 34, 6, 41, 24), .curve(44, 32, 56, 32, 59, 24), .curve(66, 6, 90, 10, 90, 33), .line(90, 64),
             .curve(90, 84, 78, 93, 61, 93), .line(39, 93), .curve(22, 93, 10, 84, 10, 64), .close]
        case .mochi:
            [.move(50, 24), .curve(78, 24, 95, 43, 96, 67), .curve(96.6, 84, 87, 90, 50, 90), .curve(13, 90, 3.4, 84, 4, 67), .curve(5, 43, 22, 24, 50, 24), .close]
        }
    }
    
    var shine: [WitlyPathStep] {
        switch self {
        case .dub: [.move(15, 36), .quad(14, 28, 21, 28)]
        case .bloom: [.move(14, 31), .quad(16, 24, 23, 24)]
        case .kit: [.move(19, 33), .quad(19, 25, 26, 23)]
        case .mochi: [.move(22, 47), .quad(30, 35, 43, 33)]
        }
    }
    
    var faceHeight: CGFloat {
        switch self {
        case .dub: 54
        case .bloom: 51
        case .kit: 59
        case .mochi: 61
        }
    }
}

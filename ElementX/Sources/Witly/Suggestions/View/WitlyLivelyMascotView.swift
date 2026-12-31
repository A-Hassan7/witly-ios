//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The mascot in the message field, for one that has its own drawing for that. It can rise above the field.
struct WitlyLivelyMascotView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyMascot) private var mascot
    
    let lively: WitlyLively
    let director: WitlyLivelyDirector
    let situation: WitlyLivelyDirector.Situation
    /// Whether the field is there to be seen.
    let isShown: Bool
    let size: CGFloat
    
    @State private var cover = WitlyCoverProbe()
    
    var body: some View {
        let canvasSize = size * (1 + 2 * WitlyLivelyDrawing.margin / WitlyLivelyDrawing.usualSize)
        // One view for both, as another one in its place would fade in with the card. It costs nothing while it is paused.
        SwiftUI.TimelineView(.animation(minimumInterval: nil, paused: !director.isMoving)) { timeline in
            let pose = director.pose(at: timeline.date)
            Canvas { context, canvas in
                WitlyLivelyDrawing(mascot: mascot, lively: lively, pose: pose, bodyColor: accent.fill, faceColor: accent.onFill, size: size)
                    .draw(in: context, canvas: canvas)
            }
        }
        .frame(width: canvasSize, height: canvasSize)
        .frame(width: size, height: size)
        .background { WitlyCoverProbeView(probe: cover) }
        .accessibilityHidden(true)
        .onChange(of: reduceMotion, initial: true) { director.reducesMotion = reduceMotion }
        .onChange(of: scenePhase, initial: true) { director.isActive = scenePhase == .active }
        .onChange(of: situation) { director.changed(to: situation) }
        .onChange(of: isShown) { appearedOrNot(isShown) }
        .onAppear {
            director.isCovered = { [cover] in cover.isCovered }
            appearedOrNot(isShown)
        }
        .onDisappear { appearedOrNot(false) }
    }
    
    private func appearedOrNot(_ isThere: Bool) {
        if isThere {
            director.appeared(lively, in: situation, view: ObjectIdentifier(cover))
        } else {
            director.disappeared(view: ObjectIdentifier(cover))
        }
    }
}

/// Knows whether a sheet, Element's or ours, or an alert is over the chat.
private final class WitlyCoverProbe {
    weak var view: UIView?
    
    /// That of the nearest view controller is also what one around it presents.
    var isCovered: Bool {
        var responder: UIResponder? = view
        while let current = responder {
            if let controller = current as? UIViewController {
                return controller.presentedViewController != nil
            }
            responder = current.next
        }
        return false
    }
}

private struct WitlyCoverProbeView: UIViewRepresentable {
    let probe: WitlyCoverProbe
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        probe.view = view
        return view
    }
    
    func updateUIView(_ view: UIView, context: Context) { }
}

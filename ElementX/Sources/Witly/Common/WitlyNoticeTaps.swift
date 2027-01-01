//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Which taps belong to a notice above every page, before iOS 26. There UIKit can ask the window twice for one tap, and the second answer
/// can be the view of the whole window instead of the button. Element's window takes that for a tap beside the notice, and lets it through
/// to the page below. So the place of the notice decides.
enum WitlyNoticeTaps {
    /// Nil where no notice is, and Element's own rule goes on.
    /// - Parameter hit: what UIKit finds at the point. Only asked for in a notice, as one more question can change what UIKit answers next.
    static func target(at point: CGPoint, in window: UIWindow, hit: @autoclosure () -> UIView?) -> UIView? {
        guard let root = window.rootViewController?.view, isNotice(at: point, in: window, below: root) else { return nil }
        guard let view = hit(), view !== window else { return root }
        return view
    }
    
    /// A notice, or where one with a button stood a moment ago.
    private static func isNotice(at point: CGPoint, in window: UIWindow, below view: UIView) -> Bool {
        guard !view.isHidden else { return false }
        if view is WitlyNoticeMarkView || view is WitlyTapStopView {
            return view.convert(view.bounds, to: window).contains(point)
        }
        return view.subviews.contains { isNotice(at: point, in: window, below: $0) }
    }
}

extension View {
    /// For a notice of ours that can stand above every page: a tap anywhere in its frame stays with it. From iOS 26 on it does so by itself.
    func witlyKeepsTapsOfNotice() -> some View {
        background {
            if #available(iOS 26, *) {
                EmptyView()
            } else {
                WitlyNoticeMark()
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Says where a notice is. Nothing is drawn, and it takes no tap itself.
struct WitlyNoticeMark: UIViewRepresentable {
    func makeUIView(context: Context) -> WitlyNoticeMarkView {
        let view = WitlyNoticeMarkView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ uiView: WitlyNoticeMarkView, context: Context) { }
}

final class WitlyNoticeMarkView: UIView { }

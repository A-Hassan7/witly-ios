//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit

extension View {
    /// Reacts on at least 44 by 44, around what is drawn smaller. The look and the place of everything stay.
    ///
    /// It belongs in the label of a button or in its style, as around the button it changes nothing for a finger.
    /// A number says how far the area may go on that side: half of the gap, where the next thing to tap has a larger area too.
    /// What is missing then goes to the other side.
    func witlyTapArea(leading: CGFloat = .infinity, trailing: CGFloat = .infinity, top: CGFloat = .infinity, bottom: CGFloat = .infinity) -> some View {
        contentShape([.interaction, .accessibility], WitlyTapArea(leading: leading, trailing: trailing, top: top, bottom: bottom))
    }
    
    /// The same around a button whose style has an area of its own, such as Compound's: what is missing around it reacts too.
    /// Only the button itself looks pressed.
    func witlyTapArea(around action: @escaping () -> Void) -> some View {
        contentShape(.accessibility, WitlyTapArea())
            .background {
                Color.clear
                    .contentShape(WitlyTapArea())
                    .onTapGesture(perform: action)
                    .accessibilityHidden(true)
            }
    }
}

/// The area of something to tap: all of it, and at least 44 by 44.
nonisolated struct WitlyTapArea: Shape {
    var leading: CGFloat = .infinity
    var trailing: CGFloat = .infinity
    var top: CGFloat = .infinity
    var bottom: CGFloat = .infinity
    
    func path(in rect: CGRect) -> Path {
        Path(area(around: rect))
    }
    
    func area(around rect: CGRect) -> CGRect {
        let sides = Self.growth(of: rect.width, start: leading, end: trailing)
        let ends = Self.growth(of: rect.height, start: top, end: bottom)
        return CGRect(x: rect.minX - sides.start, y: rect.minY - ends.start,
                      width: rect.width + sides.start + sides.end, height: rect.height + ends.start + ends.end)
    }
    
    private static func growth(of length: CGFloat, start: CGFloat, end: CGFloat) -> (start: CGFloat, end: CGFloat) {
        let missing = max(WitlyTokens.tapSize - length, 0)
        let atStart = min(start, max(missing / 2, missing - end))
        return (atStart, min(end, missing - atStart))
    }
}

/// The same for a view in a navigation bar: the bar gives it no more room than it draws in, and no touch beside that reaches it.
final class WitlyBarTapArea: NSObject, UIGestureRecognizerDelegate {
    private weak var view: UIView?
    private let action: () -> Void
    private lazy var recognizer = UITapGestureRecognizer(target: self, action: #selector(tapped))
    
    init(around view: UIView, action: @escaping () -> Void) {
        self.view = view
        self.action = action
        super.init()
        recognizer.delegate = self
    }
    
    /// Can be called again and again, as a bar can be another one later.
    func add(to bar: UIView?) {
        guard let bar, recognizer.view !== bar else { return }
        recognizer.view?.removeGestureRecognizer(recognizer)
        bar.addGestureRecognizer(recognizer)
    }
    
    /// Whether a point in the view's own coordinates is beside it and still in its area.
    func isBeside(_ point: CGPoint) -> Bool {
        guard let view, view.window != nil, !view.bounds.isEmpty else { return false }
        return !view.bounds.contains(point) && WitlyTapArea().area(around: view.bounds).contains(point)
    }
    
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // Another button keeps its own area.
        !(touch.view is UIControl) && isBeside(touch.location(in: view))
    }
    
    @objc private func tapped() {
        action()
    }
}

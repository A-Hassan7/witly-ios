//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit

/// A tap on the empty background of an open chat puts the keyboard away, as a drag does. What was typed stays, and a tap on a message does
/// what it always did.
///
/// One recognizer of the table decides by the place of the finger. A gesture of its own behind each row would leave it to SwiftUI whether a
/// tap on the text of a message, which is a view of UIKit, reaches what is behind it.
final class WitlyChatBackgroundTap: NSObject, UIGestureRecognizerDelegate {
    private weak var tableView: UITableView?
    private let isRowEmpty: (IndexPath) -> Bool
    
    /// - Parameter isRowEmpty: Whether a row counts as background as a whole, such as a date.
    init(on tableView: UITableView, isRowEmpty: @escaping (IndexPath) -> Bool) {
        self.tableView = tableView
        self.isRowEmpty = isRowEmpty
        super.init()
        let recognizer = UITapGestureRecognizer(target: self, action: #selector(putKeyboardAway))
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = self
        tableView.addGestureRecognizer(recognizer)
    }
    
    @objc func putKeyboardAway() {
        tableView?.window?.endEditing(true)
    }
    
    /// - Parameter point: In the table's own coordinates.
    func isBackground(_ point: CGPoint) -> Bool {
        guard let tableView else { return false }
        guard let indexPath = tableView.indexPathForRow(at: point), !isRowEmpty(indexPath) else { return true }
        // A row that doesn't say where its message is, such as one with only a button, is never background.
        guard let cell = tableView.cellForRow(at: indexPath) else { return false }
        let parts = WitlyMessagePart.marks(in: cell)
        return !parts.isEmpty && !parts.contains { $0.convert($0.bounds, to: tableView).contains(point) }
    }
    
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        isBackground(touch.location(in: tableView))
    }
    
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}

extension View {
    /// Says that this is a part of a message, where a tap isn't one on the background: the bubble with its reactions, who sent it, its status.
    func witlyMessagePart() -> some View {
        background { WitlyMessagePart() }
    }
}

struct WitlyMessagePart: UIViewRepresentable {
    final class MarkView: UIView { }
    
    static func marks(in view: UIView) -> [MarkView] {
        (view as? MarkView).map { [$0] } ?? view.subviews.flatMap { marks(in: $0) }
    }
    
    func makeUIView(context: Context) -> MarkView {
        let view = MarkView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ uiView: MarkView, context: Context) { }
}

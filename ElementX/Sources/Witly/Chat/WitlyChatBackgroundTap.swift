//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI
import UIKit

/// A tap on the empty background of an open chat puts the keyboard away, as a drag does. What was typed stays, and a tap on a message does
/// what it always did.
///
/// The background is of two kinds: beside the messages it is behind their rows (`WitlyRowBackground`), and where there is no row it is the
/// table itself.
final class WitlyChatBackgroundTap: NSObject, UIGestureRecognizerDelegate {
    private weak var tableView: UITableView?
    private let isRowEmpty: (IndexPath) -> Bool
    
    /// - Parameter isRowEmpty: Whether a row counts as background as a whole.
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
        return tableView.indexPathForRow(at: point).map(isRowEmpty) ?? true
    }
    
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        isBackground(touch.location(in: tableView))
    }
}

/// Behind a row, so it only gets the taps that nothing in the row takes.
struct WitlyRowBackground: View {
    let onTap: () -> Void
    
    var body: some View {
        Color.clear
            .contentShape(.rect)
            .onTapGesture(perform: onTap)
            .accessibilityHidden(true)
    }
}

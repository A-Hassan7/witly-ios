//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Whether the system is still moving something on a page, such as its search field, which opens with the page.
final class WitlyPageMotion {
    fileprivate weak var view: UIView?
    
    private var controller: UIViewController? {
        sequence(first: view as UIResponder?) { $0?.next }.lazy.compactMap { $0 as? UIViewController }.first
    }
    
    /// Right away if nothing moves. Else once it has ended, also when something else began to move by then.
    func whenOver(_ action: @escaping () -> Void) {
        let isWaiting = controller?.transitionCoordinator?.animate(alongsideTransition: nil) { _ in
            // The motion isn't quite over while it says so.
            Task { self.whenOver(action) }
        }
        if isWaiting != true {
            action()
        }
    }
}

/// Goes behind what is in a sheet, and says when iOS has brought the sheet up, however long that takes. `onAppear` comes as the sheet starts to
/// move, and `WitlyPageMotion` finds no motion yet then.
struct WitlySheetIsUp: UIViewControllerRepresentable {
    let action: () -> Void
    
    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }
    
    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.action = action
    }
    
    final class Controller: UIViewController {
        var action: () -> Void = { }
        
        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
        }
        
        /// It has that from the page that iOS presents.
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            // The motion isn't quite over while it says so.
            Task { action() }
        }
    }
}

/// Goes behind the page.
struct WitlyPageMotionView: UIViewRepresentable {
    let motion: WitlyPageMotion
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ view: UIView, context: Context) {
        motion.view = view
    }
}

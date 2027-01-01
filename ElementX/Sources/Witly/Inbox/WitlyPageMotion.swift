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

/// Whether the keyboard is there, for a sheet that closes by itself. While a sheet with a keyboard closes, iOS counts the keyboard as if the
/// sheet was down already, all of it behind the keyboard. Then what is in it has no height left, and what stands at the bottom jumps to the top.
final class WitlyKeyboardWatch {
    private var isThere = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    
    /// - Parameter isLocal: it isn't the one of another app beside this one on an iPad.
    func comes(isLocal: Bool = true) {
        if isLocal {
            isThere = true
        }
    }
    
    func hasGone() {
        isThere = false
        waiting.forEach { $0.resume() }
        waiting = []
    }
    
    /// Right away without a keyboard. Else once it has gone, which has to be on its way already.
    /// - Parameter limit: should iOS never say that it has gone, nothing may wait for good.
    func gone(within limit: Duration = .seconds(1)) async {
        guard isThere else { return }
        let timer = Task {
            try? await Task.sleep(for: limit)
            if !Task.isCancelled {
                hasGone()
            }
        }
        await withCheckedContinuation { waiting.append($0) }
        timer.cancel()
    }
}

extension View {
    func witlyWatchesKeyboard(_ watch: WitlyKeyboardWatch) -> some View {
        onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            watch.comes(isLocal: note.userInfo?[UIResponder.keyboardIsLocalUserInfoKey] as? Bool ?? true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in watch.hasGone() }
    }
}

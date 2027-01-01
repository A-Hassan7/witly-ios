//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What is fixed at the foot of the page in front: the bar, a button or the message field, and the keyboard. A notice above every page stands
/// above it. Such a notice is in a window of its own, so the page can't tell it where that is.
final class WitlyFoot {
    static let shared = WitlyFoot()
    /// Between a notice and what is fixed below it, on every page.
    static let room: CGFloat = 12
    /// Between a notice and the home indicator on a page where nothing is fixed.
    static let roomWithoutFoot: CGFloat = 24
    
    private let marks = NSHashTable<WitlyFootMark.MarkView>.weakObjects()
    /// In the coordinates of the screen.
    private var keyboard: CGRect?
    private var cancellable: AnyCancellable?
    
    init(notificationCenter: NotificationCenter = .default) {
        // One that begins to float may tell only the second.
        cancellable = notificationCenter.publisher(for: UIResponder.keyboardWillChangeFrameNotification)
            .merge(with: notificationCenter.publisher(for: UIResponder.keyboardDidChangeFrameNotification))
            .sink { [weak self] in self?.keyboard = $0.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect }
    }
    
    /// That of the pages, not that of the notices.
    static var window: UIWindow? {
        UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }
    
    func add(_ mark: WitlyFootMark.MarkView) {
        marks.add(mark)
    }
    
    /// How far down a notice may go in this window.
    func endOfNotice(in window: UIWindow) -> CGFloat {
        let withoutFoot = window.bounds.maxY - window.safeAreaInsets.bottom - Self.roomWithoutFoot
        // Never lower than that: the keyboard of an iPad can begin below a small window.
        return top(in: window).map { min($0 - Self.room, withoutFoot) } ?? withoutFoot
    }
    
    /// The upper edge of the highest of them. Nil where nothing is fixed.
    private func top(in window: UIWindow) -> CGFloat? {
        var tops: [CGFloat] = []
        if let page = WitlyInboxPlace.frontPage(of: window), let pageView = page.viewIfLoaded {
            tops = marks.allObjects.filter { $0.isOn && $0.isDescendant(of: pageView) }.compactMap { Self.frame(of: $0, in: window)?.minY }
            // Since iOS 18 an iPad has the tabs at the top.
            tops += Self.bars(of: page).compactMap { Self.frame(of: $0, in: window) }.filter { $0.midY > window.bounds.midY }.map(\.minY)
        }
        // A keyboard that floats covers no edge, and one that has closed begins at the lower one.
        let screen = window.screen
        if let keyboard, !keyboard.isEmpty, keyboard.minY < screen.bounds.maxY - 1, keyboard.maxY >= screen.bounds.maxY - 1 {
            tops.append(window.convert(keyboard, from: screen.coordinateSpace).minY)
        }
        return tops.min()
    }
    
    private static func bars(of controller: UIViewController) -> [UIView] {
        var bars = controller.children.flatMap { Self.bars(of: $0) }
        if let tabs = controller as? UITabBarController, !tabs.isTabBarHidden {
            bars.append(tabs.tabBar)
        } else if let stack = controller as? UINavigationController, !stack.isToolbarHidden {
            bars.append(stack.toolbar)
        }
        return bars
    }
    
    /// Nil if it can't be seen, has no height, or is beside the middle, where the notices are: on an iPad two pages can be side by side.
    private static func frame(of view: UIView, in window: UIWindow) -> CGRect? {
        guard view.window === window, view.bounds.height >= 1,
              sequence(first: view, next: \.superview).allSatisfy({ !$0.isHidden && $0.alpha > 0.01 }) else { return nil }
        let frame = view.convert(view.bounds, to: window)
        let middle = window.bounds.midX
        return frame.minX <= middle && frame.maxX >= middle && frame.minY < window.bounds.maxY && frame.maxY > 0 ? frame : nil
    }
}

extension View {
    /// Says that this is fixed at the foot of its page, such as a button or the message field. The bar with the tabs and the keyboard are found
    /// without it. It goes around what is seen, without the space above that.
    /// - Parameter isOn: false while it is hidden or scrolls with the page.
    func witlyIsFoot(_ isOn: Bool = true) -> some View {
        background { WitlyFootMark(isOn: isOn) }
    }
}

struct WitlyFootMark: UIViewRepresentable {
    final class MarkView: UIView {
        var isOn = true
    }
    
    var isOn = true
    var foot = WitlyFoot.shared
    
    func makeUIView(context: Context) -> MarkView {
        let view = MarkView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        foot.add(view)
        return view
    }
    
    func updateUIView(_ view: MarkView, context: Context) {
        view.isOn = isOn
    }
}

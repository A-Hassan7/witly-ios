//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import QuickLook
import SwiftUI

/// Knows whether an inbox can really be seen, so that either its "No signal" or Element's "Offline" shows, never neither. A second
/// one does the same for the names of open chats.
///
/// `onAppear` and `onDisappear` don't tell: on its side, a large phone may hide the list next to a chat, and SwiftUI still
/// counts the inbox in it as shown.
final class WitlyInboxesOnScreen {
    private struct Inbox {
        weak var place: WitlyInboxPlace?
        let appeared: ContinuousClock.Instant
    }
    
    let isShown = CurrentValueSubject<Bool, Never>(false)
    /// Not told by the inbox: SwiftUI may put off what a hidden one hears. For open chats also while the server doesn't answer, or
    /// chats are being caught up on.
    var isOffline = false {
        didSet {
            if isOffline != oldValue {
                look()
            }
        }
    }
    
    private let pause: Duration
    private var inboxes: [UUID: Inbox] = [:]
    /// Also those whose view is gone from the window, as something lies over them.
    private let known = NSHashTable<WitlyInboxPlace>.weakObjects()
    
    /// What lies over an open chat. Nil while its name can be seen, and while no chat is open.
    var coverOverChat: UIView? {
        known.allObjects.lazy.compactMap(\.cover).first
    }
    
    /// Only runs without a connection. Nothing tells when a column is hidden or comes back. With one, every inbox counts as seen: if it
    /// went by the last look, Element's message could show for a moment when the connection goes again.
    private var looking: Task<Void, Never>?
    
    /// - Parameter pause: between two looks, and how long an inbox that has just appeared counts as seen. It may still be moving in.
    init(pause: Duration = .milliseconds(500)) {
        self.pause = pause
    }
    
    /// Nothing covers this inbox, as far as it knows.
    func add(_ id: UUID, at place: WitlyInboxPlace) {
        known.add(place)
        inboxes[id] = .init(place: place, appeared: inboxes[id]?.appeared ?? .now)
        look()
    }
    
    /// This inbox disappeared, or something covers it.
    func remove(_ id: UUID) {
        inboxes[id] = nil
        look()
    }
    
    private func look() {
        inboxes = inboxes.filter { $0.value.place != nil }
        let isShownNow = inboxes.values.contains { !isOffline || $0.place?.isSeen == true || $0.appeared.duration(to: .now) < pause && $0.place?.isCovered == false }
        if isShownNow != isShown.value {
            isShown.send(isShownNow)
        }
        
        if !isOffline || inboxes.isEmpty {
            looking?.cancel()
            looking = nil
        } else if looking == nil {
            looking = Task { [weak self, pause] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: pause)
                    guard !Task.isCancelled, let self else { return }
                    look()
                }
            }
        }
    }
}

/// Where an inbox, the name of an open chat, or the title of You or Ask Witly is in the window.
final class WitlyInboxPlace {
    weak var view: UIView?
    /// Something in the page of the chat itself. After another page has opened over the chat, iOS can keep the name in the top bar's
    /// views, as if it could still be seen.
    weak var page: UIView?
    private let noticesPages: Bool
    private let isUnderCall: @MainActor () -> Bool
    
    /// - Parameter noticesPages: whether a sheet or a page over it counts, for which `page` has to be set. The inbox knows that itself.
    init(noticesPages: Bool = false, isUnderCall: @escaping @MainActor () -> Bool = { WitlyNoSignal.isUnderCall() }) {
        self.noticesPages = noticesPages
        self.isUnderCall = isUnderCall
    }
    
    /// Whether at least half of its width is on the screen, and nothing lies over it.
    var isSeen: Bool {
        guard let view, let window = view.window, !isCovered, !noticesPages || page?.window === window else { return false }
        var seen = view.convert(view.bounds, to: window)
        let width = seen.width
        var next: UIView? = view
        while let current = next {
            if current.isHidden || current.alpha < 0.01 {
                return false
            }
            if current.clipsToBounds || current === window {
                seen = seen.intersection(current.convert(current.bounds, to: window))
            }
            next = current.superview
        }
        return !seen.isEmpty && seen.width >= width / 2
    }
    
    /// Whether something is known to lie over it. While it only moves in this is false, although it can't be seen yet.
    var isCovered: Bool {
        isUnderCall() || noticesPages && (isUnderNextPage || isUnderPage)
    }
    
    /// Another page was opened from the chat, such as chat info. True from the moment on in which it starts to slide in.
    private var isUnderNextPage: Bool {
        var next: UIResponder? = page
        while let current = next {
            if let controller = current as? UIViewController, let pages = (controller.parent as? UINavigationController)?.viewControllers,
               pages.contains(controller), pages.last !== controller {
                return true
            }
            next = current.next
        }
        return false
    }
    
    /// A sheet of half the height leaves the name of a chat free.
    private var isUnderPage: Bool {
        guard let view, let window = view.window, let root = window.rootViewController else { return false }
        let frame = view.convert(view.bounds, to: window)
        return Self.pages(over: root).contains { page in
            guard Self.isPage(page), let pageView = page.viewIfLoaded, pageView.window === window,
                  // You can be a sheet itself.
                  !view.isDescendant(of: pageView) else { return false }
            return pageView.convert(pageView.bounds, to: window).contains(CGPoint(x: frame.midX, y: frame.midY))
        }
    }
    
    /// Not a menu or a question, which are presented too.
    private static func isPage(_ controller: UIViewController) -> Bool {
        let isPage = controller.presentationController is UISheetPresentationController || controller is QLPreviewController
            || [.fullScreen, .overFullScreen].contains(controller.modalPresentationStyle)
        return isPage && !controller.isBeingDismissed && !(controller.viewIfLoaded.map(WitlyQuestionMark.isIn) ?? false)
    }
    
    /// The sheet or page in front of an open chat: the last one that was presented and reaches the top, or else the pages of the chat's
    /// own stack. Nil during a call, which lies over all of them.
    var cover: UIView? {
        guard noticesPages, !isUnderCall(), !isSeen, let page else { return nil }
        var stack: UIView?
        guard var root = sequence(first: page as UIResponder, next: \.next).lazy.compactMap({ $0 as? UIViewController }).first else { return nil }
        while let parent = root.parent {
            if let pages = parent as? UINavigationController, pages.viewControllers.contains(root), pages.viewControllers.last !== root {
                stack = pages.viewIfLoaded
            }
            root = parent
        }
        // The chat can also be in a tab that isn't in front. A page over everything takes the root itself out of the window.
        guard (stack ?? page).window != nil || root.viewIfLoaded?.window == nil else { return nil }
        let front = Self.pages(over: root).last { Self.isPage($0) && Self.reachesTop($0) }
        return front?.viewIfLoaded ?? stack
    }
    
    /// The sheet or page that lies over all others in this window, also a low one, or else what the window shows first.
    static func frontPage(of window: UIWindow) -> UIViewController? {
        guard let root = window.rootViewController else { return nil }
        return pages(over: root).last { isPage($0) && $0.viewIfLoaded?.window === window } ?? root
    }
    
    /// The page that opened from below and lies over all others that start above this height. Nil if one that fills the screen does.
    static func sheet(in window: UIWindow, startingAbove height: CGFloat) -> UIView? {
        let front = front(in: window, startingAbove: height)
        return front?.presentationController is UISheetPresentationController ? front?.viewIfLoaded : nil
    }
    
    /// The pages from the right of which the last one has this view in it. Nil if another page lies over it above this height.
    static func stack(showing view: UIView, in window: UIWindow, startingAbove height: CGFloat) -> UINavigationController? {
        // A page that fills the screen and has the view in it, as Delete account over the tabs, doesn't lie over it.
        guard view.window === window, front(in: window, startingAbove: height)?.viewIfLoaded.map(view.isDescendant(of:)) ?? true else { return nil }
        var found: UINavigationController?
        for controller in sequence(first: view as UIResponder, next: \.next).lazy.compactMap({ $0 as? UIViewController }) {
            guard let stack = controller.parent as? UINavigationController, stack.viewControllers.contains(controller) else { continue }
            guard stack.viewControllers.last === controller else { return nil }
            found = found ?? stack
        }
        return found
    }
    
    private static func front(in window: UIWindow, startingAbove height: CGFloat) -> UIViewController? {
        window.rootViewController.map { pages(over: $0) }?.last { page in
            guard isPage(page), let view = page.viewIfLoaded, view.window === window else { return false }
            return view.convert(view.bounds, to: window).minY < height
        }
    }
    
    /// A low sheet, such as Info on a photo, leaves the top bar of the page behind it free, and the room below that.
    private static func reachesTop(_ controller: UIViewController) -> Bool {
        guard let view = controller.viewIfLoaded, let window = view.window else { return false }
        return view.convert(view.bounds, to: window).minY < window.safeAreaInsets.top + WitlyConnectionNotice.usualEnd
    }
    
    /// Whichever controller presents them: a photo is opened from one deep inside the chat.
    private static func pages(over controller: UIViewController) -> [UIViewController] {
        var found = controller.children.flatMap { pages(over: $0) }
        if let page = controller.presentedViewController, page.presentingViewController === controller {
            found.append(page)
            found += pages(over: page)
        }
        return found
    }
}

/// Goes behind the page of an open chat.
struct WitlyChatPageView: UIViewRepresentable {
    let place: WitlyInboxPlace
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        place.page = uiView
    }
}

/// Goes behind the inbox, and is as large.
struct WitlyInboxPlaceView: UIViewRepresentable {
    let place: WitlyInboxPlace
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        place.view = uiView
    }
}

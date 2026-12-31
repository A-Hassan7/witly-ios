//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The way of the pill from the button Make, which the user has just tapped, up to its place under the title. The pill comes up far from
/// where they look, so this leads their eyes there. Any other pill, and all of them with Reduce Motion, fade in at their place.
///
/// The Make sheet lies over the page and is still closing meanwhile. So what travels is a copy in the window, above both, and the pill
/// itself waits in its place without being drawn.
final class WitlyPillTravel {
    private let places = NSHashTable<WitlyPillPlace>.weakObjects()
    
    static var duration: TimeInterval {
        #if DEBUG
        // Slower for a film or a test.
        if let seconds = ProcessInfo.witlySetting("WITLY_TRAVEL").flatMap(TimeInterval.init) {
            return seconds
        }
        #endif
        return WitlyTokens.Motion.pillTravels
    }
    
    func add(_ place: WitlyPillPlace) {
        places.add(place)
    }
    
    /// Make was tapped. If a pill comes of it, it isn't drawn before `go` or `giveUp`.
    /// - Parameter roomID: what it is made for. On an iPad the pill of Chats is on the screen beside that of the chat.
    /// - Returns: where the pill will stand. Nil if one stands there already, or none is seen once the sheet has closed.
    func expect(from start: WitlyPillStart, roomID: String?, reduceMotion: Bool) -> WitlyPillPlace? {
        guard !reduceMotion, start.isRightAboveThePage, let window = start.view?.window else { return nil }
        let free = places.allObjects.filter { $0.isFree && !$0.isAwaited && $0.view?.window === window }
        guard let place = free.first(where: { $0.roomID != nil && $0.roomID == roomID }) ?? free.first else { return nil }
        place.isAwaited = true
        return place
    }
    
    /// The sheet starts to close.
    /// - Parameter pill: a copy of the one that waits.
    func go(from start: WitlyPillStart, to place: WitlyPillPlace, pill: some View) {
        guard let button = start.view, let window = button.window, let target = place.view, target.window === window else {
            giveUp(place)
            return
        }
        let host = UIHostingController(rootView: pill)
        host.safeAreaRegions = []
        // The sheet and the page can be told to be dark, and the window not.
        host.overrideUserInterfaceStyle = button.traitCollection.userInterfaceStyle
        let page = target.convert(target.bounds, to: nil)
        let size = CGSize(width: page.width, height: host.sizeThatFits(in: .init(width: page.width, height: .greatestFiniteMagnitude)).height)
        let end = Self.center(of: size, in: page, below: place.paddingTop)
        guard size.height > 0, window.bounds.contains(end) else {
            giveUp(place)
            return
        }
        
        let view: UIView = host.view
        view.backgroundColor = .clear
        // The pill itself is there for a finger and for VoiceOver.
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        view.bounds = .init(origin: .zero, size: size)
        let from = button.convert(button.bounds, to: nil)
        view.center = .init(x: from.midX, y: from.midY)
        window.addSubview(view)
        view.layoutIfNeeded()
        
        // Not 0, which can't be turned back into a size.
        view.transform = .init(scaleX: 0.01, y: 0.01)
        UIView.animate(withDuration: Self.duration / 3, delay: 0, options: .curveEaseOut) {
            view.transform = .identity
        }
        UIView.animate(withDuration: Self.duration, delay: 0, options: .curveEaseOut) {
            view.center = end
        } completion: { _ in
            place.isAwaited = false
            // Once the pill is drawn. It also keeps `host` until then.
            DispatchQueue.main.async { host.view.removeFromSuperview() }
        }
    }
    
    /// Nothing is made, or it can't travel. A pill that waits fades in.
    func giveUp(_ place: WitlyPillPlace) {
        withAnimation(.easeOut(duration: 0.18)) { place.isAwaited = false }
    }
    
    /// - Parameter page: all of the container, which has no height yet while the pill is new.
    static func center(of pill: CGSize, in page: CGRect, below padding: CGFloat) -> CGPoint {
        .init(x: page.midX, y: page.minY + padding + pill.height / 2)
    }
}

/// Where a pill stands, or would.
@Observable
final class WitlyPillPlace {
    /// It is on its way, or will be soon, so it isn't drawn here yet.
    fileprivate(set) var isAwaited = false
    
    /// The chat it stands in.
    @ObservationIgnored var roomID: String?
    /// There is no pill here, and one could come.
    @ObservationIgnored var isFree = false
    @ObservationIgnored var paddingTop: CGFloat = 0
    @ObservationIgnored weak var view: UIView?
}

/// The button Make.
final class WitlyPillStart {
    weak var view: UIView?
    
    /// Whether the page shows once the sheet of the button has closed, and not another sheet, such as "Your creations".
    var isRightAboveThePage: Bool {
        var responder = view?.next
        while let next = responder, !(next is UIViewController) {
            responder = next.next
        }
        guard let page = (responder as? UIViewController)?.presentingViewController else { return false }
        return page.presentingViewController == nil
    }
}

/// In the background of what has to be found in the window.
struct WitlyPillMark: UIViewRepresentable {
    let onView: (UIView) -> Void
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        onView(view)
        return view
    }
    
    func updateUIView(_ view: UIView, context: Context) {
        onView(view)
    }
}

/// The copy that travels. It says what the pill says, also if that changes on the way.
struct WitlyTravellingPill: View {
    let assistant: WitlyAssistant
    let accent: WitlyAccent
    
    var body: some View {
        Group {
            if let content = assistant.making.content {
                WitlyMakingPill(content: content, status: assistant.making, store: assistant.creations) { _ in } onOpenAll: { } onTryAgain: { _ in }
            }
        }
        .padding(.horizontal, WitlyMakingPillContainer.paddingHorizontal)
        .frame(maxWidth: .infinity)
        .environment(\.witlyAccent, accent)
    }
}

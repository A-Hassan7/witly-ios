//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The way of a new pill after a tap on Make: it appears above the message field, waits there until it is noticed, rises to its place under
/// the title, and calms down. With Reduce Motion it fades in at its place, and calms down there. All numbers are in `WitlyTokens.Pill`.
///
/// Nothing of this starts before the Make sheet has gone, however long the server takes: under or beside a sheet that closes, nobody sees it.
/// What travels is a copy in the window. The pill itself waits in its place without being drawn, and takes over once the copy is there.
final class WitlyPillTravel {
    /// The movement can't go on. The pill is drawn in its place then.
    private struct Interruption: Error { }
    
    private typealias Numbers = WitlyTokens.Pill
    
    private let places = NSHashTable<WitlyPillPlace>.weakObjects()
    private let fields = NSHashTable<UIView>.weakObjects()
    private let rows = NSHashTable<UIView>.weakObjects()
    
    /// How many times slower than in the app, for a film or a test.
    static var slowness: Double {
        #if DEBUG
        if let seconds = ProcessInfo.witlySetting("WITLY_TRAVEL").flatMap(TimeInterval.init) {
            return seconds / Numbers.all
        }
        #endif
        return 1
    }
    
    func add(_ place: WitlyPillPlace) {
        places.add(place)
    }
    
    /// A message field, above which a pill can start.
    func add(field: UIView) {
        fields.add(field)
    }
    
    /// A row of buttons right above a message field. The pill starts above it then, and not on its buttons.
    func add(row: UIView) {
        rows.add(row)
    }
    
    /// Make was tapped. If a pill comes of it, it isn't drawn before `go` or `giveUp`.
    /// - Parameters:
    ///   - roomID: what it is made for. On an iPad the pill of Chats is on the screen beside that of the chat.
    ///   - held: what the pill says now, and goes on saying until the new one is there.
    /// - Returns: where the pill will stand. Nil if that isn't seen once the sheet has closed.
    func expect(from sheet: WitlyPillSheet, roomID: String?, held: WitlyMakingStatus.Content?) -> WitlyPillPlace? {
        sheet.controller = WitlyPillSheet.controller(of: sheet.view)
        guard let window = sheet.view?.window, let page = sheet.controller?.presentingViewController else { return nil }
        // What shows once the sheet has closed: the app, or a sheet such as Ask Witly over a chat. "Your creations" has no place.
        let shown: UIView = Self.root(of: page).view
        let usable = places.allObjects.filter { !$0.isAwaited && $0.view?.window === window && $0.view?.isDescendant(of: shown) == true }
        guard let place = usable.first(where: { $0.roomID != nil && $0.roomID == roomID }) ?? usable.first else { return nil }
        place.held = held
        place.isAwaited = true
        return place
    }
    
    /// The sheet was told to close.
    /// - Parameters:
    ///   - sheet: the one with the button.
    ///   - place: what `expect` returned.
    ///   - held: what the pill says without the new creation, until that is there.
    ///   - pill: the copy, in full colour.
    ///   - reduceMotion: whether nothing may rise.
    ///   - onAppear: the user can see it from now on.
    ///   - onOpen: the copy was tapped.
    func go(from sheet: WitlyPillSheet, to place: WitlyPillPlace, held: WitlyMakingStatus.Content?, pill: some View, reduceMotion: Bool,
            onAppear: () -> Void, onOpen: @escaping () -> Void) async {
        place.held = held
        // iOS brings a keyboard back that was open before the sheet, such as that of the search in Chats.
        let putKeyboardAway = { [self] in
            if !reduceMotion {
                putAwayKeyboardInTheWay(of: place)
            }
        }
        guard await hasGone(sheet, meanwhile: putKeyboardAway) else {
            giveUp(place)
            return
        }
        try? await Task.sleep(for: .seconds(Numbers.afterSheet * Self.slowness))
        putKeyboardAway()
        if reduceMotion {
            await fadeIn(at: place, onAppear: onAppear)
        } else {
            await rise(to: place, pill: pill, onAppear: onAppear, onOpen: onOpen)
        }
    }
    
    /// Nothing is made, or it can't travel. A pill that waits fades in.
    func giveUp(_ place: WitlyPillPlace) {
        withAnimation(.easeOut(duration: 0.18)) { place.arrive(isFull: false) }
    }
    
    /// - Parameters:
    ///   - pill: its size at its place.
    ///   - page: all of the container, which has no height yet while the pill is new.
    ///   - padding: the space above it there.
    ///   - isTrailing: whether it stands at the right.
    static func end(of pill: CGSize, in page: CGRect, below padding: CGFloat, isTrailing: Bool = false) -> CGPoint {
        .init(x: isTrailing ? page.maxX - WitlyMakingPillContainer.paddingHorizontal - pill.width / 2 : page.midX,
              y: page.minY + padding + pill.height / 2)
    }
    
    /// Straight below its end, and never above it.
    /// - Parameters:
    ///   - pill: its size at its place.
    ///   - end: its middle there.
    ///   - edge: what it stands above: the message field, or the lower edge of the page.
    static func start(of pill: CGSize, scale: CGFloat, to end: CGPoint, above edge: CGFloat) -> CGPoint {
        .init(x: end.x, y: max(end.y, edge - Numbers.aboveField - pill.height * scale / 2))
    }
    
    // MARK: - Private
    
    /// The outermost one of a sheet, or of what is below all sheets.
    private static func root(of controller: UIViewController) -> UIViewController {
        var root = controller
        while let parent = root.parent {
            root = parent
        }
        return root
    }
    
    /// A sheet is in the window until its last frame, also after a swipe or a slow closing.
    private func hasGone(_ sheet: WitlyPillSheet, meanwhile: () -> Void) async -> Bool {
        let limit = ContinuousClock.now + .seconds(3)
        while sheet.controller?.viewIfLoaded?.window != nil {
            guard ContinuousClock.now < limit else { return false }
            meanwhile()
            try? await Task.sleep(for: .milliseconds(16))
        }
        return true
    }
    
    /// Without a message field the pill would start behind the keyboard.
    private func putAwayKeyboardInTheWay(of place: WitlyPillPlace) {
        guard let target = place.view, let window = target.window,
              fieldTop(on: target.convert(target.bounds, to: nil), around: target, in: window) == nil else { return }
        window.endEditing(true)
    }
    
    private func fadeIn(at place: WitlyPillPlace, onAppear: () -> Void) async {
        place.arrive(isFull: true)
        tap()
        onAppear()
        try? await Task.sleep(for: .seconds((Numbers.Reduced.appears + Numbers.Reduced.staysFull) * Self.slowness))
        calmDown(place, duration: Numbers.Reduced.calms)
    }
    
    private func rise(to place: WitlyPillPlace, pill: some View, onAppear: () -> Void, onOpen: @escaping () -> Void) async {
        guard let target = place.view, let window = target.window else {
            giveUp(place)
            return
        }
        let host = UIHostingController(rootView: pill)
        host.safeAreaRegions = []
        // The page can be told to be dark, and the window not.
        host.overrideUserInterfaceStyle = target.traitCollection.userInterfaceStyle
        let page = target.convert(target.bounds, to: nil)
        let room = CGSize(width: page.width - 2 * WitlyMakingPillContainer.paddingHorizontal, height: .greatestFiniteMagnitude)
        let size = host.sizeThatFits(in: room)
        let end = Self.end(of: size, in: page, below: place.paddingTop, isTrailing: place.isTrailing)
        guard size.width > 0, size.height > 0, window.bounds.contains(end) else {
            giveUp(place)
            return
        }
        // With large text it can be as wide as the page already, and in Chats it stands near the edge.
        let scale = min(Numbers.scale, 2 * min(end.x - page.minX, page.maxX - end.x) / size.width)
        let start = { [self] in Self.start(of: size, scale: scale, to: end, above: lowerEdge(of: page, around: target, in: window)) }
        
        let view: UIView = host.view
        view.backgroundColor = .clear
        view.bounds = .init(origin: .zero, size: size)
        view.center = start()
        view.transform = .init(scaleX: Numbers.startsAt, y: Numbers.startsAt)
        view.alpha = 0
        var isOpened = false
        let layer = WitlyTravellingPillLayer(pill: view) { isOpened = true }
        layer.frame = window.bounds
        layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(layer)
        layer.layoutIfNeeded()
        
        let started = ContinuousClock.now
        func wait(until seconds: TimeInterval, meanwhile: () -> Void = { }) async throws {
            let moment = started + .seconds(seconds * Self.slowness)
            while ContinuousClock.now < moment {
                // The user has opened it, or has gone to another page.
                guard !isOpened, place.view?.window === window else { throw Interruption() }
                meanwhile()
                try? await Task.sleep(until: min(moment, .now + .milliseconds(50)), clock: .continuous)
            }
            guard !isOpened, place.view?.window === window else { throw Interruption() }
        }
        
        do {
            onAppear()
            animate(Numbers.appears, .curveEaseOut) {
                view.alpha = 1
                view.transform = .init(scaleX: scale, y: scale)
            }
            try await wait(until: Numbers.risesAt) {
                // The keyboard can come back once the sheet has gone, and takes the field up with it.
                let new = start()
                if abs(new.y - view.center.y) > 1 {
                    UIView.animate(withDuration: 0.25) { view.center = new }
                }
            }
            animate(Numbers.rises, .curveEaseInOut) {
                view.center = .init(x: end.x, y: end.y - Numbers.tooHigh)
                view.transform = .identity
            }
            try await wait(until: Numbers.arrivesAt)
            tap()
            animate(Numbers.settles, .curveEaseInOut) { view.center = end }
            try await wait(until: Numbers.arrivesAt + Numbers.settles)
            let isIntoAnother = place.held != nil
            place.arrive(isFull: true)
            layer.isUserInteractionEnabled = false
            if isIntoAnother {
                // That one takes a moment to change into both.
                UIView.animate(withDuration: 0.24) { layer.alpha = 0 } completion: { _ in layer.removeFromSuperview() }
            } else {
                // Once the pill itself is drawn.
                DispatchQueue.main.async { layer.removeFromSuperview() }
            }
            try? await Task.sleep(until: started + .seconds(Numbers.calmsAt * Self.slowness), clock: .continuous)
            calmDown(place, duration: Numbers.calms)
        } catch {
            layer.removeFromSuperview()
            giveUp(place)
            if isOpened {
                onOpen()
            }
        }
        // Until here, as only the view is in the window.
        withExtendedLifetime(host) { }
    }
    
    /// The top of the message field, or of the row of buttons above it. Without a field that of what is at the foot of the page.
    private func lowerEdge(of page: CGRect, around target: UIView, in window: UIWindow) -> CGFloat {
        if let top = fieldTop(on: page, around: target, in: window) {
            return top
        }
        guard let view = WitlyPillSheet.controller(of: target)?.view else { return window.bounds.maxY - window.safeAreaInsets.bottom }
        return view.convert(view.safeAreaLayoutGuide.layoutFrame, to: nil).maxY
    }
    
    /// A message field stands above the keyboard, and its row above that.
    private func fieldTop(on page: CGRect, around target: UIView, in window: UIWindow) -> CGFloat? {
        // A chat under the sheet that the pill stands in has a field too.
        guard let shown = WitlyPillSheet.controller(of: target).map(Self.root)?.view else { return nil }
        func tops(of views: NSHashTable<UIView>) -> [CGFloat] {
            views.allObjects.filter { $0.window === window && $0.isDescendant(of: shown) }.map { $0.convert($0.bounds, to: nil) }
                .filter { $0.minX < page.midX && $0.maxX > page.midX && $0.height > 0 && $0.minY < window.bounds.maxY }
                .map(\.minY)
        }
        guard let field = tops(of: fields).max() else { return nil }
        return min(field, tops(of: rows).max() ?? field)
    }
    
    private func animate(_ duration: TimeInterval, _ curve: UIView.AnimationOptions, _ changes: @escaping () -> Void) {
        UIView.animate(withDuration: duration * Self.slowness, delay: 0, options: [curve, .beginFromCurrentState], animations: changes)
    }
    
    private func calmDown(_ place: WitlyPillPlace, duration: TimeInterval) {
        withAnimation(.easeInOut(duration: duration * Self.slowness)) { place.isFull = false }
    }
    
    private func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

/// Where a pill stands, or would.
@Observable
final class WitlyPillPlace {
    /// A new one is on its way, or will be soon.
    fileprivate(set) var isAwaited = false
    /// It has just come, and has its full colour for a moment.
    fileprivate(set) var isFull = false
    /// What the pill that is here already says until then.
    fileprivate(set) var held: WitlyMakingStatus.Content?
    /// The pill was swiped away and is on its way into the title line. The small sign has its place there, and isn't drawn yet.
    var isShrinking = false
    
    /// The chat it stands in.
    @ObservationIgnored var roomID: String?
    @ObservationIgnored var paddingTop: CGFloat = 0
    @ObservationIgnored var isTrailing = false
    @ObservationIgnored weak var view: UIView?
    /// Of the small sign in the title line of the same page.
    @ObservationIgnored weak var smallView: UIView?
    /// What a tap on it does.
    @ObservationIgnored var onOpen: (WitlyCreation) -> Void = { _ in }
    /// What a tap on the small sign does. The sheets belong to the container of the pill.
    @ObservationIgnored var onOpenSmall: () -> Void = { }
    
    /// Whether it is laid out without being drawn.
    var isHidden: Bool {
        isAwaited && held == nil
    }
    
    /// Whether a swipe or VoiceOver may put away what stands here.
    var canPutAway: Bool {
        !isAwaited
    }
    
    /// - Parameter content: what there is to say by now.
    /// - Returns: what the pill of this page says, also while it is hidden.
    func shown(of content: WitlyMakingStatus.Content?) -> WitlyMakingStatus.Content? {
        isAwaited ? held ?? content : content
    }
    
    /// From the middle of the pill to that of the small sign. Nil if one of them isn't on the screen.
    func wayToSmall(from pill: CGSize) -> CGSize? {
        guard let view, let smallView, let window = view.window, smallView.window === window, !smallView.bounds.isEmpty else { return nil }
        let start = WitlyPillTravel.end(of: pill, in: view.convert(view.bounds, to: nil), below: paddingTop, isTrailing: isTrailing)
        let end = smallView.convert(smallView.bounds, to: nil)
        return .init(width: end.midX - start.x, height: end.midY - start.y)
    }
    
    fileprivate func arrive(isFull: Bool) {
        self.isFull = isFull
        isAwaited = false
        held = nil
    }
}

/// The sheet with the button Make.
final class WitlyPillSheet {
    /// Anything in it.
    weak var view: UIView?
    /// Found by `expect`, as `view` can't tell it any more once it is out of the sheet.
    fileprivate(set) weak var controller: UIViewController?
    
    static func controller(of view: UIView?) -> UIViewController? {
        var responder = view?.next
        while let next = responder, !(next is UIViewController) {
            responder = next.next
        }
        return responder as? UIViewController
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

/// Lies over the window with the copy in it. Only a finger on the copy, wherever that is just now, is for it. The page has all others.
private final class WitlyTravellingPillLayer: UIView {
    private let pill: UIView
    private let onTap: () -> Void
    
    init(pill: UIView, onTap: @escaping () -> Void) {
        self.pill = pill
        self.onTap = onTap
        super.init(frame: .zero)
        pill.isUserInteractionEnabled = false
        // VoiceOver is told that it appears, and finds the pill itself two seconds later.
        accessibilityElementsHidden = true
        addSubview(pill)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        (pill.layer.presentation() ?? pill.layer).frame.contains(point) ? self : nil
    }
    
    @objc private func tapped() {
        onTap()
    }
}

/// The copy that travels. It says what was asked for, also if that is ready on the way: the pill itself says so then.
struct WitlyTravellingPill: View {
    let content: WitlyMakingStatus.Content
    let assistant: WitlyAssistant
    let accent: WitlyAccent
    
    var body: some View {
        WitlyMakingPill(content: content, status: assistant.making, store: assistant.creations, isFull: true, onPutAway: { }) { _ in } onOpenAll: { } onTryAgain: { _ in }
            .environment(\.witlyAccent, accent)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension EnvironmentValues {
    /// For a Make sheet that a chat opened: it goes, and GIFs and memes open in the chat. False if they can't now.
    @Entry var witlyOpensPopularInChat: (@MainActor () -> Bool)?
}

extension WitlyRoomSuggestionsViewModel {
    /// Whether the row under the card has "GIFs and memes". It costs no AI credits, so it is there without any too.
    var hasPopularPill: Bool {
        assistant.popular.isAvailable
    }
    
    /// Whether the row has only "GIFs and memes": after a tap on the mascot that brought a note and no reply.
    var isOnlyPopularPillUp: Bool {
        guard let ideaCard, hasPopularPill, !isOff, !isCardUp, !isRowUp(isOnSide: ideaCard.isOnSide) else { return false }
        return ideaCard.canTakeIdea && !ideaCard.isMenuShown && !ideaCard.isPopularShown && ideaCard.hasRoomForRowUnderNote
    }
    
    var isPopularUp: Bool {
        guard let ideaCard, !isOff else { return false }
        return ideaCard.isPopularShown && ideaCard.canTakeIdea
    }
    
    /// The sheet with GIFs and memes, from wherever it is opened: always on GIFs, with what is popular. KLIPY is asked for nothing else.
    func openPopular() {
        openPopular(for: nil)
    }
    
    /// - Parameter reply: The held message that it was opened for.
    func openPopular(for reply: WitlyPopularReply?) {
        guard let ideaCard, ideaCard.canTakeIdea, popularTarget.open(for: reply) else { return }
        popularSearch.showPopular(.gif)
        popularSpot.reset()
        movePopular { ideaCard.openPopular() }
    }
    
    /// From a Make sheet of this chat, which goes first.
    func openPopularFromMake() -> Bool {
        guard let ideaCard, ideaCard.canTakeIdea, !popularTarget.isSending else { return false }
        opensPopularAfterMake = true
        photoToMakeFrom = nil
        ideaToMake = nil
        draftToMake = nil
        isMakePresented = false
        return true
    }
    
    /// Once it is off the screen.
    func makeSheetClosed() {
        guard opensPopularAfterMake else { return }
        opensPopularAfterMake = false
        openPopular()
    }
    
    /// Back to the row, with the same reply or note.
    func closePopular() {
        movePopular { ideaCard?.closePopular() }
    }
    
    /// A tap on the mascot: all of it goes.
    func putPopularAway() {
        guard let ideaCard else { return }
        movePopular {
            ideaCard.closePopular()
            if isDubShowing {
                ideaCard.putAway()
            } else {
                ideaCard.close()
            }
        }
    }
    
    func movePopular(_ change: () -> Void) {
        WitlyTokens.Motion.play(UIAccessibility.isReduceMotionEnabled ? nil : WitlyTokens.Motion.cardRoom, change)
    }
}

/// What a chat knows of its sheet with GIFs and memes, and where that stands. It is drawn over the whole app, so that it can also cover the title
/// line, and goes with its chat.
@Observable
final class WitlyPopularSpot {
    /// The full page, by the user or for a search.
    var isPulledUp = false
    /// The room that each view of the chat keeps for it. The chat can be built anew with the same model, as when a large iPhone is turned or a
    /// window gets wider, and the new view can appear before the old one has gone.
    private var rooms: [AnyHashable: CGRect] = [:]
    /// The one that came last. Only that one counts.
    private var area: AnyHashable?
    /// Not while another page is over the chat.
    fileprivate(set) var isInView = false
    fileprivate(set) var accent = WitlyAccent.coral
    fileprivate(set) var restTime = WitlyRestTime.popular
    let choice: WitlyPopularChoice
    private(set) var place = WitlyPopularPlace()
    @ObservationIgnored fileprivate weak var window: UIWindow?
    
    init(popular: WitlyPopular) {
        choice = .init(popular: popular)
    }
    
    /// It opens, or was opened for another message.
    func reset() {
        isPulledUp = false
        choice.close()
        place = .init()
    }
    
    /// The room on the screen. It ends where the message field begins.
    var room: CGRect {
        area.flatMap { rooms[$0] } ?? .zero
    }
    
    func measured(_ room: CGRect, of area: AnyHashable) {
        rooms[area] = room
    }
    
    /// - Parameter area: Which view of the chat it is.
    func appeared(area: AnyHashable) {
        self.area = area
    }
    
    func isInFront(area: AnyHashable) -> Bool {
        area == self.area
    }
    
    func cameIntoView(area: AnyHashable, in window: UIWindow?) {
        appeared(area: area)
        self.window = window
        withAnimation(.easeOut(duration: 0.2)) { isInView = true }
    }
    
    /// It won't come back.
    func forget(area: AnyHashable) {
        wentOutOfView(area: area)
        rooms[area] = nil
    }
    
    func wentOutOfView(area: AnyHashable) {
        guard isInView, isInFront(area: area) else { return }
        if choice.opened == nil {
            // The list is a new one when it comes back.
            place.leave()
        }
        withAnimation(.easeOut(duration: 0.2)) { isInView = false }
    }
}

/// The open chats, for the sheet that lies over all of the app.
@Observable
final class WitlyPopularLayer {
    static let shared = WitlyPopularLayer()
    
    private(set) var chats: [WitlyRoomSuggestionsViewModel] = []
    
    func appeared(_ chat: WitlyRoomSuggestionsViewModel, area: AnyHashable) {
        chat.popularSpot.appeared(area: area)
        remove(chat)
        chats.append(chat)
    }
    
    func disappeared(_ chat: WitlyRoomSuggestionsViewModel, area: AnyHashable) {
        guard chat.popularSpot.isInFront(area: area) else { return }
        remove(chat)
    }
    
    /// For good.
    func remove(_ chat: WitlyRoomSuggestionsViewModel) {
        chats.removeAll { $0 === chat }
    }
}

// MARK: - In the chat

/// The room right above the message field that the chat keeps free for the floating sheet, so that the newest message stands over it.
struct WitlyPopularRoom: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.witlyPopularRestTime) private var restTime
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    /// Tells this view from another one of the same chat.
    @State private var area = UUID()
    
    private var height: CGFloat {
        let isAlwaysFull = WitlyPopularLayout.isAlwaysFull(textSize: dynamicTypeSize, isOnItsSide: verticalSizeClass == .compact)
        return viewModel.isPopularUp && !isAlwaysFull ? card.popularHeight + WitlyPopularPlacement.space : 0
    }
    
    var body: some View {
        let spot = viewModel.popularSpot
        Color.clear
            .frame(height: height)
            .allowsHitTesting(false)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { spot.measured($0, of: area) }
            .background { WitlyPopularWatch(spot: spot, area: area).allowsHitTesting(false).accessibilityHidden(true) }
            .onChange(of: accent, initial: true) { spot.accent = accent }
            .onChange(of: restTime, initial: true) { spot.restTime = restTime }
            .onAppear { WitlyPopularLayer.shared.appeared(viewModel, area: area) }
            .onDisappear { WitlyPopularLayer.shared.disappeared(viewModel, area: area) }
    }
}

/// Says when the chat comes and goes, from the start of a swipe back. SwiftUI says it only once the other page is there.
private struct WitlyPopularWatch: UIViewControllerRepresentable {
    let spot: WitlyPopularSpot
    let area: UUID
    
    func makeUIViewController(context: Context) -> Controller {
        .init(spot: spot, area: area)
    }
    
    func updateUIViewController(_ controller: Controller, context: Context) { }
    
    /// The chat was taken away without going out of view first, as when all of the app changes at a sign-out.
    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.spot.forget(area: controller.area)
    }
    
    final class Controller: UIViewController {
        fileprivate let spot: WitlyPopularSpot
        fileprivate let area: UUID
        
        init(spot: WitlyPopularSpot, area: UUID) {
            self.spot = spot
            self.area = area
            super.init(nibName: nil, bundle: nil)
        }
        
        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("Not from a storyboard")
        }
        
        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            spot.cameIntoView(area: area, in: view.window)
        }
        
        /// After a swipe back that was let go halfway, iOS may say only this.
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            if !spot.isInView {
                spot.cameIntoView(area: area, in: view.window)
            }
        }
        
        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            spot.wentOutOfView(area: area)
        }
    }
}

// MARK: - Over the app

extension View {
    /// Draws the sheet with GIFs and memes of the open chat over all of it. Above nothing else: a call and every page that is presented lie over it.
    func witlyPopularOverChats(in window: UIWindow?) -> some View {
        modifier(WitlyPopularOverChats(window: window))
    }
}

private struct WitlyPopularOverChats: ViewModifier {
    let window: UIWindow?
    
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    /// Only in the window of the chat, and so never over the app lock, which has one of its own.
    private var chat: WitlyRoomSuggestionsViewModel? {
        guard let window else { return nil }
        return WitlyPopularLayer.shared.chats.last { $0.popularSpot.isInView && $0.popularSpot.window === window }
    }
    
    /// Nothing of the chat can be seen then, so VoiceOver finds nothing of it either.
    private var isCovered: Bool {
        guard let chat, chat.isPopularUp else { return false }
        return chat.popularSpot.isPulledUp || WitlyPopularLayout.isAlwaysFull(textSize: dynamicTypeSize, isOnItsSide: verticalSizeClass == .compact)
    }
    
    func body(content: Content) -> some View {
        content
            .accessibilityHidden(isCovered)
            .overlay {
                ZStack {
                    if let chat, let card = chat.ideaCard {
                        WitlyPopularOverChat(viewModel: chat, card: card)
                            .id(ObjectIdentifier(chat))
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The sheet has its own room for the bars, and the keyboard lies over it.
                .ignoresSafeArea()
            }
    }
}

/// Of one chat. Usually empty.
private struct WitlyPopularOverChat: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            if viewModel.isPopularUp {
                WitlyPopularPullable(viewModel: viewModel, card: card)
                    .transition(transition)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.witlyAccent, viewModel.popularSpot.accent)
        .environment(\.witlyPopularRestTime, viewModel.popularSpot.restTime)
    }
    
    private var transition: AnyTransition {
        reduceMotion ? .opacity.animation(.easeOut(duration: 0.2)) : .opacity.combined(with: .offset(y: 40))
    }
}

private struct WitlyPopularPullable: View {
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    let card: WitlyIdeaCard
    
    /// How far the finger has pulled it down, or up if it is less than 0.
    @State private var pulled: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    private var spot: WitlyPopularSpot {
        viewModel.popularSpot
    }
    
    private var isAlwaysFull: Bool {
        WitlyPopularLayout.isAlwaysFull(textSize: dynamicTypeSize, isOnItsSide: verticalSizeClass == .compact)
    }
    
    private var isFull: Bool {
        isAlwaysFull || spot.isPulledUp
    }
    
    private var placement: WitlyPopularPlacement {
        .init(room: spot.room, height: card.popularHeight, window: spot.window?.bounds.size ?? .init(width: spot.room.maxX, height: spot.room.maxY),
              insets: spot.window?.safeAreaInsets ?? .zero, floats: !isAlwaysFull, isFull: isFull, pulled: reduceMotion ? 0 : pulled)
    }
    
    var body: some View {
        let placement = placement
        let frame = placement.frame
        let shape = UnevenRoundedRectangle(topLeadingRadius: WitlyPopularPlacement.corner, bottomLeadingRadius: placement.lowerCorner,
                                           bottomTrailingRadius: placement.lowerCorner, topTrailingRadius: WitlyPopularPlacement.corner)
        WitlyPopularSheet(assistant: viewModel.assistant, roomID: viewModel.roomID, roomName: viewModel.room.name, search: viewModel.popularSearch,
                          target: viewModel.popularTarget, choice: spot.choice, place: spot.place, isFull: isFull,
                          onGrip: isAlwaysFull ? nil : { move { spot.isPulledUp.toggle() } },
                          onSearching: { move { spot.isPulledUp = true } }, onClose: viewModel.closePopular)
            .safeAreaPadding(placement.padding)
            .frame(width: frame.width, height: frame.height, alignment: .top)
            .background(WitlyTokens.paper)
            .clipShape(shape)
            .overlay {
                // In dark the shadow can't be seen, and the sheet is as dark as the chat.
                if colorScheme == .dark {
                    shape.strokeBorder(WitlyTokens.edge, lineWidth: 1).allowsHitTesting(false)
                }
            }
            .background { shape.fill(WitlyTokens.paper).shadow(color: spot.accent.fill.opacity(0.3), radius: 8, y: 5) }
            .gesture(WitlyPopularPull(isFull: isFull, onChange: pull))
            .position(x: frame.midX, y: frame.midY)
            // The message field moves, as it does when the keyboard goes.
            .animation(reduceMotion ? nil : WitlyTokens.Motion.cardRoom, value: spot.room.maxY)
    }
    
    // MARK: - Private
    
    private func move(_ change: () -> Void) {
        WitlyTokens.Motion.play(reduceMotion ? nil : WitlyTokens.Motion.cardRoom, change)
    }
    
    private func pull(_ recognizer: UIPanGestureRecognizer) {
        let distance = recognizer.translation(in: nil).y
        switch recognizer.state {
        case .began, .changed:
            pulled = distance
        case .ended:
            switch WitlyPopularPlacement.end(ofPull: distance, velocity: recognizer.velocity(in: nil).y, isFull: isFull, isAlwaysFull: isAlwaysFull) {
            case .full: rest(pulledUp: true)
            case .floating: rest(pulledUp: false)
            // It goes from where the finger has left it.
            case .closed: viewModel.closePopular()
            }
        default:
            move { pulled = 0 }
        }
    }
    
    private func rest(pulledUp isPulledUp: Bool) {
        move {
            pulled = 0
            // Where it is always full it is so without this, and floats once the iPhone is upright again.
            if !isAlwaysFull {
                spot.isPulledUp = isPulledUp
            }
        }
    }
}

/// Where the sheet stands: floating over the message field, as the full page, or between the two under a finger.
nonisolated struct WitlyPopularPlacement: Equatable {
    enum End {
        case full
        case floating
        case closed
    }
    
    /// Beside the floating sheet, and above it up to the newest message.
    static let space: CGFloat = 8
    static let corner: CGFloat = 26
    
    /// What the chat keeps free for it. Its lower end is that of the floating sheet, and it is as wide as the chat.
    let room: CGRect
    /// Of the floating one.
    let height: CGFloat
    let window: CGSize
    let insets: UIEdgeInsets
    /// Not with the largest text, nor on an iPhone on its side.
    var floats = true
    let isFull: Bool
    /// By the finger, downwards.
    var pulled: CGFloat = 0
    
    private var floating: CGRect {
        .init(x: room.minX + Self.space, y: room.maxY - height, width: max(0, room.width - 2 * Self.space), height: height)
    }
    
    /// Right under the status bar. Beside the chat an iPad has its list of chats, which stays.
    private var full: CGRect {
        let start = room.minX <= insets.left ? 0 : room.minX
        let end = room.maxX >= window.width - insets.right ? window.width : room.maxX
        return .init(x: start, y: insets.top, width: max(0, end - start), height: max(0, window.height - insets.top))
    }
    
    /// 0 floating or below that, 1 as the full page.
    private var rise: CGFloat {
        let way = floating.minY - full.minY
        guard floats, way > 0 else { return isFull ? 1 : 0 }
        return min(1, max(0, (isFull ? 1 : 0) - pulled / way))
    }
    
    /// How far it is pulled below its lowest place.
    private var drop: CGFloat {
        max(0, isFull && floats ? full.minY + pulled - floating.minY : pulled)
    }
    
    var frame: CGRect {
        let (rise, floating, full) = (rise, floating, full)
        func between(_ low: CGFloat, _ high: CGFloat) -> CGFloat {
            low + (high - low) * rise
        }
        let origin = CGPoint(x: between(floating.minX, full.minX), y: between(floating.minY, full.minY))
        return .init(x: origin.x, y: origin.y + drop, width: between(floating.maxX, full.maxX) - origin.x, height: between(floating.maxY, full.maxY) - origin.y)
    }
    
    var lowerCorner: CGFloat {
        Self.corner * (1 - rise)
    }
    
    /// What the full page leaves free for the home indicator, and for the camera of an iPhone on its side.
    var padding: EdgeInsets {
        .init(top: 0, leading: full.minX == 0 ? insets.left * rise : 0, bottom: insets.bottom * rise, trailing: full.maxX == window.width ? insets.right * rise : 0)
    }
    
    /// Where a pull leads. One step: from the full page down to the floating sheet, and only from there away.
    static func end(ofPull distance: CGFloat, velocity: CGFloat, isFull: Bool, isAlwaysFull: Bool) -> End {
        // Where a quick one would come to rest.
        let way = distance + velocity * 0.15
        if isFull {
            guard way > 80 else { return .full }
            return isAlwaysFull ? .closed : .floating
        }
        return way < -40 ? .full : way > 80 ? .closed : .floating
    }
}

/// A finger that pulls the sheet, wherever it starts. One of UIKit's, as a `DragGesture` can't be put before what scrolls. Floating, the sheet
/// goes up before the results scroll. Down, the results scroll first, up to their start.
private struct WitlyPopularPull: UIGestureRecognizerRepresentable {
    let isFull: Bool
    let onChange: (UIPanGestureRecognizer) -> Void
    
    func makeCoordinator(converter: CoordinateSpaceConverter) -> WitlyPopularPullRule {
        .init()
    }
    
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        context.coordinator.isFull = isFull
        return recognizer
    }
    
    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.isFull = isFull
    }
    
    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onChange(recognizer)
    }
}

/// Which pulls are for the sheet.
final class WitlyPopularPullRule: NSObject, UIGestureRecognizerDelegate {
    var isFull = false
    /// The results, if the finger is on them.
    private(set) weak var scrollView: UIScrollView?
    
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touched(touch.view)
        return true
    }
    
    /// A text field scrolls too, but only its own words.
    func touched(_ view: UIView?) {
        let found = sequence(first: view) { $0?.superview }.first { $0 is UITextField || $0 is UIScrollView }
        scrollView = found as? UIScrollView
    }
    
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let recognizer = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        return pulls(velocity: recognizer.velocity(in: nil))
    }
    
    func pulls(velocity: CGPoint) -> Bool {
        guard abs(velocity.y) > abs(velocity.x) else { return false }
        guard velocity.y > 0 else { return !isFull }
        guard let scrollView else { return true }
        return scrollView.contentOffset.y <= -scrollView.adjustedContentInset.top
    }
    
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        other === scrollView?.panGestureRecognizer
    }
}

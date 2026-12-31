//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The chat that a finger moves, and the one whose buttons show. At most one at a time.
///
/// To the left, the buttons take the place of the row's end, so the picture and the name stay. To the right, the row makes room
/// for two others. A finger that goes on, a full swipe, does what the first of them does once it lifts.
@Observable
final class WitlyChatSwipe {
    static let buttonsWidth: CGFloat = 154
    /// A finger that went less far didn't mean it.
    static let enough: CGFloat = 38
    /// From here on a swipe to the right is a full one. Further than the buttons are wide, so that they can be opened without it.
    static let full: CGFloat = 200
    /// How long a finger rests on a chat for its menu.
    static let holdTime: Duration = .milliseconds(450)
    
    private(set) var roomID: String?
    /// How much of the row's end the buttons take.
    private(set) var buttons: CGFloat = 0
    /// How far the row has moved for the buttons at its start.
    private(set) var startButtons: CGFloat = 0
    /// Whether the chat changes between read and unread if the finger lifts now.
    private(set) var isFull = false
    /// Counts what can be felt.
    private(set) var ticks = 0
    
    private enum Side {
        case start, end
    }
    
    /// The buttons that were there when the finger came down.
    @ObservationIgnored private var openSide: Side?
    @ObservationIgnored private var isEnough = false
    @ObservationIgnored private var touchedRoomID: String?
    /// The chat under a finger that has moved since it came down.
    @ObservationIgnored private var movedRoomID: String?
    @ObservationIgnored private(set) var isHolding = false
    /// The menu of a held chat is over the list, so no finger can mean a chat.
    @ObservationIgnored var isMenuShown = false {
        didSet {
            if !isMenuShown, isHolding {
                // The row may never have been told that the finger lifted under the menu.
                touchedRoomID = nil
                isHolding = false
            }
        }
    }
    
    private var hasButtons: Bool {
        buttons > 0 || startButtons > 0
    }
    
    func isOpen(_ roomID: String) -> Bool {
        self.roomID == roomID && hasButtons
    }
    
    /// Whether the finger on this chat does something else than tap it.
    func isTouching(_ roomID: String) -> Bool {
        touchedRoomID == roomID
    }
    
    func began(_ roomID: String) {
        // The finger that held a chat may still move.
        guard !isHolding, !isMenuShown else { return }
        openSide = !isOpen(roomID) ? nil : buttons > 0 ? .end : .start
        if openSide == nil {
            close()
        }
        self.roomID = roomID
        touchedRoomID = roomID
        isEnough = false
    }
    
    /// - Parameters:
    ///   - distance: from where the finger came down, to the right.
    ///   - isStill: with Reduce Motion the row doesn't follow the finger.
    func moved(_ roomID: String, by distance: CGFloat, isStill: Bool = false) {
        guard self.roomID == roomID else { return }
        let isEnoughNow = abs(distance) > Self.enough
        if isEnoughNow, !isEnough {
            ticks += 1
        }
        isEnough = isEnoughNow
        let isFullNow = isFull(distance)
        if isFullNow != isFull {
            // Also on the way back, as lifting the finger then does something else.
            ticks += 1
            isFull = isFullNow
        }
        
        guard !isStill else { return }
        // Open buttons can only be closed the other way, so that one swipe never goes from one side to the other.
        switch openSide {
        case .end:
            buttons = Self.slowed(max(0, Self.buttonsWidth - distance), after: Self.buttonsWidth)
        case .start:
            startButtons = Self.slowed(max(0, Self.buttonsWidth + distance), after: Self.full)
        case nil:
            buttons = Self.slowed(max(0, -distance), after: Self.buttonsWidth)
            startButtons = Self.slowed(max(0, distance), after: Self.full)
        }
    }
    
    private func isFull(_ distance: CGFloat) -> Bool {
        switch openSide {
        case .end: false
        case .start: Self.buttonsWidth + distance > Self.full
        case nil: distance > Self.full
        }
    }
    
    /// - Returns: whether the chat changes between read and unread.
    func ended(_ roomID: String, by distance: CGFloat) -> Bool {
        guard self.roomID == roomID else { return false }
        let isLeft = distance < -Self.enough
        let isRight = distance > Self.enough
        guard !isFull(distance) else {
            close()
            return true
        }
        switch openSide {
        case .end: isRight ? close() : show(.end)
        case .start: isLeft ? close() : show(.start)
        case nil: isLeft ? show(.end) : isRight ? show(.start) : close()
        }
        return false
    }
    
    /// The gesture was stopped by something else.
    func cancelled(_ roomID: String) {
        guard self.roomID == roomID else { return }
        if let openSide {
            show(openSide)
        } else {
            close()
        }
    }
    
    func open(_ roomID: String) {
        self.roomID = roomID
        show(.end)
    }
    
    /// Those that a swipe to the right opens.
    func openStart(_ roomID: String) {
        self.roomID = roomID
        show(.start)
    }
    
    private func show(_ side: Side) {
        buttons = side == .end ? Self.buttonsWidth : 0
        startButtons = side == .start ? Self.buttonsWidth : 0
        isFull = false
    }
    
    func fingerCameDown(_ roomID: String) {
        if movedRoomID == roomID {
            movedRoomID = nil
        }
    }
    
    /// In any direction, also where no swipe can start. The row stays pressed then, but the finger doesn't rest on it.
    func fingerMoved(_ roomID: String) {
        movedRoomID = roomID
    }
    
    /// - Returns: whether the menu opens. Not under a finger that moved.
    @discardableResult
    func held(_ roomID: String) -> Bool {
        guard movedRoomID != roomID, touchedRoomID == nil, !isMenuShown else { return false }
        close()
        touchedRoomID = roomID
        isHolding = true
        ticks += 1
        return true
    }
    
    /// The finger lifted, which a button may still take for a tap.
    func released(_ roomID: String) {
        DispatchQueue.main.async { [self] in
            if touchedRoomID == roomID {
                touchedRoomID = nil
                isHolding = false
            }
        }
    }
    
    /// While the buttons of any chat show, a tap on a chat only closes them. The list may have just moved another chat under
    /// the finger, and opening a chat tells its sender that it was read.
    /// - Returns: whether the tap opens the chat.
    func tapped(_ roomID: String) -> Bool {
        guard !isTouching(roomID), !isMenuShown else { return false }
        let hadButtons = hasButtons
        close()
        return !hadButtons
    }
    
    /// SwiftUI can take a finger that swiped for a tap on the button it started on.
    /// - Returns: whether the button does something.
    func buttonTapped(_ roomID: String) -> Bool {
        guard !isTouching(roomID) else { return false }
        close()
        return true
    }
    
    /// The row left the list, maybe with the finger still on it. Then the gesture may never say that it ended.
    func disappeared(_ roomID: String) {
        if self.roomID == roomID {
            close()
        }
        if touchedRoomID == roomID {
            touchedRoomID = nil
            isHolding = false
        }
    }
    
    func close() {
        guard roomID != nil else { return }
        roomID = nil
        buttons = 0
        startButtons = 0
        isFull = false
    }
    
    /// Further than it needs to go, the row only follows slowly.
    private static func slowed(_ distance: CGFloat, after limit: CGFloat) -> CGFloat {
        distance <= limit ? distance : limit + (distance - limit) / 4
    }
}

/// A chat in the inbox that can be swiped and held.
struct WitlySwipeableChatRow: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    
    let room: HomeScreenRoom
    let context: HomeScreenViewModel.Context
    let swipe: WitlyChatSwipe
    /// Knows where the row is once it is held.
    let places: WitlyMenuPlaces
    let onAction: (WitlyChatAction) -> Void
    /// Also asked for by VoiceOver.
    let onHold: () -> Void
    
    @State private var height: CGFloat?
    @State private var hold: Task<Void, Never>?
    
    private var isActive: Bool {
        swipe.roomID == room.id
    }
    
    private var buttonsWidth: CGFloat {
        isActive ? swipe.buttons : 0
    }
    
    private var startWidth: CGFloat {
        isActive ? swipe.startButtons : 0
    }
    
    /// Where the text goes from right to left, so do the swipes.
    private var direction: CGFloat {
        layoutDirection == .rightToLeft ? -1 : 1
    }
    
    var body: some View {
        WitlyInboxListRow(room: room, context: context, isShort: buttonsWidth > WitlyChatSwipe.buttonsWidth / 2, onPress: pressed, onTap: tapped)
            // With less room for the text the row would change its height, and with it the list.
            .frame(height: isActive ? height : nil)
            .accessibilityActions {
                Button(UntranslatedL10n.screenWitlyInboxChatActions, action: onHold)
                ForEach(WitlyChatAction.all(for: room, canReport: context.viewState.reportRoomEnabled), id: \.self) { action in
                    Button(action.title) { onAction(action) }
                }
            }
            .padding(.leading, startWidth)
            .padding(.trailing, buttonsWidth - startWidth)
            // Overlays, so that they are always as high as the row.
            .overlay(alignment: .leading) {
                if startWidth > 0 {
                    startButtons
                }
            }
            .overlay(alignment: .trailing) {
                if buttonsWidth > 0 {
                    buttons
                }
            }
            .clipped()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { newHeight in
                if !isActive {
                    height = newHeight
                }
            }
            .background { WitlyMenuPlace(id: room.id, places: places) }
            .contentShape(.rect)
            .gesture(WitlyChatPan(isRightToLeft: layoutDirection == .rightToLeft,
                                  onDown: { swipe.fingerCameDown(room.id) },
                                  onMove: { swipe.fingerMoved(room.id) },
                                  onChange: panned))
            .onDisappear {
                hold?.cancel()
                swipe.disappeared(room.id)
            }
    }
    
    /// The first is at the edge. In a full swipe it takes the place of the other, as that is what happens once the finger lifts.
    private var startButtons: some View {
        let read = WitlyChatAction.read(room)
        return HStack(spacing: 0) {
            button(read, icon: read == .markAsRead ? \.markAsRead : \.markAsUnread, color: accent.onFill, background: accent.fill)
            if !swipe.isFull {
                favouriteButton
            }
        }
        .frame(width: startWidth)
        .clipped()
        .animation(reduceMotion ? nil : WitlyTokens.Motion.toggle, value: swipe.isFull)
    }
    
    private var buttons: some View {
        HStack(spacing: 0) {
            favouriteButton
            button(.mute(room), icon: room.badges.isMuteShown ? \.notifications : \.notificationsOff, color: accent.onFill, background: accent.fill)
        }
        .frame(width: buttonsWidth)
        .clipped()
    }
    
    private var favouriteButton: some View {
        button(.favourite(room), icon: room.isFavourite ? \.favouriteSolid : \.favourite, color: accent.text, background: accent.tint)
    }
    
    private func button(_ action: WitlyChatAction, icon: KeyPath<CompoundIcons, Image>, color: Color, background: Color) -> some View {
        Button {
            guard animate({ swipe.buttonTapped(room.id) }) else { return }
            onAction(action)
        } label: {
            label(action, icon: icon)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(color)
                .background(background)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(action.swipeIdentifier)
    }
    
    private func label(_ action: WitlyChatAction, icon: KeyPath<CompoundIcons, Image>) -> some View {
        VStack(spacing: 5) {
            CompoundIcon(icon, size: .medium, relativeTo: WitlyTokens.Fonts.note)
                .accessibilityHidden(true)
            Text(action.shortTitle)
                .font(WitlyTokens.Fonts.note.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        // It doesn't grow. With large text, holding the chat has the same in a menu.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 4)
    }
    
    // MARK: - Gestures
    
    private func tapped() -> Bool {
        animate { swipe.tapped(room.id) }
    }
    
    private func panned(_ recognizer: UIPanGestureRecognizer) {
        let distance = recognizer.translation(in: recognizer.view?.window).x * direction
        switch recognizer.state {
        case .began:
            swipe.began(room.id)
        case .changed:
            swipe.moved(room.id, by: distance, isStill: reduceMotion)
        case .ended:
            let changesRead = animate { swipe.ended(room.id, by: distance) }
            swipe.released(room.id)
            if changesRead {
                onAction(.read(room))
            }
        case .cancelled, .failed:
            animate { swipe.cancelled(room.id) }
            swipe.released(room.id)
        case .possible:
            break
        @unknown default:
            break
        }
    }
    
    /// Not a gesture: the button of the row would keep a long press on it from ever being noticed. The press ends by itself
    /// when the list scrolls. That the finger moved otherwise, `WitlyChatPan` notices.
    private func pressed(_ isPressed: Bool) {
        hold?.cancel()
        if isPressed {
            hold = Task {
                try? await Task.sleep(for: WitlyChatSwipe.holdTime)
                guard !Task.isCancelled, swipe.held(room.id) else { return }
                onHold()
            }
        } else if swipe.isHolding {
            swipe.released(room.id)
        }
    }
    
    @discardableResult
    private func animate<Result>(_ change: () -> Result) -> Result {
        withAnimation(reduceMotion ? nil : WitlyTokens.Motion.toggle, change)
    }
}

private extension WitlyChatAction {
    var swipeIdentifier: String {
        switch self {
        case .markAsRead, .markAsUnread: WitlyInboxA11yIdentifiers.swipeRead
        case .mute: WitlyInboxA11yIdentifiers.swipeMute
        case .favourite, .showInfo, .report, .remove: WitlyInboxA11yIdentifiers.swipeFavourite
        }
    }
}

// MARK: - Recogniser

/// A finger that goes sideways. One of UIKit's, as a `DragGesture` keeps a list from scrolling from iOS 18.
private struct WitlyChatPan: UIGestureRecognizerRepresentable {
    let isRightToLeft: Bool
    let onDown: () -> Void
    /// The finger moved, whether that becomes a swipe or not.
    let onMove: () -> Void
    let onChange: (UIPanGestureRecognizer) -> Void
    
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        .init()
    }
    
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        context.coordinator.isRightToLeft = isRightToLeft
        context.coordinator.onDown = onDown
        context.coordinator.onMove = onMove
        return recognizer
    }
    
    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.isRightToLeft = isRightToLeft
        context.coordinator.onDown = onDown
        context.coordinator.onMove = onMove
    }
    
    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onChange(recognizer)
    }
    
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isRightToLeft = false
        var onDown: () -> Void = { }
        var onMove: () -> Void = { }
        private var isForBack = false
        
        /// Takes every finger, to notice that it moves.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            if gestureRecognizer.numberOfTouches == 0 {
                onDown()
                isForBack = touch.window.map { window in
                    WitlyChatSwipe.isForBack(x: touch.location(in: window).x, width: window.bounds.width, isRightToLeft: isRightToLeft)
                } ?? false
            }
            return true
        }
        
        /// Asked once the finger has moved a little, in any direction. Once the list scrolls it is too late, and the other way
        /// round.
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            onMove()
            guard !isForBack, let recognizer = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            return WitlyChatSwipe.isSideways(recognizer.velocity(in: recognizer.view))
        }
    }
}

extension WitlyChatSwipe {
    /// The system's way back starts at this edge of the screen.
    static func isForBack(x: CGFloat, width: CGFloat, isRightToLeft: Bool) -> Bool {
        (isRightToLeft ? width - x : x) < 24
    }
    
    /// A thumb that scrolls goes a little sideways too, so when in doubt it scrolls.
    static func isSideways(_ velocity: CGPoint) -> Bool {
        abs(velocity.x) > abs(velocity.y) * 1.5
    }
}

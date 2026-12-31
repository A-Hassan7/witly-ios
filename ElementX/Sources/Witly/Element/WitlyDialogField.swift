//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For each text field in a `FullscreenDialog`. Once the keyboard is open the page then scrolls by itself: to the field and the buttons where
    /// these scroll, and where they stay in place until the field is above them.
    /// - Parameter clearsFixedButtons: false for a page that scrolls to the field by itself where its buttons stay in place.
    func witlyDialogField(clearsFixedButtons: Bool = true) -> some View {
        modifier(WitlyDialogFieldModifier(clearsFixedButtons: clearsFixedButtons))
    }
    
    /// On the scroll view of the dialog. It hears of everything after which the field may no longer show.
    func witlyFollowsDialogField() -> some View {
        modifier(WitlyDialogScrollModifier())
    }
    
    /// Around everything that scrolls in the dialog, down to the buttons if they scroll too.
    /// - Parameters:
    ///   - height: The room above the keyboard.
    ///   - buttonsHeight: That of the buttons that stay in place, with the space above and below them. Nil where they scroll.
    func witlyShowsDialogField(in height: CGFloat, above buttonsHeight: CGFloat? = nil, scrollView: ScrollViewProxy) -> some View {
        modifier(WitlyDialogPlaceModifier(height: height, buttonsHeight: buttonsHeight, scrollView: scrollView))
    }
    
    /// For the buttons where they scroll.
    func witlyScrollingDialogButtons() -> some View {
        id(WitlyDialogFieldPlace.buttons)
            .anchorPreference(key: WitlyDialogPartsKey.self, value: .bounds) { .init(buttons: $0) }
    }
}

private extension EnvironmentValues {
    @Entry var witlyDialogScroll: WitlyDialogScroll?
}

/// Where the text field is in what scrolls. It doesn't change while the page scrolls.
nonisolated struct WitlyDialogFieldPlace: Hashable {
    /// The id of the buttons.
    static let buttons = "witlyDialogButtons"
    /// Less than anybody sees.
    static let slack: CGFloat = 1.5
    
    enum Target {
        case buttons, fieldAtTheTop, fieldAboveTheButtons
    }
    
    let top: CGFloat
    let bottom: CGFloat
    /// Where the buttons end that scroll, or all that scrolls.
    let end: CGFloat
    /// The room above the keyboard.
    let height: CGFloat
    /// Of the buttons that stay in place. Nil where they scroll.
    var buttonsHeight: CGFloat?
    
    /// Where to scroll. Nil if everything is in its place. The field comes first: without room for the buttons too it goes to the upper edge,
    /// with as much of them below it as there is room for. The rest can be reached by scrolling.
    /// - Parameter scrolled: how far the page has scrolled, 0 at its top.
    func target(scrolled: CGFloat) -> Target? {
        let isTopInView = top >= scrolled - Self.slack
        let isAtTheTop = abs(top - scrolled) <= Self.slack
        guard let buttonsHeight else {
            guard end - top <= height else { return isAtTheTop ? nil : .fieldAtTheTop }
            return isTopInView && end <= scrolled + height + Self.slack ? nil : .buttons
        }
        let room = height - buttonsHeight
        guard bottom - top <= room else { return isAtTheTop ? nil : .fieldAtTheTop }
        return isTopInView && bottom <= scrolled + room + Self.slack ? nil : .fieldAboveTheButtons
    }
    
    /// For the field at the upper edge.
    /// - Parameters:
    ///   - lower: how far below the place where iOS stops with `.top` it has to be.
    ///   - inset: the room above the page that the clock or a bar covers.
    func anchorAtTheTop(lower: CGFloat, inset: CGFloat) -> UnitPoint {
        // The same part of the field and of the room are put on each other. As iOS goes on to the top of the screen, its room most likely begins
        // there too. If it is smaller, the field only gets there in more steps, and never too low.
        let room = height + inset - (bottom - top)
        return lower > 0 && lower < room ? .init(x: 0.5, y: lower / room) : .top
    }
}

/// Brings the field in use into view, and again if the page is then moved away from it. SwiftUI scrolls to the cursor by itself, sometimes after
/// this has scrolled, and then it leaves the lower edge of the field and the buttons behind the keyboard. So for a short while this looks again
/// each time the page has moved and rests, and once more when the keyboard stands.
final class WitlyDialogScroll {
    /// In case something else always wants the page elsewhere.
    static let mostTries = 5
    /// How long a layout has to stay as it is to count. One that changes from frame to frame, as while a sheet is pulled, must not scroll each time:
    /// what it writes would change the layout again.
    static let settleTime: Duration = .milliseconds(100)
    /// How long the page is brought back. Whatever moves it later means to, such as VoiceOver on its way to the text above the field.
    static let watchTime: Duration = .seconds(1)
    
    private struct Spot: Equatable {
        let field: UUID
        let place: WitlyDialogFieldPlace
    }
    
    private struct Request {
        let target: WitlyDialogFieldPlace.Target
        /// Of the field. While it is the same, where the page rests says where iOS stops, also if the rest of the layout has changed since.
        let top: CGFloat
        var hasRested = false
    }
    
    private var spot: Spot?
    /// Not yet the same for long enough.
    private var nextSpot: Spot?
    private var settling: Task<Void, Never>?
    private var scroll: ((WitlyDialogFieldPlace.Target) -> Void)?
    private var scrolled: CGFloat = 0
    private var isResting = true
    private var isHandScrolling = false
    private var isScrolledByHand = false
    private var tries = 0
    private var watchesUntil = ContinuousClock.now
    /// The room above the page that the clock or a bar covers.
    private(set) var inset: CGFloat = 0
    /// Until this has seen where the page rests after it.
    private var asked: Request?
    
    /// How much lower to ask for the upper edge. On iOS 27.0 and 27.3 the page goes on under the clock, to the top of the screen. It is measured, so
    /// it stays 0 where the page stops at the right place.
    private(set) var lower: CGFloat = 0
    
    /// Another field is in use, or it is elsewhere, also because the keyboard came, went or has another height.
    func placed(_ field: UUID, at place: WitlyDialogFieldPlace, scroll: @escaping (WitlyDialogFieldPlace.Target) -> Void) {
        self.scroll = scroll
        let new = Spot(field: field, place: place)
        guard new != nextSpot ?? spot else { return }
        nextSpot = new
        settling?.cancel()
        settling = Task { [weak self] in
            try? await Task.sleep(for: Self.settleTime)
            guard !Task.isCancelled else { return }
            self?.settled()
        }
    }
    
    func left(_ field: UUID) {
        guard (nextSpot ?? spot)?.field == field else { return }
        settling?.cancel()
        nextSpot = nil
        spot = nil
        scroll = nil
    }
    
    /// It stands now. What was asked for while it came up may not have counted.
    func keyboardStands() {
        watch()
    }
    
    func moved(to scrolled: CGFloat, below inset: CGFloat = 0, at now: ContinuousClock.Instant = .now) {
        self.scrolled = scrolled
        if inset != self.inset {
            // Such as after turning the iPhone. It was measured for the other one.
            lower = 0
            self.inset = inset
        }
        look(at: now)
    }
    
    func changed(isResting: Bool, isByHand: Bool, at now: ContinuousClock.Instant = .now) {
        if isByHand || (!isResting && asked?.hasRested == true) {
            // Something else moves it now.
            asked = nil
        } else if isResting, !self.isResting {
            asked?.hasRested = true
        }
        self.isResting = isResting
        // Also while the page still rolls on.
        isHandScrolling = isByHand || (isHandScrolling && !isResting)
        if isByHand {
            isScrolledByHand = true
        }
        look(at: now)
    }
    
    private func settled() {
        spot = nextSpot
        nextSpot = nil
        if !isHandScrolling {
            isScrolledByHand = false
        }
        watch()
    }
    
    private func watch() {
        let now = ContinuousClock.now
        tries = 0
        watchesUntil = now + Self.watchTime
        look(at: now)
    }
    
    private func look(at now: ContinuousClock.Instant) {
        guard nextSpot == nil, isResting, !isScrolledByHand, let place = spot?.place else { return }
        let answered = asked?.hasRested == true ? asked : nil
        if answered != nil {
            asked = nil
        }
        guard tries < Self.mostTries, let target = place.target(scrolled: scrolled) else { return }
        let way = scrolled - place.top
        // Further away than that, something else has moved it.
        let isBesideTheEdge = target == .fieldAtTheTop && answered?.target == .fieldAtTheTop && answered?.top == place.top
            && abs(way) <= inset + WitlyDialogFieldPlace.slack
        guard isBesideTheEdge || now <= watchesUntil else { return }
        if isBesideTheEdge {
            lower = max(0, lower + way)
        }
        tries += 1
        asked = .init(target: target, top: place.top)
        scroll?(target)
    }
}

private struct WitlyDialogScrollModifier: ViewModifier {
    @State private var scroll = WitlyDialogScroll()
    
    func body(content: Content) -> some View {
        content
            .environment(\.witlyDialogScroll, scroll)
            .onScrollGeometryChange(for: WitlyDialogScrolled.self) {
                .init(way: ($0.contentOffset.y + $0.contentInsets.top).rounded(), inset: $0.contentInsets.top.rounded())
            } action: { _, scrolled in
                scroll.moved(to: scrolled.way, below: scrolled.inset)
            }
            .onScrollPhaseChange { _, phase in
                scroll.changed(isResting: phase == .idle, isByHand: phase == .interacting)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in scroll.keyboardStands() }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidChangeFrameNotification)) { _ in scroll.keyboardStands() }
    }
}

private struct WitlyDialogPlaceModifier: ViewModifier {
    let height: CGFloat
    let buttonsHeight: CGFloat?
    let scrollView: ScrollViewProxy
    
    @Environment(\.witlyDialogScroll) private var scroll
    
    func body(content: Content) -> some View {
        content.backgroundPreferenceValue(WitlyDialogPartsKey.self) { parts in
            if let field = parts.field, buttonsHeight == nil || field.clearsFixedButtons {
                GeometryReader { geometry in
                    let bounds = geometry[field.bounds]
                    let end = parts.buttons.map { geometry[$0].maxY } ?? geometry.size.height
                    let place = WitlyDialogFieldPlace(top: bounds.minY.rounded(), bottom: bounds.maxY.rounded(.up), end: end.rounded(.up),
                                                      height: height.rounded(), buttonsHeight: buttonsHeight?.rounded(.up))
                    Color.clear
                        .onChange(of: WitlyDialogFieldTarget(field: field.id, place: place), initial: true) { _, new in
                            scroll?.placed(new.field, at: new.place) { scroll(to: $0, of: new) }
                        }
                        .onDisappear { scroll?.left(field.id) }
                }
                .accessibilityHidden(true)
            }
        }
    }
    
    private func scroll(to target: WitlyDialogFieldPlace.Target, of new: WitlyDialogFieldTarget) {
        withAnimation {
            switch target {
            case .buttons: scrollView.scrollTo(WitlyDialogFieldPlace.buttons, anchor: .bottom)
            case .fieldAtTheTop: scrollView.scrollTo(new.field, anchor: new.place.anchorAtTheTop(lower: scroll?.lower ?? 0, inset: scroll?.inset ?? 0))
            case .fieldAboveTheButtons: scrollView.scrollTo(new.field, anchor: .bottom)
            }
        }
    }
}

private nonisolated struct WitlyDialogScrolled: Equatable {
    let way: CGFloat
    let inset: CGFloat
}

private nonisolated struct WitlyDialogFieldTarget: Hashable {
    let field: UUID
    let place: WitlyDialogFieldPlace
}

private nonisolated struct WitlyDialogField {
    let id: UUID
    let bounds: Anchor<CGRect>
    let clearsFixedButtons: Bool
}

private nonisolated struct WitlyDialogParts {
    /// The one in use.
    var field: WitlyDialogField?
    /// Where they scroll.
    var buttons: Anchor<CGRect>?
}

private nonisolated enum WitlyDialogPartsKey: PreferenceKey {
    static let defaultValue = WitlyDialogParts()
    
    static func reduce(value: inout WitlyDialogParts, nextValue: () -> WitlyDialogParts) {
        let next = nextValue()
        value = .init(field: value.field ?? next.field, buttons: value.buttons ?? next.buttons)
    }
}

private struct WitlyDialogFieldModifier: ViewModifier {
    let clearsFixedButtons: Bool
    
    @FocusState private var isFocused: Bool
    @State private var id = UUID()
    
    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .id(id)
            .anchorPreference(key: WitlyDialogPartsKey.self, value: .bounds) {
                .init(field: isFocused ? .init(id: id, bounds: $0, clearsFixedButtons: clearsFixedButtons) : nil)
            }
    }
}

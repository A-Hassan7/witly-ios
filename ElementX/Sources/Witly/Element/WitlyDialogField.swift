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
    private static let slack: CGFloat = 1.5
    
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
}

/// Brings the field in use into view and keeps it there until somebody scrolls. SwiftUI scrolls to the cursor by itself, sometimes after this has
/// scrolled, and then it leaves the lower edge of the field and the buttons behind the keyboard. So this looks again each time the page has moved
/// and rests, the keyboard stands or the layout is another. It waits for none of that by the clock.
final class WitlyDialogScroll {
    /// In case something else always wants the page elsewhere.
    static let mostTries = 5
    
    private var field: UUID?
    private var place: WitlyDialogFieldPlace?
    private var scroll: ((WitlyDialogFieldPlace.Target) -> Void)?
    private var scrolled: CGFloat = 0
    private var isResting = true
    private var isScrolledByHand = false
    private var tries = 0
    
    /// Another field is in use, or it is elsewhere, also because the keyboard came, went or has another height.
    func placed(_ field: UUID, at place: WitlyDialogFieldPlace, scroll: @escaping (WitlyDialogFieldPlace.Target) -> Void) {
        self.scroll = scroll
        guard self.field != field || self.place != place else { return }
        self.field = field
        self.place = place
        isScrolledByHand = false
        tries = 0
        look()
    }
    
    func left(_ field: UUID) {
        guard self.field == field else { return }
        self.field = nil
        place = nil
        scroll = nil
    }
    
    /// It stands now. What was asked for while it came up may not have counted.
    func keyboardStands() {
        tries = 0
        look()
    }
    
    func moved(to scrolled: CGFloat) {
        self.scrolled = scrolled
        look()
    }
    
    func changed(isResting: Bool, isByHand: Bool) {
        self.isResting = isResting
        if isByHand {
            isScrolledByHand = true
        }
        look()
    }
    
    private func look() {
        guard isResting, !isScrolledByHand, tries < Self.mostTries, let target = place?.target(scrolled: scrolled) else { return }
        tries += 1
        scroll?(target)
    }
}

private struct WitlyDialogScrollModifier: ViewModifier {
    @State private var scroll = WitlyDialogScroll()
    
    func body(content: Content) -> some View {
        content
            .environment(\.witlyDialogScroll, scroll)
            .onScrollGeometryChange(for: CGFloat.self) { ($0.contentOffset.y + $0.contentInsets.top).rounded() } action: { _, scrolled in
                scroll.moved(to: scrolled)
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
                            scroll?.placed(new.field, at: new.place) { scroll(to: $0, field: new.field) }
                        }
                        .onDisappear { scroll?.left(field.id) }
                }
                .accessibilityHidden(true)
            }
        }
    }
    
    private func scroll(to target: WitlyDialogFieldPlace.Target, field: UUID) {
        withAnimation {
            switch target {
            case .buttons: scrollView.scrollTo(WitlyDialogFieldPlace.buttons, anchor: .bottom)
            case .fieldAtTheTop: scrollView.scrollTo(field, anchor: .top)
            case .fieldAboveTheButtons: scrollView.scrollTo(field, anchor: .bottom)
            }
        }
    }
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

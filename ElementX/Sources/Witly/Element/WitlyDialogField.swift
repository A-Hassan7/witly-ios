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
    
    /// Around everything that scrolls in the dialog, down to the buttons if they scroll too.
    /// - Parameters:
    ///   - height: The room above the keyboard.
    ///   - buttonsHeight: That of the buttons that stay in place, with the space above and below them. Nil where they scroll.
    func witlyShowsDialogField(in height: CGFloat, above buttonsHeight: CGFloat? = nil, scrollView: ScrollViewProxy) -> some View {
        backgroundPreferenceValue(WitlyDialogFieldKey.self) { field in
            if let field, buttonsHeight == nil || field.clearsFixedButtons {
                GeometryReader { geometry in
                    let bounds = geometry[field.bounds]
                    let place = WitlyDialogFieldPlace(top: bounds.minY.rounded(), bottom: bounds.maxY.rounded(.up), contentHeight: geometry.size.height.rounded(),
                                                      height: height.rounded(), buttonsHeight: buttonsHeight?.rounded(.up))
                    Color.clear.task(id: WitlyDialogFieldTarget(field: field.id, place: place)) {
                        // Until the keyboard stands, and SwiftUI has scrolled to the field.
                        try? await Task.sleep(for: .milliseconds(350))
                        guard !Task.isCancelled else { return }
                        withAnimation {
                            switch place.target {
                            case .buttons: scrollView.scrollTo(WitlyDialogFieldPlace.buttons, anchor: .bottom)
                            case .fieldAtTheTop: scrollView.scrollTo(field.id, anchor: .top)
                            case .fieldAboveTheButtons: scrollView.scrollTo(field.id, anchor: .bottom)
                            case nil: break
                            }
                        }
                    }
                }
                .accessibilityHidden(true)
            }
        }
    }
}

/// Where the text field is in what scrolls. It doesn't change while the page scrolls.
nonisolated struct WitlyDialogFieldPlace: Hashable {
    /// The id of the buttons.
    static let buttons = "witlyDialogButtons"
    
    enum Target {
        case buttons, fieldAtTheTop, fieldAboveTheButtons
    }
    
    let top: CGFloat
    let bottom: CGFloat
    let contentHeight: CGFloat
    /// The room above the keyboard.
    let height: CGFloat
    /// Of the buttons that stay in place. Nil where they scroll.
    var buttonsHeight: CGFloat?
    
    /// Where to scroll. Nil if the field shows as it is.
    var target: Target? {
        guard let buttonsHeight else {
            // The field and all below it. Otherwise the field goes to the upper edge, with as much of the buttons below it as there is room for.
            return contentHeight - top <= height ? .buttons : .fieldAtTheTop
        }
        // SwiftUI scrolls to the field too, but not always far enough: with the bar for passwords above the keys half of it stayed under the button.
        let room = height - buttonsHeight
        guard bottom > room else { return nil }
        return bottom - top <= room ? .fieldAboveTheButtons : .fieldAtTheTop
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

private nonisolated enum WitlyDialogFieldKey: PreferenceKey {
    static let defaultValue: WitlyDialogField? = nil
    
    static func reduce(value: inout WitlyDialogField?, nextValue: () -> WitlyDialogField?) {
        value = value ?? nextValue()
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
            .anchorPreference(key: WitlyDialogFieldKey.self, value: .bounds) { isFocused ? .init(id: id, bounds: $0, clearsFixedButtons: clearsFixedButtons) : nil }
    }
}

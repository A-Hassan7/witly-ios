//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For each text field in a `FullscreenDialog`. Where the buttons scroll, the page then scrolls to the field and the buttons by itself.
    func witlyDialogField() -> some View {
        modifier(WitlyDialogFieldModifier())
    }
    
    /// Around everything that scrolls in the dialog, down to the buttons.
    /// - Parameter height: The room above the keyboard.
    func witlyShowsDialogField(in height: CGFloat, scrollView: ScrollViewProxy) -> some View {
        backgroundPreferenceValue(WitlyDialogFieldKey.self) { field in
            if let field {
                GeometryReader { geometry in
                    let place = WitlyDialogFieldPlace(top: geometry[field.bounds].minY.rounded(), contentHeight: geometry.size.height.rounded(), height: height.rounded())
                    Color.clear.task(id: WitlyDialogFieldTarget(field: field.id, place: place)) {
                        // Until the keyboard stands, and SwiftUI has scrolled to the field.
                        try? await Task.sleep(for: .milliseconds(350))
                        guard !Task.isCancelled else { return }
                        withAnimation {
                            if place.fitsWithButtons {
                                scrollView.scrollTo(WitlyDialogFieldPlace.buttons, anchor: .bottom)
                            } else {
                                scrollView.scrollTo(field.id, anchor: .top)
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
    
    let top: CGFloat
    let contentHeight: CGFloat
    /// The room above the keyboard.
    let height: CGFloat
    
    /// The field and all below it. Otherwise the field goes to the upper edge, with as much of the buttons below it as there is room for.
    var fitsWithButtons: Bool {
        contentHeight - top <= height
    }
}

private nonisolated struct WitlyDialogFieldTarget: Hashable {
    let field: UUID
    let place: WitlyDialogFieldPlace
}

private nonisolated struct WitlyDialogField {
    let id: UUID
    let bounds: Anchor<CGRect>
}

private nonisolated enum WitlyDialogFieldKey: PreferenceKey {
    static let defaultValue: WitlyDialogField? = nil
    
    static func reduce(value: inout WitlyDialogField?, nextValue: () -> WitlyDialogField?) {
        value = value ?? nextValue()
    }
}

private struct WitlyDialogFieldModifier: ViewModifier {
    @FocusState private var isFocused: Bool
    @State private var id = UUID()
    
    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .id(id)
            .anchorPreference(key: WitlyDialogFieldKey.self, value: .bounds) { isFocused ? .init(id: id, bounds: $0) : nil }
    }
}

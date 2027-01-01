//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For the place where a `WitlyUndoNotice` with a button comes and goes. For a moment after it was tapped or has gone, a tap where it
    /// stood does nothing (`WitlyLateTaps`). The second of two taps would press what lies below, such as "Remove from Chats".
    ///
    /// It belongs around what is there without the notice too, never on the notice itself.
    /// - Parameter shown: tells the notice from the next one. Nil while there is none with a button.
    func witlyTakesTapsAfterNotice(_ shown: (some Equatable)?) -> some View {
        modifier(WitlyTapsAfterNoticeModifier(shown: shown))
    }
}

extension EnvironmentValues {
    /// Where the notices around a view come and go.
    @Entry var witlyNoticePlace: WitlyNoticePlace?
}

/// Where a notice with a button stands or stood.
final class WitlyNoticePlace {
    /// In the window. Nothing is drawn from it.
    var frame: CGRect?
    
    func takeTaps() {
        guard let frame else { return }
        WitlyLateTaps.shared.stop(at: frame, for: WitlyRestTime.undo)
    }
}

private struct WitlyTapsAfterNoticeModifier<Shown: Equatable>: ViewModifier {
    let shown: Shown?
    
    @State private var place = WitlyNoticePlace()
    
    func body(content: Content) -> some View {
        content
            .environment(\.witlyNoticePlace, place)
            .onChange(of: shown) { old, _ in
                if old != nil {
                    place.takeTaps()
                }
            }
    }
}

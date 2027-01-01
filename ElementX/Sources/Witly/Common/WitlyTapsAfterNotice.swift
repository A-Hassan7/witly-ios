//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

extension View {
    /// For the place where a `WitlyUndoNotice` with a button comes and goes. For a moment after it was tapped or has gone, a tap where it
    /// stood does nothing. The second of two taps would press what lies below, such as "Remove from Chats".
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
@Observable
final class WitlyNoticePlace {
    /// As long as a second tap can take.
    static let stay: Duration = .seconds(1)
    
    /// On the screen. Only while it takes the taps.
    private(set) var taken: CGRect?
    /// On the screen. Nothing is drawn from it.
    @ObservationIgnored var frame: CGRect?
    @ObservationIgnored private var time: Task<Void, Never>?
    
    func takeTaps() {
        guard let frame else { return }
        taken = frame
        time?.cancel()
        time = Task { [weak self] in
            try? await Task.sleep(for: Self.stay)
            if !Task.isCancelled {
                self?.taken = nil
            }
        }
    }
}

private struct WitlyTapsAfterNoticeModifier<Shown: Equatable>: ViewModifier {
    let shown: Shown?
    
    @State private var place = WitlyNoticePlace()
    
    func body(content: Content) -> some View {
        content
            .environment(\.witlyNoticePlace, place)
            .overlay {
                if let taken = place.taken {
                    // The place around it can be smaller without the notice, or nothing at all.
                    GeometryReader { geometry in
                        let origin = geometry.frame(in: .global).origin
                        WitlyTapStop()
                            .frame(width: taken.width, height: taken.height)
                            .offset(x: taken.minX - origin.x, y: taken.minY - origin.y)
                    }
                    .accessibilityHidden(true)
                    .transition(.identity)
                }
            }
            .onChange(of: shown) { old, _ in
                if old != nil {
                    place.takeTaps()
                }
            }
    }
}

/// Takes a tap and does nothing. A view of UIKit's, as the window of the app's indicators lets every tap through where nothing is drawn,
/// and SwiftUI draws nothing for a clear color.
private struct WitlyTapStop: UIViewRepresentable {
    func makeUIView(context: Context) -> WitlyTapStopView {
        WitlyTapStopView()
    }
    
    func updateUIView(_ uiView: WitlyTapStopView, context: Context) { }
}

final class WitlyTapStopView: UIView { }

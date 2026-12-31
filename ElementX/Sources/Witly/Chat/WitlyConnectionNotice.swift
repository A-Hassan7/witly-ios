//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Element's message about the connection while a page, a sheet or a photo lies over an open chat with the new top bar. It stands just
/// below the top bar there, so that it never covers a title, a name or a date, and says "No signal" as the chat does.
///
/// Anywhere else, such as over Settings, it is as Element has it.
enum WitlyConnectionNotice {
    /// "Offline", "Server unreachable" and "Syncing", as `UserSessionFlowCoordinator` names them.
    static let ids: Set = ["io.element.elementx.reachability.notification", "StaleDataIndicator"]
    
    static func offlineTitle(in chats: WitlyInboxesOnScreen = WitlyNoSignal.chats) -> String {
        chats.coverOverChat == nil ? L10n.commonOffline : UntranslatedL10n.screenWitlyInboxNoSignal
    }
    
    /// Where it stands, from where Element has it: below the safe area, in the middle of the window.
    struct Spot: Equatable {
        static let gap: CGFloat = 8
        /// For a page without any bar, and for a photo that hides its bar.
        static let usualBarHeight: CGFloat = 54
        
        let down: CGFloat
        let sideways: CGFloat
        
        /// Nil if nothing lies over an open chat.
        init?(in chats: WitlyInboxesOnScreen = WitlyNoSignal.chats) {
            guard let cover = chats.coverOverChat, let window = cover.window else { return nil }
            let page = cover.convert(cover.bounds, to: window)
            let top = max(page.minY, window.safeAreaInsets.top)
            // One that is only hidden may have moved out of the page. The bar at the bottom isn't meant.
            let bars = Self.bars(in: cover).map { $0.convert($0.bounds, to: window) }.filter { $0.maxY > top && $0.minY < top + 100 }
            down = max(0, (bars.map(\.maxY).max() ?? top + Self.usualBarHeight) + Self.gap - window.safeAreaInsets.top)
            sideways = page.midX - window.bounds.midX
        }
        
        private static func bars(in view: UIView) -> [UIView] {
            guard !view.isHidden, view.alpha > 0.01 else { return [] }
            if view is UINavigationBar || view is WitlyTopBarMark.MarkView {
                return [view]
            }
            // What scrolls isn't a bar, and can have very many views.
            return view is UIScrollView ? [] : view.subviews.flatMap { bars(in: $0) }
        }
    }
}

extension View {
    /// Says that this is the top bar of its page, for one that has its own in place of the system's.
    func witlyIsTopBar() -> some View {
        background { WitlyTopBarMark() }
    }
    
    func witlyBelowTopBar(_ indicator: UserIndicator) -> some View {
        modifier(WitlyBelowTopBarModifier(isAboutConnection: WitlyConnectionNotice.ids.contains(indicator.id)))
    }
}

struct WitlyTopBarMark: UIViewRepresentable {
    final class MarkView: UIView { }
    
    func makeUIView(context: Context) -> MarkView {
        let view = MarkView()
        view.isUserInteractionEnabled = false
        return view
    }
    
    func updateUIView(_ uiView: MarkView, context: Context) { }
}

private struct WitlyBelowTopBarModifier: ViewModifier {
    let isAboutConnection: Bool
    @State private var spot: WitlyConnectionNotice.Spot?
    
    init(isAboutConnection: Bool) {
        self.isAboutConnection = isAboutConnection
        _spot = State(initialValue: isAboutConnection ? .init() : nil)
    }
    
    func body(content: Content) -> some View {
        content
            .padding(.top, spot?.down ?? 0)
            .offset(x: spot?.sideways ?? 0)
            // Nothing tells when another page or sheet opens, or a sheet is pulled up.
            .task(id: isAboutConnection) {
                while isAboutConnection, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(200))
                    let new = WitlyConnectionNotice.Spot()
                    // Once the name can be seen again the message is on its way out, and stays where it is until then.
                    guard new != spot, new != nil || !WitlyNoSignal.chats.isShown.value else { continue }
                    withAnimation(.elementDefault) { spot = new }
                }
            }
    }
}

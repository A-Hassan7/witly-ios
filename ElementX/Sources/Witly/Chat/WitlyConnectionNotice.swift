//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// Element's message about the connection while a page, a sheet or a photo lies over an open chat with the new top bar. It stands just
/// below the top bar there, so that it never covers a title, a name or a date, and says "No signal" as the chat does.
///
/// Anywhere else, such as over Settings, and during a call it is as Element has it.
enum WitlyConnectionNotice {
    /// "Offline", "Server unreachable" and "Syncing", as `UserSessionFlowCoordinator` names them.
    static let ids: Set = ["io.element.elementx.reachability.notification", "StaleDataIndicator"]
    /// How far below the safe area it ends on a page with a usual bar. It is about 40 high.
    static let usualEnd = Spot.usualBarHeight + Spot.gap + 40
    
    static func offlineTitle(in chats: WitlyInboxesOnScreen = WitlyNoSignal.chats) -> String {
        chats.coverOverChat == nil ? L10n.commonOffline : UntranslatedL10n.screenWitlyInboxNoSignal
    }
    
    /// The message with the word for where it stands now. It may have started somewhere else.
    static func worded(_ indicator: UserIndicator, isOverChat: Bool) -> UserIndicator {
        let titles = [L10n.commonOffline, UntranslatedL10n.screenWitlyInboxNoSignal]
        guard ids.contains(indicator.id), titles.contains(indicator.title) else { return indicator }
        var indicator = indicator
        indicator.title = isOverChat ? titles[1] : titles[0]
        return indicator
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

/// Any short message of Element's. One about the connection gets its word and its place here, and both change when a page, a sheet or a
/// call opens or closes. Every other message is as Element has it.
struct WitlyConnectionNoticeView<Toast: View>: View {
    private let indicator: UserIndicator
    private let chats: WitlyInboxesOnScreen
    private let toast: (UserIndicator) -> Toast
    /// SwiftUI keeps it when another message takes the place of this one.
    @State private var spot: WitlyConnectionNotice.Spot?
    
    init(indicator: UserIndicator, in chats: WitlyInboxesOnScreen = WitlyNoSignal.chats, @ViewBuilder toast: @escaping (UserIndicator) -> Toast) {
        self.indicator = indicator
        self.chats = chats
        self.toast = toast
        _spot = State(initialValue: WitlyConnectionNotice.ids.contains(indicator.id) ? .init(in: chats) : nil)
    }
    
    private var isAboutConnection: Bool {
        WitlyConnectionNotice.ids.contains(indicator.id)
    }
    
    var body: some View {
        let place = isAboutConnection ? spot : nil
        toast(WitlyConnectionNotice.worded(indicator, isOverChat: place != nil))
            .padding(.top, place?.down ?? 0)
            .offset(x: place?.sideways ?? 0)
            .onChange(of: isAboutConnection) {
                if isAboutConnection {
                    spot = .init(in: chats)
                }
            }
            // Nothing tells when another page or sheet opens, or a sheet is pulled up.
            .task(id: isAboutConnection) {
                while isAboutConnection, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(200))
                    let new = WitlyConnectionNotice.Spot(in: chats)
                    // Once the name can be seen again the message is on its way out, and stays where it is until then.
                    guard new != spot, new != nil || !chats.isShown.value else { continue }
                    withAnimation(.elementDefault) { spot = new }
                }
            }
    }
}

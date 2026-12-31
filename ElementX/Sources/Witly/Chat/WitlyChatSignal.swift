//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What stands under the name in the top bar of a chat: the app, or that the iPhone has no connection.
struct WitlyChatLine: Equatable {
    let platform: WitlyPlatformIdentity
    let hasNoSignal: Bool
    
    /// Nil for a chat whose app isn't known, while there is a connection.
    var text: String? {
        hasNoSignal ? UntranslatedL10n.screenWitlyInboxNoSignal : platform.displayName
    }
    
    /// The logo doesn't say the app, so VoiceOver needs both.
    var spoken: String {
        [platform.displayName, hasNoSignal ? UntranslatedL10n.screenWitlyInboxNoSignal : nil].compactMap(\.self).joined(separator: ", ")
    }
}

extension WitlyRoomSuggestionsViewModel {
    /// Whether the iPhone has a connection. That the server doesn't answer is something else, and Element's message says it.
    func followSignal(of networkMonitor: NetworkMonitorProtocol) {
        let reachability = networkMonitor.reachabilityPublisher
        hasNoSignal = reachability.value == .unreachable
        reachability
            // First of all: it may come from another thread.
            .receive(on: DispatchQueue.main)
            .map { $0 == .unreachable }
            .removeDuplicates()
            .assign(to: &$hasNoSignal)
    }
}

// MARK: - Element's message over the app

/// Where the name of an open chat is in the window. While it can be seen, the chat says "No signal" itself.
final class WitlyChatPlace: WitlyInboxPlace {
    override var isSeen: Bool {
        super.isSeen && !isUnderPage
    }
    
    /// How far the top bar reaches below the edge at which messages over the app start. Nil while the name can't be seen.
    var barHeight: CGFloat? {
        guard isSeen, let view, let window = view.window else { return nil }
        var bar = view
        while !(bar is UINavigationBar), let parent = bar.superview {
            bar = parent
        }
        if !(bar is UINavigationBar) {
            bar = view
        }
        return max(0, bar.convert(bar.bounds, to: window).maxY - window.safeAreaInsets.top)
    }
    
    /// A sheet or a full page lies over the name. A sheet of half the height leaves it free.
    private var isUnderPage: Bool {
        guard let view, let window = view.window else { return false }
        let name = view.convert(view.bounds, to: window)
        var next = window.rootViewController?.presentedViewController
        while let page = next {
            // Not a menu or a question, which are presented too.
            let isPage = page.presentationController is UISheetPresentationController || [.fullScreen, .overFullScreen].contains(page.modalPresentationStyle)
            if isPage, !page.isBeingDismissed, let pageView = page.viewIfLoaded, pageView.window === window,
               pageView.convert(pageView.bounds, to: window).contains(CGPoint(x: name.midX, y: name.midY)) {
                return true
            }
            next = page.presentedViewController
        }
        return false
    }
}

/// Goes behind the name in the top bar, and is as large. It counts for as long as it is in a window: SwiftUI's `onAppear` and
/// `onDisappear` can't be relied on in a bar.
struct WitlyChatPlaceView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        PlaceView()
    }
    
    func updateUIView(_ uiView: UIView, context: Context) { }
    
    final class PlaceView: UIView {
        let place = WitlyChatPlace()
        private let id = UUID()
        private let inboxes: WitlyInboxesOnScreen
        
        init(inboxes: WitlyInboxesOnScreen = WitlyNoSignal.inboxes) {
            self.inboxes = inboxes
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            place.view = self
        }
        
        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("Not made from a file")
        }
        
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                inboxes.remove(id)
            } else {
                inboxes.add(id, at: place)
            }
        }
    }
}

extension View {
    /// Keeps the message about the connection to the server off the name in an open chat. Everywhere else, and with today's look,
    /// it stays where it is.
    func witlyBelowChatBar(_ indicator: UserIndicator) -> some View {
        modifier(WitlyBelowChatBar(isBelow: indicator.id == WitlyNoSignal.messageID))
    }
}

private struct WitlyBelowChatBar: ViewModifier {
    let isBelow: Bool
    @State private var barHeight: CGFloat
    
    /// Looks at once, so that the message doesn't start on the name.
    init(isBelow: Bool) {
        self.isBelow = isBelow
        _barHeight = State(initialValue: isBelow ? WitlyNoSignal.inboxes.chatBarHeight : 0)
    }
    
    func body(content: Content) -> some View {
        content
            .padding(.top, isBelow && barHeight > 0 ? barHeight + WitlyTokens.Space.betweenQuickButtons : 0)
            .task(id: isBelow) {
                // Nothing tells when a chat opens or closes, or when a sheet covers it. This only runs while the message shows.
                while isBelow, !Task.isCancelled {
                    let height = WitlyNoSignal.inboxes.chatBarHeight
                    if height != barHeight {
                        barHeight = height
                    }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
    }
}

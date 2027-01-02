//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What ⋯ in a chat offers, in this order.
enum WitlyChatMenuItem: CaseIterable, Identifiable {
    case info
    case media
    case witly
    case ask
    
    var id: Self {
        self
    }
    
    /// Witly can't be asked about a chat that it doesn't read.
    static func items(isOff: Bool) -> [Self] {
        allCases.filter { $0 != .ask || !isOff }
    }
    
    fileprivate var title: String {
        switch self {
        case .info: UntranslatedL10n.screenWitlyChatInfoTitle
        case .witly: UntranslatedL10n.screenWitlyOffSwitchTitle
        case .media: UntranslatedL10n.screenWitlyChatMenuMedia
        case .ask: UntranslatedL10n.screenWitlyChatAskAbout
        }
    }
    
    /// - Parameter avatar: Nil while the top bar of the chat isn't the new one, which has it.
    fileprivate func icon(avatar: RoomAvatar?, mediaProvider: MediaProviderProtocol?) -> WitlyMenuItem<Self>.Icon {
        switch self {
        case .info: if let avatar { .avatar(avatar, mediaProvider) } else { .compound(\.info) }
        case .witly: .mascot
        case .media: .compound(\.image)
        case .ask: .compound(\.search)
        }
    }
}

extension WitlyRoomSuggestionsViewModel {
    func openChatMenu() {
        guard !isChatMenuShown else { return }
        ideaCard?.closeMenu()
        ideaCard?.closePopular()
        WitlyTokens.Motion.play(UIAccessibility.isReduceMotionEnabled ? nil : WitlyTokens.Motion.menu) { isChatMenuShown = true }
    }
    
    func closeChatMenu() {
        if isChatMenuShown {
            isChatMenuShown = false
        }
    }
    
    /// Only the first counts, as the menu is closed with it.
    func choose(_ item: WitlyChatMenuItem) {
        guard isChatMenuShown else { return }
        closeChatMenu()
        onMenuItem?(item)
    }
}

/// ⋯ in the top bar of a chat. Tapping and holding it open the same menu, which `WitlyChatMenu` shows over the chat.
struct WitlyChatMenuButton: View {
    @Environment(\.witlyAccent) private var accent
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    
    @State private var finger = WitlyFinger()
    @AccessibilityFocusState private var isFocused: Bool
    
    var body: some View {
        Button(action: finger.pressing(toggle)) {
            CompoundIcon(\.overflowHorizontal)
                .background {
                    if viewModel.isChatMenuShown {
                        Circle()
                            .fill(accent.tint)
                            .padding(-8)
                    }
                }
        }
        .tint(viewModel.isChatMenuShown ? accent.text : nil)
        // On the button itself. After the backgrounds iOS 27.0 gives all of it to them too, and finds them in place of the button.
        .accessibilityLabel(UntranslatedL10n.screenWitlyChatMenuTitle)
        .accessibilityIdentifier(WitlyInChatA11yIdentifiers.menu)
        // Where VoiceOver taps. In the bar the system doesn't always find a place by itself.
        .accessibilityActivationPoint(.center)
        // VoiceOver needs no finger.
        .accessibilityAction(.default, toggle)
        .accessibilityFocused($isFocused)
        .background {
            WitlyHoldArea(finger: finger) {
                viewModel.openChatMenu()
                finger.follow(viewModel.chatMenuSlide)
            }
            .accessibilityHidden(true)
        }
        .background { WitlyFingerMoveWatch(finger: finger).allowsHitTesting(false).accessibilityHidden(true) }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { viewModel.chatMenuX = $0 }
        .onChange(of: viewModel.isChatMenuShown) {
            if !viewModel.isChatMenuShown {
                isFocused = true
            }
        }
    }
    
    private func toggle() {
        if viewModel.isChatMenuShown {
            viewModel.closeChatMenu()
        } else {
            viewModel.openChatMenu()
        }
    }
}

/// The menu of ⋯, over the whole chat. A tap beside it closes it.
struct WitlyChatMenu: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    
    var body: some View {
        ZStack {
            if viewModel.isChatMenuShown {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture(perform: viewModel.closeChatMenu)
                    .accessibilityHidden(true)
                
                GeometryReader { geometry in
                    WitlyMenuCard(items: WitlyChatMenuItem.items(isOff: viewModel.isOff).map { item in
                        .init(id: item, icon: item.icon(avatar: viewModel.avatar, mediaProvider: viewModel.mediaProvider), title: item.title)
                    },
                    slide: viewModel.chatMenuSlide,
                    tip: .up(x: viewModel.chatMenuX),
                    maxHeight: max(0, geometry.size.height - 2 * WitlyMenuMetrics.edge),
                    identifier: WitlyInChatA11yIdentifiers.menuCard,
                    onChoose: viewModel.choose,
                    onClose: viewModel.closeChatMenu)
                        .padding(WitlyMenuMetrics.edge)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                .transition(.witlyMenu(from: .init(x: 0.94, y: 0), reduceMotion: reduceMotion))
            }
        }
    }
}

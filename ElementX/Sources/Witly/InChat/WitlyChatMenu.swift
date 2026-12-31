//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// What ⋯ in a chat offers, in this order.
enum WitlyChatMenuItem: CaseIterable, Identifiable {
    case info
    case witly
    case media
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
    
    fileprivate var icon: CompoundIcon {
        switch self {
        case .info: CompoundIcon(\.info)
        case .witly: CompoundIcon(customImage: Image(asset: Asset.witlyTune))
        case .media: CompoundIcon(\.image)
        case .ask: CompoundIcon(\.search)
        }
    }
}

/// ⋯ in the top bar of a chat.
struct WitlyChatMenuButton: View {
    @ObservedObject var viewModel: WitlyRoomSuggestionsViewModel
    
    @State private var isShown = false
    @State private var chosen: WitlyChatMenuItem?
    
    var body: some View {
        Button { isShown = true } label: {
            CompoundIcon(\.overflowHorizontal)
        }
        .accessibilityLabel(UntranslatedL10n.screenWitlyChatMenuTitle)
        .accessibilityIdentifier(WitlyInChatA11yIdentifiers.menu)
        // What was chosen opens once the menu is gone, as it can be a sheet too.
        .sheet(isPresented: $isShown, onDismiss: open) {
            WitlyChatMenu(items: WitlyChatMenuItem.items(isOff: viewModel.isOff)) { item in
                chosen = item
                isShown = false
            }
        }
    }
    
    private func open() {
        if let chosen {
            viewModel.onMenuItem?(chosen)
        }
        chosen = nil
    }
}

struct WitlyChatMenu: View {
    let items: [WitlyChatMenuItem]
    /// Nil for Cancel.
    let onChoose: (WitlyChatMenuItem?) -> Void
    
    @State private var height: CGFloat = 300
    
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                WitlyRowGroup {
                    ForEach(items) { item in
                        WitlyRow(icon: item.icon, title: item.title, leads: item != .ask) { onChoose(item) }
                    }
                }
                WitlyTextButton(title: L10n.actionCancel) { onChoose(nil) }
            }
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.top, 24)
            .padding(.bottom, 8)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(WitlyTokens.Radius.sheet)
        .presentationBackground(WitlyTokens.Chat.paper)
    }
}

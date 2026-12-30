//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The frame of the bottom bar: Apple's own tab bar, which floats on iOS 26 and newer and is plain before. Only Chats has
/// anything in it so far.
///
/// Search is a tab of its own where the bar floats. Before iOS 26 it is the field at the top of Chats, which the inbox has.
struct WitlyBarView<Chats: View>: View {
    enum Item: Hashable {
        case chats
        case ask
        case you
        case search
    }
    
    @Environment(\.witlyAccent) private var accent
    @State private var selection = Item.chats
    @State private var query = ""
    
    /// Hidden while a chat is open.
    let visibility: Visibility
    let chats: Chats
    
    private var hasSearchTab: Bool {
        if #available(iOS 26, *) {
            true
        } else {
            false
        }
    }
    
    var body: some View {
        TabView(selection: $selection) {
            Tab(value: Item.chats) {
                chats.toolbar(visibility, for: .tabBar)
            } label: {
                Label { Text(L10n.screenHomeTabChats) } icon: { CompoundIcon(selection == .chats ? \.chatSolid : \.chat) }
            }
            Tab(value: Item.ask) {
                emptyTab(UntranslatedL10n.screenWitlyAskTitle)
            } label: {
                Label { Text(UntranslatedL10n.screenWitlyAskTitle) } icon: { Image(asset: Asset.witlyDub) }
            }
            Tab(value: Item.you) {
                emptyTab(L10n.commonYou)
            } label: {
                Label { Text(L10n.commonYou) } icon: { CompoundIcon(selection == .you ? \.userProfileSolid : \.userProfile) }
            }
            if hasSearchTab {
                Tab(value: Item.search, role: .search) {
                    emptyTab(UntranslatedL10n.screenRoomlistSearchPrompt)
                        .searchable(text: $query, prompt: UntranslatedL10n.screenRoomlistSearchPrompt)
                } label: {
                    Label { Text(UntranslatedL10n.screenRoomlistSearchPrompt) } icon: { CompoundIcon(\.search) }
                }
            }
        }
        .tint(accent.text)
        .witlySearchTabOnItsOwn()
    }
    
    private func emptyTab(_ title: String) -> some View {
        ElementNavigationStack {
            WitlyTokens.paper
                .ignoresSafeArea()
                .navigationTitle(title)
        }
    }
}

private extension View {
    /// From iOS 27 the search tab is a button beside the bar only if it opens the search field right away.
    @ViewBuilder
    func witlySearchTabOnItsOwn() -> some View {
        if #available(iOS 26, *) {
            tabViewSearchActivation(.searchTabSelection)
        } else {
            self
        }
    }
}

extension View {
    /// Puts the inbox into the bottom bar once that is switched on, and leaves it as it is until then.
    @ViewBuilder
    func witlyBar(visibility: @autoclosure () -> Visibility) -> some View {
        if WitlyRedesign.showsBar {
            WitlyBarView(visibility: visibility(), chats: self)
        } else {
            self
        }
    }
}

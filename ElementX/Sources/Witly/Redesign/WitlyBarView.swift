//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// The frame of the bottom bar: Apple's own tab bar, which floats on iOS 26 and newer and is plain before. Only Chats and the
/// search have anything in them so far.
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
    @State private var find: WitlyFindChat
    
    /// Hidden while a chat is open.
    private let visibility: Visibility
    private let chats: Chats
    private let opensSearch: Bool
    
    /// - Parameters:
    ///   - opensSearch: for pictures, as is `query`.
    init(visibility: Visibility, chats: Chats, opensSearch: Bool = false, query: String = "") {
        self.visibility = visibility
        self.chats = chats
        self.opensSearch = opensSearch
        _find = .init(initialValue: .init(query: query))
    }
    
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
                chats
                    .environment(\.witlyFindChat, hasSearchTab ? find : nil)
                    .toolbar(visibility, for: .tabBar)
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
                    // A chat always opens in Chats, and Back leads there.
                    WitlyFindChatScreen(find: find) { selection = .chats }
                } label: {
                    Label { Text(UntranslatedL10n.screenRoomlistSearchPrompt) } icon: { CompoundIcon(\.search) }
                }
            }
        }
        .tint(accent.text)
        .witlySearchTabOnItsOwn()
        .onChange(of: selection) { _, selection in
            if selection == .search {
                find.open()
            } else {
                find.close()
            }
        }
        .onChange(of: visibility) { _, visibility in
            // A chat was opened from elsewhere, such as a notification.
            if visibility == .hidden {
                selection = .chats
            }
        }
        .onChange(of: find.inbox != nil) {
            if opensSearch, hasSearchTab {
                selection = .search
            }
        }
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import SwiftUI

/// The connection in You and in Ask Witly. Each says it under its title as an open chat does under the name, with the same words, waits
/// and announcements, and Element's message over the app stays away meanwhile.
enum WitlyPageSignal {
    static let you = WitlyChatConnection(places: WitlyNoSignal.pages)
    static let ask = WitlyChatConnection(places: WitlyNoSignal.pages)
    
    static func follow(network: NetworkMonitorProtocol, clientProxy: ClientProxyProtocol) {
        for connection in [you, ask] {
            connection.follow(network: network, clientProxy: clientProxy)
        }
    }
}

enum WitlyPageSignalA11yIdentifiers {
    static let line = "witly-page-connection"
}

extension View {
    /// The line about the connection right below this title. While there is nothing to say it takes no room, and else the page moves down.
    /// It has no space below it: the pill of what is being made brings its own.
    /// - Parameter isOverAChat: Element's message stands here then (`WitlyConnectionNotice`), and the page only keeps the room for it.
    func witlyConnectionLine(_ connection: WitlyChatConnection, isOverAChat: Bool = false) -> some View {
        VStack(spacing: 0) {
            self
            WitlyPageSignalLine(connection: connection, isOverAChat: isOverAChat)
        }
    }
    
    /// Says that this page has that line. Only what stays in its place while the page scrolls may have it: it counts for as long as its top
    /// can be seen.
    func witlySaysConnection(_ connection: WitlyChatConnection?, in places: WitlyInboxesOnScreen = WitlyNoSignal.pages) -> some View {
        background(alignment: .top) {
            if let connection {
                WitlyChatPlaceView(place: connection.place, places: places)
                    .background { WitlyChatPageView(place: connection.place) }
                    .frame(height: WitlyTokens.tapSize)
            }
        }
    }
    
    /// Room for Element's message above what a page over a chat starts with, for a page with the system's bar. It scrolls with the page.
    /// Without an open chat below, as after "Chat info" in Chats, the message stands at the very top, and there is no room.
    func witlyRoomForConnection(_ connection: WitlyChatConnection = WitlyPageSignal.ask, over chats: WitlyInboxesOnScreen = WitlyNoSignal.chats) -> some View {
        VStack(spacing: 0) {
            WitlyConnectionRoom(connection: connection, chats: chats)
            self
        }
    }
}

private struct WitlyConnectionRoom: View {
    @ObservedObject var connection: WitlyChatConnection
    let chats: WitlyInboxesOnScreen
    /// Stays, so that nothing moves while the page closes.
    @State private var isOverAChat = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    var body: some View {
        VStack(spacing: 0) {
            if isOverAChat {
                WitlyPageSignalLine(connection: connection, isOverAChat: true)
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            if chats.coverOverChat != nil {
                isOverAChat = true
            }
        }
        // The page may not lie over the chat yet when it appears, and nothing tells when it does.
        .task(id: connection.shown) {
            while connection.shown != nil, !isOverAChat, !Task.isCancelled {
                if chats.coverOverChat != nil {
                    withAnimation(reduceMotion ? nil : .elementDefault) { isOverAChat = true }
                } else {
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
        }
    }
}

struct WitlyPageSignalLine: View {
    static let space: CGFloat = 6
    
    @ObservedObject var connection: WitlyChatConnection
    private let isOverAChat: Bool
    @State private var shown: WitlyConnectionTrouble?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    init(connection: WitlyChatConnection, isOverAChat: Bool = false) {
        self.connection = connection
        self.isOverAChat = isOverAChat
        _shown = State(initialValue: connection.shown)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if let shown, isOverAChat {
                // As high as the message at every text size.
                UserIndicatorToastView(indicator: .init(title: shown.text))
                    .hidden()
                    .padding(.top, WitlyConnectionNotice.Spot.gap)
            } else if let shown {
                Text(shown.text)
                    .font(WitlyTokens.Fonts.note)
                    .foregroundStyle(WitlyTokens.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Self.space)
                    .padding(.horizontal, WitlyTokens.Space.screenEdge)
                    .accessibilityIdentifier(WitlyPageSignalA11yIdentifiers.line)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        // The rest of the page moves with it.
        .onChange(of: connection.shown, initial: true) { _, new in
            guard new != shown else { return }
            withAnimation(reduceMotion ? nil : .elementDefault) { shown = new }
        }
    }
}

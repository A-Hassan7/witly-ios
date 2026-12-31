//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// The mascot, what is going on, and what to do about it, on a page without chats.
struct WitlyInboxMessage<Picture: View, Buttons: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let title: String
    let message: String?
    @ViewBuilder let picture: Picture
    @ViewBuilder let buttons: Buttons
    
    var body: some View {
        VStack(spacing: 10) {
            picture
            Text(title)
                .font(WitlyTokens.Fonts.message)
                .foregroundStyle(WitlyTokens.ink)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.muted)
            }
            // Large words need all the room there is, and more than one line.
            WitlyInboxMessageButtons(isWide: dynamicTypeSize.isAccessibilitySize) {
                buttons
            }
            .padding(.top, 12)
        }
        .multilineTextAlignment(.center)
        // Large text would be cut off otherwise.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 30)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }
}

/// Buttons below each other, all as wide as the words of the widest, but not too small.
private struct WitlyInboxMessageButtons: Layout {
    let isWide: Bool
    
    private let spacing: CGFloat = 4
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let width = width(proposal, subviews)
        return .init(width: width, height: heights(subviews, width: width).reduce(0, +) + spacing * CGFloat(subviews.count - 1))
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (subview, height) in zip(subviews, heights(subviews, width: bounds.width)) {
            subview.place(at: .init(x: bounds.midX, y: y), anchor: .top, proposal: .init(width: bounds.width, height: height))
            y += height + spacing
        }
    }
    
    private func width(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat {
        let words = max(155, subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0)
        guard let available = proposal.width, available.isFinite else { return words }
        return isWide ? available : min(words, available)
    }
    
    private func heights(_ subviews: Subviews, width: CGFloat) -> [CGFloat] {
        subviews.map { $0.sizeThatFits(.init(width: width, height: nil)).height }
    }
}

/// No chat fits the filters, or there are only requests.
struct WitlyInboxNoMatchView: View {
    let reason: WitlyInboxNoMatch
    let onShowAll: () -> Void
    let onShowRequests: () -> Void
    
    var body: some View {
        WitlyInboxMessage(title: reason.title, message: reason.message) {
            WitlyMascotView(reason.mascot, size: 98, isAnimated: true)
        } buttons: {
            if case .noChatsButRequests = reason {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyRequestsTitle, action: onShowRequests)
                    .accessibilityIdentifier(WitlyInboxA11yIdentifiers.requestsOnly)
            } else {
                WitlyMainButton(title: UntranslatedL10n.screenWitlyInboxShowAll, action: onShowAll)
                    .accessibilityIdentifier(WitlyInboxA11yIdentifiers.showAll)
            }
        }
    }
}

/// No chat has a name like that.
struct WitlyInboxNoHitsView: View {
    let query: String
    let onAskWitly: (String) -> Void
    let onClear: () -> Void
    
    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    var body: some View {
        WitlyInboxMessage(title: UntranslatedL10n.screenWitlyInboxNoHitsTitle(trimmedQuery), message: UntranslatedL10n.screenWitlyInboxNoHitsMessage) {
            WitlyMascotView(.none, size: 98, isAnimated: true)
        } buttons: {
            WitlyMainButton(title: UntranslatedL10n.screenWitlyInboxNoHitsAsk) { onAskWitly(trimmedQuery) }
                .accessibilityIdentifier(WitlyInboxA11yIdentifiers.askInstead)
            WitlyTextButton(title: L10n.actionClear, action: onClear)
                .accessibilityIdentifier(WitlyInboxA11yIdentifiers.clearSearch)
        }
    }
}

/// There are no chats at all, and the user's apps say why.
struct WitlyEmptyInboxPageView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let page: WitlyEmptyInboxPage
    var isRetrying = false
    /// Whether Witly can take reports.
    var canReport = true
    let onAction: (WitlyAppsAction) -> Void
    
    var body: some View {
        let pageButtons = page.buttons(canReport: canReport)
        WitlyInboxMessage(title: page.title, message: page.message) {
            if page == .connectFirst {
                welcome
            } else {
                WitlyMascotView(page.mascot, size: 98, isAnimated: true)
            }
        } buttons: {
            if let button = pageButtons.first {
                if button.isQuiet {
                    WitlyTextButton(title: button.title) { onAction(button.action) }
                        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.appsAction)
                } else {
                    WitlyMainButton(title: button.title, isBusy: isRetrying) { onAction(button.action) }
                        .disabled(isRetrying)
                        .frame(width: page == .connectFirst && !dynamicTypeSize.isAccessibilitySize ? 240 : nil)
                        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.appsAction)
                }
            }
            if pageButtons.count > 1, let button = pageButtons.last {
                WitlyTextButton(title: button.title) { onAction(button.action) }
            }
        }
    }
    
    /// The three apps around the mascot, each a little turned.
    private var welcome: some View {
        ZStack {
            logo(.whatsapp, angle: -12, x: 20, y: 44)
            WitlyMascotView(page.mascot, size: 96, isAnimated: true)
                .position(x: 98, y: 75)
            logo(.instagram, angle: 11, x: 176, y: 28)
            logo(.slack, angle: -7, x: 160, y: 130)
        }
        .frame(width: 196, height: 150)
        .accessibilityHidden(true)
    }
    
    private func logo(_ app: WitlyPlatformIdentity, angle: Double, x: CGFloat, y: CGFloat) -> some View {
        WitlyAppLogo(platform: app, size: 40)
            .rotationEffect(.degrees(angle))
            .shadow(color: .black.opacity(0.07), radius: 6, y: 4)
            .position(x: x, y: y)
    }
}

/// Above the chats, for as long as an app doesn't bring in messages. All of it is one button.
struct WitlyStoppedAppsNotice: View {
    let stopped: WitlyStoppedApps
    let onAction: (WitlyAppsAction) -> Void
    
    var body: some View {
        Button { onAction(stopped.action) } label: {
            WitlyAppsNotice(apps: stopped.apps, title: stopped.title, message: stopped.message, buttonTitle: stopped.buttonTitle)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.stopped)
    }
}

/// Above the chats, for as long as an app fails on the server. It goes by itself.
struct WitlyAppsNotWorkingNotice: View {
    let notWorking: WitlyAppsNotWorking
    
    var body: some View {
        WitlyAppsNotice(apps: notWorking.apps, title: notWorking.title, message: notWorking.message)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(WitlyInboxA11yIdentifiers.notWorking)
    }
}

private struct WitlyAppsNotice: View {
    @Environment(\.witlyAccent) private var accent
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let apps: [WitlyPlatform]
    let title: String
    let message: String
    var buttonTitle: String?
    
    /// In colour only if the user has to do something.
    private var background: Color {
        buttonTitle == nil ? WitlyTokens.soft : accent.tint
    }
    
    var body: some View {
        // With large text everything goes below each other, so that no word is split.
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            logos
            lines
            if let buttonTitle {
                button(buttonTitle)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 11)
        .frame(minHeight: 54)
        .background(background, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
        .contentShape(.rect(cornerRadius: WitlyTokens.Radius.notice))
    }
    
    private var logos: some View {
        HStack(spacing: -8) {
            ForEach(apps) { app in
                WitlyAppLogo(platform: app.identity, size: 34)
                    .background { Circle().fill(background).padding(-2) }
            }
        }
    }
    
    private var lines: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(WitlyTokens.Fonts.bodyStrong)
            Text(message)
                .font(WitlyTokens.Fonts.note)
        }
        .foregroundStyle(WitlyTokens.ink)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private func button(_ title: String) -> some View {
        Text(title)
            .font(WitlyTokens.Fonts.heading)
            .foregroundStyle(accent.onFill)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: WitlyTokens.tapSize)
            .background(accent.fill, in: .capsule)
            .fixedSize()
    }
}

/// At the top of Chats while the iPhone has no connection. It stays there when the list scrolls.
struct WitlyNoSignalLabel: View {
    @Environment(\.witlyAccent) private var accent
    
    var body: some View {
        HStack(spacing: 8) {
            WitlyMascotView(.off, size: 28)
            Text(UntranslatedL10n.screenWitlyInboxNoSignal)
                .font(WitlyTokens.Fonts.heading)
                .foregroundStyle(accent.text)
                .lineLimit(1)
        }
        .padding(.vertical, 5)
        .padding(.leading, 8)
        .padding(.trailing, 13)
        .frame(minHeight: WitlyTokens.tapSize)
        .background(accent.tint, in: .capsule)
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(WitlyInboxA11yIdentifiers.noSignal)
    }
}

enum WitlyNoSignal {
    /// What the pages that can be seen say themselves. Element's message over the app would say it twice.
    enum Said {
        case nothing
        /// Chats says that the iPhone has no connection.
        case noSignal
        /// An open chat also says that the server doesn't answer, or that chats are being caught up on (`WitlyConnectionTrouble`).
        case everything
        
        init(byInbox: Bool, byChat: Bool) {
            self = byChat ? .everything : byInbox ? .noSignal : .nothing
        }
    }
    
    static let inboxes = WitlyInboxesOnScreen()
    /// The names of open chats with the new top bar.
    static let chats = WitlyInboxesOnScreen()
    static let said = inboxes.isShown.combineLatest(chats.isShown)
        .map { Said(byInbox: $0, byChat: $1) }
        .removeDuplicates()
        .eraseToAnyPublisher()
    /// Whether a sheet or a page lies over Chats, which then can't say it. SwiftUI sees a change if this is read in a `body`.
    private(set) static var areChatsCovered: () -> Bool = { false }
    /// Whether a call fills the screen. It is drawn over the app and not presented, so nothing else notices it.
    private(set) static var isUnderCall: () -> Bool = { false }
    
    static func watchPages<Tag>(over tabs: NavigationTabCoordinator<Tag>, and chats: NavigationSplitCoordinator?, under root: NavigationRootCoordinator? = nil) {
        isUnderCall = { [weak root] in root?.isOverlayFullScreen == true }
        areChatsCovered = { [weak tabs, weak chats] in
            tabs?.sheetCoordinator != nil || tabs?.fullScreenCoverCoordinator != nil
                || chats?.sheetCoordinator != nil || chats?.fullScreenCoverCoordinator != nil
        }
    }
}

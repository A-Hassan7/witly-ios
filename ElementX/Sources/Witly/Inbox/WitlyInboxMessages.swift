//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Compound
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

/// Answers of the same weight and width: side by side if each fits in one line there, otherwise below each other.
struct WitlyEqualAnswers: Layout {
    private let spacing = WitlyTokens.Space.betweenGroups
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(width: proposal.width, subviews)
        return .init(width: frames.last?.maxX ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews)) {
            subview.place(at: .init(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .init(frame.size))
        }
    }
    
    private func frames(width: CGFloat?, _ subviews: Subviews) -> [CGRect] {
        guard !subviews.isEmpty else { return [] }
        let count = CGFloat(subviews.count)
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let sideBySide = widest * count + spacing * (count - 1)
        let width = width.flatMap { $0.isFinite ? $0 : nil } ?? sideBySide
        // Half a point for rounding: the width that it asks for has to be enough when it is placed.
        let isSideBySide = sideBySide <= width + 0.5
        let each = isSideBySide ? (width - spacing * (count - 1)) / count : width
        var origin = CGPoint.zero
        return subviews.map { subview in
            let frame = CGRect(origin: origin, size: .init(width: each, height: subview.sizeThatFits(.init(width: each, height: nil)).height))
            if isSideBySide {
                origin.x = frame.maxX + spacing
            } else {
                origin.y = frame.maxY + spacing
            }
            return frame
        }
    }
}

/// No chat fits the filters, or there are only requests.
struct WitlyInboxNoMatchView: View {
    let reason: WitlyInboxNoMatch
    /// Whether the chats that are being brought in wait for the phone.
    var isWaitingForPhone = false
    let onShowAll: () -> Void
    let onShowRequests: () -> Void
    
    var body: some View {
        WitlyInboxMessage(title: reason.title, message: isWaitingForPhone && reason == .bringingInChatsOfApp ? WitlyPhoneWait.text : reason.message) {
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

/// No chat has a name like that. "Ask Witly instead" stands below it, see `WitlyAskInsteadBar`.
struct WitlyInboxNoHitsView: View {
    let query: String
    let onClear: () -> Void
    
    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    var body: some View {
        let title = UntranslatedL10n.screenWitlyInboxNoHitsTitle(trimmedQuery)
        WitlyInboxMessage(title: title, message: nil) {
            WitlyMascotView(.none, size: 58, isAnimated: true)
        } buttons: {
            WitlyTextButton(title: L10n.actionClear, action: onClear)
                .accessibilityIdentifier(WitlyInboxA11yIdentifiers.clearSearch)
        }
        // Once the user stops typing, as the next letter ends it.
        .task(id: title) {
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled {
                AccessibilityNotification.Announcement(title).post()
            }
        }
    }
}

/// There are no chats at all, and the user's apps say why.
struct WitlyEmptyInboxPageView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    let page: WitlyEmptyInboxPage
    /// Whether the chats that are being brought in wait for the phone.
    var isWaitingForPhone = false
    var isRetrying = false
    /// Whether Witly can take reports.
    var canReport = true
    let onAction: (WitlyAppsAction) -> Void
    
    var body: some View {
        let pageButtons = page.buttons(canReport: canReport)
        WitlyInboxMessage(title: page.title, message: isWaitingForPhone && page == .bringingIn ? WitlyPhoneWait.text : page.message) {
            if page == .connectFirst {
                WitlyAppsAroundMascot(state: page.mascot, size: 96)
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

/// Whether Chats says that nobody has to start fresh any more. Only until it is closed, or the app is.
@Observable
final class WitlyWayBackNotice {
    static let shared = WitlyWayBackNotice()
    
    private(set) var isShown = false
    /// VoiceOver says it once, and not each time Chats comes back.
    private var isSaid = false
    
    func show() {
        (isShown, isSaid) = (true, false)
    }
    
    func close() {
        isShown = false
    }
    
    /// - Returns: false if it was said already.
    func say() -> Bool {
        defer { isSaid = true }
        return isShown && !isSaid
    }
}

/// Above the chats, after the pages of "Start fresh" closed by themselves. Nothing without that.
struct WitlyWayBackNoticeView: View {
    var notice = WitlyWayBackNotice.shared
    
    var body: some View {
        if notice.isShown {
            HStack(alignment: .top, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(UntranslatedL10n.screenWitlyStartFreshWayBackTitle)
                        .font(WitlyTokens.Fonts.bodyStrong)
                    Text(UntranslatedL10n.screenWitlyStartFreshWayBackMessage)
                        .font(WitlyTokens.Fonts.note)
                }
                .foregroundStyle(WitlyTokens.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(WitlyInboxA11yIdentifiers.wayBack)
                WitlySteadyButton { notice.close() } label: {
                    CompoundIcon(\.close, size: .small, relativeTo: WitlyTokens.Fonts.bodyStrong)
                        .foregroundStyle(WitlyTokens.muted)
                        .frame(width: WitlyTokens.tapSize, height: WitlyTokens.tapSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.actionClose)
            }
            .padding(.leading, 14)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, 8)
            .witlySteadyButtons()
            .task {
                // VoiceOver drops what is said while the pages over Chats still close.
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled, notice.say() else { return }
                var text = AttributedString("\(UntranslatedL10n.screenWitlyStartFreshWayBackTitle)\n\(UntranslatedL10n.screenWitlyStartFreshWayBackMessage)")
                text.accessibilitySpeechAnnouncementPriority = .high
                AccessibilityNotification.Announcement(text).post()
            }
        }
    }
}

/// Whether another device that started fresh was the user. Chats shows it until it is answered, and the page for the new code has only its "No".
@Observable
final class WitlyWasThisYouNotice {
    static let shared = WitlyWasThisYouNotice()
    
    private(set) var freshStart: WitlyFreshStart?
    @ObservationIgnored private var onAnswer: ((_ itWasMe: Bool) -> Void)?
    @ObservationIgnored private var onOpen: (() -> Void)?
    /// VoiceOver says it once, and not each time Chats comes back.
    @ObservationIgnored private var said: WitlyFreshStart?
    
    /// - Parameter onOpen: Opens the page with the question.
    func show(_ freshStart: WitlyFreshStart, onOpen: @escaping () -> Void, onAnswer: @escaping (_ itWasMe: Bool) -> Void) {
        (self.onOpen, self.onAnswer) = (onOpen, onAnswer)
        guard freshStart != self.freshStart else { return }
        self.freshStart = freshStart
    }
    
    func close() {
        guard freshStart != nil else { return }
        (freshStart, onOpen, onAnswer) = (nil, nil, nil)
    }
    
    func answer(itWasMe: Bool) {
        onAnswer?(itWasMe)
    }
    
    func open() {
        onOpen?()
    }
    
    /// - Returns: false if it was said already.
    func say() -> Bool {
        defer { said = freshStart }
        return freshStart != nil && said != freshStart
    }
}

/// "Was this you?" above the chats. Nothing if there is nothing to ask. At the accessibility sizes it is short and leads to the page, as the
/// answers would be below the edge of the screen.
struct WitlyWasThisYouNoticeView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    
    var notice = WitlyWasThisYouNotice.shared
    
    var body: some View {
        if let freshStart = notice.freshStart {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(UntranslatedL10n.screenWitlyWasThisYouTitle)
                        .font(WitlyTokens.Fonts.bodyStrong)
                    Text(message(about: freshStart))
                        .font(WitlyTokens.Fonts.note)
                }
                .foregroundStyle(WitlyTokens.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(WitlyInboxA11yIdentifiers.wasThisYou)
                if dynamicTypeSize.isAccessibilitySize {
                    WitlyQuietButton(title: UntranslatedL10n.screenWitlyWasThisYouLook, isOnSoft: true, answerHeight: 44) { notice.open() }
                } else {
                    WitlyEqualAnswers {
                        WitlyQuietButton(title: UntranslatedL10n.screenWitlyWasThisYouYes, isOnSoft: true, answerHeight: 44) { notice.answer(itWasMe: true) }
                        WitlyQuietButton(title: UntranslatedL10n.screenWitlyWasThisYouNo, isOnSoft: true, answerHeight: 44) { notice.answer(itWasMe: false) }
                    }
                }
            }
            .padding(14)
            .background(WitlyTokens.soft, in: .rect(cornerRadius: WitlyTokens.Radius.notice))
            .padding(.horizontal, WitlyTokens.Space.screenEdge)
            .padding(.bottom, 8)
            .witlySteadyButtons()
            .task(id: freshStart) {
                // VoiceOver drops what is said while the pages over Chats still close.
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled, notice.say() else { return }
                var text = AttributedString("\(UntranslatedL10n.screenWitlyWasThisYouTitle)\n\(message(about: freshStart))")
                text.accessibilitySpeechAnnouncementPriority = .high
                AccessibilityNotification.Announcement(text).post()
            }
        }
    }
    
    private func message(about freshStart: WitlyFreshStart) -> String {
        dynamicTypeSize.isAccessibilitySize ? UntranslatedL10n.screenWitlyWasThisYouMessageShort : freshStart.question
    }
}

/// "It wasn't me" at the bottom of the page for the new code, for somebody who has put taking the account back off.
struct WitlyItWasntMeButton: View {
    var notice = WitlyWasThisYouNotice.shared
    
    var body: some View {
        if notice.freshStart != nil {
            Button(UntranslatedL10n.screenWitlyWasThisYouNo) { notice.answer(itWasMe: false) }
                .buttonStyle(.compound(.tertiary))
                .accessibilityIdentifier(WitlyStartFreshA11yIdentifiers.itWasntMe)
        }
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
        /// An open chat, You and Ask Witly also say that the server doesn't answer, or that chats are being caught up on
        /// (`WitlyConnectionTrouble`).
        case everything
        
        init(byInbox: Bool, byChat: Bool) {
            self = byChat ? .everything : byInbox ? .noSignal : .nothing
        }
    }
    
    static let inboxes = WitlyInboxesOnScreen()
    /// The names of open chats with the new top bar.
    static let chats = WitlyInboxesOnScreen()
    /// You and Ask Witly. Not among the chats, as a page over one of these two has Element's message as it is.
    static let pages = WitlyInboxesOnScreen()
    static let said = inboxes.isShown.combineLatest(chats.isShown, pages.isShown)
        .map { Said(byInbox: $0, byChat: $1 || $2) }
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

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

/// What an inbox without chats says, from the state of every app. The first kind that any app is in wins.
struct WitlyEmptyInboxState: Hashable {
    /// In order of importance.
    enum Kind: CaseIterable {
        case bringingIn, setupUnfinished, disconnected, reconnecting, connected, unknown, connectFirst
        
        init(_ status: WitlyPlatformStatus) {
            self = switch status {
            case .connectedImportingHistory: .bringingIn
            case .needsAttention: .setupUnfinished
            case .disconnected: .disconnected
            case .interrupted: .reconnecting
            case .connected: .connected
            case .checking, .unknown: .unknown
            // An app that is being set up is only being prepared: nobody is logged in to it yet.
            case .notConfigured, .readyToLink, .settingUp, .removing: .connectFirst
            }
        }
    }
    
    enum Action: Equatable {
        case connectFirst, openConnectedApps, connectAnother, tryAgain
    }
    
    let kind: Kind
    /// The apps in this state, in the usual order, as far as this build can connect them.
    let logos: [WitlyPlatform]
    /// How each app is doing.
    let kinds: [WitlyPlatform: Kind]
    /// The app that the title or the text names.
    private let platform: WitlyPlatform
    /// More than one app is in this state.
    private let isSeveral: Bool
    private let canConnectAnother: Bool
    
    /// An app without a status counts as unknown.
    init(statuses: [WitlyPlatform: WitlyPlatformStatus], connectable: Set<WitlyPlatform>) {
        let kinds = WitlyPlatform.allCases.map { (platform: $0, kind: Kind(statuses[$0] ?? .unknown)) }
        let kind = Kind.allCases.first { kind in kinds.contains { $0.kind == kind } } ?? .unknown
        let platforms = kinds.filter { $0.kind == kind }.map(\.platform)
        self.kind = kind
        self.kinds = .init(uniqueKeysWithValues: kinds.map { ($0.platform, $0.kind) })
        logos = platforms.filter(connectable.contains)
        platform = platforms.first ?? .whatsapp
        isSeveral = platforms.count > 1
        canConnectAnother = kinds.contains { $0.kind == .connectFirst && connectable.contains($0.platform) }
    }
    
    /// It changes by itself, so it's worth asking again.
    var isInProgress: Bool {
        kind == .bringingIn || kind == .reconnecting
    }
    
    var title: String {
        switch kind {
        case .bringingIn: UntranslatedL10n.screenWitlyPlatformsDescriptionConnectedImporting
        case .setupUnfinished: UntranslatedL10n.screenWitlyInboxSetupUnfinished(platform.name)
        case .disconnected: UntranslatedL10n.screenWitlyInboxDisconnected(platform.name)
        case .reconnecting: UntranslatedL10n.screenWitlyInboxReconnecting(platform.name)
        case .connected, .unknown: UntranslatedL10n.screenWitlyInboxNoChats
        case .connectFirst: UntranslatedL10n.screenWitlyInboxConnectFirst
        }
    }
    
    var message: String {
        switch kind {
        case .bringingIn: UntranslatedL10n.screenWitlyInboxBringingInMessage
        case .setupUnfinished: UntranslatedL10n.screenWitlyInboxSetupUnfinishedMessage
        case .disconnected: UntranslatedL10n.screenWitlyPlatformsDescriptionReconnect
        case .reconnecting: UntranslatedL10n.screenWitlyPlatformsDescriptionInterrupted
        case .connected where isSeveral: UntranslatedL10n.screenWitlyInboxConnectedSeveralMessage
        case .connected: UntranslatedL10n.screenWitlyInboxConnectedMessage(platform.name)
        case .unknown: UntranslatedL10n.screenWitlyInboxUnknownMessage
        case .connectFirst: UntranslatedL10n.screenWitlyInboxConnectFirstMessage
        }
    }
    
    var action: Action? {
        switch kind {
        case .bringingIn, .reconnecting: nil
        case .setupUnfinished, .disconnected: .openConnectedApps
        case .connected: canConnectAnother ? .connectAnother : nil
        case .unknown: .tryAgain
        case .connectFirst: .connectFirst
        }
    }
}

/// Asks the backend about the user's apps: in today's inbox only while it has no chats, in that of the redesign always.
@Observable
final class WitlyEmptyInbox {
    /// Nil until the first answer is in, so that nobody with an app is asked to connect their first one.
    private(set) var state: WitlyEmptyInboxState?
    /// The same answer for the inbox of the redesign and Flirting.
    private(set) var report: WitlyAppsReport?
    private(set) var isRetrying = false
    
    @ObservationIgnored private let service: any WitlyPlatformsService
    @ObservationIgnored private let connectable: Set<WitlyPlatform>
    @ObservationIgnored private let recentConnections: WitlyRecentConnections
    @ObservationIgnored private let interval: Duration
    @ObservationIgnored private let calmInterval: Duration
    @ObservationIgnored private var loadCount = 0
    /// The newest load that brought something. What an earlier one still brings is old.
    @ObservationIgnored private var answeredCount = 0
    
    init(service: any WitlyPlatformsService,
         state: WitlyEmptyInboxState? = nil,
         report: WitlyAppsReport? = nil,
         isSlackLoginEnabled: Bool = WitlyConfig.isSlackLoginEnabled,
         recentConnections: WitlyRecentConnections = .shared,
         interval: Duration = .seconds(10),
         calmInterval: Duration = .seconds(60)) {
        self.service = service
        self.state = state
        self.report = report
        connectable = WitlyPlatform.connectable(isSlackLoginEnabled: isSlackLoginEnabled)
        self.recentConnections = recentConnections
        self.interval = interval
        self.calmInterval = calmInterval
    }
    
    /// Current also right after a sign-in, before the server has answered again.
    /// - Parameter appsWithChats: `witlyAppsWithChats` of the client.
    func stoppedApps(appsWithChats: Set<WitlyPlatformIdentity>) -> WitlyStoppedApps? {
        report?.stoppedApps(appsWithChats: appsWithChats, recentConnections: recentConnections)
    }
    
    /// The same for what stands below the last chat.
    func listEnd(appsWithChats: Set<WitlyPlatformIdentity>) -> WitlyInboxListEnd? {
        report?.listEnd(appsWithChats: appsWithChats, recentConnections: recentConnections)
    }
    
    /// Asks now and from time to time, until the task is cancelled: an app can stop at any moment, also while there are chats.
    func watch() async {
        await load()
        while !Task.isCancelled {
            try? await Task.sleep(for: report?.isAboutToChange == true ? interval : calmInterval)
            if !Task.isCancelled {
                await load()
            }
        }
    }
    
    /// Asks now, and again while something is in progress, until the task is cancelled.
    func keepCurrent() async {
        await load()
        while !Task.isCancelled {
            try? await Task.sleep(for: interval)
            if !Task.isCancelled, state?.isInProgress == true {
                await load()
            }
        }
    }
    
    /// Read as Connected apps does. When it fails, the last answer stays.
    func load() async {
        loadCount += 1
        let count = loadCount
        var list: WitlyBridgeList?
        do {
            list = try await service.bridgeList()
        } catch {
            WitlyLog.warning("Couldn't load the apps for the inbox")
        }
        guard !Task.isCancelled, count > answeredCount else { return }
        if list != nil {
            answeredCount = count
        } else if state != nil || count != loadCount {
            return
        }
        
        let current = (list?.statuses() ?? [:]).map { ($0, recentConnections.apply(to: $1, of: $0)) }
        let statuses = Dictionary(uniqueKeysWithValues: current)
        state = .init(statuses: statuses, connectable: connectable)
        let newReport = WitlyAppsReport(statuses: statuses, retryable: list?.retryableSetupPlatforms() ?? [],
                                        failed: list?.failedLinkedPlatforms() ?? [], neverLinked: list?.neverLinkedPlatforms() ?? [],
                                        connectable: connectable)
        if newReport != report {
            report = newReport
        }
    }
    
    func retry() async {
        isRetrying = true
        await load()
        isRetrying = false
    }
    
    /// For VoiceOver, once chats are on their way: the title on the screen.
    /// - Parameter isRedesign: whether that is the page of the redesign.
    func bringingInTitle(isRedesign: Bool) -> String? {
        if isRedesign {
            guard let report, case .bringingIn = WitlyEmptyInboxPage(report) else { return nil }
            return WitlyEmptyInboxPage.bringingIn.title
        }
        return state?.kind == .bringingIn ? state?.title : nil
    }
    
    /// There are chats now. Should they ever all go, the old answer would no longer hold.
    func reset() {
        answeredCount = loadCount
        state = nil
        report = nil
    }
}

extension Notification.Name {
    /// Connected apps was closed, so an app may have been connected or removed.
    static let witlyConnectedAppsClosed = Notification.Name("WitlyConnectedAppsClosed")
}

extension View {
    /// Keeps `emptyInbox` current for as long as this view shows an inbox without chats.
    /// - Parameter isAlwaysCurrent: also while there are chats, for as long as this view shows.
    func witlyEmptyInbox(_ emptyInbox: WitlyEmptyInbox, isEmpty: Bool, isAlwaysCurrent: Bool = false) -> some View {
        modifier(WitlyEmptyInboxUpdates(emptyInbox: emptyInbox, isEmpty: isEmpty, isAlwaysCurrent: isAlwaysCurrent))
    }
}

private struct WitlyEmptyInboxUpdates: ViewModifier {
    let emptyInbox: WitlyEmptyInbox
    let isEmpty: Bool
    let isAlwaysCurrent: Bool
    
    @State private var isInBackground = false
    
    private let backgrounds = NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
    private let returns = NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
    private let connectedAppsClosings = NotificationCenter.default.publisher(for: .witlyConnectedAppsClosed)
    
    func body(content: Content) -> some View {
        content
            .task(id: [isEmpty, isAlwaysCurrent && isInBackground]) {
                if isAlwaysCurrent {
                    // It starts again, with a new answer, when the user is back.
                    guard !isInBackground else { return }
                    await emptyInbox.watch()
                } else if isEmpty {
                    await emptyInbox.keepCurrent()
                } else {
                    emptyInbox.reset()
                }
            }
            .onReceive(backgrounds) { _ in isInBackground = true }
            .onReceive(returns) { _ in
                isInBackground = false
                if isEmpty, !isAlwaysCurrent {
                    Task { await emptyInbox.load() }
                }
            }
            .onReceive(connectedAppsClosings) { _ in
                if isEmpty || isAlwaysCurrent {
                    Task { await emptyInbox.load() }
                }
            }
            // Once, not with every check.
            .onChange(of: emptyInbox.bringingInTitle(isRedesign: isAlwaysCurrent), initial: true) { _, title in
                guard isEmpty, let title else { return }
                AccessibilityNotification.Announcement(title).post()
            }
    }
}

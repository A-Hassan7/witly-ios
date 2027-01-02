//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// What `GET /bridges` said last about every app, for the inbox of the redesign and Flirting. All that the inbox says about them is chosen here.
struct WitlyAppsReport: Equatable {
    /// An app without a status counts as unknown.
    var statuses: [WitlyPlatform: WitlyPlatformStatus] = [:]
    /// Those whose setup failed and can be started again without losing anything.
    var retryable: Set<WitlyPlatform> = []
    /// Those that worked before and failed on the server, so their setup did finish.
    var failed: Set<WitlyPlatform> = []
    /// Those that are set up and were never signed in to.
    var neverLinked: Set<WitlyPlatform> = []
    var connectable = Set(WitlyPlatform.allCases)
    
    /// Worth asking again soon, as is an answer that never came. An app is unknown for a moment also when its sign-in was
    /// started and left.
    var isAboutToChange: Bool {
        statuses.isEmpty || !failed.isEmpty || statuses.values.contains {
            [.connectedImportingHistory, .interrupted, .disconnected, .unknown, .settingUp, .removing].contains($0)
        }
    }
    
    /// The apps that are certainly connected, also those without a chat yet.
    var connectedApps: Set<WitlyPlatformIdentity> {
        Set(apps { $0.isConnected || $0 == .interrupted }.map(\.identity))
    }
    
    /// Below the last chat. "Connect an app" takes certainty that no app was ever set up, or that all were removed. One that
    /// stopped has "Reconnect" at the top.
    func listEnd(appsWithChats: Set<WitlyPlatformIdentity> = [], recentConnections: WitlyRecentConnections = .init()) -> WitlyInboxListEnd? {
        var current = self
        current.statuses = Self.statuses(statuses, appsWithChats: appsWithChats, neverLinked: neverLinked, recentConnections: recentConnections)
        guard current.connectedApps.isEmpty else { return .newChat }
        let isWithoutApps = failed.isEmpty && current.apps { ![.notConfigured, .readyToLink, .needsAttention].contains($0) }.isEmpty
        return isWithoutApps ? .connectApp : nil
    }
    
    /// What the server says about an app, for Chats, You, Connected apps and Flirting alike, so that one can't call it stopped and
    /// another not. Once an account is gone completely, nobody is signed in, as before a first sign-in. With chats of the app on the
    /// phone it was signed in before, so it stopped, unless the server knows that it never was: then the chats are from before it
    /// was removed and set up again. An app that was removed in Witly has no bridge any more, and never counts as stopped. Nor does
    /// one that was just signed in to on this phone: the answer may be from before that.
    /// - Parameters:
    ///   - appsWithChats: from `ClientProxyProtocol.witlyAppsWithChats`.
    ///   - neverLinked: `neverLinkedPlatforms()` of the same answer.
    ///   - recentConnections: `.shared` in the app.
    static func status(_ status: WitlyPlatformStatus, of app: WitlyPlatform, appsWithChats: Set<WitlyPlatformIdentity>,
                       neverLinked: Set<WitlyPlatform>, recentConnections: WitlyRecentConnections) -> WitlyPlatformStatus {
        guard status == .readyToLink else { return status }
        let current = recentConnections.apply(to: status, of: app)
        return current == .readyToLink && appsWithChats.contains(app.identity) && !neverLinked.contains(app) ? .disconnected : current
    }
    
    /// The same for all of them.
    static func statuses(_ statuses: [WitlyPlatform: WitlyPlatformStatus], appsWithChats: Set<WitlyPlatformIdentity>,
                         neverLinked: Set<WitlyPlatform>, recentConnections: WitlyRecentConnections) -> [WitlyPlatform: WitlyPlatformStatus] {
        Dictionary(uniqueKeysWithValues: statuses.map {
            ($0, status($1, of: $0, appsWithChats: appsWithChats, neverLinked: neverLinked, recentConnections: recentConnections))
        })
    }
    
    /// For a page, ask `WitlyEmptyInbox`, which knows the recent sign-ins.
    func stoppedApps(appsWithChats: Set<WitlyPlatformIdentity> = [], recentConnections: WitlyRecentConnections = .init()) -> WitlyStoppedApps? {
        let statuses = Self.statuses(statuses, appsWithChats: appsWithChats, neverLinked: neverLinked, recentConnections: recentConnections)
        return .init(WitlyPlatform.allCases.filter { statuses[$0] == .disconnected })
    }
    
    var appsNotWorking: WitlyAppsNotWorking? {
        .init(WitlyPlatform.allCases.filter(failed.contains))
    }
    
    func status(of app: WitlyPlatformIdentity) -> WitlyPlatformStatus? {
        statuses.first { $0.key.identity == app }?.value
    }
    
    /// Whether chats of this app can still come in. Also true if nothing certain is known about it.
    func canBringIn(_ app: WitlyPlatformIdentity) -> Bool {
        switch status(of: app) {
        case .connected, .connectedImportingHistory, .interrupted, .checking, .unknown, nil: true
        case .notConfigured, .settingUp, .needsAttention, .readyToLink, .disconnected, .removing: false
        }
    }
    
    /// In the order that apps always have.
    fileprivate func apps(_ isIncluded: (WitlyPlatformStatus) -> Bool) -> [WitlyPlatform] {
        WitlyPlatform.allCases.filter { isIncluded(statuses[$0] ?? .unknown) }
    }
}

extension ClientProxyProtocol {
    /// The apps that have chats on the phone, see `WitlyInboxApp.platforms`. The current ones come at once.
    var witlyAppsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never> {
        platformIndex.snapshotPublisher
            // The first has its chats sooner, the second has them all whatever filter is on.
            .combineLatest(roomSummaryProvider.roomListPublisher, staticRoomSummaryProvider.roomListPublisher)
            .scan(Set<WitlyPlatformIdentity>()) { known, new in
                WitlyInboxApp.platforms(known: known, index: new.0, listed: new.1.map(\.platform) + new.2.map(\.platform))
            }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }
}

/// What stands below the last chat.
enum WitlyInboxListEnd {
    /// How to start a new chat, which takes an app.
    case newChat
    case connectApp
}

/// What a button about the user's apps does.
enum WitlyAppsAction: Equatable {
    /// Today's way to connect an app.
    case connect
    case reconnect(WitlyPlatform)
    case retrySetup(WitlyPlatform)
    case openConnectedApps
    case reportProblem
    /// Asks again how the apps are doing.
    case tryAgain
}

/// Apps that no longer bring in messages, until the user signs in to them again. With several there is still one notice.
struct WitlyStoppedApps: Equatable {
    let apps: [WitlyPlatform]
    
    init?(_ apps: [WitlyPlatform]) {
        guard !apps.isEmpty else { return nil }
        self.apps = apps
    }
    
    var title: String {
        apps.count == 1 ? UntranslatedL10n.screenWitlySettingsAppStopped(apps[0].name) : UntranslatedL10n.screenWitlyInboxStoppedSeveralTitle(apps.count)
    }
    
    var message: String {
        switch apps.count {
        case 1: UntranslatedL10n.screenWitlyInboxStoppedMessage
        case 2: UntranslatedL10n.screenWitlyInboxStoppedTwoApps(apps[0].name, apps[1].name)
        default: UntranslatedL10n.screenWitlyInboxStoppedThreeApps(apps[0].name, apps[1].name, apps[2].name)
        }
    }
    
    var buttonTitle: String {
        UntranslatedL10n.screenWitlyInboxReconnect
    }
    
    /// With several, each has its own way back in Connected apps.
    var action: WitlyAppsAction {
        apps.count == 1 ? .reconnect(apps[0]) : .openConnectedApps
    }
    
    /// The same for another page with one button for all of them: what it opens on top of Connected apps, if anything.
    var step: WitlyConnectedAppsStep? {
        guard case .reconnect(let app) = action else { return nil }
        return .reconnect(app)
    }
}

/// Apps that worked before and don't now, through no fault of the user. Signing in again wouldn't help, so there is no button.
struct WitlyAppsNotWorking: Equatable {
    let apps: [WitlyPlatform]
    
    init?(_ apps: [WitlyPlatform]) {
        guard !apps.isEmpty else { return nil }
        self.apps = apps
    }
    
    var title: String {
        apps.count == 1 ? UntranslatedL10n.screenWitlyInboxNotWorkingTitle(apps[0].name) : UntranslatedL10n.screenWitlyInboxNotWorkingSeveralTitle(apps.count)
    }
    
    var message: String {
        UntranslatedL10n.screenWitlyInboxNotWorkingMessage
    }
}

/// What the inbox says while there are no chats at all.
enum WitlyEmptyInboxPage: Equatable {
    case stopped(WitlyStoppedApps)
    case notWorking(WitlyAppsNotWorking)
    case setupUnfinished(WitlyPlatform, canRetry: Bool)
    case reconnecting(WitlyPlatform)
    case bringingIn
    case noChatsYet(canConnectAnother: Bool)
    case unknown
    case connectFirst
    
    /// The first that fits wins, and of several apps the first in the usual order. If nothing is certain about any app, none of
    /// them fits and it is `unknown`. What is certain about one app goes before not knowing about another.
    /// - Parameters:
    ///   - report: how the apps are doing.
    ///   - isWaitingForPhone: whether the bridge says that an import waits for the phone. The server only estimates how long one takes,
    ///     and can call the app connected before that.
    init(_ report: WitlyAppsReport, isWaitingForPhone: Bool = false) {
        func first(_ status: WitlyPlatformStatus) -> WitlyPlatform? {
            report.apps { $0 == status }.first
        }
        
        self = if let stopped = report.stoppedApps() {
            .stopped(stopped)
        } else if let notWorking = report.appsNotWorking {
            .notWorking(notWorking)
        } else if let app = first(.needsAttention) {
            .setupUnfinished(app, canRetry: report.retryable.contains(app) && report.connectable.contains(app))
        } else if let app = first(.interrupted) {
            .reconnecting(app)
        } else if first(.connectedImportingHistory) != nil || isWaitingForPhone && first(.connected) != nil {
            .bringingIn
        } else if first(.connected) != nil {
            // An app that is being set up is only being prepared: nobody is logged in to it yet.
            .noChatsYet(canConnectAnother: report.apps { [.notConfigured, .readyToLink, .settingUp, .removing].contains($0) }
                .contains(where: report.connectable.contains))
        } else if !report.apps({ $0 == .unknown || $0 == .checking }).isEmpty {
            .unknown
        } else {
            .connectFirst
        }
    }
    
    var mascot: WitlyMascotState {
        switch self {
        case .stopped, .notWorking, .setupUnfinished, .unknown: .off
        case .reconnecting, .bringingIn: .think
        case .noChatsYet: .rest
        case .connectFirst: .idea
        }
    }
    
    var title: String {
        switch self {
        case .stopped(let stopped): stopped.title
        case .notWorking(let notWorking): notWorking.title
        case .setupUnfinished: UntranslatedL10n.screenWitlyInboxEmptySetupTitle
        case .reconnecting(let app): UntranslatedL10n.screenWitlyInboxEmptyReconnectingTitle(app.name)
        case .bringingIn: UntranslatedL10n.screenWitlyInboxEmptyBringingInTitle
        case .noChatsYet: UntranslatedL10n.screenWitlyInboxEmptyNoneTitle
        case .unknown: UntranslatedL10n.screenWitlyInboxEmptyUnknownTitle
        case .connectFirst: UntranslatedL10n.screenWitlyInboxEmptyFirstTitle
        }
    }
    
    var message: String {
        switch self {
        case .stopped(let stopped): stopped.message
        case .notWorking(let notWorking): notWorking.message
        case .setupUnfinished(let app, canRetry: true): UntranslatedL10n.screenWitlyInboxEmptySetupMessage(app.name)
        // Setting it up again could lose what is there, so Witly doesn't offer it.
        case .setupUnfinished(let app, canRetry: false): UntranslatedL10n.screenWitlyInboxEmptySetupStuckMessage(app.name)
        case .reconnecting: UntranslatedL10n.screenWitlyInboxEmptyReconnectingMessage
        case .bringingIn: UntranslatedL10n.screenWitlyInboxEmptyBringingInMessage
        case .noChatsYet: UntranslatedL10n.screenWitlyInboxEmptyNoneMessage
        case .unknown: UntranslatedL10n.screenWitlyInboxEmptyUnknownMessage
        case .connectFirst: UntranslatedL10n.screenWitlyInboxEmptyFirstMessage
        }
    }
    
    struct Button: Equatable {
        let title: String
        let action: WitlyAppsAction
        /// Only text, as nothing is wrong.
        var isQuiet = false
    }
    
    var button: Button? {
        switch self {
        case .stopped(let stopped): .init(title: stopped.buttonTitle, action: stopped.action)
        case .setupUnfinished(let app, canRetry: true): .init(title: L10n.actionTryAgain, action: .retrySetup(app))
        case .setupUnfinished: .init(title: L10n.commonReportAProblem, action: .reportProblem)
        case .noChatsYet(canConnectAnother: true): .init(title: UntranslatedL10n.screenWitlyInboxConnectAnother, action: .connect, isQuiet: true)
        case .unknown: .init(title: L10n.actionTryAgain, action: .tryAgain)
        case .connectFirst: .init(title: UntranslatedL10n.screenWitlyInboxConnectApp, action: .connect)
        case .notWorking, .reconnecting, .bringingIn, .noChatsYet: nil
        }
    }
    
    /// The main one first.
    /// - Parameter canReport: whether Witly can take reports. Without that a setup that can't be started again has only one way
    ///   left, which is then the main button.
    func buttons(canReport: Bool) -> [Button] {
        if case .setupUnfinished(_, canRetry: false) = self, !canReport {
            [.init(title: UntranslatedL10n.screenWitlyInboxOpenConnectedApps, action: .openConnectedApps)]
        } else {
            [button, secondButton].compactMap(\.self)
        }
    }
    
    /// Below the button.
    var secondButton: Button? {
        switch self {
        case .setupUnfinished(_, canRetry: false): .init(title: UntranslatedL10n.screenWitlyInboxOpenConnectedApps, action: .openConnectedApps, isQuiet: true)
        default: nil
        }
    }
}

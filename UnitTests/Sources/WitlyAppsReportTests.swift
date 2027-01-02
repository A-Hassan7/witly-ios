//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

/// What the inbox of the redesign says about the user's apps.
@MainActor
struct WitlyAppsReportTests {
    // MARK: - Without chats
    
    struct Line {
        let status: WitlyPlatformStatus
        let title: String
        let message: String
        let mascot: WitlyMascotState
        let button: WitlyEmptyInboxPage.Button?
    }
    
    /// The words are those of the design, letter for letter.
    @Test(arguments: [
        Line(status: .disconnected, title: "WhatsApp stopped", message: "New messages aren’t arriving.", mascot: .off,
             button: .init(title: "Reconnect", action: .reconnect(.whatsapp))),
        Line(status: .needsAttention, title: "Setup didn’t finish", message: "Try setting up WhatsApp again.", mascot: .off,
             button: .init(title: "Try again", action: .retrySetup(.whatsapp))),
        Line(status: .interrupted, title: "WhatsApp is reconnecting…", message: "New messages will arrive once it’s back.", mascot: .think, button: nil),
        Line(status: .connectedImportingHistory, title: "Bringing in your chats", message: "They’ll appear as they arrive. This takes a few minutes.",
             mascot: .think, button: nil),
        Line(status: .connected, title: "No chats yet", message: "They’ll appear here as they arrive.", mascot: .rest,
             button: .init(title: "Connect another app", action: .connect, isQuiet: true)),
        Line(status: .unknown, title: "Couldn’t check your apps", message: "We can’t tell if new messages are coming in right now.", mascot: .off,
             button: .init(title: "Try again", action: .tryAgain)),
        Line(status: .notConfigured, title: "Bring your chats here", message: "Connect WhatsApp, Instagram or Slack to get started.", mascot: .idea,
             button: .init(title: "Connect an app", action: .connect))
    ])
    func eachStateHasItsOwnPage(line: Line) {
        let page = WitlyEmptyInboxPage(report([.whatsapp: line.status], retryable: [.whatsapp]))
        #expect(page.title == line.title)
        #expect(page.message == line.message)
        #expect(page.mascot == line.mascot)
        #expect(page.button == line.button)
    }
    
    @Test("While the import waits for the phone the page stays, though the server already calls the app connected")
    func waitingForPhone() {
        #expect(WitlyEmptyInboxPage(report([.whatsapp: .connected]), isWaitingForPhone: true) == .bringingIn)
        #expect(WitlyEmptyInboxPage(report([.whatsapp: .connectedImportingHistory]), isWaitingForPhone: true) == .bringingIn)
        // What the user has to know first.
        #expect(WitlyEmptyInboxPage(report([.whatsapp: .connected, .slack: .disconnected]), isWaitingForPhone: true).title == "Slack stopped")
        #expect(WitlyEmptyInboxPage(report([.whatsapp: .interrupted]), isWaitingForPhone: true) == .reconnecting(.whatsapp))
    }
    
    @Test("Chats can come in from an app unless it is certain that nobody is signed in to it", arguments: [
        (.connected, true), (.connectedImportingHistory, true), (.interrupted, true), (.unknown, true), (.checking, true),
        (.disconnected, false), (.readyToLink, false), (.removing, false), (.notConfigured, false), (.needsAttention, false), (.settingUp, false)
    ] as [(WitlyPlatformStatus, Bool)])
    func canBringIn(status: WitlyPlatformStatus, isPossible: Bool) {
        #expect(report([.whatsapp: status]).canBringIn(.whatsapp) == isPossible)
        #expect(WitlyAppsReport().canBringIn(.whatsapp))
    }
    
    @Test
    func theFirstThatFitsWins() {
        let inOrder: [WitlyPlatformStatus] = [.disconnected, .needsAttention, .interrupted, .connectedImportingHistory, .connected, .unknown, .notConfigured]
        for (index, status) in inOrder.enumerated() {
            for other in inOrder.dropFirst(index + 1) {
                // Whichever app comes first in the usual order.
                let page = WitlyEmptyInboxPage(report([.whatsapp: other, .instagram: status, .slack: other]))
                #expect(page.title == WitlyEmptyInboxPage(report([.instagram: status])).title)
            }
        }
    }
    
    @Test
    func ofSeveralAppsTheFirstIsNamed() {
        #expect(WitlyEmptyInboxPage(report([.instagram: .interrupted, .slack: .interrupted])) == .reconnecting(.instagram))
        #expect(WitlyEmptyInboxPage(report([.instagram: .needsAttention, .slack: .needsAttention], retryable: [.instagram]))
            == .setupUnfinished(.instagram, canRetry: true))
    }
    
    /// Starting it again deletes what is there, so it is only offered when nothing can be lost.
    @Test
    func aSetupThatMayNotStartAgainCanBeReported() {
        let page = WitlyEmptyInboxPage(report([.slack: .needsAttention]))
        #expect(page.title == "Setup didn’t finish")
        #expect(page.message == "Slack couldn’t be set up.")
        #expect(page.button == .init(title: "Report a problem", action: .reportProblem))
        #expect(page.secondButton == .init(title: "Open Connected apps", action: .openConnectedApps, isQuiet: true))
        #expect(WitlyEmptyInboxPage.setupUnfinished(.instagram, canRetry: true).secondButton == nil)
        
        var notInThisBuild = report([.instagram: .needsAttention], retryable: [.instagram])
        notInThisBuild.connectable = [.whatsapp]
        #expect(WitlyEmptyInboxPage(notInThisBuild) == .setupUnfinished(.instagram, canRetry: false))
    }
    
    /// The only way left is the main button.
    @Test
    func withoutReportsConnectedAppsIsTheMainButton() {
        let stuck = WitlyEmptyInboxPage.setupUnfinished(.slack, canRetry: false)
        #expect(stuck.buttons(canReport: false) == [.init(title: "Open Connected apps", action: .openConnectedApps, isQuiet: false)])
        #expect(stuck.buttons(canReport: true).map(\.action) == [.reportProblem, .openConnectedApps])
        #expect(stuck.buttons(canReport: true).map(\.isQuiet) == [false, true])
        
        // Nothing else depends on it.
        let others: [WitlyEmptyInboxPage] = [.setupUnfinished(.instagram, canRetry: true), .noChatsYet(canConnectAnother: true), .unknown, .connectFirst, .bringingIn]
        for page in others {
            #expect(page.buttons(canReport: false) == page.buttons(canReport: true))
        }
    }
    
    @Test
    func anotherAppIsOfferedOnlyWhileOneIsLeft() {
        #expect(WitlyEmptyInboxPage(report([.whatsapp: .connected, .instagram: .connected, .slack: .connected])).button == nil)
        var withoutSlack = report([.whatsapp: .connected, .instagram: .connected])
        withoutSlack.connectable = [.whatsapp, .instagram]
        #expect(WitlyEmptyInboxPage(withoutSlack).button == nil)
    }
    
    @Test
    func whatIsCertainGoesBeforeWhatIsNot() {
        let nothing = report([.whatsapp: .unknown, .instagram: .unknown, .slack: .unknown])
        #expect(WitlyEmptyInboxPage(nothing) == .unknown)
        #expect(WitlyEmptyInboxPage(report([.whatsapp: .unknown, .slack: .disconnected])).title == "Slack stopped")
        #expect(WitlyEmptyInboxPage(report([.whatsapp: .unknown])) == .unknown)
    }
    
    /// Nobody with an app is asked to connect their first one.
    @Test
    func withoutAnAnswerNothingIsClaimed() {
        #expect(WitlyEmptyInboxPage(.init()) == .unknown)
        #expect(WitlyAppsReport().stoppedApps() == nil)
        #expect(WitlyAppsReport().connectedApps.isEmpty)
        #expect(WitlyAppsReport().isAboutToChange)
    }
    
    // MARK: - With chats
    
    /// How to start a new chat, or, only when it is certain that no app is set up, that one has to be connected for it.
    @Test
    func belowTheLastChat() {
        for status in [WitlyPlatformStatus.connected, .connectedImportingHistory, .interrupted] {
            #expect(report([.whatsapp: status]).listEnd() == .newChat, "\(status)")
            #expect(report([.whatsapp: status, .slack: .unknown]).listEnd() == .newChat, "\(status)")
            #expect(report([.whatsapp: status, .slack: .disconnected]).listEnd() == .newChat, "\(status)")
        }
        for status in [WitlyPlatformStatus.notConfigured, .readyToLink, .needsAttention] {
            #expect(report([.whatsapp: status]).listEnd() == .connectApp, "\(status)")
        }
        for status in [WitlyPlatformStatus.unknown, .checking, .settingUp, .removing] {
            #expect(report([.whatsapp: status]).listEnd() == nil, "\(status)")
        }
        #expect(WitlyAppsReport().listEnd() == nil)
    }
    
    /// "Reconnect" at the top is then the one thing to do.
    @Test
    func anAppThatStoppedOrFailsCountsAsSetUp() {
        #expect(report([.whatsapp: .disconnected]).listEnd() == nil)
        
        let signedOut = report([.whatsapp: .readyToLink])
        #expect(signedOut.listEnd(appsWithChats: [.whatsapp]) == nil)
        #expect(signedOut.listEnd(appsWithChats: [.slack]) == .connectApp)
        // Just signed in to, which the server doesn't know yet.
        let recentConnections = WitlyRecentConnections()
        recentConnections.record(.whatsapp)
        #expect(signedOut.listEnd(appsWithChats: [.whatsapp], recentConnections: recentConnections) == .newChat)
        
        var notWorking = report([.whatsapp: .needsAttention])
        notWorking.failed = [.whatsapp]
        #expect(notWorking.listEnd() == nil)
    }
    
    @Test
    func severalStoppedAppsAreOneNotice() throws {
        let one = try #require(report([.slack: .disconnected, .whatsapp: .connected]).stoppedApps())
        #expect(one.title == "Slack stopped")
        #expect(one.message == "New messages aren’t arriving.")
        #expect(one.action == .reconnect(.slack))
        #expect(one.step == .reconnect(.slack))
        
        let two = try #require(report([.slack: .disconnected, .whatsapp: .disconnected]).stoppedApps())
        #expect(two.apps == [.whatsapp, .slack])
        #expect(two.title == "2 apps stopped")
        #expect(two.message == "WhatsApp and Slack")
        #expect(two.buttonTitle == "Reconnect")
        // Each has its own way back there.
        #expect(two.action == .openConnectedApps)
        #expect(two.step == nil)
        
        let three = try #require(report([.slack: .disconnected, .whatsapp: .disconnected, .instagram: .disconnected]).stoppedApps())
        #expect(three.title == "3 apps stopped")
        #expect(three.message == "WhatsApp, Instagram and Slack")
    }
    
    /// Nothing else is certain enough, or lasts long enough, to stand above the chats.
    @Test(arguments: [WitlyPlatformStatus.unknown, .interrupted, .needsAttention, .settingUp, .removing, .readyToLink, .connectedImportingHistory])
    func onlyAStoppedAppIsANotice(status: WitlyPlatformStatus) {
        #expect(report([.whatsapp: status]).stoppedApps() == nil)
    }
    
    /// Chats that stayed when it was removed prove nothing about the app that was set up since.
    @Test
    func chatsDoNotMakeAnAppStoppedThatWasNeverLinked() {
        var report = report([.whatsapp: .readyToLink, .instagram: .readyToLink, .slack: .disconnected])
        report.neverLinked = [.whatsapp]
        #expect(report.stoppedApps(appsWithChats: [.whatsapp, .instagram, .slack])?.apps == [.instagram, .slack])
        
        report.statuses = self.report([.whatsapp: .readyToLink]).statuses
        #expect(report.listEnd(appsWithChats: [.whatsapp]) == .connectApp)
    }
    
    /// Once an account is gone completely, nobody is signed in, as before a first sign-in.
    @Test
    func anAppWithChatsThatIsNoLongerLinkedStopped() {
        let report = report([.whatsapp: .readyToLink, .instagram: .readyToLink])
        #expect(report.stoppedApps(appsWithChats: [.whatsapp, .slack])?.apps == [.whatsapp])
        #expect(report.stoppedApps(appsWithChats: [])?.apps == nil)
        #expect(WitlyEmptyInboxPage(report) == .connectFirst)
    }
    
    @Test(arguments: [WitlyPlatformStatus.disconnected, .interrupted, .connectedImportingHistory, .unknown, .settingUp, .removing])
    func whatChangesSoonIsAskedAboutMoreOften(status: WitlyPlatformStatus) {
        #expect(report([.whatsapp: status, .slack: .connected]).isAboutToChange)
        #expect(!report([.whatsapp: .connected]).isAboutToChange)
    }
    
    // MARK: - Not working
    
    /// The words are those of the design, letter for letter.
    @Test
    func anAppThatFailedOnTheServerIsNotStopped() throws {
        var report = report([.whatsapp: .needsAttention, .slack: .needsAttention])
        report.failed = [.whatsapp]
        let one = try #require(report.appsNotWorking)
        #expect(one.title == "WhatsApp isn’t working right now")
        #expect(one.message == "This one’s on us. Some new messages may be missing.")
        #expect(report.stoppedApps() == nil)
        #expect(report.isAboutToChange)
        
        let page = WitlyEmptyInboxPage(report)
        #expect(page == .notWorking(one))
        #expect(page.mascot == .off)
        #expect(page.button == nil)
        #expect(page.secondButton == nil)
        
        report.failed = [.slack, .whatsapp]
        #expect(report.appsNotWorking?.title == "2 apps aren’t working right now")
        #expect(report.appsNotWorking?.message == one.message)
        #expect(report.appsNotWorking?.apps == [.whatsapp, .slack])
        
        report.statuses[.instagram] = .disconnected
        #expect(WitlyEmptyInboxPage(report).title == "Instagram stopped")
    }
    
    /// "Setup didn’t finish" is only for an app that never worked.
    @Test
    func onlyAnAppThatWasLinkedStopsWorking() {
        let list = WitlyBridgeList(entries: [
            .platform(.whatsapp, .init(deploy: .error, registration: .registered, login: .connected, remote: .connected, statusStale: true)),
            .platform(.instagram, .init(deploy: .error, registration: .pending, login: .loggedOut, remote: .notProvisioned, statusStale: nil)),
            .platform(.slack, .init(deploy: .ready, registration: .registered, login: .connected, remote: .connected, statusStale: false))
        ])
        #expect(list.failedLinkedPlatforms() == [.whatsapp])
        #expect(list.retryableSetupPlatforms() == [.instagram])
    }
    
    // MARK: - No signal
    
    /// Element's message shows then, as Chats can't be seen.
    @Test
    func noSignalIsLeftToElementWhileSomethingCoversChats() {
        let tabs = NavigationTabCoordinator<Int>()
        let chats = NavigationSplitCoordinator(placeholderCoordinator: EmptyCoordinator())
        WitlyNoSignal.watchPages(over: tabs, and: chats)
        #expect(!WitlyNoSignal.areChatsCovered())
        
        tabs.setSheetCoordinator(EmptyCoordinator())
        #expect(WitlyNoSignal.areChatsCovered())
        tabs.setSheetCoordinator(nil)
        #expect(!WitlyNoSignal.areChatsCovered())
        
        chats.setSheetCoordinator(EmptyCoordinator())
        #expect(WitlyNoSignal.areChatsCovered())
        chats.setSheetCoordinator(nil)
        chats.setFullScreenCoverCoordinator(EmptyCoordinator())
        #expect(WitlyNoSignal.areChatsCovered())
        chats.setFullScreenCoverCoordinator(nil)
        #expect(!WitlyNoSignal.areChatsCovered())
    }
    
    /// For the menu of the apps, which also has those without a chat.
    @Test
    func connectedAppsAreThoseThatAreCertainlyConnected() {
        let report = report([.whatsapp: .connectedImportingHistory, .instagram: .interrupted, .slack: .unknown])
        #expect(report.connectedApps == [.whatsapp, .instagram])
        #expect(report.status(of: .slack) == .unknown)
        #expect(report.status(of: .unknown) == nil)
    }
    
    // MARK: - Helpers
    
    /// The apps that aren't named were never connected.
    private func report(_ statuses: [WitlyPlatform: WitlyPlatformStatus], retryable: Set<WitlyPlatform> = []) -> WitlyAppsReport {
        let others = WitlyPlatform.allCases.map { ($0, WitlyPlatformStatus.notConfigured) }
        return .init(statuses: statuses.merging(others) { status, _ in status }, retryable: retryable)
    }
}

private final class EmptyCoordinator: CoordinatorProtocol { }

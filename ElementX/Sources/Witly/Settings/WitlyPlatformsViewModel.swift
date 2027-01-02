//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

typealias WitlyPlatformsViewModelType = StateStoreViewModelV2<WitlyPlatformsViewState, WitlyPlatformsViewAction>

/// The backend surface the platforms screen needs; injected so tests and previews use synthetic services.
nonisolated protocol WitlyPlatformsService: Sendable {
    func bridgeList() async throws -> WitlyBridgeList
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome
    func bridgeLogins(service: BridgeService) async throws -> WitlyBridgeLogins
}

extension AGChatAPIClient: WitlyPlatformsService { }

@MainActor
protocol WitlyPlatformsViewModelProtocol {
    var actionsPublisher: AnyPublisher<WitlyPlatformsViewModelAction, Never> { get }
    var context: WitlyPlatformsViewModelType.Context { get }
    
    func refresh(isQuiet: Bool) async
}

/// Lists the supported platforms with their honest status, and owns permanent removal. Every action is
/// scoped to one platform; a load or a removal never changes another platform's row.
final class WitlyPlatformsViewModel: WitlyPlatformsViewModelType, WitlyPlatformsViewModelProtocol {
    private let service: any WitlyPlatformsService
    private let recentConnections: WitlyRecentConnections
    private let notificationCenter: NotificationCenter
    /// Bumped by every load so only the newest load may write its result.
    private var loadGeneration = 0
    /// Ordering clock for local events (removal start/answer, connect hand-off). A load that started before
    /// a platform's latest event describes an older server state and must not overwrite that platform.
    private var eventClock = 0
    private var lastEvent: [WitlyPlatform: Int] = [:]
    /// What the server said last about each app, before its chats on the phone count.
    private var answers: [WitlyPlatform: WitlyPlatformStatus] = [:]
    /// Those of them that were never signed in to.
    private var neverLinked: Set<WitlyPlatform> = []
    private var appsWithChats: Set<WitlyPlatformIdentity> = []
    /// Platforms seen connected on this screen: their setup is never started again.
    private var previouslyConnected: Set<WitlyPlatform> = []
    /// Their removal was asked for, but no answer came in time. With many chats it takes longer than the app waits.
    /// The time is when it was sent.
    private var unansweredRemovals: [WitlyPlatform: Date] = [:]
    /// How long the server may take to show a removal in its list: it first checks whether it can remove the app.
    private static let removalStartWindow: TimeInterval = 30
    private let now: () -> Date
    /// Bumped whenever an app's page opens, closes or asks for its accounts, so a late answer is never shown.
    private var detailGeneration = 0
    /// The app of the open page had no account, so its page asks for them once it has one.
    private var needsAccounts = false
    /// The page of an app that was never connected stays, as that is where it can be.
    private var closesDetailOnceGone = false
    
    private let actionsSubject: PassthroughSubject<WitlyPlatformsViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyPlatformsViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    /// - Parameter appsWithChats: `witlyAppsWithChats` of the client.
    init(service: any WitlyPlatformsService,
         appsWithChats: AnyPublisher<Set<WitlyPlatformIdentity>, Never> = Just([]).eraseToAnyPublisher(),
         isSlackLoginEnabled: Bool = WitlyConfig.isSlackLoginEnabled,
         initialState: WitlyPlatformsViewState = .init(),
         recentConnections: WitlyRecentConnections = .init(),
         notificationCenter: NotificationCenter = .default,
         now: @escaping () -> Date = Date.init) {
        self.service = service
        self.recentConnections = recentConnections
        self.notificationCenter = notificationCenter
        self.now = now
        var initialState = initialState
        initialState.connectablePlatforms = WitlyPlatform.connectable(isSlackLoginEnabled: isSlackLoginEnabled)
        super.init(initialViewState: initialState)
        
        appsWithChats
            .sink { [weak self] in self?.update(appsWithChats: $0) }
            .store(in: &cancellables)
    }
    
    override func process(viewAction: WitlyPlatformsViewAction) {
        switch viewAction {
        case .refresh:
            Task { await refresh() }
        case .poll:
            guard state.isWaitingForServer else { return }
            Task { await refresh(isQuiet: true) }
        case .connect(let platform):
            connect(platform)
        case .retrySetup(let platform):
            retrySetup(platform)
        case .openDetail(let platform):
            guard row(for: platform)?.status.allowsRemoval == true else { return }
            openDetail(of: platform)
        case .openPage(let platform):
            openDetail(of: platform)
        case .loadAccounts:
            Task { await loadAccounts() }
        case .detailClosed:
            clearDetail()
        case .requestRemoval(let platform):
            guard canRemove(platform) else { return }
            state.bindings.platformPendingRemoval = platform
        case .confirmRemoval(let platform):
            guard state.bindings.platformPendingRemoval == platform else { return }
            state.bindings.platformPendingRemoval = nil
            Task { await remove(platform) }
        case .cancelRemoval:
            state.bindings.platformPendingRemoval = nil
        }
    }
    
    /// Loads every platform's status in one request. A failed load marks the rows `unknown` rather than
    /// keeping a state that can no longer be vouched for. Platforms are resolved independently: a bad row
    /// for one never changes what a valid row for the other says.
    func refresh(isQuiet: Bool = false) async {
        loadGeneration += 1
        let generation = loadGeneration
        let startedAt = eventClock
        let askedAt = now()
        
        // Back from a sign-in, the last answer is old, and the new one may take a moment.
        update(appsWithChats: appsWithChats)
        
        // A retry visibly re-checks instead of leaving the previous "unavailable" on screen.
        for index in state.rows.indices where !isQuiet && state.rows[index].status == .unknown && !state.rows[index].removal.isInFlight {
            state.rows[index].status = .checking
        }
        
        let list: WitlyBridgeList?
        do {
            list = try await service.bridgeList()
        } catch {
            WitlyLog.warning("Couldn't load platform status")
            list = nil
        }
        guard generation == loadGeneration else { return }
        // One missed background check mustn't end the checking, or the spinner would never finish.
        guard list != nil || !isQuiet else { return }
        
        let statuses = list?.statuses()
        let retryable = list?.retryableSetupPlatforms() ?? []
        let newNeverLinked = list?.neverLinkedPlatforms() ?? []
        for index in state.rows.indices {
            let platform = state.rows[index].platform
            guard state.rows[index].removal != .removing, (lastEvent[platform] ?? 0) <= startedAt else { continue }
            state.rows[index].canRetrySetup = retryable.contains(platform) && !previouslyConnected.contains(platform)
            if newNeverLinked.contains(platform) {
                neverLinked.insert(platform)
            } else {
                neverLinked.remove(platform)
            }
            let status = statuses?[platform].map { recentConnections.apply(to: $0, of: platform) }
            settleUnansweredRemoval(ofRowAt: index, status: status ?? .unknown, askedAt: askedAt)
            apply(status ?? .unknown, toRowAt: index)
        }
        
        if needsAccounts, let platform = state.detailPlatform, let status = row(for: platform)?.status,
           status.hasExistingBridge, !status.hasNoAccount {
            await loadAccounts()
        }
    }
    
    /// Permanently removes one platform. `204` is completion; `202` is only "queued" and never reported
    /// as success until a later status check shows the platform gone.
    func remove(_ platform: WitlyPlatform) async {
        guard canRemove(platform) else { return }
        recordEvent(for: platform)
        recentConnections.forget(platform)
        update(platform) { $0.removal = .removing }
        let sentAt = now()
        
        do {
            switch try await service.removeBridge(service: platform.service) {
            case .completed:
                previouslyConnected.remove(platform)
                update(platform) {
                    $0.removal = .removed
                    $0.status = .checking
                }
                closeDetail(of: platform)
            case .queued:
                update(platform) { $0.removal = .queued }
            }
            notificationCenter.post(name: .witlyChatAppRemoved, object: nil)
        } catch where Self.mayStillBeRunning(error) {
            WitlyLog.warning("No answer yet about removing \(platform.name)")
            unansweredRemovals[platform] = sentAt
            update(platform) { $0.removal = .queued }
        } catch {
            WitlyLog.error("Failed removing \(platform.name)")
            update(platform) { $0.removal = .failed }
        }
        recordEvent(for: platform)
        
        // Whatever the outcome, the server's own status has the final word.
        await refresh()
        // Its page is still open if it wasn't removed, but the account may be gone.
        if state.detailPlatform == platform {
            await loadAccounts()
        }
    }
    
    /// Asks the bridge who is logged in, unless the app is known to have no account. Without an answer the page keeps what it has,
    /// which is nothing when it opens.
    func loadAccounts() async {
        guard let platform = state.detailPlatform else { return }
        guard row(for: platform)?.status.hasNoAccount != true else {
            forgetAccounts()
            needsAccounts = true
            return
        }
        needsAccounts = false
        detailGeneration += 1
        let generation = detailGeneration
        let logins = try? await service.bridgeLogins(service: platform.service)
        // Also bumped when the accounts were forgotten meanwhile.
        guard generation == detailGeneration, let logins else { return }
        state.accounts = logins.accounts(for: platform)
    }
    
    // MARK: - Private
    
    /// The app stopped waiting, or lost the connection as in the background. The server goes on with the removal either way.
    private static func mayStillBeRunning(_ error: Error) -> Bool {
        (error as? AGChatAPIError)?.status == -1 || (error as? URLError)?.code == .networkConnectionLost
    }
    
    /// Only the server knows whether a removal without an answer began. Until it says, the app counts as being removed.
    private func settleUnansweredRemoval(ofRowAt index: Int, status: WitlyPlatformStatus, askedAt: Date) {
        let platform = state.rows[index].platform
        guard let sentAt = unansweredRemovals[platform] else { return }
        switch status {
        case .unknown:
            return
        case .notConfigured:
            break // `apply` ends it.
        case .removing:
            notificationCenter.post(name: .witlyChatAppRemoved, object: nil)
        default:
            // After a broken connection this can be from before the removal began.
            guard askedAt.timeIntervalSince(sentAt) >= Self.removalStartWindow else { return }
            state.rows[index].removal = .failed
        }
        unansweredRemovals[platform] = nil
    }
    
    private func retrySetup(_ platform: WitlyPlatform) {
        guard platform != .slack, state.connectablePlatforms.contains(platform),
              let row = row(for: platform), row.status == .needsAttention, row.canRetrySetup,
              !row.removal.isInFlight else { return }
        recordEvent(for: platform)
        update(platform) { $0.removal = .idle }
        actionsSubject.send(.retrySetup(platform))
    }
    
    private func openDetail(of platform: WitlyPlatform) {
        detailGeneration += 1
        state.detailPlatform = platform
        state.accounts = []
        needsAccounts = false
        closesDetailOnceGone = row(for: platform)?.status.allowsRemoval == true
        actionsSubject.send(.showDetail(platform))
    }
    
    private func clearDetail() {
        detailGeneration += 1
        state.detailPlatform = nil
        state.accounts = []
        needsAccounts = false
        state.bindings.platformPendingRemoval = nil
    }
    
    /// Whoever logs in next may be somebody else. An answer that is still on its way is about the old account.
    private func forgetAccounts() {
        detailGeneration += 1
        state.accounts = []
    }
    
    /// The app is gone, so its page has nothing left to show.
    private func closeDetail(of platform: WitlyPlatform) {
        guard state.detailPlatform == platform else { return }
        clearDetail()
        actionsSubject.send(.closeDetail)
    }
    
    private func canRemove(_ platform: WitlyPlatform) -> Bool {
        guard let row = row(for: platform) else { return false }
        return row.status.allowsRemoval && !row.removal.isInFlight
    }
    
    private func connect(_ platform: WitlyPlatform) {
        guard state.connectablePlatforms.contains(platform),
              let row = row(for: platform), row.status.allowsConnect, !row.removal.isInFlight else { return }
        recordEvent(for: platform)
        update(platform) { $0.removal = .idle }
        if state.detailPlatform == platform {
            forgetAccounts()
        }
        actionsSubject.send(.connect(platform, reusingExistingBridge: row.status.hasExistingBridge))
    }
    
    private func recordEvent(for platform: WitlyPlatform) {
        eventClock += 1
        lastEvent[platform] = eventClock
    }
    
    /// They may come after the server's answer, or go. Never touches a row that waits for a new answer.
    private func update(appsWithChats: Set<WitlyPlatformIdentity>) {
        self.appsWithChats = appsWithChats
        for index in state.rows.indices {
            let row = state.rows[index]
            guard let answer = answers[row.platform], row.removal != .removing, row.status == .readyToLink || row.status == .disconnected,
                  currentStatus(answer, of: row.platform) != row.status else { continue }
            apply(answer, toRowAt: index)
        }
    }
    
    /// Decided in the same place as for Chats, You and Flirting.
    private func currentStatus(_ answer: WitlyPlatformStatus, of platform: WitlyPlatform) -> WitlyPlatformStatus {
        WitlyAppsReport.status(answer, of: platform, appsWithChats: appsWithChats, neverLinked: neverLinked,
                               recentConnections: recentConnections)
    }
    
    private func apply(_ fetchedStatus: WitlyPlatformStatus, toRowAt index: Int) {
        let platform = state.rows[index].platform
        answers[platform] = fetchedStatus
        let status = currentStatus(fetchedStatus, of: platform)
        switch status {
        case .connected, .connectedImportingHistory, .interrupted:
            previouslyConnected.insert(platform)
        case .notConfigured:
            previouslyConnected.remove(platform)
            if closesDetailOnceGone {
                closeDetail(of: platform)
            }
        default:
            break
        }
        
        if state.detailPlatform == platform, status.allowsRemoval {
            closesDetailOnceGone = true
        }
        state.rows[index].status = status
        if state.detailPlatform == platform, status.hasNoAccount {
            forgetAccounts()
            needsAccounts = true
        }
        switch (status, state.rows[index].removal) {
        case (.notConfigured, .queued), (.notConfigured, .failed):
            state.rows[index].removal = .removed
            notificationCenter.post(name: .witlyChatAppRemoved, object: nil)
        case (.removing, .failed):
            state.rows[index].removal = .queued
        case (.readyToLink, .failed):
            // Its account is gone after all, so there is nothing left to try again.
            state.rows[index].removal = .idle
        case (.notConfigured, _), (.unknown, _), (.checking, _):
            break
        case (_, .removed):
            state.rows[index].removal = .idle
        default:
            break
        }
        
        if state.bindings.platformPendingRemoval == platform, !status.allowsRemoval {
            state.bindings.platformPendingRemoval = nil
        }
    }
    
    private func row(for platform: WitlyPlatform) -> WitlyPlatformRow? {
        state.rows.first { $0.platform == platform }
    }
    
    private func update(_ platform: WitlyPlatform, _ change: (inout WitlyPlatformRow) -> Void) {
        guard let index = state.rows.firstIndex(where: { $0.platform == platform }) else { return }
        change(&state.rows[index])
    }
}

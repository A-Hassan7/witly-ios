//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import Testing

/// Synthetic backend: scripted `GET /bridges` answers (optionally delayed) and `DELETE` outcomes.
/// Proves the app's handling only; no real service or account is involved.
private actor FakePlatformsService: WitlyPlatformsService {
    struct Load {
        var delay: Duration = .zero
        var result: Result<[BridgeStatusResponse], Error>
    }
    
    private var loads: [Load]
    private var removals: [Result<BridgeRemovalOutcome, Error>]
    private(set) var loadCount = 0
    private(set) var removedServices: [BridgeService] = []
    
    init(loads: [Load], removals: [Result<BridgeRemovalOutcome, Error>] = []) {
        self.loads = loads
        self.removals = removals
    }
    
    func bridges() async throws -> [BridgeStatusResponse] {
        loadCount += 1
        let load = loads.count > 1 ? loads.removeFirst() : loads[0]
        if load.delay > .zero {
            try await Task.sleep(for: load.delay)
        }
        return try load.result.get()
    }
    
    func removeBridge(service: BridgeService) async throws -> BridgeRemovalOutcome {
        removedServices.append(service)
        return try removals.removeFirst().get()
    }
}

private struct Outage: Error { }

private func bridge(_ service: String,
                    deploy: String = "READY",
                    registration: String = "REGISTERED",
                    login: String = "CONNECTED",
                    remote: String = "CONNECTED",
                    stale: Bool? = false) -> BridgeStatusResponse {
    let staleJSON = stale.map { ", \"status_stale\": \($0)" } ?? ""
    return try! JSONDecoder().decode(BridgeStatusResponse.self, from: Data("""
    {"bridge_id": "b-\(service)", "service": "\(service)", "deploy_status": "\(deploy)",
     "registration_status": "\(registration)", "login_status": "\(login)", "remote_state": "\(remote)",
     "remote_state_checked_at": null\(staleJSON)}
    """.utf8))
}

@MainActor
struct WitlyPlatformsTests {
    // MARK: - Status mapping
    
    @Test
    func onlyFreshReadyStatusesAreTrusted() {
        #expect(WitlyPlatformStatus(bridge: nil) == .notConfigured)
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp")) == .connected)
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp", remote: "BACKFILLING")) == .connected)
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp", remote: "LOGGED_OUT")) == .loggedOut)
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp", remote: "BAD_CREDENTIALS")) == .loggedOut)
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp", login: "NOT_STARTED", remote: "NOT_PROVISIONED")) == .readyToLink)
        
        // Stale, unflagged (older backend) and not-ready answers never claim a state.
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp", stale: true)) == .unknown)
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp", remote: "LOGGED_OUT", stale: true)) == .unknown)
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp", stale: nil)) == .unknown)
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp", deploy: "PROVISIONING")) == .unknown)
        #expect(WitlyPlatformStatus(bridge: bridge("whatsapp", registration: "PENDING", remote: "LOGGED_OUT")) == .unknown)
    }
    
    @Test
    func listDecodesBothShapesAndSkipsUnknownServices() throws {
        let item = #"{"bridge_id":"b","service":"whatsapp","deploy_status":"READY","registration_status":"REGISTERED","login_status":"CONNECTED","remote_state":"CONNECTED","status_stale":false}"#
        let other = #"{"bridge_id":"c","service":"somethingnew","deploy_status":"READY"}"#
        
        let bare = try JSONDecoder().decode(BridgeListResponse.self, from: Data("[\(item),\(other)]".utf8))
        let wrapped = try JSONDecoder().decode(BridgeListResponse.self, from: Data("{\"bridges\":[\(other),\(item)]}".utf8))
        
        #expect(bare.bridges.map(\.service) == [.whatsapp])
        #expect(wrapped.bridges.first?.statusStale == false)
    }
    
    // MARK: - Loading
    
    @Test
    func loadPopulatesEachPlatformIndependently() async {
        let viewModel = makeViewModel(loads: [.init(result: .success([bridge("whatsapp"), bridge("instagram", remote: "LOGGED_OUT")]))])
        #expect(viewModel.state.rows.map(\.status) == [.checking, .checking])
        
        await viewModel.refresh()
        
        #expect(status(.whatsapp, in: viewModel) == .connected)
        #expect(status(.instagram, in: viewModel) == .loggedOut)
    }
    
    @Test
    func failedLoadIsUnknownNotAnOutageOrLogout() async {
        let viewModel = makeViewModel(loads: [.init(result: .success([bridge("whatsapp")])),
                                              .init(result: .failure(Outage()))])
        await viewModel.refresh()
        await viewModel.refresh()
        
        #expect(status(.whatsapp, in: viewModel) == .unknown)
        #expect(status(.instagram, in: viewModel) == .unknown)
    }
    
    @Test
    func retryShowsCheckingThenRecovers() async {
        let viewModel = makeViewModel(loads: [.init(result: .failure(Outage())),
                                              .init(delay: .milliseconds(50), result: .success([bridge("whatsapp")]))])
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .unknown)
        
        let retry = Task { await viewModel.refresh() }
        await Task.yield()
        #expect(status(.whatsapp, in: viewModel) == .checking)
        await retry.value
        #expect(status(.whatsapp, in: viewModel) == .connected)
    }
    
    @Test
    func newestConcurrentLoadWins() async throws {
        let service = FakePlatformsService(loads: [.init(delay: .milliseconds(200), result: .success([bridge("whatsapp")])),
                                                   .init(result: .success([]))])
        let viewModel = WitlyPlatformsViewModel(service: service)
        
        let older = Task { await viewModel.refresh() }
        while await service.loadCount < 1 {
            await Task.yield()
        }
        await viewModel.refresh()
        await older.value
        
        #expect(status(.whatsapp, in: viewModel) == .notConfigured)
    }
    
    // MARK: - Actions
    
    @Test
    func connectAndReconnectAreOfferedOnlyWhenTheStatusAllowsIt() async {
        let viewModel = makeViewModel(loads: [.init(result: .success([bridge("instagram", remote: "LOGGED_OUT"), bridge("whatsapp", stale: true)]))])
        var actions: [WitlyPlatformsViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        
        viewModel.process(viewAction: .connect(.instagram)) // still checking
        await viewModel.refresh()
        viewModel.process(viewAction: .connect(.whatsapp)) // unknown
        viewModel.process(viewAction: .connect(.instagram))
        
        #expect(actions.count == 1)
        guard case .connect(.instagram, let reusing) = actions.first else {
            Issue.record("Expected an Instagram connect action")
            return
        }
        #expect(reusing)
        cancellable.cancel()
    }
    
    @Test
    func notConfiguredConnectCreatesANewBridge() async {
        let viewModel = makeViewModel(loads: [.init(result: .success([]))])
        var actions: [WitlyPlatformsViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        await viewModel.refresh()
        
        viewModel.process(viewAction: .connect(.whatsapp))
        
        guard case .connect(.whatsapp, let reusing) = actions.first else {
            Issue.record("Expected a WhatsApp connect action")
            return
        }
        #expect(!reusing)
        cancellable.cancel()
    }
    
    // MARK: - Removal
    
    @Test
    func removalNeedsAConnectedPlatformAndExplicitConfirmation() async {
        let viewModel = makeViewModel(loads: [.init(result: .success([bridge("whatsapp"), bridge("instagram", remote: "LOGGED_OUT")]))])
        await viewModel.refresh()
        
        viewModel.process(viewAction: .requestRemoval(.instagram))
        #expect(viewModel.state.bindings.platformPendingRemoval == nil)
        
        viewModel.process(viewAction: .requestRemoval(.whatsapp))
        #expect(viewModel.state.bindings.platformPendingRemoval == .whatsapp)
        viewModel.process(viewAction: .cancelRemoval)
        #expect(viewModel.state.bindings.platformPendingRemoval == nil)
    }
    
    @Test
    func completedRemovalIsConfirmedAndLeavesOtherPlatformsAlone() async {
        let service = FakePlatformsService(loads: [.init(result: .success([bridge("whatsapp"), bridge("instagram")])),
                                                   .init(result: .success([bridge("instagram")]))],
                                           removals: [.success(.completed)])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        
        await viewModel.remove(.whatsapp)
        
        #expect(row(.whatsapp, in: viewModel).removal == .removed)
        #expect(status(.whatsapp, in: viewModel) == .notConfigured)
        #expect(status(.instagram, in: viewModel) == .connected)
        #expect(row(.instagram, in: viewModel).removal == .idle)
        #expect(await service.removedServices == [.whatsapp])
    }
    
    @Test
    func queuedRemovalIsNotSuccessUntilTheStatusShowsItGone() async {
        let service = FakePlatformsService(loads: [.init(result: .success([bridge("whatsapp")])),
                                                   .init(result: .success([bridge("whatsapp")])),
                                                   .init(result: .success([]))],
                                           removals: [.success(.queued)])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        
        await viewModel.remove(.whatsapp)
        #expect(row(.whatsapp, in: viewModel).removal == .queued)
        #expect(status(.whatsapp, in: viewModel) == .connected)
        
        await viewModel.refresh()
        #expect(row(.whatsapp, in: viewModel).removal == .removed)
        #expect(status(.whatsapp, in: viewModel) == .notConfigured)
    }
    
    @Test
    func failedRemovalIsReportedAndReconciled() async {
        let service = FakePlatformsService(loads: [.init(result: .success([bridge("whatsapp")]))],
                                           removals: [.failure(Outage())])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        
        await viewModel.remove(.whatsapp)
        
        #expect(row(.whatsapp, in: viewModel).removal == .failed)
        #expect(status(.whatsapp, in: viewModel) == .connected)
    }
    
    @Test
    func loadFinishingDuringRemovalDoesNotOverwriteThatRow() async throws {
        let service = FakePlatformsService(loads: [.init(result: .success([bridge("whatsapp"), bridge("instagram")])),
                                                   .init(delay: .milliseconds(100), result: .success([bridge("whatsapp", remote: "LOGGED_OUT"), bridge("instagram", remote: "LOGGED_OUT")]))],
                                           removals: [.success(.queued)])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        
        let slowLoad = Task { await viewModel.refresh() }
        while await service.loadCount < 2 {
            await Task.yield()
        }
        viewModel.state.rows[0].removal = .removing
        await slowLoad.value
        
        #expect(status(.whatsapp, in: viewModel) == .connected)
        #expect(status(.instagram, in: viewModel) == .loggedOut)
    }
    
    // MARK: - Helpers
    
    private func makeViewModel(loads: [FakePlatformsService.Load]) -> WitlyPlatformsViewModel {
        WitlyPlatformsViewModel(service: FakePlatformsService(loads: loads))
    }
    
    private func row(_ platform: WitlyPlatform, in viewModel: WitlyPlatformsViewModel) -> WitlyPlatformRow {
        viewModel.state.rows.first { $0.platform == platform }!
    }
    
    private func status(_ platform: WitlyPlatform, in viewModel: WitlyPlatformsViewModel) -> WitlyPlatformStatus {
        row(platform, in: viewModel).status
    }
}

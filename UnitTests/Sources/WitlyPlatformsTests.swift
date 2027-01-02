//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Foundation
import os
import Testing
import UIKit

/// Synthetic backend: scripted `GET /bridges` answers (optionally delayed) and `DELETE` outcomes.
/// Proves the app's handling only; no real service or account is involved.
private actor FakePlatformsService: WitlyPlatformsService {
    struct Load {
        var delay: Duration = .zero
        var result: Result<WitlyBridgeList, Error>
    }
    
    private var loads: [Load]
    private var removals: [Result<BridgeRemovalOutcome, Error>]
    /// The last one answers every further request too.
    private var logins: [Result<[WitlyBridgeLogins.Login], Error>]
    private(set) var loadCount = 0
    private(set) var removedServices: [BridgeService] = []
    
    init(loads: [Load], removals: [Result<BridgeRemovalOutcome, Error>] = [],
         logins: [Result<[WitlyBridgeLogins.Login], Error>] = [.success([.init(name: nil, profile: .init(phone: "+447700900123"))])]) {
        self.loads = loads
        self.removals = removals
        self.logins = logins
    }
    
    func bridgeList() async throws -> WitlyBridgeList {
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
    
    func bridgeLogins(service: BridgeService) async throws -> WitlyBridgeLogins {
        try WitlyBridgeLogins(logins: (logins.count > 1 ? logins.removeFirst() : logins[0]).get())
    }
}

private struct Outage: Error { }

/// The four ways to wait for a bridge.
private nonisolated enum BridgeSetUp: CaseIterable {
    case new, newSlack, again, existing
}

/// Scripted provisioning API that records every call, so tests can prove nothing was deleted or re-posted.
private actor FakeProvisioningAPI: WitlyBridgeProvisioningAPI {
    struct Row {
        var deploy: String
        var login = "LOGGED_OUT"
        var remote = "NOT_PROVISIONED"
        
        var response: BridgeStatusResponse {
            // swiftlint:disable:next force_try
            try! JSONDecoder().decode(BridgeStatusResponse.self, from: Data("""
            {"bridge_id": "b", "service": "slack", "deploy_status": "\(deploy)", "registration_status": "REGISTERED",
             "login_status": "\(login)", "remote_state": "\(remote)", "remote_state_checked_at": null}
            """.utf8))
        }
    }
    
    private var posts: [Row]
    private var statuses: [Row]
    private(set) var calls: [String] = []
    
    init(posts: [Row], statuses: [Row]) {
        self.posts = posts
        self.statuses = statuses
    }
    
    func postBridge(service: BridgeService) async throws -> BridgeStatusResponse {
        calls.append("POST \(service.rawValue)")
        return posts.removeFirst().response
    }
    
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse {
        calls.append("GET \(service.rawValue)")
        return (statuses.count > 1 ? statuses.removeFirst() : statuses[0]).response
    }
    
    func deleteBridge(service: BridgeService) async throws {
        calls.append("DELETE \(service.rawValue)")
    }
}

/// One `GET /bridges` row as the backend serialises it.
private func bridgeJSON(_ service: String,
                        deploy: String = "READY",
                        registration: String = "REGISTERED",
                        login: String = "CONNECTED",
                        remote: String = "CONNECTED",
                        stale: Bool? = false) -> String {
    let staleJSON = stale.map { ", \"status_stale\": \($0)" } ?? ""
    return """
    {"bridge_id": "b-\(service)", "service": "\(service)", "deploy_status": "\(deploy)",
     "registration_status": "\(registration)", "login_status": "\(login)", "remote_state": "\(remote)",
     "remote_state_checked_at": "2026-01-01T00:00:00"\(staleJSON)}
    """
}

private func decodeList(_ json: String) -> WitlyBridgeList {
    // swiftlint:disable:next force_try
    try! JSONDecoder().decode(WitlyBridgeList.self, from: Data(json.utf8))
}

private func list(_ rows: String...) -> WitlyBridgeList {
    decodeList("[\(rows.joined(separator: ","))]")
}

private func success(_ rows: String...) -> Result<WitlyBridgeList, Error> {
    .success(decodeList("[\(rows.joined(separator: ","))]"))
}

@MainActor
struct WitlyPlatformsTests {
    @Test
    func eachPlatformHasItsCanonicalMark() {
        for platform in WitlyPlatform.allCases {
            #expect(UIImage(named: platform.markAssetName) != nil)
        }
    }
    
    // MARK: - Decoding
    
    @Test
    func listDecodesBothWireShapes() {
        let item = bridgeJSON("whatsapp")
        
        let bare = decodeList("[\(item)]")
        let wrapped = decodeList("{\"bridges\": [\(item)]}")
        
        #expect(bare == wrapped)
        #expect(bare.statuses()[.whatsapp] == .connected)
    }
    
    @Test
    func nonListBodiesAreNotAuthoritative() {
        for body in ["{}", "null", "\"ok\"", "{\"bridges\": null}", "{\"bridges\": {}}"] {
            #expect(throws: (any Error).self) {
                try JSONDecoder().decode(WitlyBridgeList.self, from: Data(body.utf8))
            }
        }
    }
    
    @Test
    func rowsAreClassifiedWithoutFailingTheList() {
        let decoded = decodeList("""
        [\(bridgeJSON("whatsapp")), \(bridgeJSON("messenger")), {"bridge_id": "x"}, 7, null,
         {"service": "instagram", "deploy_status": "READY"}, {"service": 5}, {"service": ""}]
        """)
        
        #expect(decoded.entries.count == 8)
        #expect(decoded.entries.filter { $0 == .unidentifiable }.count == 5)
        #expect(decoded.entries.filter { $0 == .unsupportedService }.count == 1)
        #expect(decoded.entries.contains(.platform(.instagram, nil)))
    }
    
    // MARK: - Absence and presence
    
    @Test
    func onlyAnAttributableListWithoutTheRowMeansNeverConfigured() {
        #expect(list().statuses() == [.whatsapp: .notConfigured, .instagram: .notConfigured, .slack: .notConfigured])
        #expect(decodeList("{\"bridges\": []}").statuses()[.whatsapp] == .notConfigured)
        
        let otherServicesOnly = list(bridgeJSON("messenger"), bridgeJSON("discord"), bridgeJSON("somethingnew"))
        #expect(otherServicesOnly.statuses() == [.whatsapp: .notConfigured, .instagram: .notConfigured, .slack: .notConfigured])
        
        let unattributable = decodeList("[{\"bridge_id\": \"x\"}, \(bridgeJSON("instagram"))]")
        #expect(unattributable.statuses()[.whatsapp] == .unknown)
        #expect(unattributable.statuses()[.instagram] == .connected)
    }
    
    @Test
    func presentButNotReadyRowsAreNeverNotConfigured() {
        func status(_ json: String) -> WitlyPlatformStatus? {
            list(json).statuses()[.whatsapp]
        }
        
        #expect(status(bridgeJSON("whatsapp", deploy: "PROVISIONING", registration: "PENDING", login: "LOGGED_OUT", remote: "NOT_PROVISIONED")) == .settingUp)
        #expect(status(bridgeJSON("whatsapp", registration: "PENDING", login: "LOGGED_OUT", remote: "NOT_PROVISIONED")) == .settingUp)
        #expect(status(bridgeJSON("whatsapp", deploy: "ERROR", login: "LOGGED_OUT", remote: "NOT_PROVISIONED")) == .needsAttention)
        #expect(status(bridgeJSON("whatsapp", registration: "ERROR", login: "LOGGED_OUT", remote: "NOT_PROVISIONED")) == .needsAttention)
        #expect(status(bridgeJSON("whatsapp", deploy: "DELETING")) == .removing)
    }
    
    @Test
    func staleUnknownMalformedAndContradictoryRowsClaimNothing() {
        let unclaimed = [
            bridgeJSON("whatsapp", stale: true),
            bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT", stale: true),
            bridgeJSON("whatsapp", stale: nil),
            bridgeJSON("whatsapp", deploy: "SOMETHING_NEW"),
            bridgeJSON("whatsapp", remote: "SOMETHING_NEW"),
            bridgeJSON("whatsapp", login: "CONNECTED", remote: "LOGGED_OUT"),
            bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "CONNECTED"),
            bridgeJSON("whatsapp", login: "ERROR", remote: "NOT_PROVISIONED"),
            #"{"service": "whatsapp"}"#,
            #"{"service": "whatsapp", "deploy_status": null, "registration_status": 1}"#
        ]
        
        for json in unclaimed {
            #expect(list(json).statuses()[.whatsapp] == .unknown, "\(json)")
        }
    }
    
    @Test
    func duplicatedRowsFailClosedForThatPlatformOnly() {
        let statuses = list(bridgeJSON("whatsapp"), bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT"), bridgeJSON("instagram")).statuses()
        
        #expect(statuses[.whatsapp] == .unknown)
        #expect(statuses[.instagram] == .connected)
    }
    
    @Test
    func aWrongServiceOrMalformedRowNeverTouchesTheOtherPlatform() {
        let statuses = list(#"{"service": "instagram", "deploy_status": "READY"}"#, bridgeJSON("whatsapp", remote: "BACKFILLING")).statuses()
        
        #expect(statuses[.instagram] == .unknown)
        #expect(statuses[.whatsapp] == .connectedImportingHistory)
        
        let swapped = list(bridgeJSON("instagram", login: "LOGGED_OUT", remote: "LOGGED_OUT")).statuses()
        #expect(swapped[.whatsapp] == .notConfigured)
    }
    
    @Test
    func readyFirstLoginAndDisconnectedAreDistinct() {
        func status(login: String, remote: String) -> WitlyPlatformStatus? {
            list(bridgeJSON("whatsapp", login: login, remote: remote)).statuses()[.whatsapp]
        }
        
        #expect(status(login: "LOGGED_OUT", remote: "NOT_PROVISIONED") == .readyToLink)
        #expect(status(login: "LOGGED_OUT", remote: "LOGGED_OUT") == .readyToLink)
        #expect(status(login: "LOGGING_IN", remote: "LOGGED_OUT") == .readyToLink)
        #expect(status(login: "LOGGED_OUT", remote: "BAD_CREDENTIALS") == .disconnected)
        #expect(status(login: "DISCONNECTED", remote: "LOGGED_OUT") == .disconnected)
        #expect(WitlyPlatformStatus.readyToLink.hasExistingBridge)
        #expect(!WitlyPlatformStatus.notConfigured.hasExistingBridge)
    }
    
    /// Only an account that was linked can have bad credentials.
    @Test
    func signingInAgainIsStillStoppedAndAFirstSignInNever() {
        func status(remote: String, stale: Bool = false) -> WitlyPlatformStatus? {
            list(bridgeJSON("slack", login: "LOGGING_IN", remote: remote, stale: stale)).statuses()[.slack]
        }
        
        #expect(status(remote: "BAD_CREDENTIALS") == .disconnected)
        #expect(status(remote: "BAD_CREDENTIALS", stale: true) == .unknown)
        for remote in ["NOT_PROVISIONED", "LOGGED_OUT"] {
            #expect(status(remote: remote) == .readyToLink, "\(remote)")
        }
        for remote in ["CONNECTED", "BACKFILLING", "TRANSIENT_DISCONNECT"] {
            #expect(status(remote: remote) == .unknown, "\(remote)")
        }
    }
    
    /// The user opened the sign-in of a stopped app and left it: the same as before they did.
    @Test(arguments: ["LOGGED_OUT", "LOGGING_IN"])
    func aStoppedAppOffersReconnect(login: String) async throws {
        let answer = success(bridgeJSON("slack", login: login, remote: "BAD_CREDENTIALS"))
        let viewModel = makeViewModel(loads: [.init(result: answer)], isSlackLoginEnabled: true)
        var actions: [WitlyPlatformsViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        await viewModel.refresh()
        
        let row = try #require(viewModel.state.rows.first { $0.platform == .slack })
        #expect(row.status == .disconnected)
        #expect(WitlyPlatformPresentation(row: row, isConnectable: true).action == .reconnect)
        #expect(try answer.get().needsYouCount == 1)
        // Nothing changes by itself, so the list doesn't ask again on its own.
        #expect(!viewModel.state.isWaitingForServer)
        
        viewModel.process(viewAction: .connect(.slack))
        guard case .connect(.slack, reusingExistingBridge: true) = actions.last else {
            Issue.record("It didn't open the sign-in for the bridge that is there.")
            return
        }
        cancellable.cancel()
    }
    
    @Test
    func transientRemoteIssueIsNeitherSignOutNorRemovable() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp", remote: "TRANSIENT_DISCONNECT")))])
        var actions: [WitlyPlatformsViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        await viewModel.refresh()
        
        #expect(status(.whatsapp, in: viewModel) == .interrupted)
        viewModel.process(viewAction: .connect(.whatsapp))
        viewModel.process(viewAction: .requestRemoval(.whatsapp))
        
        #expect(actions.isEmpty)
        #expect(viewModel.state.bindings.platformPendingRemoval == nil)
        cancellable.cancel()
    }
    
    /// The chats decide, as in Chats, You and Flirting, and not what this page saw before.
    @Test(arguments: [true, false])
    func aLinkedPlatformThatLaterReadsLoggedOutIsDisconnectedIfItHasChats(hasChats: Bool) async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"))),
                                                   .init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT")))])
        let viewModel = WitlyPlatformsViewModel(service: service, appsWithChats: Just(hasChats ? [.whatsapp] : []).eraseToAnyPublisher())
        await viewModel.refresh()
        await viewModel.refresh()
        
        #expect(status(.whatsapp, in: viewModel) == (hasChats ? .disconnected : .readyToLink))
    }
    
    /// Right after the start the server may answer before the chats are there.
    @Test
    func chatsThatComeOrGoLaterChangeOnlyAnAppWithNobodyLoggedIn() async {
        let chats = CurrentValueSubject<Set<WitlyPlatformIdentity>, Never>([])
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT"),
                                                                         bridgeJSON("instagram", login: "LOGGED_OUT", remote: "BAD_CREDENTIALS")))])
        let viewModel = WitlyPlatformsViewModel(service: service, appsWithChats: chats.eraseToAnyPublisher())
        chats.send([.whatsapp])
        #expect(status(.whatsapp, in: viewModel) == .checking)
        chats.send([])
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .readyToLink)
        
        chats.send([.whatsapp, .slack])
        #expect(status(.whatsapp, in: viewModel) == .disconnected)
        #expect(status(.slack, in: viewModel) == .notConfigured)
        chats.send([])
        #expect(status(.whatsapp, in: viewModel) == .readyToLink)
        #expect(status(.instagram, in: viewModel) == .disconnected)
    }
    
    // MARK: - Loading
    
    @Test
    func loadPopulatesEachPlatformIndependently() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp"), bridgeJSON("instagram", login: "LOGGED_OUT", remote: "BAD_CREDENTIALS")))])
        #expect(viewModel.state.rows.map(\.status) == [.checking, .checking, .checking])
        
        await viewModel.refresh()
        
        #expect(status(.whatsapp, in: viewModel) == .connected)
        #expect(status(.instagram, in: viewModel) == .disconnected)
    }
    
    @Test
    func failedLoadIsUnknownNotAnOutageOrLogout() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp"))),
                                              .init(result: .failure(Outage()))])
        await viewModel.refresh()
        await viewModel.refresh()
        
        #expect(status(.whatsapp, in: viewModel) == .unknown)
        #expect(status(.instagram, in: viewModel) == .unknown)
    }
    
    @Test
    func retryShowsCheckingThenRecovers() async {
        let viewModel = makeViewModel(loads: [.init(result: .failure(Outage())),
                                              .init(delay: .milliseconds(50), result: success(bridgeJSON("whatsapp")))])
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .unknown)
        
        let retry = Task { await viewModel.refresh() }
        await Task.yield()
        #expect(status(.whatsapp, in: viewModel) == .checking)
        await retry.value
        #expect(status(.whatsapp, in: viewModel) == .connected)
    }
    
    @Test
    func newestConcurrentLoadWins() async {
        let service = FakePlatformsService(loads: [.init(delay: .milliseconds(200), result: success(bridgeJSON("whatsapp"))),
                                                   .init(result: success())])
        let viewModel = WitlyPlatformsViewModel(service: service)
        
        let older = Task { await viewModel.refresh() }
        while await service.loadCount < 1 {
            await Task.yield()
        }
        await viewModel.refresh()
        await older.value
        
        #expect(status(.whatsapp, in: viewModel) == .notConfigured)
    }
    
    @Test
    func loadStartedBeforeAConnectHandOffDoesNotOverwriteThatPlatform() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "NOT_PROVISIONED"))),
                                                   .init(delay: .milliseconds(100), result: success(bridgeJSON("instagram", login: "LOGGED_OUT", remote: "LOGGED_OUT")))])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        
        let slowLoad = Task { await viewModel.refresh() }
        while await service.loadCount < 2 {
            await Task.yield()
        }
        viewModel.process(viewAction: .connect(.whatsapp))
        await slowLoad.value
        
        #expect(status(.whatsapp, in: viewModel) == .readyToLink)
        #expect(status(.instagram, in: viewModel) == .readyToLink)
    }
    
    // MARK: - Actions
    
    @Test
    func connectAndReconnectAreOfferedOnlyWhenTheStatusAllowsIt() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("instagram", login: "LOGGED_OUT", remote: "BAD_CREDENTIALS"), bridgeJSON("whatsapp", stale: true)))])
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
    func readyForFirstLoginReusesTheExistingBridgeAndAbsenceCreatesOne() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "NOT_PROVISIONED")))])
        var actions: [WitlyPlatformsViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        await viewModel.refresh()
        
        viewModel.process(viewAction: .connect(.whatsapp))
        viewModel.process(viewAction: .connect(.instagram))
        
        guard actions.count == 2, case .connect(.whatsapp, let whatsappReuses) = actions[0], case .connect(.instagram, let instagramReuses) = actions[1] else {
            Issue.record("Expected two connect actions")
            return
        }
        #expect(whatsappReuses)
        #expect(!instagramReuses)
        cancellable.cancel()
    }
    
    @Test
    func platformsThatAreStillBeingSetUpOrRemovedOfferNoActionButChecking() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp", deploy: "PROVISIONING", registration: "PENDING", login: "LOGGED_OUT", remote: "NOT_PROVISIONED"),
                                                                    bridgeJSON("instagram", deploy: "DELETING")))])
        var actions: [WitlyPlatformsViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        await viewModel.refresh()
        
        for platform in WitlyPlatform.allCases {
            viewModel.process(viewAction: .connect(platform))
            viewModel.process(viewAction: .requestRemoval(platform))
        }
        
        #expect(actions.isEmpty)
        #expect(viewModel.state.bindings.platformPendingRemoval == nil)
        #expect(status(.whatsapp, in: viewModel) == .settingUp)
        #expect(status(.instagram, in: viewModel) == .removing)
        cancellable.cancel()
    }
    
    // MARK: - Removal
    
    @Test
    func removalNeedsAPlatformThatWasConnectedAndExplicitConfirmation() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp")))])
        await viewModel.refresh()
        
        viewModel.process(viewAction: .requestRemoval(.instagram))
        #expect(viewModel.state.bindings.platformPendingRemoval == nil)
        
        viewModel.process(viewAction: .requestRemoval(.whatsapp))
        #expect(viewModel.state.bindings.platformPendingRemoval == .whatsapp)
        viewModel.process(viewAction: .cancelRemoval)
        #expect(viewModel.state.bindings.platformPendingRemoval == nil)
        
        viewModel.process(viewAction: .confirmRemoval(.whatsapp)) // nothing was pending
        #expect(row(.whatsapp, in: viewModel).removal == .idle)
    }
    
    @Test
    func aStoppedAppIsRemovedWithoutConnectingItAgain() async {
        let stopped = bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "BAD_CREDENTIALS")
        let service = FakePlatformsService(loads: [.init(result: success(stopped, bridgeJSON("instagram"))),
                                                   .init(result: success(bridgeJSON("instagram")))],
                                           removals: [.success(.completed)])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .disconnected)
        
        // Its page opens from today's list too.
        viewModel.process(viewAction: .openDetail(.whatsapp))
        #expect(viewModel.state.detailPlatform == .whatsapp)
        
        viewModel.process(viewAction: .requestRemoval(.whatsapp))
        #expect(viewModel.state.bindings.platformPendingRemoval == .whatsapp)
        #expect(await service.removedServices.isEmpty)
        
        await viewModel.remove(.whatsapp)
        #expect(await service.removedServices == [.whatsapp])
        #expect(row(.whatsapp, in: viewModel).removal == .removed)
        #expect(status(.whatsapp, in: viewModel) == .notConfigured)
        #expect(viewModel.state.detailPlatform == nil)
        #expect(status(.instagram, in: viewModel) == .connected)
    }
    
    /// Reconnecting is what is left if the server can't remove it.
    @Test(arguments: [WitlyPlatform.whatsapp, .instagram, .slack])
    func aStoppedAppThatCouldNotBeRemovedCanStillBeReconnected(platform: WitlyPlatform) async {
        let stopped = bridgeJSON(platform.service.rawValue, login: "LOGGED_OUT", remote: "BAD_CREDENTIALS")
        let service = FakePlatformsService(loads: [.init(result: success(stopped))], removals: [.failure(Outage()), .success(.completed)])
        let viewModel = WitlyPlatformsViewModel(service: service, isSlackLoginEnabled: true)
        await viewModel.refresh()
        viewModel.process(viewAction: .openDetail(platform))
        
        await viewModel.remove(platform)
        #expect(row(platform, in: viewModel).removal == .failed)
        #expect(status(platform, in: viewModel) == .disconnected)
        #expect(viewModel.state.detailPlatform == platform)
        let presentation = WitlyPlatformPresentation(row: row(platform, in: viewModel), isConnectable: true)
        #expect(presentation.status == "Couldn’t remove \(platform.name)")
        #expect(presentation.note == "Please try again.")
        #expect(presentation.action == .reconnect)
        
        // It can be tried again, and is asked about again.
        viewModel.process(viewAction: .requestRemoval(platform))
        #expect(viewModel.state.bindings.platformPendingRemoval == platform)
        viewModel.process(viewAction: .cancelRemoval)
        
        var connected: [WitlyPlatform] = []
        let cancellable = viewModel.actionsPublisher.sink { action in
            guard case .connect(let platform, let reusingExistingBridge) = action else { return }
            #expect(reusingExistingBridge)
            connected.append(platform)
        }
        viewModel.process(viewAction: .connect(platform))
        #expect(connected == [platform])
        #expect(row(platform, in: viewModel).removal == .idle)
        #expect(await service.removedServices == [platform.service])
        cancellable.cancel()
    }
    
    /// Nothing is left to try again then, and there is no button for it.
    @Test
    func aFailedRemovalThatLeavesNoAccountReadsAsNotConnected() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "BAD_CREDENTIALS"))),
                                                   .init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT")))],
                                           removals: [.failure(Outage())])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        
        await viewModel.remove(.whatsapp)
        #expect(status(.whatsapp, in: viewModel) == .readyToLink)
        #expect(row(.whatsapp, in: viewModel).removal == .idle)
        #expect(WitlyPlatformPresentation(row: row(.whatsapp, in: viewModel), isConnectable: true).action == .connect)
    }
    
    @Test
    func onlyAStoppedAppOffersReconnectAfterAFailedRemoval() {
        func action(_ status: WitlyPlatformStatus, isConnectable: Bool = true, removal: WitlyPlatformRemoval = .failed) -> WitlyPlatformPresentation.Action? {
            WitlyPlatformPresentation(row: .init(platform: .slack, status: status, removal: removal), isConnectable: isConnectable).action
        }
        #expect(action(.disconnected) == .reconnect)
        #expect(action(.disconnected, isConnectable: false) == nil)
        #expect(action(.disconnected, removal: .removing) == nil)
        #expect(action(.disconnected, removal: .queued) == nil)
        for status in [WitlyPlatformStatus.connected, .connectedImportingHistory, .interrupted, .needsAttention] {
            #expect(action(status) == nil)
        }
    }
    
    /// Such as offline, where the check after it fails too. Whether it can be removed or reconnected isn't known then.
    @Test(arguments: [("CONNECTED", "CONNECTED", nil), ("LOGGED_OUT", "BAD_CREDENTIALS", .reconnect)] as [(String, String, WitlyPlatformPresentation.Action?)])
    func afterAFailedRemovalAnAppThatCanNotBeCheckedCanBeCheckedAgain(login: String, remote: String, action: WitlyPlatformPresentation.Action?) async {
        let app = success(bridgeJSON("whatsapp", login: login, remote: remote))
        let service = FakePlatformsService(loads: [.init(result: app), .init(result: .failure(Outage())), .init(delay: .milliseconds(200), result: app)],
                                           removals: [.failure(Outage())])
        let viewModel = WitlyPlatformsViewModel(service: service)
        func presentation() -> WitlyPlatformPresentation {
            .init(row: row(.whatsapp, in: viewModel), isConnectable: true)
        }
        await viewModel.refresh()
        viewModel.process(viewAction: .openDetail(.whatsapp))
        
        await viewModel.remove(.whatsapp)
        #expect(status(.whatsapp, in: viewModel) == .unknown)
        #expect(presentation().status == "Couldn’t remove WhatsApp")
        #expect(presentation().note == "We can’t check this right now.")
        #expect(presentation().action == .refresh)
        #expect(WitlyPlatformPageSummary(row: row(.whatsapp, in: viewModel), presentation: presentation())?.action == .refresh)
        
        // "Try again" shows that it checks.
        let check = Task { await viewModel.refresh() }
        for _ in 0..<100 where status(.whatsapp, in: viewModel) != .checking {
            try? await Task.sleep(for: .milliseconds(1))
        }
        #expect(presentation().status == UntranslatedL10n.screenWitlyPlatformsDescriptionChecking)
        #expect(presentation().action == nil)
        
        // Then the page has everything again, and still says what happened.
        await check.value
        #expect(presentation().status == "Couldn’t remove WhatsApp")
        #expect(presentation().note == "Please try again.")
        #expect(presentation().action == action)
        viewModel.process(viewAction: .requestRemoval(.whatsapp))
        #expect(viewModel.state.bindings.platformPendingRemoval == .whatsapp)
    }
    
    /// Today's page of an app has every button that its row in the list has.
    @Test
    func thePageOfAnAppHasTheButtonOfItsRow() {
        func summary(_ status: WitlyPlatformStatus, removal: WitlyPlatformRemoval = .idle, canRetry: Bool = false) -> WitlyPlatformPageSummary? {
            let row = WitlyPlatformRow(platform: .whatsapp, status: status, removal: removal, canRetrySetup: canRetry)
            return .init(row: row, presentation: .init(row: row, isConnectable: true))
        }
        // An app that has no account any more, after a removal that failed.
        #expect(summary(.readyToLink)?.action == .connect)
        #expect(summary(.notConfigured)?.action == .connect)
        #expect(summary(.unknown)?.action == .refresh)
        #expect(summary(.needsAttention, canRetry: true)?.action == .retrySetup)
        #expect(summary(.disconnected)?.action == .reconnect)
        #expect(summary(.disconnected)?.message == UntranslatedL10n.screenWitlyPlatformsDescriptionReconnect)
        #expect(summary(.disconnected, removal: .failed)?.action == .reconnect)
        #expect(summary(.disconnected, removal: .failed)?.message == "Please try again.")
        
        #expect(summary(.connected)?.title == "Your chats are up to date")
        #expect(summary(.connected)?.action == nil)
        #expect(summary(.checking) == nil)
        #expect(summary(.removing) == nil)
    }
    
    /// The server may need a while.
    @Test
    func thePageOfAStoppedAppClosesOnceItIsGone() async {
        let stopped = bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "BAD_CREDENTIALS")
        let service = FakePlatformsService(loads: [.init(result: success(stopped)),
                                                   .init(result: success(bridgeJSON("whatsapp", deploy: "DELETING"))),
                                                   .init(result: success())],
                                           removals: [.success(.queued)])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        viewModel.process(viewAction: .openPage(.whatsapp))
        
        await viewModel.remove(.whatsapp)
        #expect(row(.whatsapp, in: viewModel).removal == .queued)
        #expect(viewModel.state.detailPlatform == .whatsapp)
        
        await viewModel.refresh()
        #expect(row(.whatsapp, in: viewModel).removal == .removed)
        #expect(viewModel.state.detailPlatform == nil)
    }
    
    /// It is asked the same way for both, so the question can stay.
    @Test
    func aPendingConfirmationStaysWhenThePlatformStops() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp"))),
                                              .init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "BAD_CREDENTIALS")))])
        await viewModel.refresh()
        viewModel.process(viewAction: .requestRemoval(.whatsapp))
        
        await viewModel.refresh()
        
        #expect(status(.whatsapp, in: viewModel) == .disconnected)
        #expect(viewModel.state.bindings.platformPendingRemoval == .whatsapp)
    }
    
    @Test
    func aPendingConfirmationIsDroppedWhenNothingIsKnownAnyMore() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp"))),
                                              .init(result: success(bridgeJSON("whatsapp", stale: true)))])
        await viewModel.refresh()
        viewModel.process(viewAction: .requestRemoval(.whatsapp))
        
        await viewModel.refresh()
        
        #expect(viewModel.state.bindings.platformPendingRemoval == nil)
    }
    
    @Test
    func completedRemovalIsConfirmedAndLeavesOtherPlatformsAlone() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"), bridgeJSON("instagram"))),
                                                   .init(result: success(bridgeJSON("instagram")))],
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
    func queuedRemovalIsNotSuccessUntilAbsenceIsProven() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"))),
                                                   .init(result: success(bridgeJSON("whatsapp", deploy: "DELETING"))),
                                                   .init(result: success(bridgeJSON("whatsapp", stale: true))),
                                                   .init(result: success())],
                                           removals: [.success(.queued)])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        
        await viewModel.remove(.whatsapp)
        #expect(row(.whatsapp, in: viewModel).removal == .queued)
        #expect(status(.whatsapp, in: viewModel) == .removing)
        
        await viewModel.refresh() // stale
        #expect(row(.whatsapp, in: viewModel).removal == .queued)
        
        await viewModel.refresh()
        #expect(row(.whatsapp, in: viewModel).removal == .removed)
        #expect(status(.whatsapp, in: viewModel) == .notConfigured)
    }
    
    @Test
    func aMalformedOrUnattributableListNeverConfirmsAQueuedRemoval() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"))),
                                                   .init(result: success(bridgeJSON("whatsapp", deploy: "DELETING"))),
                                                   .init(result: success(#"{"bridge_id": "x"}"#)),
                                                   .init(result: .failure(Outage()))],
                                           removals: [.success(.queued)])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        await viewModel.remove(.whatsapp)
        
        await viewModel.refresh()
        #expect(row(.whatsapp, in: viewModel).removal == .queued)
        await viewModel.refresh()
        #expect(row(.whatsapp, in: viewModel).removal == .queued)
    }
    
    @Test
    func actionsOnAPlatformWaitWhileItsRemovalIsQueued() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"), bridgeJSON("instagram", login: "LOGGED_OUT", remote: "BAD_CREDENTIALS")))],
                                           removals: [.success(.queued)])
        let viewModel = WitlyPlatformsViewModel(service: service)
        var actions: [WitlyPlatformsViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        await viewModel.refresh()
        await viewModel.remove(.whatsapp) // queued; the follow-up load still reads it as connected
        
        viewModel.process(viewAction: .requestRemoval(.whatsapp))
        viewModel.process(viewAction: .connect(.whatsapp))
        await viewModel.remove(.whatsapp)
        
        #expect(viewModel.state.bindings.platformPendingRemoval == nil)
        #expect(actions.isEmpty)
        #expect(await service.removedServices == [.whatsapp])
        
        viewModel.process(viewAction: .connect(.instagram)) // the other platform stays manageable
        #expect(actions.count == 1)
        cancellable.cancel()
    }
    
    @Test
    func failedRemovalIsReportedThenConfirmedByAbsence() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"))),
                                                   .init(result: success(bridgeJSON("whatsapp"))),
                                                   .init(result: success())],
                                           removals: [.failure(Outage())])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        
        await viewModel.remove(.whatsapp)
        #expect(row(.whatsapp, in: viewModel).removal == .failed)
        #expect(status(.whatsapp, in: viewModel) == .connected)
        
        await viewModel.refresh()
        #expect(row(.whatsapp, in: viewModel).removal == .removed)
    }
    
    @Test
    func reopeningTheScreenShowsAServerSideRemovalAndThenItsCompletion() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp", deploy: "DELETING"), bridgeJSON("instagram"))),
                                                   .init(result: success(bridgeJSON("instagram")))])
        let viewModel = WitlyPlatformsViewModel(service: service)
        
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .removing)
        #expect(status(.instagram, in: viewModel) == .connected)
        
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .notConfigured)
    }
    
    @Test
    func loadFinishingDuringRemovalDoesNotOverwriteThatRow() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"), bridgeJSON("instagram"))),
                                                   .init(delay: .milliseconds(100), result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT"), bridgeJSON("instagram", login: "LOGGED_OUT", remote: "BAD_CREDENTIALS")))],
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
        #expect(status(.instagram, in: viewModel) == .disconnected)
    }
    
    // MARK: - Slack pilot
    
    @Test
    func slackIsNotConnectableUnlessThePilotFlagIsOn() async {
        let off = makeViewModel(loads: [.init(result: success())], isSlackLoginEnabled: false)
        let on = makeViewModel(loads: [.init(result: success())], isSlackLoginEnabled: true)
        var offActions: [WitlyPlatformsViewModelAction] = []
        var onActions: [WitlyPlatformsViewModelAction] = []
        let offCancellable = off.actionsPublisher.sink { offActions.append($0) }
        let onCancellable = on.actionsPublisher.sink { onActions.append($0) }
        await off.refresh()
        await on.refresh()
        
        off.process(viewAction: .connect(.slack))
        on.process(viewAction: .connect(.slack))
        
        #expect(offActions.isEmpty)
        #expect(onActions.count == 1)
        #expect(WitlyPlatform.connectable(isSlackLoginEnabled: false) == [.whatsapp, .instagram])
        #expect(WitlyPlatform.connectable(isSlackLoginEnabled: true).contains(.slack))
        offCancellable.cancel()
        onCancellable.cancel()
    }
    
    @Test
    func backfillingWhileConnectedIsImportingForEveryApp() {
        let statuses = list(bridgeJSON("slack", deploy: "READY", registration: "REGISTERED", login: "CONNECTED", remote: "BACKFILLING"),
                            bridgeJSON("whatsapp", remote: "BACKFILLING")).statuses()
        
        #expect(statuses[.slack] == .connectedImportingHistory)
        #expect(statuses[.slack]?.isConnected == true)
        #expect(statuses[.whatsapp] == .connectedImportingHistory)
    }
    
    @Test
    func theBackfillingFlagMarksAnyConnectedAppAsImportingAndMayBeAbsent() {
        let flagged = bridgeJSON("instagram").dropLast() + #", "backfilling": true}"#
        let statuses = list(String(flagged), bridgeJSON("whatsapp")).statuses()
        
        #expect(statuses[.instagram] == .connectedImportingHistory)
        #expect(statuses[.whatsapp] == .connected)
    }
    
    @Test
    func loginDetailsKeepOnlyWhatEachAppShows() throws {
        let logins = try JSONDecoder().decode(WitlyBridgeLogins.self, from: Data("""
        {"logins": [{"name": "Example Workspace - jane@example.com", "profile": {"phone": "+447700900123", "username": "jane"},
                     "state": {"error": "ignored"}},
                    {"name": "", "profile": {}}]}
        """.utf8))
        
        #expect(logins.accounts(for: .whatsapp) == ["+447700900123"])
        #expect(logins.accounts(for: .instagram) == ["@jane"])
        #expect(logins.accounts(for: .slack) == ["Example Workspace - jane@example.com"])
    }
    
    @Test
    func instagramNeverFallsBackToADisplayName() {
        let logins = WitlyBridgeLogins(logins: [.init(name: "Jane Example", profile: nil)])
        
        #expect(logins.accounts(for: .instagram).isEmpty)
        #expect(logins.accounts(for: .whatsapp) == ["Jane Example"])
    }
    
    @Test
    func onlyAFailedNeverLinkedSetupCanBeRetriedAndNeverForSlack() {
        let neverLinked = list(bridgeJSON("whatsapp", deploy: "ERROR", login: "LOGGED_OUT", remote: "NOT_PROVISIONED"),
                               bridgeJSON("instagram", deploy: "ERROR", login: "CONNECTED", remote: "CONNECTED"),
                               bridgeJSON("slack", deploy: "ERROR", login: "LOGGED_OUT", remote: "NOT_PROVISIONED"))
        #expect(neverLinked.retryableSetupPlatforms() == [.whatsapp])
        
        // Signed out remotely: it was linked once.
        let onceLinked = list(bridgeJSON("whatsapp", deploy: "ERROR", login: "LOGGED_OUT", remote: "LOGGED_OUT"))
        #expect(onceLinked.retryableSetupPlatforms().isEmpty)
    }
    
    @Test(arguments: [("CONNECTED", "CONNECTED"), ("LOGGED_OUT", "LOGGED_OUT"), ("LOGGED_OUT", "BAD_CREDENTIALS"),
                      ("DISCONNECTED", "NOT_PROVISIONED"), ("LOGGING_IN", "NOT_PROVISIONED")])
    func aBridgeThatWasOrMayHaveBeenLinkedNeverReachesDelete(login: String, remote: String) async {
        let api = FakeProvisioningAPI(posts: [.init(deploy: "ERROR", login: login, remote: remote)], statuses: [])
        let controller = WitlyBridgeConnectController(api: api, pollInterval: .milliseconds(1), maxAttempts: 2)
        
        await #expect(throws: WitlyBridgeConnectError.self) {
            try await controller.redeployNeverLinkedBridge(service: .whatsapp)
        }
        #expect(await api.calls == ["POST whatsapp"])
    }
    
    @Test
    func tryingAgainSetsANeverLinkedBridgeUpAgain() async throws {
        let api = FakeProvisioningAPI(posts: [.init(deploy: "ERROR"), .init(deploy: "READY")], statuses: [])
        let controller = WitlyBridgeConnectController(api: api, pollInterval: .milliseconds(1), maxAttempts: 2)
        
        try await controller.redeployNeverLinkedBridge(service: .instagram)
        
        #expect(await api.calls == ["POST instagram", "DELETE instagram", "POST instagram"])
    }
    
    @Test
    func openingAnAppShowsItsAccountAndClosingForgetsIt() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp")))])
        await viewModel.refresh()
        var actions: [WitlyPlatformsViewModelAction] = []
        let cancellable = viewModel.actionsPublisher.sink { actions.append($0) }
        defer { cancellable.cancel() }
        
        viewModel.context.send(viewAction: .openDetail(.instagram))
        #expect(viewModel.state.detailPlatform == nil)
        
        viewModel.context.send(viewAction: .openDetail(.whatsapp))
        await viewModel.loadAccounts()
        #expect(actions.count == 1)
        #expect(viewModel.state.accounts == ["+447700900123"])
        
        viewModel.context.send(viewAction: .detailClosed)
        #expect(viewModel.state.accounts.isEmpty)
    }
    
    /// The removal failed, but its account is gone. The bridge still names it.
    @Test
    func aPageThatSaysNotConnectedNamesNoAccount() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp", login: "DISCONNECTED", remote: "BAD_CREDENTIALS"))),
                                                   .init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT"))),
                                                   .init(result: .failure(Outage()))],
                                           removals: [.failure(Outage())])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        viewModel.context.send(viewAction: .openDetail(.whatsapp))
        await viewModel.loadAccounts()
        #expect(viewModel.state.accounts == ["+447700900123"])
        
        await viewModel.remove(.whatsapp)
        #expect(status(.whatsapp, in: viewModel) == .readyToLink)
        #expect(viewModel.state.detailPlatform == .whatsapp)
        #expect(viewModel.state.accounts.isEmpty)
        
        // Asking again changes nothing, and neither does losing the connection.
        await viewModel.loadAccounts()
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .unknown)
        #expect(viewModel.state.accounts.isEmpty)
    }
    
    /// The question who is logged in fails after that, so the page names nobody rather than the old account.
    @Test
    func connectingAgainForgetsTheOldAccount() async {
        let stopped = bridgeJSON("whatsapp", login: "DISCONNECTED", remote: "BAD_CREDENTIALS")
        let service = FakePlatformsService(loads: [.init(result: success(stopped)), .init(result: success(bridgeJSON("whatsapp")))],
                                           logins: [.success([.init(name: nil, profile: .init(phone: "+447700900123"))]), .failure(Outage())])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        viewModel.context.send(viewAction: .openDetail(.whatsapp))
        await viewModel.loadAccounts()
        #expect(viewModel.state.accounts == ["+447700900123"])
        
        viewModel.context.send(viewAction: .connect(.whatsapp))
        #expect(viewModel.state.accounts.isEmpty)
        
        await viewModel.refresh()
        await viewModel.loadAccounts()
        #expect(status(.whatsapp, in: viewModel) == .connected)
        #expect(viewModel.state.accounts.isEmpty)
    }
    
    /// Back from the sign-in, the page asks for both at once, and the app may still count as not connected when it asks for the account.
    @Test
    func theAccountOfANewlyConnectedAppShowsOnceItsStatusIsKnown() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT"))),
                                              .init(result: success(bridgeJSON("whatsapp")))])
        await viewModel.refresh()
        viewModel.context.send(viewAction: .openPage(.whatsapp))
        await viewModel.loadAccounts()
        #expect(viewModel.state.accounts.isEmpty)
        
        await viewModel.refresh()
        #expect(viewModel.state.accounts == ["+447700900123"])
    }
    
    /// Its chats are still there, so the page says "Disconnected".
    @Test
    func afterARemovalThePageAsksAgainWhoIsLoggedIn() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"))),
                                                   .init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT")))],
                                           removals: [.failure(Outage())],
                                           logins: [.success([.init(name: nil, profile: .init(phone: "+447700900123"))]), .success([])])
        let viewModel = WitlyPlatformsViewModel(service: service, appsWithChats: Just([.whatsapp]).eraseToAnyPublisher())
        await viewModel.refresh()
        viewModel.context.send(viewAction: .openDetail(.whatsapp))
        await viewModel.loadAccounts()
        #expect(viewModel.state.accounts == ["+447700900123"])
        
        await viewModel.remove(.whatsapp)
        #expect(status(.whatsapp, in: viewModel) == .disconnected)
        #expect(viewModel.state.accounts.isEmpty)
    }
    
    @Test
    func withoutAnAnswerAfterARemovalThePageKeepsTheAccount() async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"))), .init(result: .failure(Outage()))],
                                           removals: [.failure(Outage())],
                                           logins: [.success([.init(name: nil, profile: .init(phone: "+447700900123"))]), .failure(Outage())])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        viewModel.context.send(viewAction: .openDetail(.whatsapp))
        await viewModel.loadAccounts()
        
        await viewModel.remove(.whatsapp)
        #expect(row(.whatsapp, in: viewModel).removal == .failed)
        #expect(viewModel.state.accounts == ["+447700900123"])
    }
    
    // MARK: - The page of an app in the redesign
    
    @Test
    func aStoppedAppShowsItsAccountToo() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp", login: "DISCONNECTED", remote: "LOGGED_OUT")))])
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .disconnected)
        
        viewModel.context.send(viewAction: .openPage(.whatsapp))
        await viewModel.loadAccounts()
        #expect(viewModel.state.detailPlatform == .whatsapp)
        #expect(viewModel.state.accounts == ["+447700900123"])
    }
    
    @Test
    func thePageOfANewAppStaysUntilTheAppWasThere() async {
        let viewModel = makeViewModel(loads: [.init(result: success()), .init(result: success()),
                                              .init(result: success(bridgeJSON("whatsapp"))), .init(result: success())])
        await viewModel.refresh()
        var closed = 0
        let cancellable = viewModel.actionsPublisher.sink {
            if case .closeDetail = $0 {
                closed += 1
            }
        }
        defer { cancellable.cancel() }
        
        viewModel.context.send(viewAction: .openPage(.whatsapp))
        // Not connected yet, which is why the page is open.
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .notConfigured)
        #expect(closed == 0)
        
        // Connected from the page, so its account shows there.
        await viewModel.refresh()
        await viewModel.loadAccounts()
        #expect(viewModel.state.accounts == ["+447700900123"])
        
        // Removed again.
        await viewModel.refresh()
        #expect(closed == 1)
        #expect(viewModel.state.detailPlatform == nil)
    }
    
    @Test
    func aDoubleTapOpensOneReport() throws {
        let stack = NavigationStackCoordinator()
        let flow = WitlyPlatformsFlowCoordinator(navigationStackCoordinator: stack, witlySession: WitlySession(), matrixDeviceID: nil,
                                                 appsWithChats: Just([]).eraseToAnyPublisher(),
                                                 diagnostics: .live(dsn: nil), service: FakePlatformsService(loads: []))
        flow.onReport = { stack.push(BlankFormCoordinator()) }
        flow.start()
        
        // From the list.
        let list = try #require(stack.stackCoordinators.last as? WitlyPlatformsCoordinator)
        list.onReport?()
        list.onReport?()
        #expect(stack.stackCoordinators.count == 2)
        stack.pop()
        
        // From the page of an app.
        list.context.send(viewAction: .openPage(.slack))
        let page = try #require(stack.stackCoordinators.last as? WitlyPlatformDetailCoordinator)
        page.onReport?()
        page.onReport?()
        #expect(stack.stackCoordinators.count == 3)
        #expect(stack.stackCoordinators.last is BlankFormCoordinator)
    }
    
    /// Its list is the root of a stack of its own.
    @Test(arguments: [false, true])
    func theSheetOverTheInboxOpensOneReport(canReport: Bool) throws {
        let stack = NavigationStackCoordinator()
        let flow = WitlyPlatformsFlowCoordinator(navigationStackCoordinator: stack, witlySession: WitlySession(), matrixDeviceID: nil,
                                                 appsWithChats: Just([]).eraseToAnyPublisher(),
                                                 diagnostics: .live(dsn: nil), service: FakePlatformsService(loads: []))
        if canReport {
            flow.onReport = { stack.push(BlankFormCoordinator()) }
        }
        flow.startAsRoot { }
        let list = try #require(stack.rootCoordinator as? WitlyPlatformsCoordinator)
        #expect((list.onReport != nil) == canReport)
        list.onReport?()
        list.onReport?()
        #expect(stack.stackCoordinators.count == (canReport ? 1 : 0))
        stack.pop()
        
        list.context.send(viewAction: .openPage(.slack))
        let page = try #require(stack.stackCoordinators.last as? WitlyPlatformDetailCoordinator)
        #expect((page.onReport != nil) == canReport)
        page.onReport?()
        page.onReport?()
        #expect(stack.stackCoordinators.count == (canReport ? 2 : 1))
    }
    
    /// Such as a report that the user is writing.
    @Test(arguments: [false, true])
    func aFinishedRemovalClosesOnlyThePageOfTheApp(isCovered: Bool) async throws {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp"))), .init(result: success())], removals: [.success(.completed)])
        let stack = NavigationStackCoordinator()
        let flow = WitlyPlatformsFlowCoordinator(navigationStackCoordinator: stack, witlySession: WitlySession(), matrixDeviceID: nil,
                                                 appsWithChats: Just([]).eraseToAnyPublisher(),
                                                 diagnostics: .live(dsn: nil), service: service)
        flow.start()
        let list = try #require(stack.stackCoordinators.first as? WitlyPlatformsCoordinator)
        func waitUntil(_ condition: () -> Bool) async throws {
            for _ in 0..<500 where !condition() {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(condition())
        }
        
        list.context.send(viewAction: .refresh)
        try await waitUntil { list.context.viewState.rows.first?.status.isConnected == true }
        list.context.send(viewAction: .openPage(.whatsapp))
        #expect(stack.stackCoordinators.count == 2)
        let report = BlankFormCoordinator()
        if isCovered {
            stack.push(report)
        }
        
        list.context.send(viewAction: .requestRemoval(.whatsapp))
        list.context.send(viewAction: .confirmRemoval(.whatsapp))
        try await waitUntil { list.context.viewState.rows.first?.status == .notConfigured }
        #expect(await service.removedServices == [.whatsapp])
        if isCovered {
            #expect(stack.stackCoordinators.last === report)
        } else {
            #expect(stack.stackCoordinators.count == 1)
        }
    }
    
    @Test("A second quick tap on Connect starts no second sign-in, also for another app")
    func connectTappedTwice() async throws {
        let service = FakePlatformsService(loads: [.init(result: success())])
        let stack = NavigationStackCoordinator()
        let flow = WitlyPlatformsFlowCoordinator(navigationStackCoordinator: stack, witlySession: WitlySession(), matrixDeviceID: nil,
                                                 appsWithChats: Just([]).eraseToAnyPublisher(),
                                                 diagnostics: .live(dsn: nil), service: service)
        flow.start()
        let list = try #require(stack.stackCoordinators.first as? WitlyPlatformsCoordinator)
        list.context.send(viewAction: .refresh)
        try await waitUntil { list.context.viewState.rows.first?.status == .notConfigured }
        #expect(stack.stackCoordinators.count == 1)
        
        list.context.send(viewAction: .connect(.whatsapp))
        list.context.send(viewAction: .connect(.whatsapp))
        list.context.send(viewAction: .connect(.instagram))
        #expect(stack.stackCoordinators.count == 2)
        #expect(stack.stackCoordinators.last is WitlyOnboardingConnectCoordinator)
        
        stack.pop(animated: false)
        #expect(stack.stackCoordinators.count == 1)
        list.context.send(viewAction: .connect(.instagram))
        #expect(stack.stackCoordinators.count == 2, "It opens again once the page is gone")
    }
    
    @Test
    func eachStateIsSaidOnceWithAButtonOnlyWhenThereIsSomethingToDo() {
        func presentation(_ status: WitlyPlatformStatus, canRetry: Bool = false,
                          platform: WitlyPlatform = .whatsapp) -> WitlyPlatformPresentation {
            WitlyPlatformPresentation(row: .init(platform: platform, status: status, canRetrySetup: canRetry), isConnectable: true)
        }
        
        #expect(presentation(.notConfigured).action == .connect)
        #expect(presentation(.disconnected).action == .reconnect)
        #expect(presentation(.needsAttention, canRetry: true).action == .retrySetup)
        #expect(presentation(.needsAttention, platform: .slack).action == nil)
        #expect(presentation(.needsAttention, platform: .slack).note == "Slack couldn’t be set up.")
        #expect(presentation(.unknown).action == .refresh)
        for status in [WitlyPlatformStatus.checking, .settingUp, .connected, .connectedImportingHistory, .interrupted, .removing] {
            #expect(presentation(status).action == nil)
        }
        #expect(presentation(.connectedImportingHistory).note == UntranslatedL10n.screenWitlySyncingDuration)
    }
    
    @Test
    func onlyDisconnectedAndUnfinishedAppsNeedTheUser() {
        #expect(list(bridgeJSON("whatsapp", login: "DISCONNECTED", remote: "LOGGED_OUT"),
                     bridgeJSON("instagram", deploy: "ERROR"),
                     bridgeJSON("slack")).needsYouCount == 2)
        // Connected, reconnecting, stale and never set up are not counted.
        #expect(list(bridgeJSON("whatsapp", remote: "TRANSIENT_DISCONNECT"),
                     bridgeJSON("instagram", stale: true)).needsYouCount == 0)
        #expect(WitlyConnectedAppsRow.label(1) == "1 needs you")
        #expect(WitlyConnectedAppsRow.label(2) == "2 need you")
    }
    
    @Test
    func firstSlackConnectPostsOnceAndNeverDeletesOrRecreates() async throws {
        let api = FakeProvisioningAPI(posts: [.init(deploy: "PROVISIONING"), .init(deploy: "READY")], statuses: [.init(deploy: "READY")])
        let controller = WitlyBridgeConnectController(api: api, pollInterval: .milliseconds(1), maxAttempts: 5)
        
        try await controller.ensureNewBridgeReadyWithoutRecreate(service: .slack)
        
        #expect(await api.calls == ["POST slack", "GET slack"])
    }
    
    @Test
    func aFailedSlackDeploymentNeedsAttentionWithoutDelete() async {
        let api = FakeProvisioningAPI(posts: [.init(deploy: "ERROR")], statuses: [])
        let controller = WitlyBridgeConnectController(api: api, pollInterval: .milliseconds(1), maxAttempts: 5)
        
        await #expect(throws: WitlyBridgeConnectError.self) {
            try await controller.ensureNewBridgeReadyWithoutRecreate(service: .slack)
        }
        #expect(await api.calls == ["POST slack"])
    }
    
    @Test
    func reconnectingSlackOnlyReadsStatus() async throws {
        let api = FakeProvisioningAPI(posts: [], statuses: [.init(deploy: "READY")])
        let controller = WitlyBridgeConnectController(api: api, pollInterval: .milliseconds(1), maxAttempts: 5)
        
        try await controller.awaitExistingBridgeReady(service: .slack)
        
        #expect(await api.calls == ["GET slack"])
    }
    
    // MARK: - Helpers
    
    // MARK: - Just connected
    
    @Test
    func aJustConnectedAppReadsAsSyncingForTwoMinutes() {
        var now = Date(timeIntervalSince1970: 0)
        let recent = WitlyRecentConnections { now }
        recent.record(.whatsapp)
        
        for status in [WitlyPlatformStatus.connected, .readyToLink, .unknown] {
            #expect(recent.apply(to: status, of: .whatsapp) == .connectedImportingHistory)
        }
        #expect(recent.apply(to: .connected, of: .instagram) == .connected)
        
        now = now.addingTimeInterval(WitlyRecentConnections.syncingWindow - 1)
        #expect(recent.apply(to: .connected, of: .whatsapp) == .connectedImportingHistory)
        now = now.addingTimeInterval(1)
        #expect(recent.apply(to: .connected, of: .whatsapp) == .connected)
    }
    
    @Test
    func aProblemReportedByTheServerIsNeverHiddenBySyncing() {
        let recent = WitlyRecentConnections()
        recent.record(.whatsapp)
        
        for status in [WitlyPlatformStatus.disconnected, .interrupted, .needsAttention, .removing, .notConfigured, .settingUp] {
            #expect(recent.apply(to: status, of: .whatsapp) == status)
        }
        recent.forget(.whatsapp)
        #expect(recent.apply(to: .connected, of: .whatsapp) == .connected)
    }
    
    @Test
    func theListKeepsCheckingAndStopsSpinningWhenTheWindowEnds() async {
        var now = Date(timeIntervalSince1970: 0)
        let recent = WitlyRecentConnections { now }
        recent.record(.whatsapp)
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp")))])
        let viewModel = WitlyPlatformsViewModel(service: service, recentConnections: recent)
        
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .connectedImportingHistory)
        #expect(viewModel.context.viewState.isWaitingForServer)
        
        now = now.addingTimeInterval(WitlyRecentConnections.syncingWindow)
        await viewModel.refresh(isQuiet: true)
        #expect(status(.whatsapp, in: viewModel) == .connected)
        #expect(!viewModel.context.viewState.isWaitingForServer)
    }
    
    /// The last answer is from before the sign-in, and the first chats arrive before the next one.
    @Test
    func chatsThatArriveRightAfterASignInDontMakeTheAppStopped() async {
        let recent = WitlyRecentConnections()
        let chats = CurrentValueSubject<Set<WitlyPlatformIdentity>, Never>([])
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT")))])
        let viewModel = WitlyPlatformsViewModel(service: service, appsWithChats: chats.eraseToAnyPublisher(), recentConnections: recent)
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .readyToLink)
        
        recent.record(.whatsapp)
        chats.send([.whatsapp])
        #expect(status(.whatsapp, in: viewModel) == .connectedImportingHistory)
    }
    
    /// Its chats were there all the time, so nothing but the sign-in changed.
    @Test(.timeLimit(.minutes(1)))
    func backFromASignInTheAppIsNotStoppedWhileTheListAsks() async {
        let recent = WitlyRecentConnections()
        let signedOut = success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT"))
        let service = FakePlatformsService(loads: [.init(result: signedOut), .init(delay: .seconds(60), result: signedOut)])
        let viewModel = WitlyPlatformsViewModel(service: service, appsWithChats: Just([.whatsapp]).eraseToAnyPublisher(), recentConnections: recent)
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .disconnected)
        
        recent.record(.whatsapp)
        let refresh = Task { await viewModel.refresh() }
        while await service.loadCount < 2 {
            await Task.yield()
        }
        #expect(status(.whatsapp, in: viewModel) == .connectedImportingHistory)
        refresh.cancel()
        await refresh.value
    }
    
    @Test
    func aMissedBackgroundCheckKeepsSyncingOnScreen() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp", remote: "BACKFILLING"))),
                                              .init(result: .failure(Outage()))])
        
        await viewModel.refresh()
        await viewModel.refresh(isQuiet: true)
        
        #expect(status(.whatsapp, in: viewModel) == .connectedImportingHistory)
        #expect(viewModel.context.viewState.isWaitingForServer)
    }
    
    private func makeViewModel(loads: [FakePlatformsService.Load], isSlackLoginEnabled: Bool = false) -> WitlyPlatformsViewModel {
        WitlyPlatformsViewModel(service: FakePlatformsService(loads: loads), isSlackLoginEnabled: isSlackLoginEnabled)
    }
    
    private func row(_ platform: WitlyPlatform, in viewModel: WitlyPlatformsViewModel) -> WitlyPlatformRow {
        viewModel.state.rows.first { $0.platform == platform }!
    }
    
    private func status(_ platform: WitlyPlatform, in viewModel: WitlyPlatformsViewModel) -> WitlyPlatformStatus {
        row(platform, in: viewModel).status
    }
}

// MARK: - Never linked

extension WitlyPlatformsTests {
    /// A server that doesn't keep the two apart says `LOGGED_OUT` for both, and then the chats decide as they always did.
    @Test(arguments: [WitlyPlatform.whatsapp, .instagram, .slack], ["LOGGED_OUT", "LOGGING_IN"])
    func onlyAServerThatKnowsItWasNeverLinkedOverrulesTheChats(platform: WitlyPlatform, login: String) async {
        let service = FakePlatformsService(loads: ["NOT_PROVISIONED", "LOGGED_OUT", "NOT_PROVISIONED", "BAD_CREDENTIALS"].map {
            .init(result: success(bridgeJSON(platform.service.rawValue, login: login, remote: $0)))
        })
        let chats = CurrentValueSubject<Set<WitlyPlatformIdentity>, Never>([])
        let viewModel = WitlyPlatformsViewModel(service: service, appsWithChats: chats.eraseToAnyPublisher())
        
        await viewModel.refresh()
        #expect(status(platform, in: viewModel) == .readyToLink)
        // Chats that come after the answer.
        chats.send([platform.identity])
        #expect(status(platform, in: viewModel) == .readyToLink)
        
        await viewModel.refresh()
        #expect(status(platform, in: viewModel) == .disconnected)
        await viewModel.refresh()
        #expect(status(platform, in: viewModel) == .readyToLink)
        await viewModel.refresh()
        #expect(status(platform, in: viewModel) == .disconnected)
    }
    
    /// A setup that failed isn't one of them, nor is an answer that is old or that the app doesn't understand.
    @Test
    func onlyAnAppThatIsSetUpCountsAsNeverLinked() {
        func neverLinked(_ row: String) -> Set<WitlyPlatform> {
            list(row).neverLinkedPlatforms()
        }
        
        #expect(neverLinked(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "NOT_PROVISIONED")) == [.whatsapp])
        #expect(neverLinked(bridgeJSON("whatsapp", login: "LOGGING_IN", remote: "NOT_PROVISIONED")) == [.whatsapp])
        #expect(neverLinked(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT")) == [])
        #expect(neverLinked(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "NOT_PROVISIONED", stale: true)) == [])
        #expect(neverLinked(bridgeJSON("whatsapp", deploy: "ERROR", login: "LOGGED_OUT", remote: "NOT_PROVISIONED")) == [])
        #expect(neverLinked(bridgeJSON("whatsapp", login: "CONNECTED", remote: "NOT_PROVISIONED")) == [])
    }
}

extension WitlyPlatformsTests {
    /// Without a tap on "Try again".
    @Test
    func anAppThatCouldntBeCheckedIsAskedForAgain() async {
        let viewModel = makeViewModel(loads: [.init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "NOT_PROVISIONED", stale: true))),
                                              .init(result: success(bridgeJSON("whatsapp", login: "LOGGED_OUT", remote: "LOGGED_OUT")))])
        await viewModel.refresh()
        #expect(status(.whatsapp, in: viewModel) == .unknown)
        #expect(viewModel.context.viewState.isWaitingForServer)
        
        await viewModel.refresh(isQuiet: true)
        #expect(status(.whatsapp, in: viewModel) == .readyToLink)
        #expect(!viewModel.context.viewState.isWaitingForServer)
    }
}

/// How often the app asks whether a bridge is ready.
struct WitlyBridgePausesTests {
    @Test
    func aBridgeThatIsReadyAtOnceIsNotAskedAboutAgain() async throws {
        let api = FakeProvisioningAPI(posts: [.init(deploy: "READY")], statuses: [])
        let controller = WitlyBridgeConnectController(api: api) { _ in Issue.record("Nothing to wait for") }
        
        _ = try await controller.ensureBridgeReady(service: .instagram)
        
        #expect(await api.calls == ["POST instagram"])
    }
    
    @Test(arguments: BridgeSetUp.allCases)
    private func aBridgeIsAskedAboutSoonAtFirst(setUp: BridgeSetUp) async throws {
        let waiting = FakeProvisioningAPI.Row(deploy: "PROVISIONING")
        // Without a POST the first status comes before the first pause.
        let statuses = Array(repeating: waiting, count: setUp == .existing ? 6 : 5) + [.init(deploy: "READY")]
        let api = FakeProvisioningAPI(posts: [waiting], statuses: statuses)
        let pauses = OSAllocatedUnfairLock<[Duration]>(initialState: [])
        let controller = WitlyBridgeConnectController(api: api) { pause in pauses.withLock { $0.append(pause) } }
        
        switch setUp {
        case .new: _ = try await controller.ensureBridgeReady(service: .instagram)
        case .newSlack: try await controller.ensureNewBridgeReadyWithoutRecreate(service: .slack)
        case .again: try await controller.redeployNeverLinkedBridge(service: .instagram)
        case .existing: try await controller.awaitExistingBridgeReady(service: .instagram)
        }
        
        #expect(pauses.withLock { $0 } == [.milliseconds(500), .seconds(1), .seconds(1), .seconds(2), .seconds(3), .seconds(3)])
    }
    
    @Test
    func aSlowBridgeStillHasTwoMinutes() async {
        let api = FakeProvisioningAPI(posts: [.init(deploy: "PROVISIONING")], statuses: [.init(deploy: "PROVISIONING")])
        let pauses = OSAllocatedUnfairLock<[Duration]>(initialState: [])
        let controller = WitlyBridgeConnectController(api: api) { pause in pauses.withLock { $0.append(pause) } }
        
        await #expect(throws: WitlyBridgeConnectError.self) { _ = try await controller.ensureBridgeReady(service: .instagram) }
        
        #expect(pauses.withLock { $0 }.reduce(.zero, +) == .milliseconds(121_500))
    }
}

/// `POST /bridges/prepare`. Every request goes to a stubbed `URLProtocol`.
struct WitlyPrepareBridgesTests {
    @Test("One empty request goes out, and none is tried again after a failure", arguments: [204, 401, 404, 422, 500])
    func oneRequest(status: Int) async {
        PrepareURLProtocol.reset(status: status)
        
        if status == 204 {
            await #expect(throws: Never.self) { try await apiClient(isSignedIn: true).prepareBridges() }
        } else {
            await #expect(throws: AGChatAPIError.self) { try await apiClient(isSignedIn: true).prepareBridges() }
        }
        
        #expect(PrepareURLProtocol.requests == ["POST /bridges/prepare"])
    }
    
    @Test("Nothing goes out without a sign-in")
    func signedOut() async {
        PrepareURLProtocol.reset(status: 204)
        
        await #expect(throws: SupabaseAuthError.self) { try await apiClient(isSignedIn: false).prepareBridges() }
        
        #expect(PrepareURLProtocol.requests.isEmpty)
    }
    
    @Test("The server hears once that Connected apps is open, and a failure changes nothing there", arguments: [false, true], [false, true])
    func startsAppsEarly(isSheet: Bool, fails: Bool) async throws {
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let startAppsEarly: @Sendable () async throws -> Void = {
            calls.withLock { $0 += 1 }
            if fails {
                throw Outage()
            }
        }
        let stack = NavigationStackCoordinator()
        let flow = WitlyPlatformsFlowCoordinator(navigationStackCoordinator: stack, witlySession: WitlySession(), matrixDeviceID: nil,
                                                 appsWithChats: Just([]).eraseToAnyPublisher(), diagnostics: .live(dsn: nil),
                                                 service: FakePlatformsService(loads: [.init(result: success())]), startAppsEarly: startAppsEarly)
        #expect(calls.withLock { $0 } == 0)
        
        if isSheet {
            flow.startAsRoot { }
        } else {
            flow.start()
        }
        let list = try #require((isSheet ? stack.rootCoordinator : stack.stackCoordinators.first) as? WitlyPlatformsCoordinator)
        try await waitUntil { calls.withLock { $0 } == 1 }
        
        // As each time the page appears.
        for _ in 0..<2 {
            list.context.send(viewAction: .refresh)
        }
        try await waitUntil { list.context.viewState.rows.allSatisfy { $0.status == .notConfigured } }
        try await Task.sleep(for: .milliseconds(200))
        #expect(calls.withLock { $0 } == 1)
        #expect(list.context.viewState.rows.allSatisfy { $0.status == .notConfigured })
        #expect(stack.stackCoordinators.count == (isSheet ? 0 : 1))
    }
    
    private func apiClient(isSignedIn: Bool) -> AGChatAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PrepareURLProtocol.self]
        let urlSession = URLSession(configuration: configuration)
        let session = WitlySession(authService: SupabaseAuthService(urlSession: urlSession), persistence: PreparePersistence(isSignedIn: isSignedIn))
        return AGChatAPIClient(session: session, urlSession: urlSession)
    }
}

private nonisolated struct PreparePersistence: WitlySessionPersisting {
    let isSignedIn: Bool
    var identifier: String {
        "witly-prepare-bridges-tests-\(isSignedIn)"
    }
    
    func load() -> WitlySessionData? {
        guard isSignedIn else { return nil }
        return WitlySessionData(supabaseToken: "token",
                                supabaseRefreshToken: "refresh",
                                supabaseTokenExpiresAt: Date.distantFuture.timeIntervalSince1970,
                                userId: "user")
    }
    
    func save(_ data: WitlySessionData) throws { }
    func remove() throws { }
}

private final nonisolated class PrepareURLProtocol: URLProtocol {
    private static let state = OSAllocatedUnfairLock<(status: Int, requests: [String])>(initialState: (204, []))
    
    static var requests: [String] {
        state.withLock { $0.requests }
    }
    
    static func reset(status: Int) {
        state.withLock { $0 = (status, []) }
    }
    
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }
    
    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }
    
    override func startLoading() {
        guard let url = request.url else { return }
        let line = "\(request.httpMethod ?? "") \(url.path())"
        let status = Self.state.withLock { state in
            state.requests.append(line)
            return state.status
        }
        if let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocolDidFinishLoading(self)
    }
    
    override func stopLoading() { }
}

/// What `WitlyLeftoverChats` goes by.
struct WitlyPlatformsRemovalNoticeTests {
    /// Other suites remove apps at the same time.
    private let notificationCenter = NotificationCenter()
    
    @Test("A removal is announced when the server accepts it and when it is done, and a failed one isn't",
          arguments: [(.completed, [1, 1]), (.queued, [1, 2]), (nil, [0, 0])] as [(BridgeRemovalOutcome?, [Int])])
    func removal(outcome: BridgeRemovalOutcome?, announced: [Int]) async {
        let app = bridgeJSON("whatsapp")
        let service = FakePlatformsService(loads: [.init(result: success(app)),
                                                   .init(result: outcome == .completed ? success() : success(app)),
                                                   .init(result: outcome == nil ? success(app) : success())],
                                           removals: [outcome.map { .success($0) } ?? .failure(Outage())])
        let viewModel = WitlyPlatformsViewModel(service: service, notificationCenter: notificationCenter)
        await viewModel.refresh()
        var count = 0
        let cancellable = notificationCenter.publisher(for: .witlyChatAppRemoved).sink { _ in count += 1 }
        defer { cancellable.cancel() }
        
        await viewModel.remove(.whatsapp)
        #expect(count == announced[0])
        await viewModel.refresh()
        #expect(count == announced[1])
    }
    
    @Test("A removal without an answer in time goes on, until the server says that it ended or never began",
          arguments: [AGChatAPIError(status: -1, detail: "Too slow"), URLError(.networkConnectionLost)] as [any Error])
    func removalWithoutAnAnswer(error: any Error) async {
        let app = bridgeJSON("whatsapp")
        let cases: [(answer: Result<WitlyBridgeList, Error>, end: WitlyPlatformRemoval)] = [
            (success(bridgeJSON("whatsapp", deploy: "DELETING")), .queued), (success(), .removed), (success(app), .failed)
        ]
        for (answer, end) in cases {
            let service = FakePlatformsService(loads: [.init(result: success(app)), .init(result: .failure(Outage())), .init(result: answer)],
                                               removals: [.failure(error)])
            var now = Date()
            let viewModel = WitlyPlatformsViewModel(service: service, notificationCenter: notificationCenter) { now }
            await viewModel.refresh()
            var count = 0
            let cancellable = notificationCenter.publisher(for: .witlyChatAppRemoved).sink { _ in count += 1 }
            defer { cancellable.cancel() }
            
            await viewModel.remove(.whatsapp)
            #expect(removal(in: viewModel) == .queued)
            #expect(viewModel.state.isWaitingForServer)
            #expect(count == 0)
            
            now += 60
            await viewModel.refresh(isQuiet: true)
            #expect(removal(in: viewModel) == end)
            #expect(count == (end == .failed ? 0 : 1))
        }
    }
    
    @Test("After a broken connection, an untouched app is only believed from a list asked 30 seconds after the removal was sent",
          arguments: [true, false])
    func brokenConnection(begins: Bool) async {
        let app = success(bridgeJSON("whatsapp"))
        let last = begins ? success(bridgeJSON("whatsapp", deploy: "DELETING")) : app
        let service = FakePlatformsService(loads: [.init(result: app), .init(result: app), .init(result: app), .init(result: last)],
                                           removals: [.failure(URLError(.networkConnectionLost))])
        var now = Date()
        let viewModel = WitlyPlatformsViewModel(service: service, notificationCenter: notificationCenter) { now }
        await viewModel.refresh()
        
        await viewModel.remove(.whatsapp)
        #expect(removal(in: viewModel) == .queued)
        now += 29
        await viewModel.refresh(isQuiet: true)
        #expect(removal(in: viewModel) == .queued)
        #expect(viewModel.state.isWaitingForServer)
        now += 1
        await viewModel.refresh(isQuiet: true)
        #expect(removal(in: viewModel) == (begins ? .queued : .failed))
    }
    
    @Test("A removal that the server refuses, or that was never sent, has failed",
          arguments: [AGChatAPIError(status: 503, detail: "No"), URLError(.notConnectedToInternet)] as [any Error])
    func refusedRemoval(error: any Error) async {
        let service = FakePlatformsService(loads: [.init(result: success(bridgeJSON("whatsapp")))], removals: [.failure(error)])
        let viewModel = WitlyPlatformsViewModel(service: service)
        await viewModel.refresh()
        await viewModel.remove(.whatsapp)
        #expect(removal(in: viewModel) == .failed)
    }
    
    private func removal(in viewModel: WitlyPlatformsViewModel) -> WitlyPlatformRemoval? {
        viewModel.state.rows.first { $0.platform == .whatsapp }?.removal
    }
}

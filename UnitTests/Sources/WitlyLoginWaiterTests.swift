//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Foundation
import Synchronization
import Testing

/// A made-up backend for a login that waits for the user to approve it in another app. The replies to the
/// waiting request are scripted; once they are used up the request stays open until it is cancelled.
private actor FakeWaitingAPI: WitlyBridgeLoginAPI {
    private let first: LoginStep
    private let afterFirst: LoginStep
    private var replies: [Result<LoginStep, Error>]
    /// The last one stays.
    private var statuses: [String]
    
    private(set) var starts = 0
    private(set) var waits: [(loginID: String, stepID: String)] = []
    private(set) var txnIDs: [String?] = []
    private(set) var openWaits = 0
    private(set) var statusReads = 0
    
    init(first: LoginStep = approvalStep, afterFirst: LoginStep = approvalStep, replies: [Result<LoginStep, Error>] = [],
         statuses: [String] = ["CONNECTED"]) {
        self.first = first
        self.afterFirst = afterFirst
        self.replies = replies
        self.statuses = statuses
    }
    
    func addReply(_ reply: Result<LoginStep, Error>) {
        replies.append(reply)
    }
    
    func bridgeLoginFlows(service: BridgeService) async throws -> [BridgeLoginFlow] {
        [BridgeLoginFlow(id: "instagram-password", name: nil, description: nil)]
    }
    
    func startBridgeLogin(service: BridgeService, flowId: String) async throws -> LoginStep {
        starts += 1
        return first
    }
    
    func submitBridgeLoginStep(service: BridgeService, loginId: String, stepId: String, stepType: String,
                               txnId: String?, data: [String: String]) async throws -> LoginStep {
        guard stepType == "display_and_wait" else { return afterFirst }
        waits.append((loginId, stepId))
        txnIDs.append(txnId)
        guard replies.isEmpty else { return try replies.removeFirst().get() }
        
        openWaits += 1
        defer { openWaits -= 1 }
        do {
            try await Task.sleep(for: .seconds(60))
        } catch {
            throw URLError(.cancelled)
        }
        return afterFirst
    }
    
    func cancelBridgeLogin(service: BridgeService, loginId: String) async throws -> BridgeStatusResponse {
        throw AGChatAPIError(status: 404, detail: "Not Found")
    }
    
    func bridgeStatus(service: BridgeService) async throws -> BridgeStatusResponse {
        statusReads += 1
        let status = statuses.count > 1 ? statuses.removeFirst() : statuses[0]
        return try JSONDecoder().decode(BridgeStatusResponse.self, from: Data("""
        {"bridge_id": "b", "service": "\(service.rawValue)", "deploy_status": "READY", "registration_status": "REGISTERED",
         "login_status": "\(status)", "remote_state": "\(status == "CONNECTED" ? "CONNECTED" : "LOGGED_OUT")",
         "remote_state_checked_at": null, "status_stale": false}
        """.utf8))
    }
}

private nonisolated func step(_ json: String) -> LoginStep {
    // swiftlint:disable:next force_try
    try! JSONDecoder().decode(LoginStep.self, from: Data(json.utf8))
}

private nonisolated let credentialsStep = step("""
{"login_id": "l1", "type": "user_input", "step_id": "creds",
 "user_input": {"fields": [{"type": "username", "id": "username", "name": "Username"},
                           {"type": "password", "id": "password", "name": "Password"}]}}
""")
private nonisolated let approvalStep = step("""
{"login_id": "l1", "type": "display_and_wait", "step_id": "approve", "txn_id": "t1", "display_and_wait": {"type": "nothing"}}
""")
private nonisolated let phoneStep = step("""
{"login_id": "l1", "type": "user_input", "step_id": "phone",
 "user_input": {"fields": [{"type": "phone_number", "id": "phone_number", "name": "Phone number"}]}}
""")
private nonisolated let pairingStep = step("""
{"login_id": "l1", "type": "display_and_wait", "step_id": "pair", "txn_id": "t2", "display_and_wait": {"type": "code", "data": "ABCD-EFGH"}}
""")
private nonisolated let codeStep = step("""
{"login_id": "l1", "type": "user_input", "step_id": "code", "txn_id": "t3",
 "user_input": {"fields": [{"type": "2fa_code", "id": "code", "name": "Code"}]}}
""")
private nonisolated let completeStep = step("""
{"login_id": "l1", "type": "complete", "step_id": "done"}
""")

private nonisolated let gone = AGChatAPIError(status: 400, detail: "x", code: "M_NOT_FOUND")
private nonisolated let dropped = URLError(.networkConnectionLost)

/// A clock that only moves when a test says so.
private final nonisolated class TestClock: Sendable {
    private let date = Mutex(Date(timeIntervalSince1970: 0))
    
    var now: Date {
        date.withLock { $0 }
    }
    
    func advance(by seconds: TimeInterval) {
        date.withLock { $0 += seconds }
    }
}

private func quickTiming(firstPause: TimeInterval = 0.001, serverFailures: Int = 10, statusChecks: Int = 3,
                         freshRequest: TimeInterval = 0) -> WitlyLoginWaiter.Timing {
    .init(limit: 1800, firstPause: firstPause, longestPause: max(firstPause, 0.002), serverFailures: serverFailures, statusPause: 0.001,
          statusChecks: statusChecks, freshRequest: freshRequest)
}

@MainActor
private func eventually(_ condition: @MainActor () async -> Bool) async -> Bool {
    for _ in 0..<500 {
        if await condition() {
            return true
        }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}

@MainActor
struct WitlyLoginWaiterTests {
    private func answer(from api: FakeWaitingAPI, timing: WitlyLoginWaiter.Timing = quickTiming(),
                        waiter: WitlyLoginWaiter? = nil, clock: TestClock = .init(), taking seconds: TimeInterval = 0) async throws -> LoginStep? {
        try await (waiter ?? WitlyLoginWaiter(timing: timing) { clock.now }).answer {
            clock.advance(by: seconds)
            return try await api.submitBridgeLoginStep(service: .instagram, loginId: "l1", stepId: "approve",
                                                       stepType: "display_and_wait", txnId: "t1", data: [:])
        } status: {
            try await api.bridgeStatus(service: .instagram)
        }
    }
    
    @Test("A request that breaks off is sent again for the same step", arguments: [
        URLError(.networkConnectionLost),
        URLError(.notConnectedToInternet),
        AGChatAPIError(status: -1, detail: "x"),
        AGChatAPIError(status: 500, detail: "x"),
        AGChatAPIError(status: 502, detail: "x")
    ] as [any Error])
    func asksAgain(_ error: any Error) async throws {
        let api = FakeWaitingAPI(replies: [.failure(error), .failure(error), .success(completeStep)])
        
        #expect(try await answer(from: api)?.type == "complete")
        #expect(await api.waits.map(\.loginID) == ["l1", "l1", "l1"])
        #expect(await api.waits.map(\.stepID) == ["approve", "approve", "approve"])
        #expect(await api.starts == 0)
    }
    
    @Test("The request names the step by the bridge's own mark, if the bridge gave one", arguments: [("t1", "t1"), ("", nil), (nil, nil)] as [(String?, String?)])
    func requestBody(txnID: String?, sent: String?) {
        let body = AGChatAPIClient.loginStepBody(stepId: "approve", stepType: "display_and_wait", txnId: txnID, data: [:])
        
        #expect(body["txn_id"] as? String == sent)
        #expect(body["step_id"] as? String == "approve")
        #expect(body["step_type"] as? String == "display_and_wait")
        #expect(body.count == (sent == nil ? 3 : 4))
    }
    
    @Test("An answer of the bridge is never asked for again", arguments: [
        AGChatAPIError(status: 400, detail: "x", code: "FI.MAU.META_AFAD_STOPPED"),
        AGChatAPIError(status: 400, detail: "x"),
        AGChatAPIError(status: 502, detail: "x", code: "M_UNKNOWN"),
        AGChatAPIError(status: 401, detail: "x"),
        SupabaseAuthError(message: "x", status: 401)
    ] as [any Error])
    func realFailuresEndIt(_ error: any Error) async {
        let api = FakeWaitingAPI(replies: [.failure(error), .success(completeStep)])
        
        await #expect(throws: (any Error).self) { try await answer(from: api) }
        #expect(await api.waits.count == 1)
    }
    
    @Test("A login that is gone but connected has finished", arguments: [[.failure(dropped), .failure(gone)], [.failure(gone)]] as [[Result<LoginStep, any Error>]])
    func finishedUnheard(replies: [Result<LoginStep, any Error>]) async throws {
        let api = FakeWaitingAPI(replies: replies, statuses: ["LOGGING_IN", "CONNECTED"])
        
        #expect(try await answer(from: api) == nil)
        #expect(await api.statusReads == 2)
    }
    
    @Test("A login that is gone and not connected has failed", arguments: [("LOGGED_OUT", 1), ("LOGGING_IN", 3)])
    func goneAndNotConnected(status: String, reads: Int) async {
        let api = FakeWaitingAPI(replies: [.failure(dropped), .failure(gone)], statuses: [status])
        
        await #expect(throws: AGChatAPIError.self) { try await answer(from: api) }
        #expect(await api.statusReads == reads)
    }
    
    @Test("A server that keeps failing ends it")
    func serverKeepsFailing() async {
        let error = AGChatAPIError(status: 500, detail: "x")
        let api = FakeWaitingAPI(replies: Array(repeating: .failure(error), count: 10))
        
        await #expect(throws: AGChatAPIError.self) { try await answer(from: api, timing: quickTiming(serverFailures: 3)) }
        #expect(await api.waits.count == 3)
    }
    
    @Test("After the login's time it is over, unless it had finished", arguments: [("LOGGING_IN", false), ("CONNECTED", true)])
    func timeIsOver(status: String, isConnected: Bool) async throws {
        let api = FakeWaitingAPI(replies: Array(repeating: .failure(dropped), count: 10), statuses: [status])
        
        if isConnected {
            #expect(try await answer(from: api, taking: 1800) == nil)
        } else {
            let error = await #expect(throws: AGChatAPIError.self) { try await answer(from: api, taking: 1800) }
            #expect(error.map { WitlyInstagramLoginError.classify($0) } == .expired)
        }
        #expect(await api.waits.count == 1)
        #expect(await api.statusReads == 1)
    }
    
    @Test("The same step again at once: the next request comes after a pause and within the same limits")
    func sameStepAtOnce() async {
        let clock = TestClock()
        let api = FakeWaitingAPI(replies: Array(repeating: .success(approvalStep), count: 200), statuses: ["LOGGING_IN"])
        let waiter = WitlyLoginWaiter(timing: quickTiming()) { clock.now }
        
        // Each answer comes after 10 seconds, too quick for a real wait. 1800 seconds are the limit.
        var error: AGChatAPIError?
        while error == nil {
            do {
                #expect(try await answer(from: api, waiter: waiter, clock: clock, taking: 10)?.stepId == "approve")
            } catch let thrown as AGChatAPIError {
                error = thrown
            } catch {
                Issue.record(error)
                return
            }
        }
        
        #expect(error.map { WitlyInstagramLoginError.classify($0) } == .expired)
        #expect(await api.waits.count == 180)
    }
    
    @Test("The next wait starts at once after a real wait, and after a pause otherwise", arguments: [(30, 2), (29, 1)])
    func pauseBeforeTheNextWait(seconds: TimeInterval, requests: Int) async throws {
        let clock = TestClock()
        let api = FakeWaitingAPI(replies: [.success(approvalStep)])
        let waiter = WitlyLoginWaiter(timing: quickTiming(firstPause: 60)) { clock.now }
        #expect(try await answer(from: api, waiter: waiter, clock: clock, taking: seconds)?.stepId == "approve")
        
        let task = Task { try await answer(from: api, waiter: waiter, clock: clock) }
        if requests == 2 {
            #expect(await eventually { await api.waits.count == 2 })
        } else {
            try await Task.sleep(for: .milliseconds(100))
        }
        
        #expect(await api.waits.count == requests)
        task.cancel()
    }
    
    @Test("Failures of the server are counted across waits")
    func serverFailuresAcrossWaits() async throws {
        let failure = Result<LoginStep, any Error>.failure(AGChatAPIError(status: 500, detail: "x"))
        let api = FakeWaitingAPI(replies: [failure, .success(approvalStep), failure, failure, failure])
        let waiter = WitlyLoginWaiter(timing: quickTiming(serverFailures: 3))
        
        #expect(try await answer(from: api, waiter: waiter)?.stepId == "approve")
        await #expect(throws: AGChatAPIError.self) { try await answer(from: api, waiter: waiter) }
        
        #expect(await api.waits.count == 4)
    }
    
    @Test("Asking again now replaces a request that hangs")
    func asksAgainNow() async throws {
        let api = FakeWaitingAPI()
        let waiter = WitlyLoginWaiter(timing: quickTiming())
        let task = Task { try await answer(from: api, waiter: waiter) }
        #expect(await eventually { await api.openWaits == 1 })
        
        await api.addReply(.success(completeStep))
        waiter.askAgainNow()
        
        #expect(try await task.value?.type == "complete")
        #expect(await api.waits.count == 2)
        #expect(await api.openWaits == 0)
    }
    
    @Test("Asking again now leaves a request alone that was only just sent")
    func leavesAFreshRequestAlone() async {
        let api = FakeWaitingAPI()
        let waiter = WitlyLoginWaiter(timing: quickTiming(freshRequest: 60))
        let task = Task { try await answer(from: api, waiter: waiter) }
        #expect(await eventually { await api.openWaits == 1 })
        
        waiter.askAgainNow()
        try? await Task.sleep(for: .milliseconds(50))
        
        #expect(await api.waits.count == 1)
        #expect(await api.openWaits == 1)
        task.cancel()
    }
    
    @Test("Cancelling ends the request and nothing is sent after it")
    func cancelling() async {
        let api = FakeWaitingAPI()
        let task = Task { try await answer(from: api) }
        #expect(await eventually { await api.openWaits == 1 })
        
        task.cancel()
        
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await api.openWaits == 0)
        #expect(await api.waits.count == 1)
    }
}

/// The same on the connect page: what the user sees while the waiting request breaks off and is repeated.
@MainActor
struct WitlyLoginWaitingPageTests {
    private func makeViewModel(_ api: FakeWaitingAPI, platform: WitlyConnectPlatform = .instagram,
                               timing: WitlyLoginWaiter.Timing = quickTiming()) -> WitlyOnboardingConnectViewModel {
        WitlyOnboardingConnectViewModel(witlySession: WitlySession(), prepareBridge: { }, prepareInstagramBridge: { },
                                        whatsAppLogin: api, instagramLogin: WitlyInstagramLogin(api: api),
                                        loginWaitTiming: timing, initialPlatform: platform)
    }
    
    private func logInToInstagram(_ viewModel: WitlyOnboardingConnectViewModel) async {
        #expect(await eventually { viewModel.state.phase == .instagramLogin })
        viewModel.context.instagramUsername = "someone"
        viewModel.context.instagramPassword = "pw"
        viewModel.process(viewAction: .submitInstagramCredentials)
    }
    
    private func waitForApproval(_ viewModel: WitlyOnboardingConnectViewModel, _ api: FakeWaitingAPI) async {
        await logInToInstagram(viewModel)
        #expect(await eventually { await api.openWaits == 1 })
    }
    
    private func waitForPairing(_ viewModel: WitlyOnboardingConnectViewModel, _ api: FakeWaitingAPI) async {
        #expect(await eventually { viewModel.state.phase == .ready })
        viewModel.process(viewAction: .confirmReady)
        viewModel.context.phoneNumber = "+15550100"
        viewModel.process(viewAction: .submitPhone)
        #expect(await eventually { await api.openWaits == 1 })
    }
    
    private func isWaiting(_ viewModel: WitlyOnboardingConnectViewModel) -> Bool {
        if case .instagramWaiting = viewModel.state.phase {
            true
        } else {
            false
        }
    }
    
    @Test("Approving in Instagram: the page keeps waiting and then connects, with one login")
    func instagram() async {
        let api = FakeWaitingAPI(first: credentialsStep, replies: [.failure(dropped), .failure(dropped)])
        let viewModel = makeViewModel(api)
        await waitForApproval(viewModel, api)
        #expect(await api.waits.count == 3)
        #expect(isWaiting(viewModel))
        #expect(viewModel.state.errorMessage == nil)
        
        await api.addReply(.success(completeStep))
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        
        #expect(await eventually { viewModel.state.phase == .connected })
        #expect(viewModel.state.errorMessage == nil)
        #expect(await api.starts == 1)
        #expect(await api.waits.count == 4)
    }
    
    @Test("Instagram asked for a code while nobody listened: the page shows that step, in the same login")
    func movedOn() async {
        let api = FakeWaitingAPI(first: credentialsStep, replies: [.failure(dropped)])
        let viewModel = makeViewModel(api)
        await waitForApproval(viewModel, api)
        
        await api.addReply(.success(codeStep))
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        
        #expect(await eventually {
            if case .instagramVerification(let prompt) = viewModel.state.phase {
                prompt.stepId == "code"
            } else {
                false
            }
        })
        #expect(viewModel.state.errorMessage == nil)
        #expect(await api.txnIDs == ["t1", "t1", "t1"])
        #expect(await api.starts == 1)
    }
    
    @Test("Instagram moved on too far: the login has to be started again")
    func movedOnTooFar() async {
        let api = FakeWaitingAPI(first: credentialsStep)
        let viewModel = makeViewModel(api)
        await waitForApproval(viewModel, api)
        
        await api.addReply(.failure(AGChatAPIError(status: 502, detail: "x", code: "M_BAD_STATE")))
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        
        #expect(await eventually { viewModel.state.phase == .instagramLogin })
        #expect(viewModel.state.errorMessage == WitlyOnboardingConnectViewModel.instagramMessage(for: .expired, verifying: false))
        #expect(await api.starts == 1)
    }
    
    @Test("Two approvals in a row: the page doesn't ask in a rush, and asks at once when the app comes back")
    func sameStepAgain() async {
        let api = FakeWaitingAPI(first: credentialsStep, replies: [.success(approvalStep)])
        let viewModel = makeViewModel(api, timing: quickTiming(firstPause: 60))
        await logInToInstagram(viewModel)
        #expect(await eventually { await api.waits.count == 1 })
        try? await Task.sleep(for: .milliseconds(100))
        #expect(await api.waits.count == 1)
        #expect(isWaiting(viewModel))
        #expect(viewModel.state.errorMessage == nil)
        
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        
        #expect(await eventually { await api.openWaits == 1 })
        #expect(await api.waits.count == 2)
        #expect(await api.starts == 1)
        viewModel.process(viewAction: .skip)
    }
    
    @Test("Without the background nothing is sent again")
    func becomingActiveAlone() async {
        let api = FakeWaitingAPI(first: credentialsStep)
        let viewModel = makeViewModel(api)
        await waitForApproval(viewModel, api)
        
        viewModel.process(viewAction: .becameActive)
        try? await Task.sleep(for: .milliseconds(50))
        
        #expect(await api.waits.count == 1)
        viewModel.process(viewAction: .skip)
    }
    
    @Test("Start over and Skip end the waiting", arguments: [true, false])
    func cancelling(isStartingOver: Bool) async {
        let api = FakeWaitingAPI(first: credentialsStep)
        let viewModel = makeViewModel(api)
        await waitForApproval(viewModel, api)
        
        viewModel.process(viewAction: isStartingOver ? .startOver : .skip)
        #expect(await eventually { await api.openWaits == 0 })
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        try? await Task.sleep(for: .milliseconds(50))
        
        #expect(await api.waits.count == 1)
        #expect(viewModel.state.errorMessage == nil)
    }
    
    @Test("Leaving the page ends the waiting")
    func leavingThePage() async {
        let api = FakeWaitingAPI(first: credentialsStep)
        let viewModel = makeViewModel(api)
        await waitForApproval(viewModel, api)
        
        viewModel.stop()
        
        #expect(await eventually { await api.openWaits == 0 })
        #expect(await api.waits.count == 1)
    }
    
    @Test("The approval was refused or ran out: the page says that Instagram didn't let the login through", arguments: [
        .failure(AGChatAPIError(status: 400, detail: "x", code: "FI.MAU.META_AFAD_STOPPED")),
        .failure(AGChatAPIError(status: 400, detail: "x", code: "FI.MAU.META_UNSUPPORTED_WEB_CHECKPOINT")),
        .failure(AGChatAPIError(status: 400, detail: "x")),
        .success(credentialsStep)
    ] as [Result<LoginStep, any Error>])
    func instagramStops(reply: Result<LoginStep, any Error>) async {
        let api = FakeWaitingAPI(first: credentialsStep, replies: [.failure(dropped)])
        let viewModel = makeViewModel(api)
        await waitForApproval(viewModel, api)
        
        await api.addReply(reply)
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        
        #expect(await eventually { viewModel.state.phase == .instagramLogin })
        #expect(viewModel.state.errorMessage == WitlyOnboardingConnectViewModel.instagramMessage(for: .notApproved, verifying: false))
        #expect(await api.starts == 1)
    }
    
    @Test("The bridge fails while the page waits: the internet isn't blamed", arguments: ["M_UNKNOWN", "M_FORBIDDEN"])
    func bridgeFailsWhileWaiting(code: String) async {
        let api = FakeWaitingAPI(first: credentialsStep, replies: [.failure(AGChatAPIError(status: 502, detail: "x", code: code))])
        let viewModel = makeViewModel(api)
        await logInToInstagram(viewModel)
        
        #expect(await eventually { viewModel.state.errorMessage != nil })
        #expect(viewModel.state.phase == .instagramLogin)
        #expect(viewModel.state.errorMessage == WitlyOnboardingConnectViewModel.instagramMessage(for: .stepFailed, verifying: false))
        #expect(await api.waits.count == 1)
    }
    
    @Test("Our own server is away while the page waits: Instagram isn't blamed")
    func instagramServerAway() async {
        let api = FakeWaitingAPI(first: credentialsStep, replies: Array(repeating: .failure(AGChatAPIError(status: 502, detail: "x")), count: 3))
        let viewModel = makeViewModel(api, timing: quickTiming(serverFailures: 3))
        await logInToInstagram(viewModel)
        
        #expect(await eventually { viewModel.state.errorMessage != nil })
        #expect(viewModel.state.phase == .instagramLogin)
        #expect(viewModel.state.errorMessage == UntranslatedL10n.screenWitlyConnectErrorUnfinished)
        #expect(await api.waits.count == 3)
    }
    
    @Test("Entering the code in WhatsApp: the code stays, and the page then connects")
    func whatsApp() async {
        let api = FakeWaitingAPI(first: phoneStep, afterFirst: pairingStep, replies: [.failure(dropped)])
        let viewModel = makeViewModel(api, platform: .whatsapp)
        await waitForPairing(viewModel, api)
        #expect(viewModel.state.phase == .pairing)
        #expect(viewModel.state.pairingCode == "ABCD-EFGH")
        #expect(viewModel.state.errorMessage == nil)
        
        // WhatsApp's bridge forgets a login once it has finished.
        await api.addReply(.failure(gone))
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        
        #expect(await eventually { viewModel.state.phase == .connected })
        #expect(await api.starts == 1)
        #expect(await api.waits.map(\.stepID) == ["pair", "pair", "pair"])
        #expect(await api.txnIDs == ["t2", "t2", "t2"])
    }
    
    @Test("WhatsApp giving up on the code is still an error")
    func whatsAppGivesUp() async {
        let api = FakeWaitingAPI(first: phoneStep, afterFirst: pairingStep)
        let viewModel = makeViewModel(api, platform: .whatsapp)
        await waitForPairing(viewModel, api)
        
        await api.addReply(.failure(AGChatAPIError(status: 400, detail: "x", code: "FI.MAU.WHATSAPP.LOGIN_TIMEOUT")))
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        
        #expect(await eventually { viewModel.state.errorMessage != nil })
        #expect(viewModel.state.phase == .pairing)
        #expect(viewModel.state.errorMessage != UntranslatedL10n.screenWitlyConnectErrorUnfinished)
    }
    
    @Test("Our own server is away while the code shows: WhatsApp isn't blamed")
    func whatsAppServerAway() async {
        let api = FakeWaitingAPI(first: phoneStep, afterFirst: pairingStep)
        let viewModel = makeViewModel(api, platform: .whatsapp, timing: quickTiming(serverFailures: 1))
        await waitForPairing(viewModel, api)
        
        await api.addReply(.failure(AGChatAPIError(status: 502, detail: "x")))
        viewModel.process(viewAction: .enteredBackground)
        viewModel.process(viewAction: .becameActive)
        
        #expect(await eventually { viewModel.state.errorMessage != nil })
        #expect(viewModel.state.phase == .pairing)
        #expect(viewModel.state.errorMessage == UntranslatedL10n.screenWitlyConnectErrorUnfinished)
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Waits for the answer to one `display_and_wait` step of a chat app's login, while the user approves it or
/// enters a code in that app.
///
/// The request for that answer often breaks off while the login itself goes on: iOS suspends Witly as soon as
/// the other app is in front, the connection drops, or the server stops waiting after 230 seconds. The bridge
/// keeps the login for 30 minutes and runs each step only once, so sending the same request again joins the
/// step that is already running. It never starts a second login. If the bridge has moved on by one step in the
/// meantime, the step's `txnId` in the request makes it answer with the step it is at now.
///
/// One waiter is for one login attempt, whose waits follow each other: the pauses and limits go on from one to
/// the next. That matters when Instagram asks for two approvals in a row. Both steps have the same ID, so the
/// bridge can answer a repeated request at once, with the step it is still at, instead of waiting.
/// Cancelling the task that awaits `answer` ends it.
final class WitlyLoginWaiter {
    nonisolated struct Timing: Sendable {
        /// As long as the bridge keeps a login (`loginTimeout` in mautrix-go's `provisioninglogin.go`).
        var limit: TimeInterval = 30 * 60
        /// The pause before asking again. It doubles with every quick failure or answer, up to `longestPause`.
        var firstPause: TimeInterval = 1
        var longestPause: TimeInterval = 10
        /// A request that lasted this long was really waiting, so the next pause is short again.
        var realWait: TimeInterval = 30
        /// Quick failures of the server, without a real wait between them, before giving up. A missing connection
        /// has no such limit.
        var serverFailures = 10
        /// How often, and how many times, to look whether a login that is gone had finished. Together a bit
        /// more than the 30 seconds in which the backend notices a login nobody told it about.
        var statusPause: TimeInterval = 5
        var statusChecks = 8
        /// A request younger than this was sent on coming back and is left alone: it may be refreshing the sign-in.
        var freshRequest: TimeInterval = 5
    }
    
    private let timing: Timing
    private let now: @Sendable () -> Date
    
    private var startedAt: Date?
    private var askedAt: Date
    private var pause: TimeInterval
    private var serverFailures = 0
    private var needsPause = false
    private var cancelRequest: (() -> Void)?
    private var cancelPause: (() -> Void)?
    private var isAskingAgain = false
    
    init(timing: Timing = .init(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.timing = timing
        self.now = now
        askedAt = now()
        pause = timing.firstPause
    }
    
    /// Sends `request` until it is answered, the login really failed, or its time is over.
    ///
    /// Returns `nil` if the login finished while nobody was listening and the bridge can't say so any more.
    /// Then only `status` can tell.
    func answer<Answer: Sendable>(to request: @escaping @Sendable () async throws -> Answer,
                                  status: @escaping @Sendable () async throws -> BridgeStatusResponse) async throws -> Answer? {
        let startedAt = startedAt ?? now()
        self.startedAt = startedAt
        
        while true {
            if needsPause {
                needsPause = false
                await wait(for: pause)
                try Task.checkCancellation()
                pause = min(pause * 2, timing.longestPause)
            }
            guard now().timeIntervalSince(startedAt) < timing.limit else {
                if try await hasFinished(status, checks: 1) {
                    return nil
                }
                throw AGChatAPIError(status: -1, detail: "The login took too long", code: "FI.MAU.BRIDGE.LOGIN_TIMED_OUT")
            }
            
            askedAt = now()
            do {
                let answer = try await send(request)
                // If the answer is a step to wait for again, that is asked for at once only after a real wait.
                needsPause = !resetAfterRealWait()
                return answer
            } catch {
                try Task.checkCancellation()
                
                if isAskingAgain, Self.isCancellation(error) {
                    isAskingAgain = false
                } else {
                    guard let interruption = Interruption(error) else {
                        if Self.isLoginGone(error), try await hasFinished(status, checks: timing.statusChecks) {
                            return nil
                        }
                        throw error
                    }
                    resetAfterRealWait()
                    if interruption == .server {
                        serverFailures += 1
                        guard serverFailures < timing.serverFailures else { throw error }
                    }
                    needsPause = true
                }
                WitlyLog.info("A login's waiting request broke off, asking again")
            }
        }
    }
    
    /// Sends the request again right away, for when the app is back in front. A request that was open while the
    /// app was suspended can hang without ever failing.
    func askAgainNow() {
        cancelPause?()
        guard let cancelRequest, now().timeIntervalSince(askedAt) >= timing.freshRequest else { return }
        isAskingAgain = true
        cancelRequest()
    }
    
    /// Whether no answer of the bridge arrived, because the connection or our own server is away.
    static func isInterruption(_ error: Error) -> Bool {
        Interruption(error) != nil
    }
    
    // MARK: - Private
    
    private enum Interruption {
        /// No answer arrived: no connection, a dropped one or a timeout.
        case connection
        /// The server failed without passing on an answer of the bridge.
        case server
        
        init?(_ error: Error) {
            switch error {
            case is URLError:
                self = .connection
            case let error as AGChatAPIError where error.status == -1 && error.code == nil:
                self = .connection
            case let error as AGChatAPIError where error.status >= 500 && error.code == nil:
                self = .server
            case let error as SupabaseAuthError where error.status == -1 || error.status >= 500:
                self = .server
            default:
                return nil
            }
        }
    }
    
    /// Whether the last request really waited. Then the pause and the count of failures start again.
    @discardableResult
    private func resetAfterRealWait() -> Bool {
        guard now().timeIntervalSince(askedAt) >= timing.realWait else { return false }
        pause = timing.firstPause
        serverFailures = 0
        return true
    }
    
    private static func isCancellation(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }
    
    /// The bridge doesn't know the login any more: it finished, failed or ran out earlier, or the bridge restarted.
    private static func isLoginGone(_ error: Error) -> Bool {
        ["M_NOT_FOUND", "FI.MAU.BRIDGE.LOGIN_LOST"].contains((error as? AGChatAPIError)?.code)
    }
    
    private func send<Answer: Sendable>(_ request: @escaping @Sendable () async throws -> Answer) async throws -> Answer {
        try Task.checkCancellation()
        isAskingAgain = false
        let task = Task { try await request() }
        cancelRequest = { task.cancel() }
        defer { cancelRequest = nil }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }
    
    private func wait(for seconds: TimeInterval) async {
        let task = Task { _ = try? await Task.sleep(for: .seconds(seconds)) }
        cancelPause = { task.cancel() }
        defer { cancelPause = nil }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }
    
    /// `LOGGING_IN` stays for a while after a login that failed too, so this looks a few times and then gives up.
    private func hasFinished(_ status: @Sendable () async throws -> BridgeStatusResponse, checks: Int) async throws -> Bool {
        for check in 0..<checks {
            if check > 0 {
                await wait(for: timing.statusPause)
                try Task.checkCancellation()
            }
            do {
                let bridge = try await status()
                switch bridge.loginStatus {
                case "CONNECTED" where [.connected, .backfilling].contains(bridge.remoteState):
                    return true
                case "LOGGED_OUT":
                    return false
                default:
                    continue
                }
            } catch {
                try Task.checkCancellation()
                guard Interruption(error) != nil else { return false }
            }
        }
        return false
    }
}

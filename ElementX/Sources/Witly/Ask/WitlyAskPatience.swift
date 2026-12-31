//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Network
import UIKit

/// How long the app goes on asking the server for an answer that was made already, or is being made.
///
/// Asking with the key of the question only reads what the server has, so it is never charged. The server can't say that it has
/// nothing any more: it sends nothing then, as it does before Witly has begun.
nonisolated struct WitlyAskPatience: Sendable {
    /// Every question is answered or given up by then.
    static let answerLimit: TimeInterval = 180
    /// The server keeps an answer for 5 minutes.
    static let lifetime: TimeInterval = answerLimit + 5 * 60
    static let longestDelay: Duration = .seconds(15)
    /// Whatever the server has comes at once.
    static let shortestSilence: TimeInterval = 10
    
    /// Before the first retry. It doubles with each one after that.
    var firstDelay: Duration = .seconds(1)
    var now: @Sendable () -> Date = { .now }
    /// Waits at most this long. True when a good moment for another try came earlier.
    var wait: @Sendable (Duration) async throws -> Bool = { try await Self.waitForNextChance(atMost: $0) }
    
    func delay(beforeRetry retry: Int) -> Duration {
        min(firstDelay * (1 << min(retry, 10)), Self.longestDelay)
    }
    
    /// The server can't have the answer any more. A clock that was set back counts as well, but not by a little.
    func isOver(_ request: WitlyAskRequest) -> Bool {
        !(-60...Self.lifetime).contains(age(of: request))
    }
    
    /// The server would have something by now, if it still has anything.
    func isAnswerDue(_ request: WitlyAskRequest) -> Bool {
        age(of: request) > Self.answerLimit
    }
    
    /// How long the stream may stay silent before it is opened again.
    func silence(for request: WitlyAskRequest) -> TimeInterval {
        min(170, max(Self.shortestSilence, Self.answerLimit - age(of: request) + 1))
    }
    
    private func age(of request: WitlyAskRequest) -> TimeInterval {
        now().timeIntervalSince(request.askedAt)
    }
    
    /// Until the connection comes back or the app comes to the front.
    static func waitForNextChance(atMost delay: Duration) async throws -> Bool {
        let isEarly = await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                try? await Task.sleep(for: delay)
                return false
            }
            group.addTask {
                var wasGone = false
                for await path in NWPathMonitor() {
                    if path.status != .satisfied {
                        wasGone = true
                    } else if wasGone {
                        break
                    }
                }
                return true
            }
            group.addTask {
                for await _ in NotificationCenter.default.notifications(named: UIApplication.willEnterForegroundNotification).map({ _ in true }) {
                    break
                }
                return true
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
        try Task.checkCancellation()
        return isEarly
    }
}

//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Foundation

/// Whether the server answers while Witly is being set up. Without any answer for a while the page says that the set-up is paused.
///
/// It asks by itself, apart from the set-up, whose own requests may just take long. So a slow server isn't called away.
final class WitlySetupConnection {
    private let isPausedSubject = CurrentValueSubject<Bool, Never>(false)
    var isPausedPublisher: CurrentValuePublisher<Bool, Never> {
        isPausedSubject.asCurrentValuePublisher()
    }
    
    private(set) var isPaused: Bool {
        get { isPausedSubject.value }
        set { isPausedSubject.send(newValue) }
    }
    
    private var silence = Duration.zero
    private let patience: Duration
    private let tick: Duration
    private let answers: () async -> Bool
    
    /// - Parameters:
    ///   - patience: How long there may be no answer.
    ///   - tick: How often that is checked. Every third time the server is asked again.
    ///   - answers: Whether the server answers.
    init(patience: Duration = .seconds(15), tick: Duration = .seconds(1), answers: @escaping () async -> Bool) {
        self.patience = patience
        self.tick = tick
        self.answers = answers
    }
    
    /// For as long as the page shows.
    func watch() async {
        var round = 0
        while !Task.isCancelled {
            if round.isMultiple(of: 3) {
                // Not awaited: one that hangs must hold up neither the next nor the page.
                Task { if await answers() { answered() } }
            }
            round += 1
            
            let start = ContinuousClock.now
            try? await Task.sleep(for: tick)
            // The app may have been in the background meanwhile, which says nothing about the server.
            silence += min(ContinuousClock.now - start, tick * 2)
            if silence >= patience, !isPaused {
                WitlyLog.warning("No answer from the server; the set-up is paused")
                isPaused = true
            }
        }
    }
    
    /// Whether anything answers there.
    nonisolated static func answers(at url: URL, urlSession: URLSession = .witly) async -> Bool {
        guard let response = try? await urlSession.data(for: URLRequest(url: url, timeoutInterval: 15)).1 as? HTTPURLResponse else { return false }
        return !isAway(status: response.statusCode)
    }
    
    /// Whether that comes from what stands before a server, which itself doesn't answer. Cloudflare has numbers of its own for it.
    nonisolated static func isAway(status: Int) -> Bool {
        [502, 503, 504, 520, 521, 522, 523, 524, 530].contains(status)
    }
    
    /// Whether a request to sign in or up ended without an answer. What it asked for may have happened all the same.
    nonisolated static func isUnanswered(_ error: Error) -> Bool {
        switch error {
        case let error as URLError: error.code != .cancelled
        case let error as SupabaseAuthError: error.errorCode == nil && isAway(status: error.status)
        default: false
        }
    }
    
    // MARK: - Private
    
    private func answered() {
        silence = .zero
        if isPaused {
            WitlyLog.info("The server answers again; the set-up goes on")
            isPaused = false
        }
    }
}

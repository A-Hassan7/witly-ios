//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

typealias WitlyOnboardingAccountSetupViewModelType = StateStoreViewModelV2<WitlyOnboardingAccountSetupViewState, WitlyOnboardingAccountSetupViewAction>

/// Follows the setup of the account: how long it takes, whether it failed or nothing answers, and when it is done.
final class WitlyOnboardingAccountSetupViewModel: WitlyOnboardingAccountSetupViewModelType, WitlyOnboardingAccountSetupViewModelProtocol {
    /// From then on it takes longer than usual.
    private let usualTime: Duration
    private var isTakingLong = false
    
    private let sessionGate: WitlyOnboardingSessionGate
    private let sleep: (Duration) async throws -> Void
    @CancellableTask private var clock: Task<Void, Never>?
    @CancellableTask private var watch: Task<Void, Never>?
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingAccountSetupViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingAccountSetupViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(sessionGate: WitlyOnboardingSessionGate,
         connection: WitlySetupConnection,
         usualTime: Duration = .seconds(120),
         sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.sessionGate = sessionGate
        self.usualTime = usualTime
        self.sleep = sleep
        super.init(initialViewState: .init())
        
        startClock()
        // With the last failure, if the setup had one before this page opened.
        sessionGate.failurePublisher
            .compactMap(\.self)
            .sink { [weak self] in self?.fail($0) }
            .store(in: &cancellables)
        
        // An attempt can hang for long before it fails, so the page doesn't wait for that.
        connection.isPausedPublisher
            .dropFirst()
            .sink { [weak self] isPaused in
                if isPaused {
                    self?.pause()
                } else {
                    self?.goOn()
                }
            }
            .store(in: &cancellables)
        watch = Task { await connection.watch() }
        
        Task { [weak self] in
            guard await (try? sessionGate.readySession()) != nil else { return }
            self?.actionsSubject.send(.finished)
        }
    }
    
    isolated deinit {
        watch?.cancel()
    }
    
    override func process(viewAction: WitlyOnboardingAccountSetupViewAction) {
        switch viewAction {
        case .tryAgain:
            startClock()
            state.phase = .working
            sessionGate.retryNow()
        case .logOut:
            actionsSubject.send(.logOut)
        }
    }
    
    // MARK: - Private
    
    private func fail(_ failure: WitlySetupFailure) {
        state.phase = .failed(failure)
    }
    
    private func pause() {
        guard state.phase != .failed(.accountDeletion) else { return } // That is the end.
        state.phase = .paused(isTakingLong: isTakingLong)
    }
    
    private func goOn() {
        guard case .paused = state.phase else { return }
        state.phase = isTakingLong ? .takingLong : .working
        sessionGate.retryNow()
    }
    
    private func startClock() {
        isTakingLong = false
        clock = Task { [weak self, sleep, usualTime] in
            try? await sleep(usualTime)
            guard !Task.isCancelled else { return }
            self?.takesLong()
        }
    }
    
    private func takesLong() {
        isTakingLong = true
        switch state.phase {
        case .working: state.phase = .takingLong
        case .paused: state.phase = .paused(isTakingLong: true)
        case .takingLong, .failed: break
        }
    }
}

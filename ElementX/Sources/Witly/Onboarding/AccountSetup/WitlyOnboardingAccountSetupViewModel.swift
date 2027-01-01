//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import SwiftUI

typealias WitlyOnboardingAccountSetupViewModelType = StateStoreViewModelV2<WitlyOnboardingAccountSetupViewState, WitlyOnboardingAccountSetupViewAction>

/// Follows the setup of the account: how long it takes, whether it failed, and when it is done.
final class WitlyOnboardingAccountSetupViewModel: WitlyOnboardingAccountSetupViewModelType, WitlyOnboardingAccountSetupViewModelProtocol {
    /// From then on it takes longer than usual.
    static let usualTime = Duration.seconds(120)
    
    private let sessionGate: WitlyOnboardingSessionGate
    private let sleep: (Duration) async throws -> Void
    @CancellableTask private var clock: Task<Void, Never>?
    
    private let actionsSubject: PassthroughSubject<WitlyOnboardingAccountSetupViewModelAction, Never> = .init()
    var actionsPublisher: AnyPublisher<WitlyOnboardingAccountSetupViewModelAction, Never> {
        actionsSubject.eraseToAnyPublisher()
    }
    
    init(sessionGate: WitlyOnboardingSessionGate, sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.sessionGate = sessionGate
        self.sleep = sleep
        super.init(initialViewState: .init())
        
        startClock()
        // With the last failure, if the setup had one before this page opened.
        sessionGate.failurePublisher
            .compactMap(\.self)
            .sink { [weak self] in self?.fail($0) }
            .store(in: &cancellables)
        
        Task { [weak self] in
            guard await (try? sessionGate.readySession()) != nil else { return }
            self?.actionsSubject.send(.finished)
        }
    }
    
    override func process(viewAction: WitlyOnboardingAccountSetupViewAction) {
        switch viewAction {
        case .tryAgain:
            state.phase = .working
            startClock()
            sessionGate.retryNow()
        case .logOut:
            actionsSubject.send(.logOut)
        }
    }
    
    // MARK: - Private
    
    private func fail(_ failure: WitlySetupFailure) {
        clock = nil
        state.phase = .failed(failure)
    }
    
    private func startClock() {
        clock = Task { [weak self, sleep] in
            try? await sleep(Self.usualTime)
            guard !Task.isCancelled, self?.state.phase == .working else { return }
            self?.state.phase = .takingLong
        }
    }
}

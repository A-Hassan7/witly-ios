//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import UIKit

/// Confirming a device signs it first and stores the key of the message backup last. If the app is closed or goes offline
/// in between, the device counts as confirmed, so "Confirm your digital identity" never opens again, but the older
/// messages stay locked. This finishes the job with the code saved on this phone (`WitlySavedRecoveryCode`), for as long
/// as the session lives. Without a code that works, Element's "Your backup needs your recovery code" stays the way on.
@MainActor
final class WitlyUnfinishedRecovery {
    private let savedCode: WitlySavedRecoveryCode
    private let delay: Duration
    /// Each try asks the homeserver, and a code that was replaced elsewhere never works.
    private var triesLeft = 5
    private var cancellable: AnyCancellable?
    @CancellableTask private var task: Task<Void, Never>?
    
    /// - Parameters:
    ///   - isSettingUp: The first set-up of recovery passes through the same state.
    ///   - delay: Confirming on the page does too, and needs a moment to finish by itself.
    init(savedCode: WitlySavedRecoveryCode,
         isSettingUp: @escaping () -> Bool = { false },
         securityState: CurrentValuePublisher<SessionSecurityState, Never>,
         reachability: CurrentValuePublisher<HomeserverReachability, Never>,
         notificationCenter: NotificationCenter = .default,
         delay: Duration = .seconds(10)) {
        self.savedCode = savedCode
        self.delay = delay
        
        let becameActive = notificationCenter.publisher(for: UIApplication.didBecomeActiveNotification).map { _ in () }.prepend(())
        cancellable = securityState.combineLatest(reachability, becameActive)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.finishIfNeeded {
                    securityState.value.verificationState == .verified && securityState.value.recoveryState == .incomplete
                        && reachability.value == .reachable && !isSettingUp()
                }
            }
    }
    
    convenience init?(userSession: UserSessionProtocol, setup: WitlyRecoverySetup?) {
        guard let savedCode = WitlySavedRecoveryCode(clientProxy: userSession.clientProxy) else { return nil }
        self.init(savedCode: savedCode,
                  isSettingUp: { [weak setup] in setup?.isRunning == true },
                  securityState: userSession.sessionSecurityStatePublisher,
                  reachability: userSession.clientProxy.homeserverReachabilityPublisher)
    }
    
    private func finishIfNeeded(isNeeded: @escaping () -> Bool) {
        guard task == nil, triesLeft > 0, isNeeded() else { return }
        task = Task { [weak self, delay] in
            var delay = delay
            repeat {
                try? await Task.sleep(for: delay)
                delay *= 3
                guard !Task.isCancelled else { return }
            } while await self?.finish(isNeeded: isNeeded) == .failed
            self?.task = nil
        }
    }
    
    /// - Returns: `nil` if there is nothing left to do, or no more tries.
    private func finish(isNeeded: () -> Bool) async -> WitlySavedRecoveryCode.Outcome? {
        guard triesLeft > 0, isNeeded() else { return nil }
        let outcome = await savedCode.confirmDevice()
        if [.failed, .confirmed].contains(outcome) {
            triesLeft -= 1
        }
        return outcome
    }
}

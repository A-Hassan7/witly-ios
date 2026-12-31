//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
import Observation
import SwiftUI

/// The lock in front of what Witly knows. It opens once the user proves it's them, and closes when the app leaves the screen.
///
/// The screens behind it are covered whenever it isn't open (`witlyKnowsPrivacy`), however they got there.
@Observable
final class WitlyKnowsLock {
    enum Check {
        case passed
        /// The iPhone has no passcode, but Witly has a PIN.
        case needsPIN
        /// There is nothing to check against yet.
        case needsSetup
        /// The iPhone's question was cancelled or failed. The covered page stays, with a button that asks again.
        case refused
    }
    
    enum Event {
        /// The user should be told that the check didn't work.
        case refused
        /// The user doesn't remember their PIN.
        case forgotPIN
        /// Nobody can be asked over the screens, so they have to go.
        case closeScreens
    }
    
    private(set) var isOpen = false
    /// Another app, the app switcher or a system screen is in front.
    private(set) var isInactive = false
    /// The user is being asked to prove it's them.
    private(set) var isChecking = false
    /// The last time the iPhone asked, it was cancelled or failed.
    private var wasRefused = false
    
    /// Whether the cover has its button "Unlock": only once the iPhone's own question is gone, so that there are never two at a time.
    var canAskAgain: Bool {
        wasRefused && !isOpen && !isChecking && !isInactive
    }
    
    var isCovered: Bool {
        !isOpen || isInactive
    }
    
    @ObservationIgnored let events = PassthroughSubject<Event, Never>()
    @ObservationIgnored let appLockService: AppLockServiceProtocol
    /// Called when it closes, to let go of what was loaded.
    @ObservationIgnored var onClose: (() -> Void)?
    @ObservationIgnored private var shownScreens = 0
    @ObservationIgnored private var isInBackground = false
    /// A window with a screen behind the lock was put away, and it isn't known yet whether the whole app goes.
    @ObservationIgnored private var hasWindowLeft = false
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    
    init(appLockService: AppLockServiceProtocol, notificationCenter: NotificationCenter = .default) {
        self.appLockService = appLockService
        
        // Passing the app's own screen lock counts, so nobody is asked twice.
        appLockService.witlyIsUnlockedPublisher
            .sink { [weak self] isUnlocked in
                if isUnlocked {
                    self?.open()
                }
            }
            .store(in: &cancellables)
        
        notificationCenter.publisher(for: UIApplication.willResignActiveNotification)
            .sink { [weak self] _ in self?.isInactive = true }
            .store(in: &cancellables)
        notificationCenter.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in self?.didEnterBackground() }
            .store(in: &cancellables)
        notificationCenter.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.didBecomeActive() }
            .store(in: &cancellables)
    }
    
    /// Asks for Face ID, Touch ID or the iPhone's passcode, unless it is open already.
    func check() async -> Check {
        guard !isOpen else { return .passed }
        guard !isChecking else { return .refused }
        isChecking = true
        wasRefused = false
        defer { isChecking = false }
        
        let result = await appLockService.verifyDeviceOwner(reason: UntranslatedL10n.screenWitlyKnowsLockReason)
        guard !isInBackground else { return .refused }
        
        switch result {
        case .verified:
            open()
            return .passed
        case .appLockPINRequired:
            return .needsPIN
        case .unavailable:
            return .needsSetup
        case .unverified, .cancelled, .error:
            wasRefused = true
            events.send(.refused)
            return .refused
        }
    }
    
    /// The user passed the check in another way: their Witly PIN, or by setting one.
    func open() {
        isOpen = true
        wasRefused = false
    }
    
    /// A page is about to open and ask, so an answer from before doesn't count.
    func startOver() {
        wasRefused = false
    }
    
    /// "Unlock" on the cover.
    func askAgain() async {
        guard canAskAgain else { return }
        await askOverScreens()
    }
    
    func screenAppeared() {
        shownScreens += 1
    }
    
    func screenDisappeared() {
        shownScreens -= 1
    }
    
    /// One window with a screen behind the lock was put away, as on an iPad. If the whole app goes, the user is asked on the way back.
    func windowEnteredBackground() {
        guard !isInBackground else { return }
        if isInactive {
            hasWindowLeft = true
        } else {
            closeWithScreens()
        }
    }
    
    // MARK: - Private
    
    /// Without a passcode there is nothing to ask over the covered screens, so they go. Opening one again asks for the PIN, or to set one.
    private func askOverScreens() async {
        switch await check() {
        case .passed, .refused:
            break
        case .needsPIN, .needsSetup:
            if !isInBackground {
                events.send(.closeScreens)
            }
        }
    }
    
    /// Those in other windows go too, as nobody is asked there and covered they would have no way out.
    private func closeWithScreens() {
        guard isOpen else { return }
        isOpen = false
        onClose?()
        events.send(.closeScreens)
    }
    
    private func didEnterBackground() {
        isInBackground = true
        hasWindowLeft = false
        isOpen = false
        // Asked anew on the way back.
        wasRefused = false
        onClose?()
    }
    
    private func didBecomeActive() {
        isInactive = false
        if hasWindowLeft {
            hasWindowLeft = false
            closeWithScreens()
        }
        // Face ID also makes the app inactive for a moment. That isn't leaving it.
        guard isInBackground else { return }
        isInBackground = false
        
        // When the app's screen lock asks, that is the check.
        guard !isOpen, !(appLockService.isEnabled && appLockService.computeNeedsUnlock(didBecomeActiveAt: .now)) else { return }
        guard shownScreens > 0 else {
            // Those left open in another tab have no way out once they are covered.
            events.send(.closeScreens)
            return
        }
        Task { await askOverScreens() }
    }
}

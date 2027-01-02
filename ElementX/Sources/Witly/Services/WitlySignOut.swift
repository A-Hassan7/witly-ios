//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Foundation

/// Follows an account while it is signed out. `UserSessionManager.logout` tells it about every way of signing out, and
/// `RootFlowCoordinator` why the user asked for it and what to show afterwards.
final class WitlySignOut {
    /// Called when an account starts to sign out, so that its chats leave the screen at once.
    var onStart: ((_ userID: String) -> Void)?
    
    private let cleanup: WitlySignOutCleanup
    private let clearCaches: () -> Void
    private var intentTracker = WitlyLogoutIntentTracker()
    private var outcomes: [String: WitlySignOutCleanup.Outcome] = [:]
    
    init(cleanup: WitlySignOutCleanup = WitlySignOutCleanup(),
         clearCaches: @escaping () -> Void = {
             WitlySharedCache().clear()
             WitlyCreationFiles.shared.removeAll()
         }) {
        self.cleanup = cleanup
        self.clearCaches = clearCaches
    }
    
    func sessionStarted() {
        Task { await cleanup.sessionStarted() }
    }
    
    /// Why the next sign-out happens. Without it, a sign-out counts as the system's.
    func mark(_ intent: WitlyLogoutIntent) {
        intentTracker.mark(intent)
    }
    
    /// Call before the account leaves its homeserver. What it returns goes to `finish`.
    func start(_ clientProxy: ClientProxyProtocol) -> Departing {
        // Consumed first, so that no later sign-out can inherit it.
        let intent = intentTracker.consume()
        WitlyChatLogin.leaves(userID: clientProxy.userID)
        clearCaches()
        onStart?(clientProxy.userID)
        return Departing(account: WitlyCanonicalAccount(userID: clientProxy.userID, homeserverURL: clientProxy.homeserver),
                         deviceID: clientProxy.deviceID,
                         intent: intent)
    }
    
    /// Call once the account's chats were removed from this phone. It removes the rest that the account keeps here, and
    /// ends only this device's Witly sign-in.
    func finish(_ departing: Departing, isDeviceLoggedOut: Bool) async {
        outcomes[departing.account.userID] = await cleanup.finish(.init(account: departing.account,
                                                                        deviceID: departing.deviceID,
                                                                        intent: departing.intent,
                                                                        isDeviceLoggedOut: isDeviceLoggedOut))
        // Asked for while this sign-out was already on its way.
        _ = intentTracker.consume()
    }
    
    func takeOutcome(userID: String) -> WitlySignOutCleanup.Outcome? {
        outcomes.removeValue(forKey: userID)
    }
    
    struct Departing {
        let account: WitlyCanonicalAccount
        let deviceID: String?
        let intent: WitlyLogoutIntent
    }
}

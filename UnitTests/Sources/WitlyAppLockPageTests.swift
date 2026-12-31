//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine
@testable import ElementX
import Testing
import UIKit

/// What the app shows while it is locked or about to be. When it locks is Element's, see `AppLockUITests`.
@MainActor
struct WitlyAppLockPageTests {
    @Test(arguments: [false, true])
    func untilThePINIsAskedForThePageIsEmpty(hasFaceID: Bool) async throws {
        let service = AppLockServiceMock.mock()
        service.isEnabledPublisher = Just(true).eraseToAnyPublisher()
        service.biometricUnlockTrusted = hasFaceID
        service.computeNeedsUnlockDidBecomeActiveAtReturnValue = true
        service.unlockWithBiometricsReturnValue = .failed
        
        let center = NotificationCenter()
        let navigation = NavigationRootCoordinator()
        let flow = AppLockFlowCoordinator(initialState: .unlocked, appLockService: service, navigationCoordinator: navigation,
                                          notificationCenter: center, appSettings: .volatile())
        // The page has to be there before the window with the chats and sheets goes behind it.
        var pages = [(any CoordinatorProtocol)?]()
        let cancellable = flow.actions.sink { action in
            #expect(action == .lockApp)
            pages.append(navigation.rootCoordinator)
        }
        defer { cancellable.cancel() }
        
        for name in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification,
                     UIApplication.willEnterForegroundNotification] {
            center.post(name: name, object: nil)
        }
        #expect(pages.count == 3)
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(pages.count == 4)
        
        if hasFaceID {
            // Behind the question of Face ID too, which failed here.
            #expect(pages.allSatisfy { $0 is SplashScreenCoordinator })
            try await waitUntil { service.unlockWithBiometricsCallsCount == 1 }
            try await waitUntil {
                center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
                return pages.count == 5
            }
        } else {
            #expect(pages.dropLast().allSatisfy { $0 is SplashScreenCoordinator })
        }
        #expect(pages.last is AppLockScreenCoordinator)
    }
}

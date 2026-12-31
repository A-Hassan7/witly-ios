//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import Foundation

/// The app with settings open.
final class WitlyMadeUpSettingsScreen: WitlyMadeUpAppScreen {
    override class var name: String {
        "settings"
    }
    
    override var route: AppRoute? {
        .settings
    }
}

/// Developer options as they are without somebody signed in, so that "Flirting" shows without scrolling.
final class WitlyMadeUpDeveloperOptionsScreen: WitlyMadeUpScreen {
    override class var name: String {
        "developer-options"
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        let coordinator = NavigationStackCoordinator()
        coordinator.setRootCoordinator(DeveloperOptionsScreenCoordinator(appSettings: context.appSettings,
                                                                         screenHook: DefaultDeveloperOptionsScreenHook(), clientProxy: nil))
        return coordinator
    }
}
#endif

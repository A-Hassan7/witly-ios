//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

#if DEBUG
import SwiftUI

/// The Look page.
final class WitlyMadeUpLookScreen: WitlyMadeUpScreen {
    override class var name: String {
        "look"
    }
    
    override func start(in context: Context) -> CoordinatorProtocol? {
        let navigation = NavigationStackCoordinator()
        navigation.setRootCoordinator(WitlyLookScreenCoordinator(parameters: .init(appSettings: context.appSettings)))
        return navigation
    }
}
#endif

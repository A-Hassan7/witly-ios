//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine

@MainActor
protocol WitlyOnboardingConnectViewModelProtocol {
    var actionsPublisher: AnyPublisher<WitlyOnboardingConnectViewModelAction, Never> { get }
    var context: WitlyOnboardingConnectViewModelType.Context { get }
    
    /// Called when the page is gone for good, not when the app goes to the background.
    func stop()
}

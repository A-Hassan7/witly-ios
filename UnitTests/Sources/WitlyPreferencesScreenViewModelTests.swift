//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

@testable import ElementX
import Testing

@MainActor
struct WitlyPreferencesScreenViewModelTests {
    @Test
    func appearanceRowRoutesToTheAppearanceScreen() async throws {
        let viewModel = WitlyPreferencesScreenViewModel()
        
        let deferred = deferFulfillment(viewModel.actionsPublisher) { $0 == .appearance }
        viewModel.context.send(viewAction: .appearance)
        try await deferred.fulfill()
    }
}

extension WitlyPreferencesScreenViewModelAction: Equatable { }

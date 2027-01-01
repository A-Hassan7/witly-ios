//
// Copyright 2027 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Combine

protocol WitlyOnboardingAccountSetupViewModelProtocol {
    var actionsPublisher: AnyPublisher<WitlyOnboardingAccountSetupViewModelAction, Never> { get }
    var context: WitlyOnboardingAccountSetupViewModelType.Context { get }
}
